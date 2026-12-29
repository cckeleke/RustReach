#include <windows.h>
#include <exdisp.h>
#include <shlobj.h>
#include <shlguid.h>
#include <wrl/client.h>
#include <atomic>
#include <string>
#include <shellapi.h>
#include <vector>

using Microsoft::WRL::ComPtr;

namespace {
bool append_path(IShellItem* item, std::wstring& paths, bool folder) {
    PWSTR raw = nullptr;
    if (FAILED(item->GetDisplayName(SIGDN_FILESYSPATH, &raw)) || !raw) return false;
    std::wstring path(raw);
    CoTaskMemFree(raw);
    if (path.size() < 3 || path[1] != L':' || path[2] != L'\\' ||
        GetDriveTypeW(path.substr(0, 3).c_str()) != DRIVE_FIXED) return false;
    DWORD attrs = GetFileAttributesW(path.c_str());
    if (attrs == INVALID_FILE_ATTRIBUTES || (attrs & FILE_ATTRIBUTE_REPARSE_POINT) ||
        bool(attrs & FILE_ATTRIBUTE_DIRECTORY) != folder || paths.size() + path.size() > 30000)
        return false;
    paths += path;
    paths += L'\n';
    return true;
}

bool inspect(POINT pt, bool selection, std::wstring& paths) {
    HWND hit = WindowFromPoint(pt);
    if (!hit) return false;
    HWND root = GetAncestor(hit, GA_ROOT);
    wchar_t name[64] = {};
    GetClassNameW(root, name, 64);
    if (wcscmp(name, L"CabinetWClass") != 0) return false;
    ComPtr<IShellWindows> windows;
    if (FAILED(CoCreateInstance(CLSID_ShellWindows, nullptr, CLSCTX_LOCAL_SERVER,
                                IID_PPV_ARGS(&windows)))) return false;
    long count = 0;
    windows->get_Count(&count);
    for (long i = 0; i < count; ++i) {
        VARIANT index = {};
        index.vt = VT_I4;
        index.lVal = i;
        ComPtr<IDispatch> dispatch;
        ComPtr<IWebBrowserApp> app;
        ComPtr<IServiceProvider> services;
        ComPtr<IShellBrowser> browser;
        ComPtr<IShellView> view;
        ComPtr<IFolderView2> folder;
        SHANDLE_PTR handle = 0;
        HWND pane = nullptr;
        if (FAILED(windows->Item(index, &dispatch)) || !dispatch ||
            FAILED(dispatch.As(&app)) || FAILED(app->get_HWND(&handle)) ||
            reinterpret_cast<HWND>(handle) != root || FAILED(dispatch.As(&services)) ||
            FAILED(services->QueryService(SID_STopLevelBrowser, IID_PPV_ARGS(&browser))) ||
            FAILED(browser->QueryActiveShellView(&view)) || !view ||
            FAILED(view->GetWindow(&pane)) || !IsWindowVisible(pane) ||
            (pane != hit && !IsChild(pane, hit)) || FAILED(view.As(&folder))) continue;
        if (!selection) {
            ComPtr<IShellItem> item;
            ComPtr<IPersistFolder2> current;
            PIDLIST_ABSOLUTE pidl = nullptr;
            if (FAILED(folder->GetFolder(IID_PPV_ARGS(&current))) || !current ||
                FAILED(current->GetCurFolder(&pidl)) || !pidl) return false;
            HRESULT hr = SHCreateItemFromIDList(pidl, IID_PPV_ARGS(&item));
            CoTaskMemFree(pidl);
            return SUCCEEDED(hr) && item && append_path(item.Get(), paths, true);
        }
        ComPtr<IShellItemArray> items;
        DWORD n = 0;
        if (FAILED(folder->GetSelection(FALSE, &items)) || !items ||
            FAILED(items->GetCount(&n)) || !n || n > 64) return false;
        for (DWORD j = 0; j < n; ++j) {
            ComPtr<IShellItem> item;
            if (FAILED(items->GetItemAt(j, &item)) || !item ||
                !append_path(item.Get(), paths, false)) return false;
        }
        return true;
    }
    return false;
}
}

extern "C" int rr_explorer_paths(int x, int y, bool selection, bool local, wchar_t* out) {
    static std::atomic_flag busy = ATOMIC_FLAG_INIT;
    if (busy.test_and_set()) return 0;
    POINT pt = {x, y};
    int len = 0;
    HRESULT hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (SUCCEEDED(hr)) {
        std::wstring paths;
        if ((!local || GetCursorPos(&pt)) && inspect(pt, selection, paths)) {
            len = static_cast<int>(paths.size());
            paths.copy(out, len);
        }
        CoUninitialize();
    }
    busy.clear();
    return len;
}

