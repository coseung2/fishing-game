# Windows standalone: save-profile ownership (draft)

The shipped Windows package and its private archive are unchanged. Do not run
the shipped unlocked build or a Windows editor play session on the same save
profile beside this candidate (they don't participate in the native lock).

The draft owns the existing `user://reservoir_demo_v1.json` through one
sibling marker, `reservoir_demo_v1.json.instance-lock`. The Win32 kernel grants
one non-inheritable `OPEN_ALWAYS` / share-mode-zero handle per underlying
profile file. The marker stays empty and is never deleted; a normal exit or
process death releases its handle. A second opener receives a polite refusal
only for the actual sharing error; missing/incompatible libraries and all
other failures get separate unavailable guidance. Both fail closed before
initializing the world or journal. The marker doesn't contain a PID, journal
data, or a stale timeout. A directory, link, nonempty file, or ambiguous save
name is refused instead of repaired implicitly.

The GDExtension descriptor and DLL are copied to the **disposable Windows
export project only**, before its editor import. There is no .gdextension
under the checked-in `fishing_3d` project, so Linux, the editor source checkout,
and Web do not discover a missing or unsupported native library. The Web
session guard is a separate concern; neither browser storage nor the legacy
save schema or catch retry code changes here. The exact supported Windows
app needs the DLL next to its .exe and .pck; using the Web export workflow to
export a Windows app without this extension properly fails closed, not open.

## Pins and private validation

`build.py` pins each dependency SHA-256 and platform. The exact official
Godot 4.6.1 editor generates both ABI JSON inputs. The bindings are upstream
[godot-cpp 10.0.1](https://github.com/godotengine/godot-cpp/releases/tag/10.0.1-stable)
at commit `7d69bf214ce5f4bd2a75ce9047f606bdd536e679` (MIT); the explicit
API target is 4.6.1, never the bindings' default newer version.
The static C++ runtime and Windows sysroot are from pinned
[LLVM-MinGW 20260616](https://github.com/mstorsjo/llvm-mingw/releases/tag/20260616),
with the supplied Windows UCRT. A pinned embedded CPython 3.13.9 runs the
pinned SCons 4.11.1 wheel with no package installs. The pinned driver checks
the external DLL is PE32+ AMD64, has the one expected export, and links only
to built-in Windows DLLs. If a future candidate package is separately
approved, include exact dependency notices for the bindings and any linked
LLVM-MinGW components; an older audit cannot authorize redistribution.

Only the separate, explicitly named private QA branch can run
`.github/workflows/qa-native-save-profile-lock.yml`. It verifies the exact
reviewed release ancestor, preserves all 318 original media, builds a
temporary Windows candidate with a separate DLL. The regression control reads
only the exact already-delivered archived EXE/PCK from its private Actions
run, and fails if that artifact expires. The job verifies complete ordinary
play and visible save/restart, then checks same-profile refusal,
profile independence and recovery after normal/forced closure in private
test profiles. It uploads nothing and does not modify the shipped release.
Cross-compilation or evidence against a synthetic editor project does not
prove native Windows two-process behavior.

Technical references:
[Windows CreateFileW sharing semantics](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-createfilew)
and [Godot 4.6 export feature tags](https://docs.godotengine.org/en/4.6/tutorials/export/feature_tags.html).
