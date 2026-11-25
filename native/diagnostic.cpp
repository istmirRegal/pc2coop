// Original PC2Coop code, MIT. Zero-result Lua callbacks: no Lua ABI access.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cstring>
#include <string>

std::string pc2_system_line();

namespace {
HMODULE module_handle = nullptr;
SRWLOCK file_lock = SRWLOCK_INIT;
HANDLE log_file = INVALID_HANDLE_VALUE;
unsigned long bytes_written = 0;
constexpr unsigned long file_limit = 4 * 1024 * 1024;
struct Record {
    char bytes[4096];
    unsigned int size = 0;
    int high = -1;
    bool active = false;
    bool overflow = false;
};
thread_local Record record;

// Crash note (FEAT-222): the first few fatal exceptions of this game run go into the log
// before the game's own handler runs. First chance - the game may still handle one.
ULONG_PTR exe_base = 0, exe_end = 0, own_base = 0, own_end = 0;

void image_range(HMODULE module, ULONG_PTR& base, ULONG_PTR& end) noexcept {
    base = end = reinterpret_cast<ULONG_PTR>(module);
    if (!module) return;
    auto dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(module);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE) return;
    auto nt = reinterpret_cast<const IMAGE_NT_HEADERS*>(reinterpret_cast<const char*>(module) + dos->e_lfanew);
    if (nt->Signature == IMAGE_NT_SIGNATURE) end = base + nt->OptionalHeader.SizeOfImage;
}

// The module an address lies in, for the crash note. No loader lock (the game may crash while
// it holds it, e.g. when it quits): the image base comes from the unwind tables, the name from
// the export directory of the image in memory.
void module_of(ULONG_PTR pc, char* out, size_t size, ULONG_PTR& offset) noexcept {
    offset = pc;
    out[0] = 0;
    if (pc >= exe_base && pc < exe_end) { strcpy_s(out, size, "game"); offset = pc - exe_base; return; }
    if (pc >= own_base && pc < own_end) { strcpy_s(out, size, "PC2CoopDiagnostic.dll"); offset = pc - own_base; return; }
    ULONG64 base = 0;
    RtlLookupFunctionEntry(pc, &base, nullptr);
    if (!base) { strcpy_s(out, size, "?"); return; }
    offset = pc - base;
    __try {
        auto dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
        auto nt = reinterpret_cast<const IMAGE_NT_HEADERS*>(base + dos->e_lfanew);
        const IMAGE_DATA_DIRECTORY& dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT];
        if (dos->e_magic == IMAGE_DOS_SIGNATURE && nt->Signature == IMAGE_NT_SIGNATURE && dir.VirtualAddress && dir.Size) {
            auto exports = reinterpret_cast<const IMAGE_EXPORT_DIRECTORY*>(base + dir.VirtualAddress);
            const char* name = reinterpret_cast<const char*>(base + exports->Name);
            size_t i = 0;
            for (; i + 1 < size && i < 48 && name[i] > ' ' && name[i] != '|'; ++i) out[i] = name[i];
            out[i] = 0;
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        out[0] = 0;
    }
    if (!out[0]) sprintf_s(out, size, "module@0x%llX", static_cast<unsigned long long>(base));
}

