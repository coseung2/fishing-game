#!/usr/bin/env python3
"""Audit an unencrypted standalone Godot 4.6.1 Web PCK without extracting it."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import struct
import sys
from typing import BinaryIO

# Match Godot 4.6.1-stable core/io/file_access_pack.cpp and
# editor/export/editor_export_platform.cpp (PCK V3, standalone).
HEADER = struct.Struct("<4sIIIIIQQ64x")
U32 = struct.Struct("<I")
ITEM = struct.Struct("<QQ16sI")
ENGINE = (4, 6, 1)
MAX_PATH = 16_384
MAX_ENTRIES = 250_000
MAX_METADATA = 256 * 1024
CHUNK = 1024 * 1024
PATH_FIELD = re.compile(r'(path(?:\.[a-zA-Z0-9_-]+)?)\s*=\s*("(?:[^"\\]|\\.)*")')


class PackError(ValueError):
    """Not an auditable pack in the supported format."""


@dataclass(frozen=True, slots=True)
class Entry:
    path: str
    offset: int
    size: int
    md5: bytes


@dataclass(frozen=True, slots=True)
class Pack:
    size: int
    file_base: int
    directory_start: int
    directory_end: int
    entries: tuple[Entry, ...]


def read_exact(stream: BinaryIO, length: int, label: str) -> bytes:
    data = stream.read(length)
    if len(data) != length:
        raise PackError(f"Truncated {label}")
    return data


def canonical_path(value: str) -> str:
    path = value.removeprefix("res://")
    parts = path.split("/")
    if (
        not path
        or any(part in ("", ".", "..") for part in parts)
        or "\\" in path
        or ":" in path
        or any(ord(c) < 32 or ord(c) == 127 or 0xD800 <= ord(c) <= 0xDFFF for c in path)
    ):
        raise PackError(f"Invalid resource path: {value!r}")
    return "res://" + path


def read_pack(stream: BinaryIO) -> Pack:
    stream.seek(0, 2)
    size = stream.tell()
    stream.seek(0)
    magic, version, major, minor, patch, flags, file_base, directory = HEADER.unpack(
        read_exact(stream, HEADER.size, "PCK header")
    )
    if magic != b"GDPC":
        raise PackError("Not a standalone Godot PCK (GDPC not at byte 0)")
    if version != 3 or (major, minor, patch) != ENGINE:
        raise PackError(f"Unsupported PCK v{version} from Godot {major}.{minor}.{patch}; expected v3 / 4.6.1")
    if flags & ~2:
        raise PackError(f"Unsupported pack flags 0x{flags:x}; encrypted/sparse packs are not auditable")
    if not HEADER.size <= file_base <= directory <= size - U32.size:
        raise PackError("Header points outside the file or beyond payload")
    stream.seek(directory)
    count, = U32.unpack(read_exact(stream, U32.size, "directory count"))
    min_entry = U32.size + 4 + ITEM.size
    if count > MAX_ENTRIES or count > (size - stream.tell()) // min_entry:
        raise PackError("Invalid directory count")
    entries, seen = [], set()
    for index in range(count):
        n, = U32.unpack(read_exact(stream, U32.size, f"entry {index} path length"))
        if not 0 < n <= MAX_PATH or (n % 4) != 0 or stream.tell() + n + ITEM.size > size:
            raise PackError(f"Invalid padded path length for entry {index}")
        raw_path = read_exact(stream, n, f"entry {index} path")
        content = raw_path.rstrip(b"\0")
        if len(raw_path) - len(content) > 3:
            raise PackError(f"Invalid path padding for entry {index}")
        try:
            path = canonical_path(content.decode("utf-8"))
        except UnicodeDecodeError as exc:
            raise PackError(f"Invalid UTF-8 path for entry {index}") from exc
        if path in seen:
            raise PackError(f"Duplicate resource path: {path}")
        seen.add(path)
        offset, item_size, md5, item_flags = ITEM.unpack(read_exact(stream, ITEM.size, path))
        if item_flags:
            raise PackError(f"Unsupported entry flags 0x{item_flags:x}: {path}")
        absolute = file_base + offset
        if absolute > directory or item_size > directory - absolute:
            raise PackError(f"Payload out of bounds: {path}")
        entries.append(Entry(path, absolute, item_size, md5))
    end = file_base
    for entry in sorted((e for e in entries if e.size), key=lambda e: e.offset):
        if entry.offset < end:
            raise PackError(f"Overlapping payload: {entry.path}")
        end = entry.offset + entry.size
    return Pack(size, file_base, directory, stream.tell(), tuple(entries))


def hash_stream(stream: BinaryIO, length: int, hasher) -> str:
    left = length
    while left:
        part = read_exact(stream, min(left, CHUNK), "payload to hash")
        hasher.update(part)
        left -= len(part)
    return hasher.hexdigest()


def verify_payloads(stream: BinaryIO, pack: Pack) -> None:
    for e in sorted(pack.entries, key=lambda item: item.offset):
        stream.seek(e.offset)
        actual = hash_stream(stream, e.size, hashlib.md5(usedforsecurity=False))
        if actual != e.md5.hex():
            raise PackError(f"Payload MD5 mismatch: {e.path}")


def import_links(stream: BinaryIO, pack: Pack) -> tuple[list[dict], list[str]]:
    """Only explicit [remap] path / path.variant records, not runtime reachability."""
    links, unparsed = [], []
    names = {e.path for e in pack.entries}
    for entry in sorted(pack.entries, key=lambda e: e.path):
        _, _, suffix = entry.path.rpartition(".")
        if suffix not in ("import", "remap"):
            continue
        if entry.size > MAX_METADATA:
            unparsed.append(entry.path)
            continue
        stream.seek(entry.offset)
        try:
            content = read_exact(stream, entry.size, entry.path).rstrip(b"\0").decode("utf-8")
        except UnicodeDecodeError:
            unparsed.append(entry.path)
            continue
        inside = False
        found = False
        partial = False
        for line in content.splitlines():
            line = line.strip()
            if line.startswith("[") and line.endswith("]"):
                inside = line == "[remap]"
                continue
            if not inside or not re.match(r"path(?:\.[\w-]+)?\s*=", line):
                continue
            match = PATH_FIELD.fullmatch(line)
            if not match:
                partial = True
                continue
            key, value = match.groups()
            try:
                decoded = json.loads(value)
                if not decoded.startswith("res://"):
                    raise PackError("Remap target not in res://")
                target = canonical_path(decoded)
            except (ValueError, TypeError):
                partial = True
                continue
            links.append({
                "source": entry.path.removesuffix("." + suffix),
                "metadata": entry.path,
                "variant": key[5:] if key != "path" else "default",
                "target": target,
                "target_in_pack": target in names,
            })
            found = True
        if not found or partial:
            unparsed.append(entry.path)
    links.sort(key=lambda x: (x["source"], x["variant"], x["target"]))
    return links, unparsed


def audit(stream: BinaryIO, top: int = 20, check_payloads: bool = False) -> dict:
    pack = read_pack(stream)
    if check_payloads:
        verify_payloads(stream, pack)
    links, unparsed = import_links(stream, pack)
    by_target = defaultdict(list)
    for link in links:
        by_target[link["target"]].append(link["source"])

    stream.seek(0)
    sha256 = hash_stream(stream, pack.size, hashlib.sha256())
    ranking = sorted(pack.entries, key=lambda e: (-e.size, e.path))
    usage, counts = Counter(), Counter()
    for entry in ranking:
        extension = PurePosixPath(entry.path[6:]).suffix.lower() or "(none)"
        usage[extension] += entry.size
        counts[extension] += 1
    payload = sum(e.size for e in pack.entries)
    return {
        "schema_version": 1,
        "pck_version": 3,
        "godot_version": ".".join(map(str, ENGINE)),
        "sha256": sha256,
        "pack_bytes": pack.size,
        "files": len(pack.entries),
        "payload_md5_verified": check_payloads,
        "accounting": {
            "header_bytes": HEADER.size,
            "pre_payload_padding_bytes": pack.file_base - HEADER.size,
            "payload_bytes": payload,
            "payload_padding_bytes": pack.directory_start - pack.file_base - payload,
            "directory_bytes": pack.directory_end - pack.directory_start,
            "trailing_bytes": pack.size - pack.directory_end,
        },
        "by_extension": [
            {"extension": ext, "bytes": size, "files": counts[ext]}
            for ext, size in sorted(usage.items(), key=lambda x: (-x[1], x[0]))
        ],
        "largest_files": [
            {"path": e.path, "bytes": e.size, "offset": e.offset, "source_aliases": sorted(set(by_target[e.path]))}
            for e in ranking[:top]
        ],
        "remaps": links,
        "remap_metadata_unparsed": unparsed,
    }


def as_text(report: dict) -> str:
    lines = [
        f"Godot {report['godot_version']} PCK v{report['pck_version']}: "
        f"{report['pack_bytes']:,} B / {report['files']:,} entries",
        f"SHA-256: {report['sha256']}",
        "Byte accounting:",
    ]
    for key, value in report["accounting"].items():
        lines.append(f"  {value:>13,}  {key}")
    lines.append("Largest packed payloads (bytes):")
    for row in report["largest_files"]:
        lines.append(f"  {row['bytes']:>13,}  {row['path']}")
        for alias in row["source_aliases"]:
            lines.append(f"                  source: {alias}")
    lines.append("Payload by extension (bytes / files):")
    for row in report["by_extension"]:
        lines.append(f"  {row['bytes']:>13,}  {row['files']:>6,}  {row['extension']}")
    missing = [edge for edge in report["remaps"] if not edge["target_in_pack"]]
    lines.append(f"Explicit import/remap links: {len(report['remaps'])}; absent targets: {len(missing)}")
    for edge in missing:
        lines.append(f"  {edge['metadata']} [{edge['variant']}] -> {edge['target']}")
    for metadata in report["remap_metadata_unparsed"]:
        lines.append(f"  No complete static remap parsed: {metadata}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pck", type=Path, help="standalone Game Web .pck")
    parser.add_argument("--top", type=int, default=20, help="number of largest files to include")
    parser.add_argument("--json", action="store_true", help="stable machine-readable report, including all remap edges")
    parser.add_argument("--verify-payloads", action="store_true", help="verify each payload against its recorded MD5")
    args = parser.parse_args(argv)
    if args.top < 0:
        parser.error("--top must not be negative")
    try:
        with args.pck.open("rb") as stream:
            report = audit(stream, args.top, args.verify_payloads)
    except (OSError, PackError) as exc:
        print(f"PCK inventory: {exc}", file=sys.stderr)
        return 2
    print(json.dumps(report, ensure_ascii=False, indent=2) if args.json else as_text(report))
    return 0


if __name__ == "__main__":
    sys.exit(main())
