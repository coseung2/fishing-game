"""Build the draft Windows x64 extension from only exact, public inputs."""
from __future__ import annotations

from hashlib import file_digest
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import urllib.parse
import urllib.request
import zipfile

CPP = "7d69bf214ce5f4bd2a75ce9047f606bdd536e679"
OFFICIAL = "4.6.1.stable.official.14d19694e"
EDITOR = "Godot_v4.6.1-stable_win64.exe"
CONSOLE = "Godot_v4.6.1-stable_win64_console.exe"
EDITOR_SHA = {
    EDITOR: "1e5efe381f62ee1cea6bc18caac71c0c74bd6e68e6af5c6efb3dbe76628f61c7",
    CONSOLE: "bd9e27c6994a128aaab45cdda4d372de87b91900618ba2de55c6aa29248d5b56",
}
DLL = "sanbit_save_profile_lock.dll"
DESCRIPTOR = "SanbitSaveProfileLock.gdextension"
ENTRY = "sanbit_save_profile_lock_init"
INPUTS = {
    "godot-cpp.tar.gz": ("https://codeload.github.com/godotengine/godot-cpp/tar.gz/" + CPP,
                         "a342b531be78c49af85cbec33103c908821fb12bfff940e80bb4ea1cd57579a0", 5_000_000),
    "llvm-mingw.zip": ("https://github.com/mstorsjo/llvm-mingw/releases/download/20260616/llvm-mingw-20260616-ucrt-x86_64.zip",
                       "b9b68a4d276e16fa25802aaba458e4638f64b3884c290aaccdc2d87083b6ca35", 187_504_083),
    "python.zip": ("https://www.python.org/ftp/python/3.13.9/python-3.13.9-embed-amd64.zip",
                   "91d828c2da3a029b41699e918674a0cb379c02cf20dab9c501306885f837402a", 13_000_000),
    "scons.whl": ("https://files.pythonhosted.org/packages/8e/43/d6285848e893c19682c06e92679dc1a07d37ff7ea148747b1df681ec496c/scons-4.11.1-py3-none-any.whl",
                  "454cef364348053422696e3d2ecb4fa593c96a624f955842eaaea64f95c8d11d", 5_000_000),
}
LLVM_VERSION = "22.1.8"
LLVM_COMMIT = "ca7933e47d3a3451d81e72ac174dcb5aa28b59d1"
ALLOW_HOSTS = frozenset({"github.com", "codeload.github.com", "release-assets.githubusercontent.com",
                         "objects.githubusercontent.com", "api.github.com", "files.pythonhosted.org", "www.python.org"})


def fail(msg):
    raise RuntimeError(msg)


def sha(path):
    with path.open("rb") as f:
        return file_digest(f, "sha256").hexdigest()


def check_url(url):
    item = urllib.parse.urlsplit(url)
    if (item.scheme != "https" or item.hostname not in ALLOW_HOSTS or item.username is not None
            or item.password is not None or item.port not in (None, 443)):
        fail("Unapproved dependency source/redirect")
    return url


class CheckedRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return super().redirect_request(req, fp, code, msg, headers, check_url(newurl))


def archives(root, offline=None):
    root.mkdir()
    opener = urllib.request.build_opener(CheckedRedirect())
    output = {}
    for key, (url, wanted, cap) in INPUTS.items():
        path = root / key
        if offline is None:
            try:
                request = urllib.request.Request(check_url(url), headers={"User-Agent":"sanbit-private-windows-qa/1"})
                with opener.open(request, timeout=45) as src, path.open("xb") as dst:
                    total = 0
                    for chunk in iter(lambda:src.read(1024 * 1024), b""):
                        total += len(chunk)
                        if total > cap:
                            fail(f"Unexpected size: {key}")
                        dst.write(chunk)
            except (OSError, ValueError):
                # The public archive can also be supplied offline at its immutable hash.
                fail(f"The approved dependency could not be fetched: {key}")
        else:
            shutil.copyfile(offline / key, path)
        if path.stat().st_size > cap or sha(path) != wanted:
            fail(f"Approved dependency digest mismatch: {key}")
        output[key] = path
    return output


def safe_parts(value):
    if ("\\" in value or ":" in value or value.startswith("/") or
            any(v in ("", ".", "..") or v.endswith((" ", ".")) for v in value.rstrip("/").split("/"))):
        fail("Unexpected path in a pinned dependency")
    return PurePosixPath(value).parts