// Return addresses from the fault on (x64 unwind data). A frame that cannot be read ends the walk.
int walk_stack(const CONTEXT* fault, ULONG64* frames, int max) noexcept {
    int count = 0;
    __try {
        CONTEXT context = *fault;
        while (count < max && context.Rip) {
            ULONG64 pc = context.Rip, base = 0;
            frames[count++] = pc;
            PRUNTIME_FUNCTION function = RtlLookupFunctionEntry(pc, &base, nullptr);
            if (function) {
                void* handler_data = nullptr;
                ULONG64 frame = 0;
                RtlVirtualUnwind(UNW_FLAG_NHANDLER, base, pc, function, &context, &handler_data, &frame, nullptr);
            } else {
                context.Rip = *reinterpret_cast<const ULONG64*>(context.Rsp);   // a leaf function
                context.Rsp += 8;
            }
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) {
    }
    return count;
}

LONG CALLBACK crash_watch(EXCEPTION_POINTERS* info) noexcept {
    static volatile LONG written = 0;
    DWORD code = info && info->ExceptionRecord ? info->ExceptionRecord->ExceptionCode : 0;
    switch (code) {
    case EXCEPTION_ACCESS_VIOLATION: case EXCEPTION_STACK_OVERFLOW: case EXCEPTION_ILLEGAL_INSTRUCTION:
    case EXCEPTION_INT_DIVIDE_BY_ZERO: case EXCEPTION_PRIV_INSTRUCTION:
    case 0xC0000374:   // heap corruption
    case 0xC0000409:   // fail fast / stack buffer overrun
        break;
    default:
        return EXCEPTION_CONTINUE_SEARCH;
    }
    if (InterlockedIncrement(&written) > 8) return EXCEPTION_CONTINUE_SEARCH;
    ULONG_PTR at = reinterpret_cast<ULONG_PTR>(info->ExceptionRecord->ExceptionAddress);
    char where[64];
    ULONG_PTR offset = 0;
    module_of(at, where, sizeof(where), offset);
    char line[1200];
    int size = sprintf_s(line, "exception|code=0x%08lX|in=%s+0x%llX|thread=%lu", static_cast<unsigned long>(code), where,
                         static_cast<unsigned long long>(offset), GetCurrentThreadId());
    // Since 2.3.1 (quit crash still there after the DLL was pinned): what was touched, and the
    // way there - which modules (game, Steam, the UI, Lua, this DLL) were on the stack.
    const EXCEPTION_RECORD* record_of = info->ExceptionRecord;
    if (size > 0 && code == EXCEPTION_ACCESS_VIOLATION && record_of->NumberParameters >= 2) {
        ULONG_PTR kind = record_of->ExceptionInformation[0];
        size += sprintf_s(line + size, sizeof(line) - size, "|access=%s@0x%llX",
                          kind == 0 ? "read" : kind == 1 ? "write" : kind == 8 ? "execute" : "?",
                          static_cast<unsigned long long>(record_of->ExceptionInformation[1]));
    }
    if (size > 0 && code != EXCEPTION_STACK_OVERFLOW && info->ContextRecord) {
        ULONG64 frames[14];
        int count = walk_stack(info->ContextRecord, frames, 14);
        size += sprintf_s(line + size, sizeof(line) - size, "|stack=");
        for (int i = 1; i < count && size > 0 && size < static_cast<int>(sizeof(line)) - 160; ++i) {
            char name[64];
            ULONG_PTR off = 0;
            module_of(static_cast<ULONG_PTR>(frames[i]), name, sizeof(name), off);
            size += sprintf_s(line + size, sizeof(line) - size, "%s%s+0x%llX", i > 1 ? "<" : "", name, static_cast<unsigned long long>(off));
        }
    }
    if (size > 0) size += sprintf_s(line + size, sizeof(line) - size, "|first-chance (the game may still handle it)\n");
    // Never wait here: the crashing thread may hold the lock itself.
    if (size > 0 && TryAcquireSRWLockExclusive(&file_lock)) {
        DWORD done = 0;
        if (log_file != INVALID_HANDLE_VALUE) WriteFile(log_file, line, static_cast<DWORD>(size), &done, nullptr);
        ReleaseSRWLockExclusive(&file_lock);
    }
    return EXCEPTION_CONTINUE_SEARCH;
}

void append(const char* bytes, DWORD size) noexcept {
    AcquireSRWLockExclusive(&file_lock);
    if (log_file != INVALID_HANDLE_VALUE && bytes_written + size <= file_limit) {
        DWORD written = 0;
        if (WriteFile(log_file, bytes, size, &written, nullptr)) bytes_written += written;
    }
    ReleaseSRWLockExclusive(&file_lock);
}

int nibble(unsigned int value) noexcept {
    if (!record.active || record.overflow) return 0;
    if (record.high < 0) {
        record.high = static_cast<int>(value);
    } else if (record.size < sizeof(record.bytes)) {
        record.bytes[record.size++] = static_cast<char>((record.high << 4) | value);
        record.high = -1;
    } else {
        record.overflow = true;
    }
    return 0;
}
}

void pc2_net_command(const char* bytes, unsigned int size) noexcept;

void pc2_diagnostic_event(const char* message) noexcept {
    append(message, static_cast<DWORD>(std::strlen(message)));
    append("\n", 1);
}

// The developer command channel (a file dropped next to the DLL) exists for automated
// tests only. Players' installations do not have the marker file, so there it is off.
static bool developer_mode() noexcept {
    static int state = -1;
    if (state < 0) {
        wchar_t path[2048];
        DWORD length = GetModuleFileNameW(module_handle, path, 2048);
        wchar_t* slash = length && length < 2048 ? wcsrchr(path, L'\\') : nullptr;
        state = slash && wcscpy_s(slash + 1, 2048 - (slash + 1 - path), L"pc2coop-dev.flag") == 0
            && GetFileAttributesW(path) != INVALID_FILE_ATTRIBUTES ? 1 : 0;
    }
    return state == 1;
}

// F8 (developer dialog) is reported only with the marker file (TP-31: players never see it).
bool pc2_developer_mode() noexcept { return developer_mode(); }

