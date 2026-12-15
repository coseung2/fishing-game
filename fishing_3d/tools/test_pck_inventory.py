"""Byte-level tests for PCK v3 inventory; imports no production assets."""
import base64
import hashlib
import io
import struct
import unittest

from pck_inventory import HEADER, ITEM, U32, PackError, audit


def md5(data):
    return hashlib.md5(data, usedforsecurity=False).digest()


def align(data, n):
    data.extend(bytes((-len(data)) % n))


def pck(files, *, changed=None, trailing=b""):
    # Fab the same V3 layout as the export editor: absolute header, aligned
    # payloads, then directory with UTF-8+NUL-padded paths and relative offsets.
    packet = bytearray(HEADER.size)
    align(packet, 16)
    base = len(packet)
    records = []
    for path, content in files:
        align(packet, 16)
        records.append([path, len(packet) - base, len(content), md5(content), 0])
        packet.extend(content)
    align(packet, 16)
    directory = len(packet)
    packet.extend(U32.pack(len(records)))
    for i, entry in enumerate(records):
        if changed:
            changed(i, entry)
        path, offset, size, digest, flags = entry
        encoded = bytearray(path.encode("utf-8") if isinstance(path, str) else path)
        align(encoded, 4)
        packet.extend(U32.pack(len(encoded)))
        packet.extend(encoded)
        packet.extend(ITEM.pack(offset, size, digest, flags))
    HEADER.pack_into(packet, 0, b"GDPC", 3, 4, 6, 1, 2, base, directory)
    packet.extend(trailing)
    return bytes(packet)


