// Crash note test (FEAT-222): the real diagnostic.cpp in this exe (so "game" is the exe). A read
// through a bad pointer must give one log line with the place, the address read and the way
// there (since 2.3.1). Built and run by tests/test_native_crash_note.py. Exit code 0 = pass.
#include "../../native/diagnostic.cpp"
#include "../../native/report.cpp"
#include <fstream>
#include <iterator>

void pc2_net_command(const char*, unsigned int) noexcept {}

namespace {
volatile int* volatile bad = reinterpret_cast<int*>(0x10);

__declspec(noinline) int deep_read() { return *bad; }
__declspec(noinline) int caller() { return deep_read() + 1; }

int fault_once() {
    __try {
        return caller();
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return -1;
    }
}
}

int main() {
    pc2_bootstrap(nullptr);
    int failures = 0;
    if (fault_once() != -1) { std::printf("FAIL no fault\n"); ++failures; }
    wchar_t path[MAX_PATH];
    DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
    std::wstring log(path, size);
    log = log.substr(0, log.rfind(L'\\')) + L"\\pc2coop-diagnostic-" + std::to_wstring(GetCurrentProcessId()) + L".log";
    std::ifstream file(log, std::ios::binary);
    std::string text((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    size_t at = text.find("exception|code=0xC0000005|in=game+0x");
    std::string line = at == std::string::npos ? "" : text.substr(at, text.find('\n', at) - at);
    std::printf("%s\n", line.c_str());
    auto expect = [&](const char* part, const char* what) {
        if (line.find(part) == std::string::npos) { std::printf("FAIL %s\n", what); ++failures; }
    };
    expect("exception|", "a crash note is written");
    expect("|access=read@0x10|", "the address read");
    expect("|stack=game+0x", "the way there, in this module");
    expect("<game+0x", "more than one frame");
    expect("<ntdll.dll+0x", "frames of other modules carry their name");
    expect("|first-chance", "the note ends as before");
    if (failures == 0) std::printf("PASS\n");
    return failures == 0 ? 0 : 1;
}