def unzip(archive, dest, prefix=None):
    dest.mkdir()
    seen = set()
    with zipfile.ZipFile(archive) as z:
        for entry in z.infolist():
            names = safe_parts(entry.filename)
            if stat.S_ISLNK(entry.external_attr >> 16):
                fail("Refusing an indirect ZIP file")
            if prefix:
                if names[0] != prefix:
                    fail("Unexpected pinned archive root")
                names = names[1:]
            if not names:
                continue
            rel = "/".join(names).casefold()
            if rel in seen:
                fail("Duplicate pinned ZIP path")
            seen.add(rel)
            where = dest.joinpath(*names)
            if entry.is_dir():
                where.mkdir(parents=True, exist_ok=True)
            else:
                where.parent.mkdir(parents=True, exist_ok=True)
                with z.open(entry) as src, where.open("xb") as out:
                    shutil.copyfileobj(src, out)


def cpp_sources(archive, dest):
    dest.mkdir()
    seen = set()
    with tarfile.open(archive, "r:gz") as tar:
        for entry in tar:
            parts = safe_parts(entry.name)
            if parts[0] != f"godot-cpp-{CPP}" or not (entry.isdir() or entry.isfile()):
                fail("Unexpected source archive path or type")
            if len(parts) == 1:
                continue
            rel = "/".join(parts[1:]).casefold()
            if rel in seen:
                fail("Duplicate pinned archive path")
            seen.add(rel)
            where = dest.joinpath(*parts[1:])
            if entry.isdir():
                where.mkdir(parents=True, exist_ok=True)
            else:
                where.parent.mkdir(parents=True, exist_ok=True)
                with tar.extractfile(entry) as src, where.open("xb") as out:
                    shutil.copyfileobj(src, out)