class InventoryTest(unittest.TestCase):

    def test_godot_461_pckpacker_fixture(self):
        # Exact PCKPacker bytes, NOT the synthetic builder above. See
        # PCK_INVENTORY.md for the two inputs and the reproduction script.
        raw = base64.b64decode(
            b"R0RQQwMAAAAEAAAABgAAAAEAAAACAAAAgAAAAAAAAADAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
            b"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
            b"AAAAAAAAAAAAAAAAAAAAAf7/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFtyZW1hcF0KcGF0"
            b"aD0icmVzOi8vdGlueS5iaW4iCgAAAgAAAAgAAAB0aW55LmJpbgAAAAAAAAAABAAAAAAAAADxKawt"
            b"ig7nSSMBLRyO2DqGAAAAABAAAAB0aW55LnJhdy5yZW1hcAAAIAAAAAAAAAAeAAAAAAAAAPKV1M8i"
            b"Q4QPYup1eReFNpYAAAAA",
            validate=True,
        )
        report = audit(io.BytesIO(raw), check_payloads=True)
        self.assertEqual(report["sha256"], "35206d3cbd40f424887633a60f63f68d2ccb739af9b06f1577990c677e0e0ac9")
        self.assertTrue(report["payload_md5_verified"])
        self.assertEqual(report["files"], 2)
        self.assertEqual(report["pack_bytes"], 300)
        self.assertEqual(sum(report["accounting"].values()), 300)
        self.assertEqual(report["accounting"]["payload_bytes"], 34)
        self.assertEqual(report["largest_files"], [
            {"path": "res://tiny.raw.remap", "offset": 160, "bytes": 30, "source_aliases": []},
            {"path": "res://tiny.bin", "offset": 128, "bytes": 4, "source_aliases": ["res://tiny.raw"]},
        ])
        self.assertEqual(report["remaps"], [{
            "source": "res://tiny.raw", "metadata": "res://tiny.raw.remap", "variant": "default",
            "target": "res://tiny.bin", "target_in_pack": True,
        }])
        self.assertEqual(report["remap_metadata_unparsed"], [])
        corrupt = bytearray(raw)
        corrupt[128] ^= 1
        with self.assertRaisesRegex(PackError, r"Payload MD5 mismatch: res://tiny\.bin"):
            audit(io.BytesIO(corrupt), check_payloads=True)

    def test_accounting_and_order(self):
        data = pck([("z.gdc", b"y" * 129), ("가나다.bin", b"y" * 129), ("a.gdc", b"")], trailing=b"test")
        row = audit(io.BytesIO(data), top=2, check_payloads=True)
        self.assertEqual(row, audit(io.BytesIO(data), top=2, check_payloads=True))
        self.assertEqual(row["sha256"], hashlib.sha256(data).hexdigest())
        self.assertEqual(row["pack_bytes"], len(data))
        self.assertTrue(row["payload_md5_verified"])
        self.assertEqual(row["files"], 3)
        self.assertEqual(sum(row["accounting"].values()), len(data))
        self.assertEqual(row["accounting"]["header_bytes"], 104)
        self.assertEqual(row["accounting"]["pre_payload_padding_bytes"], 8)
        self.assertEqual(row["accounting"]["payload_bytes"], 258)
        self.assertEqual(row["accounting"]["trailing_bytes"], 4)
        self.assertEqual([f["path"] for f in row["largest_files"]], ["res://z.gdc", "res://가나다.bin"])
        self.assertEqual(row["by_extension"][1], {"extension": ".gdc", "bytes": 129, "files": 2})

    def test_import_per_variant_and_missing_target_without_guessing(self):
        data = pck([
            ("Lake.gd.remap", b'[remap]\npath="res://Lake.gdc"\n'),
            ("Lake.gdc", b"GDScript compiled"),
            ("assets/test.webp.import", b'[remap]\npath.s3tc="res://tex.ctex"\npath.etc2="res://missing.ctex"\n\0'),
            ("tex.ctex", b"mock binary image bytes"),
            ("unknown.remap", b'[deps]\npath="res://never"\n'),
            ("partial.remap", b'[remap]\npath="not_game_data"\n'),
        ])
        report = audit(io.BytesIO(data))
        self.assertEqual(report["remap_metadata_unparsed"], ["res://partial.remap", "res://unknown.remap"])
        self.assertEqual({edge["variant"] for edge in report["remaps"]}, {"default", "etc2", "s3tc"})
        self.assertEqual([e["target"] for e in report["remaps"] if not e["target_in_pack"]], ["res://missing.ctex"])
        texture = next(row for row in report["largest_files"] if row["path"] == "res://tex.ctex")
        self.assertEqual(texture["source_aliases"], ["res://assets/test.webp"])
        self.assertEqual(audit(io.BytesIO(data), top=0)["largest_files"], [])

    def test_bad_magic_engine_flags_and_bounds(self):
        data = pck([("ok.bin", b"hello")])
        for offset, packer, value, pattern in (
            (0, "<4s", b"zip!", "standalone"),
            (4, "<I", 2, "Unsupported PCK"),
            (16, "<I", 0, "expected v3 / 4.6.1"),
            (16, "<I", 2, r"Unsupported PCK v3 from Godot 4\.6\.2; expected v3 / 4\.6\.1"),
            (20, "<I", 1, "Unsupported pack flags"),
            (20, "<I", 4, "Unsupported pack flags"),
            (20, "<I", 8, "Unsupported pack flags"),
            (24, "<Q", 99, "Header points"),
            (32, "<Q", len(data), "Header points"),
        ):
            with self.subTest(offset=offset, value=value):
                tampered = bytearray(data)
                struct.pack_into(packer, tampered, offset, value)
                with self.assertRaisesRegex(PackError, pattern):
                    audit(io.BytesIO(tampered))

    def test_rejects_count_length_paths_and_entry_flags(self):
        data = pck([("a.bin", b"a")])
        directory, = struct.unpack_from("<Q", data, 32)
        for offset, length, pattern in (
            (directory, 987654321, "directory count"),
            (directory + 4, 2147483647, "path length"),
            (directory + 4, 5, "path length"),
        ):
            with self.subTest(offset=offset, length=length):
                tampered = bytearray(data)
                struct.pack_into("<I", tampered, offset, length)
                with self.assertRaisesRegex(PackError, pattern):
                    audit(io.BytesIO(tampered))
        for file in ["../sample", "/absolute", "path\\source", "a//b", b"\xff", b"a\0bad"]:
            with self.subTest(file=file):
                with self.assertRaises(PackError):
                    audit(io.BytesIO(pck([(file, b"a")])))
        with self.assertRaisesRegex(PackError, "Duplicate resource"):
            audit(io.BytesIO(pck([("a.bin", b"a"), ("res://a.bin", b"b")])))
        for flags in (1, 2, 4, 8):
            with self.subTest(flags=flags):
                with self.assertRaisesRegex(PackError, "Unsupported entry flags"):
                    audit(io.BytesIO(pck([("a.bin", b"a")], changed=lambda i, e: e.__setitem__(4, flags))))

    def test_rejects_payload_overflow_overlap_and_corruption(self):
        rows = [("a.bin", b"abcdefghijklmnopqrstuvwxyz"), ("b.bin", b"ed")]
        with self.assertRaisesRegex(PackError, "Payload out of bounds"):
            audit(io.BytesIO(pck(rows, changed=lambda i, e: e.__setitem__(2, 100_000_000))))
        def move_second(i, entry):
            if i:
                entry[1] = 5
        with self.assertRaisesRegex(PackError, "Overlapping payload"):
            audit(io.BytesIO(pck(rows, changed=move_second)))
        corrupt = bytearray(pck(rows))
        corrupt[112] ^= 1
        self.assertFalse(audit(io.BytesIO(corrupt))["payload_md5_verified"])
        with self.assertRaisesRegex(PackError, "Payload MD5 mismatch"):
            audit(io.BytesIO(corrupt), check_payloads=True)

    def test_directory_truncation(self):
        good = pck([("one.bin", b"pass")])
        for truncated in [good[:103], good[:-5], good[:-1]]:
            with self.subTest(size=len(truncated)):
                with self.assertRaises(PackError):
                    audit(io.BytesIO(truncated))


if __name__ == "__main__":
    unittest.main()
