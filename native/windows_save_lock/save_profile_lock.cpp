#if !defined(_WIN32) || !defined(_WIN64) || (!defined(_M_X64) && !defined(__x86_64__))
#error Sanbit save lock has a Windows x86-64 ABI only.
#endif

#ifndef NOMINMAX
#define NOMINMAX
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <algorithm>
#include <cstdint>
#include <string>

#include <godot_cpp/classes/project_settings.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/char_string.hpp>
#include <godot_cpp/variant/string.hpp>

namespace {
using namespace godot;

constexpr int64_t acquired = 0;
constexpr int64_t busy = 1;
constexpr int64_t unavailable = 2;
constexpr wchar_t lock_suffix[] = L".instance-lock";
constexpr auto journal_path = "user://reservoir_demo_v1.json";

SRWLOCK state_lock = SRWLOCK_INIT;
HANDLE held = INVALID_HANDLE_VALUE;
std::wstring held_path;

class StateGuard {
public:
    StateGuard() { AcquireSRWLockExclusive(&state_lock); }
    ~StateGuard() { ReleaseSRWLockExclusive(&state_lock); }
    StateGuard(const StateGuard &) = delete;
    StateGuard &operator=(const StateGuard &) = delete;
};

bool absolute_normal_path(const std::wstring &p) {
    if (p.rfind(L"\\\\", 0) == 0) {
        // Ordinary UNC is valid; caller cannot feed a Win32 device namespace.
        return p.size() > 4 && p[2] != L'.' && p[2] != L'?' && p[2] != L'\\';
    }
    return p.size() > 3 && ((p[0] >= L'A' && p[0] <= L'Z') || (p[0] >= L'a' && p[0] <= L'z')) &&
            p[1] == L':' && p[2] == L'\\';
}

std::wstring sibling_lock_path(const String &p_save_path) {
    // Shipment has exactly one journal. Reject alternate leaf names rather
    // than accidentally splitting ownership across an 8.3 or stream spelling.
    if (p_save_path != journal_path) {
        return {};
    }
    const auto *settings = ProjectSettings::get_singleton();
    if (settings == nullptr) {
        return {};
    }
    const auto path = settings->globalize_path(p_save_path).utf16();
    static_assert(sizeof(wchar_t) == sizeof(char16_t));
    if (path.length() <= 0 || path.length() > 32700) {
        return {};
    }
    const char16_t *first = path.get_data();
    std::wstring name(first, first + path.length());
    if (name.find(L'\0') != std::wstring::npos) {
        return {};
    }
    std::replace(name.begin(), name.end(), L'/', L'\\');
    if (!absolute_normal_path(name)) {
        return {};
    }
    // Standard Windows normalization before applying the explicit Unicode
    // long-path prefix; kernel sharing enforces equivalence of parent aliases.
    const DWORD capacity = GetFullPathNameW(name.c_str(), 0, nullptr, nullptr);
    if (capacity == 0 || capacity > 32700) {
        return {};
    }
    std::wstring canonical(capacity, L'\0');
    const DWORD length = GetFullPathNameW(name.c_str(), capacity, canonical.data(), nullptr);
    if (length == 0 || length >= capacity) {
        return {};
    }
    canonical.resize(length);
    if (!absolute_normal_path(canonical)) {
        return {};
    }
    canonical += lock_suffix;
    if (canonical.rfind(L"\\\\", 0) == 0) {
        return L"\\\\?\\UNC\\" + canonical.substr(2);
    }
    return L"\\\\?\\" + canonical;
}

class SanbitSaveProfileLock : public RefCounted {
    GDCLASS(SanbitSaveProfileLock, RefCounted)

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("acquire", "user_save_path"), &SanbitSaveProfileLock::acquire);
    }

public:
    int64_t acquire(const String &p_save_path) {
        auto name = sibling_lock_path(p_save_path);
        if (name.empty()) {
            return unavailable;
        }
        const StateGuard guard;
        if (held != INVALID_HANDLE_VALUE) {
            // No public release operation, and only the same path may reenter.
            return CompareStringOrdinal(held_path.c_str(), -1, name.c_str(), -1, TRUE) == CSTR_EQUAL
                    ? acquired : unavailable;
        }
        // NULL security attributes make the handle non-inheritable. No delete
        // sharing, no unlink or truncation, and no separate existence check.
        const HANDLE candidate = CreateFileW(name.c_str(), GENERIC_READ | GENERIC_WRITE, 0, nullptr,
                OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
        if (candidate == INVALID_HANDLE_VALUE) {
            return GetLastError() == ERROR_SHARING_VIOLATION ? busy : unavailable;
        }
        BY_HANDLE_FILE_INFORMATION info = {};
        if (GetFileType(candidate) != FILE_TYPE_DISK || !GetFileInformationByHandle(candidate, &info) ||
                (info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) != 0 ||
                info.nNumberOfLinks != 1 || info.nFileSizeHigh != 0 || info.nFileSizeLow != 0) {
            CloseHandle(candidate);
            return unavailable;
        }
        held_path.swap(name);
        held = candidate;
        return acquired;
    }
};

void initialize(ModuleInitializationLevel level) {
    if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
        GDREGISTER_CLASS(SanbitSaveProfileLock);
    }
}

void terminate(ModuleInitializationLevel level) {
    if (level != MODULE_INITIALIZATION_LEVEL_SCENE) {
        return;
    }
    const StateGuard guard;
    if (held != INVALID_HANDLE_VALUE) {
        CloseHandle(held);
        held = INVALID_HANDLE_VALUE;
        held_path.clear();
    }
}
} // namespace

extern "C" GDExtensionBool GDE_EXPORT sanbit_save_profile_lock_init(
        GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
        GDExtensionInitialization *initialization) {
    godot::GDExtensionBinding::InitObject binding(get_proc_address, library, initialization);
    binding.register_initializer(initialize);
    binding.register_terminator(terminate);
    binding.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return binding.init();
}
