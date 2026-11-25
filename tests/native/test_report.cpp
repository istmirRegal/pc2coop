// Problem report test: the real report.cpp against made-up logs next to this exe.
// A co-player who has left is no longer in the list from Lua; the report must still replace
// his name from the "session:player|<id>|<name>" line of the logs - also from an older game
// start and from the left-out middle of a long log (GitHub issue 2).
// Built and run by tests/test_native_report.py. Exit code 0 = pass.
#include "../../native/report.cpp"
#include <cstdio>
#include <fstream>
#include <iterator>

bool pc2_developer_mode() noexcept { return true; }

namespace {
int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) { std::printf("FAIL %s\n", what); ++failures; }
}

std::wstring here() {
    wchar_t path[MAX_PATH];
    DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
    std::wstring text(path, size);
    return text.substr(0, text.rfind(L'\\'));
}

void write(const std::wstring& path, const std::string& text, int age_minutes) {
    std::ofstream(path, std::ios::binary) << text;
    HANDLE file = CreateFileW(path.c_str(), FILE_WRITE_ATTRIBUTES, 0, nullptr, OPEN_EXISTING, 0, nullptr);
    FILETIME now;
    GetSystemTimeAsFileTime(&now);
    ULARGE_INTEGER at{};
    at.LowPart = now.dwLowDateTime;
    at.HighPart = now.dwHighDateTime;
    at.QuadPart -= static_cast<ULONGLONG>(age_minutes) * 60ULL * 10000000ULL;
    FILETIME when{at.LowPart, at.HighPart};
    SetFileTime(file, nullptr, nullptr, &when);
    CloseHandle(file);
}

std::string read(const std::wstring& path) {
    std::ifstream file(path, std::ios::binary);
    return std::string(std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>());
}
}

int main() {
    std::wstring dir = here(), out = dir + L"\\out";
    CreateDirectoryW(out.c_str(), nullptr);
    // An older game start: Vici joined, then left; her name is in a feed and a DLC line.
    write(dir + L"\\pc2coop-diagnostic-100.log",
          "[PC2CoopSession] session:net-ready|76561190000000100|Kimberly\n"
          "[PC2CoopSession] session:player|76561190000000200|Vici\n"
          "[PC2CoopSession] session:content-refused|256|Vici\n"
          "[PC2CoopSession] session:feed|Vici hat Bank gelöscht\n", 30);
    // A long game start: the line naming Bartholomew stands in the middle that is left out.
    std::string filler;
    for (int i = 0; i < 30000; ++i) filler += "[PC2CoopSession] session:snap|role=host|players=2|stage=park|frame=1\n";
    write(dir + L"\\pc2coop-diagnostic-200.log",
          filler + "[PC2CoopSession] session:player|76561190000000300|Bartholomew\n" + filler
          + "[PC2CoopSession] session:feed|Bartholomew hat Weg gelöscht\n", 20);
    // The newest start: only this player in the session now, Vici named again without her line.
    write(dir + L"\\pc2coop-diagnostic-300.log",
          "[PC2CoopSession] session:net-ready|76561190000000100|Kimberly\n"
          "[PC2CoopSession] session:feed|Vici hat Baum gelöscht\n"
          "[PC2CoopSession] session:member|76561190000000400|Ottilie\n"
          "[PC2CoopSession] session:feed|Ottilie hat Bank gebaut\n"
          "[PC2CoopSession] session:player|76561190000009|Short id\n", 10);

    std::string answer = pc2_write_report("de|" + narrow(out) + "|2.3.1|76561190000000100=Kimberly");
    check(answer.rfind("report:done|", 0) == 0, "report written");
    std::string report = read(out + L"\\" + widen(answer.substr(12)));
    check(report.size() > 1000, "report has the logs");
    check(report.find("Kimberly") == std::string::npos, "this player is replaced");
    check(report.find("Vici") == std::string::npos, "a co-player who has left is replaced");
    check(report.find("Bartholomew") == std::string::npos, "a name announced in the left-out middle is replaced");
    check(report.find("Ottilie") == std::string::npos, "a lobby member's line from older logs is read too");
    check(report.find("session:member|P1|P1") != std::string::npos, "a lobby member gets the label of its Steam id (P1)");
    for (const char* id : {"76561190000000100", "76561190000000200", "76561190000000300", "76561190000000400"})
        check(report.find(id) == std::string::npos, "no Steam id is left");
    // Labels in the order the ids turn up: this player, then the logs from the newest on.
    check(report.find("session:feed|P2 hat Weg") != std::string::npos, "a name from the left-out middle gets its label (P2)");
    check(report.find("session:player|P3|P3") != std::string::npos, "a name gets the label of its Steam id (P3)");
    check(report.find("session:feed|P3 hat Bank") != std::string::npos, "the feed line keeps its text");
    check(report.find("bytes left out") != std::string::npos, "the long log is shortened");
    check(report.find("Short id") != std::string::npos, "a line without a real Steam id teaches nothing");
    if (failures == 0) std::printf("PASS\n");
    return failures == 0 ? 0 : 1;
}
