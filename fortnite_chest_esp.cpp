// fortnite_chest_esp.cpp - external only, OpenProcess + RPM
// build: cl /EHsc /O2 fortnite_chest_esp.cpp /link user32.lib gdi32.lib
// run as admin, attach to FortniteClient-Win64-Shipping.exe
// hotkeys: INSERT toggle menu, F1 toggle chest ESP, F2 toggle only-unsearched

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <tlhelp32.h>
#include <psapi.h>
#include <iostream>
#include <vector>
#include <string>
#include <cmath>

namespace off {
    // FILL / update these after every patch (itsunderscores/Fortnite-Offsets or your dump)
    constexpr uintptr_t GWorld          = 0x1C9DA790;   // encrypted/ref, resolve via gEngine if needed
    constexpr uintptr_t GEngine         = 0x1C9DC1D8;
    constexpr uintptr_t PersistentLevel = 0x38;
    constexpr uintptr_t Actors          = 0x1D8;        // ULevel::Actors (TArray)
    constexpr uintptr_t ActorCount      = 0x1E0;        // TArray.Num
    constexpr uintptr_t RootComponent   = 0x1B0;
    constexpr uintptr_t RelativeLocation= 0x140;        // USceneComponent
    constexpr uintptr_t ComponentToWorld= 0x1E0;        // FTransform
    // ABuildingContainer
    constexpr uintptr_t bAlreadySearched= 0xD2A;        // bitfield, bit 4 usually
    constexpr uintptr_t SearchText      = 0xD80;
}

struct Vec3 { float x, y, z; };
struct FTransform {
    float rot[4];
    Vec3  trans;
    float scale[4];
};

HANDLE g_hProc = nullptr;
uintptr_t g_base = 0;
bool g_esp = true;
bool g_onlyUnsearched = true;
bool g_menu = true;

uintptr_t GetModuleBase(const wchar_t* name) {
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, GetCurrentProcessId());
    // attach target first
    return 0; // placeholder, real attach below
}

bool Attach(const wchar_t* procName) {
    PROCESSENTRY32W pe{ sizeof(pe) };
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return false;
    DWORD pid = 0;
    if (Process32FirstW(snap, &pe)) {
        do {
            if (!_wcsicmp(pe.szExeFile, procName)) {
                pid = pe.th32ProcessID;
                break;
            }
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    if (!pid) return false;
    g_hProc = OpenProcess(PROCESS_VM_READ | PROCESS_QUERY_INFORMATION, FALSE, pid);
    if (!g_hProc) return false;

    HMODULE mods[1024];
    DWORD needed;
    if (EnumProcessModules(g_hProc, mods, sizeof(mods), &needed)) {
        g_base = (uintptr_t)mods[0];
    }
    return g_base != 0;
}

template<typename T>
T RPM(uintptr_t addr) {
    T v{};
    ReadProcessMemory(g_hProc, (LPCVOID)addr, &v, sizeof(T), nullptr);
    return v;
}

std::string ReadFString(uintptr_t addr) {
    // basic FString read (count + data), skip for now
    return "Chest";
}

bool IsChest(uintptr_t actor) {
    // simple name check or class id; improve with GetName / GNames
    // for demo we treat every ABuildingContainer-like actor as candidate
    // real: resolve UObject::Class -> Name
    uint8_t searched = RPM<uint8_t>(actor + off::bAlreadySearched);
    bool already = (searched & (1 << 4)) != 0; // common bit
    if (g_onlyUnsearched && already) return false;
    return true;
}

Vec3 GetActorLoc(uintptr_t actor) {
    uintptr_t root = RPM<uintptr_t>(actor + off::RootComponent);
    if (!root) return {};
    FTransform t = RPM<FTransform>(root + off::ComponentToWorld);
    return t.trans;
}

void DrawOverlay() {
    // minimal GDI overlay for demo; replace with ImGui+DX11 for real use
    HWND hwnd = GetForegroundWindow();
    HDC hdc = GetDC(hwnd);
    if (!hdc) return;

    SetBkMode(hdc, TRANSPARENT);
    SetTextColor(hdc, RGB(0, 255, 0));

    // resolve world
    uintptr_t uworld = RPM<uintptr_t>(g_base + off::GWorld);
    if (!uworld) { ReleaseDC(hwnd, hdc); return; }

    uintptr_t level = RPM<uintptr_t>(uworld + off::PersistentLevel);
    if (!level) { ReleaseDC(hwnd, hdc); return; }

    uintptr_t actors = RPM<uintptr_t>(level + off::Actors);
    int32_t count = RPM<int32_t>(level + off::ActorCount);
    if (count <= 0 || count > 20000) { ReleaseDC(hwnd, hdc); return; }

    int drawn = 0;
    for (int i = 0; i < count && drawn < 80; ++i) {
        uintptr_t actor = RPM<uintptr_t>(actors + i * 8);
        if (!actor) continue;
        if (!IsChest(actor)) continue;

        Vec3 loc = GetActorLoc(actor);
        // no full W2S here - just dump closest for console farm assist
        // real version: camera + viewmatrix W2S then DrawText at screen pos
        char buf[64];
        sprintf_s(buf, "CHEST %.0f %.0f %.0f", loc.x, loc.y, loc.z);
        TextOutA(hdc, 20, 40 + drawn * 16, buf, (int)strlen(buf));
        drawn++;
    }

    char info[128];
    sprintf_s(info, "chests visible: %d  [F1 esp] [F2 unsearched] [INSERT menu]", drawn);
    TextOutA(hdc, 20, 20, info, (int)strlen(info));

    ReleaseDC(hwnd, hdc);
}

int main() {
    if (!Attach(L"FortniteClient-Win64-Shipping.exe")) {
        std::cout << "attach failed\n";
        return 1;
    }
    std::cout << "attached, base " << std::hex << g_base << std::dec << "\n";
    std::cout << "F1 toggle esp | F2 only unsearched | INSERT menu | ESC quit\n";

    while (!(GetAsyncKeyState(VK_ESCAPE) & 1)) {
        if (GetAsyncKeyState(VK_F1) & 1) g_esp = !g_esp;
        if (GetAsyncKeyState(VK_F2) & 1) g_onlyUnsearched = !g_onlyUnsearched;
        if (GetAsyncKeyState(VK_INSERT) & 1) g_menu = !g_menu;

        if (g_esp) DrawOverlay();
        Sleep(8);
    }
    CloseHandle(g_hProc);
    return 0;
}