def command(args, work, env, timeout):
    result = subprocess.run(args, cwd=work, env=env, timeout=timeout, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
    if result.returncode:
        print(result.stdout[-10_000:].replace("::", ": :"), flush=True)
        fail(f"Pinned tool failed: {Path(args[0]).name} ({result.returncode})")
    return result.stdout


def prove_dll(dll, objdump, env):
    with dll.open("rb") as f:
        dos = f.read(64)
        if len(dos) != 64 or dos[:2] != b"MZ":
            fail("Expected an MZ image")
        f.seek(struct.unpack_from("<I", dos, 60)[0])
        pe = f.read(24)
        if len(pe) != 24 or pe[:6] != b"PE\0\0\x64\x86":
            fail("The lock extension is not x86-64 PE")
        optional_size, characteristics = struct.unpack_from("<HH", pe, 20)
        optional = f.read(optional_size)
        if (not characteristics & 0x2000 or len(optional) < 224 or
                struct.unpack_from("<H", optional)[0] != 0x20B
                or any(struct.unpack_from("<II", optional, 112 + 8 * 13))):
            fail("Expected a PE32+ DLL with no delayed dependency loading")
    listing = command([objdump, "-p", dll], dll.parent, env, timeout=60)
    imports = sorted({x.casefold() for x in re.findall(r"(?m)^\s*DLL Name:\s*([A-Za-z0-9_.-]+)\s*$", listing)})
    if ("kernel32.dll" not in imports or any(
        x not in ("kernel32.dll", "ucrtbase.dll", "ntdll.dll", "msvcrt.dll", "advapi32.dll") and
        not re.fullmatch(r"api-ms-win-crt-[a-z-]+-l1-1-0\.dll", x) for x in imports
    )):
        fail(f"Non-system extension imports: {imports}")
    exports = re.findall(r"(?m)^\s*[0-9]+\s+0x[0-9A-Fa-f]+\s+([A-Za-z_][A-Za-z0-9_]+)\s*$",listing)
    # llvm-objdump's export table uses Ordinal/RVA/Name rows. Require the one
    # public entry, and never load this scratch DLL for static inspection.
    if exports != [ENTRY]:
        fail(f"Unexpected public extension ABI: {exports}")
    return {"name":DLL,"bytes":dll.stat().st_size,"sha256":sha(dll),"imports":imports,"exports":exports}


def build(source, work, editor, engine_env, offline=None):
    if sys.platform != "win32" or struct.calcsize("P") != 8:
        fail("This path builds only on the isolated x64 Windows runner")
    if not all(sha(editor.parent / f) == want for f,want in EDITOR_SHA.items()) or editor.name != CONSOLE:
        fail("Unexpected Godot 4.6.1 tools")
    work.mkdir()
    paths = archives(work/"archives",offline)
    cpp_sources(paths["godot-cpp.tar.gz"],work/"godot-cpp")
    unzip(paths["llvm-mingw.zip"],work/"llvm","llvm-mingw-20260616-ucrt-x86_64")
    unzip(paths["python.zip"],work/"py")
    unzip(paths["scons.whl"],work/"scons")
    for name in ("SConstruct","save_profile_lock.cpp","build_profile.json"):
        shutil.copyfile(source / name, work / name)
    python = work/"py/python.exe"
    compiler = work/"llvm/bin/x86_64-w64-mingw32-clang++.exe"
    objdump = work/"llvm/bin/llvm-objdump.exe"
    abi = work/"abi"
    abi.mkdir()
    if command([editor,"--version"],abi,engine_env,30).strip()!=OFFICIAL:
        fail("The official Godot ABI generator version changed")
    command([editor,"--headless","--audio-driver","Dummy","--dump-extension-api","--dump-gdextension-interface-json"],abi,engine_env,60)
    api = abi/"extension_api.json"
    interface = abi/"gdextension_interface.json"
    info = json.loads(api.read_bytes())["header"]
    if tuple(info[k] for k in ("version_major","version_minor","version_patch","version_status","version_build","precision")) != (4,6,1,"stable","official","single") or not interface.is_file():
        fail("Unapproved GDExtension ABI")
    # The compiler interpreter comes from the verified embedded archive.
    # Do not forward the repository token, user/path overrides, or py packages.
    env = {k:v for k,v in engine_env.items() if k.casefold() in
           ("systemroot","systemdrive","windir","comspec","tmp","temp","appdata","localappdata","userprofile","home","pathext")}
    sysroot = Path(next(v for k,v in env.items() if k.casefold() == "systemroot"))
    env["PATH"] = str(work/"llvm/bin") + os.pathsep + str(sysroot/"System32")
    # QA proves RUNNER_ARCH=X64 before calling this Windows PE64 builder.
    # SCons probes Intel's compiler during Environment() setup even if the
    # pinned LLVM-MinGW backend is selected next. Supply its one expected key.
    env["PROCESSOR_ARCHITECTURE"] = "AMD64"
    if command([python,"-IB","-c","import struct,sys; print(*sys.version_info[:3],struct.calcsize('P'))"],work,env,30).strip()!="3 13 9 8":
        fail("Unexpected pinned build Python")
    tool = command([compiler,"--version"],work,env,30)
    if (f"clang version {LLVM_VERSION}" not in tool or LLVM_COMMIT not in tool
            or not re.search(r"(?m)^Target: x86_64-.*windows",tool)):
        fail(f"Unexpected frozen LLVM target/build: {tool[:200]}")
    bootstrap = "import sys; p=sys.argv.pop(1); sys.path.insert(0,p); from SCons.Script import main; main()"
    text = command([python,"-IB","-c",bootstrap,str(work/"scons"),"-Q","-j4","platform=windows","arch=x86_64",
                    "target=template_release","use_llvm=yes","use_mingw=yes",f"mingw_prefix={work/'llvm'}",
                    f"gdextension_dir={abi}",f"custom_api_file={api}",f"build_profile={work/'build_profile.json'}",
                    "lto=none","optimize=size","debug_symbols=no","use_static_cpp=yes","use_hot_reload=no"],
                   work,env,600)
    if "unknown scons variables" in text.casefold():
        fail("A pinned SCons setting was ignored")
    # Compiler may also leave internal import/debug files in the tools tree.
    # Only this proved single DLL will be copied into the Windows export.
    dll = work / DLL
    proof = prove_dll(dll,objdump,env)
    proof.update(engine=OFFICIAL,api_sha256=sha(api),interface_sha256=sha(interface),godot_cpp=CPP,llvm=LLVM_VERSION)
    print("SANBIT_LOCK_DLL " + json.dumps(proof,sort_keys=True),flush=True)
    return dll, proof