bool pc2_diagnostic_inbox(char* data, DWORD capacity, DWORD* size) noexcept {
    static FILETIME last_write{};
    static DWORD last_size = 0;
    if (!developer_mode()) return false;
    wchar_t path[2048];
    DWORD length = GetModuleFileNameW(module_handle, path, 2048);
    if (!length || length >= 2048) return false;
    wchar_t* slash = wcsrchr(path, L'\\');
    if (!slash || swprintf_s(slash+1, 2048-(slash+1-path),
            L"pc2coop-inbox-%lu.txt", GetCurrentProcessId()) <= 0) return false;
    HANDLE file = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                             nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) return false;
    BY_HANDLE_FILE_INFORMATION info{};
    bool ok = GetFileInformationByHandle(file, &info) && !info.nFileSizeHigh
        && info.nFileSizeLow > 0 && info.nFileSizeLow <= capacity;
    if (ok && CompareFileTime(&last_write, &info.ftLastWriteTime) == 0 && last_size == info.nFileSizeLow) ok = false;
    if (ok) ok = ReadFile(file, data, capacity, size, nullptr) && *size == info.nFileSizeLow;
    if (ok) { last_write = info.ftLastWriteTime; last_size = info.nFileSizeLow; }
    CloseHandle(file);
    return ok;
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
    if (reason == DLL_PROCESS_ATTACH) module_handle = instance;
    // Unloaded while the game still runs would mean a crash (see pc2_bootstrap). The line tells
    // a report which way the DLL went; no lock wait in the loader lock.
    if (reason == DLL_PROCESS_DETACH && TryAcquireSRWLockExclusive(&file_lock)) {
        const char* line = reserved ? "dll:detach|process-exit\n" : "dll:detach|unloaded-while-running\n";
        DWORD done = 0;
        if (log_file != INVALID_HANDLE_VALUE) WriteFile(log_file, line, static_cast<DWORD>(strlen(line)), &done, nullptr);
        ReleaseSRWLockExclusive(&file_lock);
    }
    return TRUE;
}

extern "C" __declspec(dllexport) int pc2_bootstrap(void*) noexcept {
    // Called by Lua after LoadLibrary has finished; no work in the loader lock.
    AcquireSRWLockExclusive(&file_lock);
    if (log_file == INVALID_HANDLE_VALUE) {
        wchar_t path[32768];
        DWORD size = GetModuleFileNameW(module_handle, path, 32768);
        if (size && size < 32768) {
            wchar_t* slash = wcsrchr(path, L'\\');
            if (slash && swprintf_s(slash + 1, 32768 - (slash + 1 - path),
                    L"pc2coop-diagnostic-%lu.log", GetCurrentProcessId()) > 0) {
                log_file = CreateFileW(path, GENERIC_WRITE, FILE_SHARE_READ, nullptr,
                                      CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
            }
        }
    }
    ReleaseSRWLockExclusive(&file_lock);
    char header[128];
    int size = sprintf_s(header, "PC2COOP diagnostic=1 pid=%lu thread=%lu no-lua-abi=1\n",
                         GetCurrentProcessId(), GetCurrentThreadId());
    if (size > 0) append(header, static_cast<DWORD>(size));
    static bool once = false;
    if (!once) {
        once = true;
        try {
            std::string system = pc2_system_line() + "\n";
            append(system.data(), static_cast<DWORD>(system.size()));
        } catch (...) {}
        image_range(GetModuleHandleW(nullptr), exe_base, exe_end);
        image_range(module_handle, own_base, own_end);
        // Crash on quitting (owner, every version): Lua frees the DLL when the game closes its Lua
        // states (package.loadlib -> FreeLibrary), but Steam still holds our callback objects and
        // Windows our exception handler - both would then point into unmapped code. Pinned, the
        // DLL stays until the process ends.
        HMODULE pinned = nullptr;
        bool pin = GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN,
                                      reinterpret_cast<LPCWSTR>(&crash_watch), &pinned) != FALSE;
        append(pin ? "dll:pinned\n" : "dll:pin-failed\n", pin ? 11 : 15);
        AddVectoredExceptionHandler(0, crash_watch);
    }
    return 0;
}

extern "C" __declspec(dllexport) int pc2_log_begin(void*) noexcept {
    record = Record{};
    record.active = true;
    return 0;
}

extern "C" __declspec(dllexport) int pc2_log_end(void*) noexcept {
    if (record.active) {
        if (record.overflow || record.high >= 0) {
            constexpr char rejected[] = "[diagnostic record rejected]\n";
            append(rejected, sizeof(rejected) - 1);
        } else {
            append(record.bytes, record.size);
            append("\n", 1);
        }
    }
    record.active = false;
    return 0;
}

// Same nibble record as the log, but handed to the Steam transport as one command.
extern "C" __declspec(dllexport) int pc2_net_end(void*) noexcept {
    if (record.active && !record.overflow && record.high < 0) pc2_net_command(record.bytes, record.size);
    record.active = false;
    return 0;
}

#define NIBBLE(name, value) extern "C" __declspec(dllexport) int pc2_nibble_##name(void*) noexcept { return nibble(value); }
NIBBLE(0, 0) NIBBLE(1, 1) NIBBLE(2, 2) NIBBLE(3, 3)
NIBBLE(4, 4) NIBBLE(5, 5) NIBBLE(6, 6) NIBBLE(7, 7)
NIBBLE(8, 8) NIBBLE(9, 9) NIBBLE(a, 10) NIBBLE(b, 11)
NIBBLE(c, 12) NIBBLE(d, 13) NIBBLE(e, 14) NIBBLE(f, 15)