namespace {
bool class_is(HWND hwnd, const wchar_t* expected) {
    wchar_t cls[128] = {};
    return GetClassNameW(hwnd, cls, 128) && !wcscmp(cls, expected);
}

HWND desktop_list(POINT pt) {
    HWND hit = WindowFromPoint(pt);
    HWND root = GetAncestor(hit, GA_ROOT);
    if (!class_is(root, L"Progman") && !class_is(root, L"WorkerW")) return nullptr;
    HWND view = FindWindowExW(root, nullptr, L"SHELLDLL_DefView", nullptr);
    if (!view) return nullptr;
    HWND list = FindWindowExW(view, nullptr, L"SysListView32", nullptr);
    return list && (hit == list || hit == view) ? list : nullptr;
}

// Only the window that opted into file drops, never an arbitrary foreground app.
HWND accepting_window(POINT pt) {
    HWND hit = WindowFromPoint(pt);
    HWND root = GetAncestor(hit, GA_ROOT);
    if (!root || class_is(root, L"CabinetWClass") || class_is(root, L"Progman") ||
        class_is(root, L"WorkerW") || class_is(root, L"Shell_TrayWnd")) return nullptr;
    for (HWND w = hit; w; w = GetParent(w)) {
        if (IsWindowEnabled(w) && (GetWindowLongPtrW(w, GWL_EXSTYLE) & WS_EX_ACCEPTFILES))
            return w;
        if (w == root) break;
    }
    return nullptr;
}

bool position_icons(HWND list, POINT pt, const wchar_t* names) {
    if (!ScreenToClient(list, &pt)) return false;
    ComPtr<IShellWindows> windows;
    ComPtr<IDispatch> desktop;
    ComPtr<IServiceProvider> services;
    ComPtr<IShellBrowser> browser;
    ComPtr<IShellView> view;
    ComPtr<IFolderView> folder;
    ComPtr<IShellFolder> shell;
    VARIANT loc = {}, empty = {};
    loc.vt = VT_I4;
    loc.lVal = CSIDL_DESKTOP;
    long hwnd = 0;
    if (FAILED(CoCreateInstance(CLSID_ShellWindows, nullptr, CLSCTX_LOCAL_SERVER,
                               IID_PPV_ARGS(&windows))) ||
        FAILED(windows->FindWindowSW(&loc, &empty, SWC_DESKTOP, &hwnd,
                                     SWFO_NEEDDISPATCH, &desktop)) || !desktop ||
        FAILED(desktop.As(&services)) ||
        FAILED(services->QueryService(SID_STopLevelBrowser, IID_PPV_ARGS(&browser))) ||
        FAILED(browser->QueryActiveShellView(&view)) || !view ||
        FAILED(view.As(&folder)) || folder->GetAutoArrange() != S_FALSE ||
        FAILED(folder->GetFolder(IID_PPV_ARGS(&shell))) || !shell) return false;
    POINT spacing = {96, 96};
    folder->GetSpacing(&spacing);
    RECT area = {};
    GetClientRect(list, &area);
    const LONG dx = spacing.x > 0 ? spacing.x : 96;
    const LONG dy = spacing.y > 0 ? spacing.y : 96;
    const LONG x0 = pt.x;
    for (; *names; names += wcslen(names) + 1) {
        PIDLIST_RELATIVE pidl = nullptr;
        std::wstring name(names);
        if (FAILED(shell->ParseDisplayName(nullptr, nullptr, &name[0], nullptr, &pidl, nullptr))
            || !pidl) return false;
        PCUITEMID_CHILD item = ILFindLastID(pidl);
        HRESULT hr = folder->SelectAndPositionItems(1, &item, &pt, SVSI_POSITIONITEM);
        CoTaskMemFree(pidl);
        if (FAILED(hr)) return false;
        pt.x += dx;
        if (pt.x + dx > area.right) {
            pt.x = x0;
            pt.y += dy;
            if (pt.y + dy > area.bottom) pt.y = 0;
        }
    }
    return true;
}
}

extern "C" int rr_drop_target(int x, int y, wchar_t* out, uintptr_t* handle, DWORD* pid) {
    POINT pt = {x,y};
    HWND w = desktop_list(pt);
    const bool desktop = w != nullptr;
    if (!w) w = accepting_window(pt);
    if (!w || !GetWindowThreadProcessId(w, pid) || *pid == GetCurrentProcessId()) return 0;
    PWSTR raw = nullptr;
    if (FAILED(SHGetKnownFolderPath(desktop ? FOLDERID_Desktop : FOLDERID_Downloads,
                                    0, nullptr, &raw)) || !raw) return 0;
    std::wstring path(raw);
    CoTaskMemFree(raw);
    if (path.size() < 3 || path.size() >= 32000 || path[1] != L':' ||
        GetDriveTypeW(path.substr(0, 3).c_str()) != DRIVE_FIXED) return 0;
    wcscpy_s(out, 32768, path.c_str());
    *handle = reinterpret_cast<uintptr_t>(w);
    return desktop ? 1 : 2;
}

extern "C" bool rr_finish_drop(int x, int y, uintptr_t handle, DWORD pid,
                               bool desktop, const wchar_t* names, size_t units) {
    HWND w = reinterpret_cast<HWND>(handle);
    DWORD current = 0;
    if (!IsWindow(w) || !GetWindowThreadProcessId(w, &current) || pid != current) return false;
    POINT pt = {x,y};
    if (desktop) {
        if (!class_is(w, L"SysListView32") || FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)))
            return false;
        bool placed = position_icons(w, pt, names);
        CoUninitialize();
        return placed;
    }
    if (accepting_window(pt) != w || !ScreenToClient(w, &pt)) return false;
    SIZE_T bytes = units * sizeof(wchar_t);
    HGLOBAL mem = GlobalAlloc(GHND, sizeof(DROPFILES) + bytes);
    if (!mem) return false;
    auto* drop = static_cast<DROPFILES*>(GlobalLock(mem));
    if (!drop) { GlobalFree(mem); return false; }
    drop->pFiles = sizeof(DROPFILES);
    drop->pt = pt;
    drop->fWide = TRUE;
    memcpy(drop + 1, names, bytes);
    GlobalUnlock(mem);
    if (PostMessageW(w, WM_DROPFILES, reinterpret_cast<WPARAM>(mem), 0)) return true;
    GlobalFree(mem);
    return false;
}
