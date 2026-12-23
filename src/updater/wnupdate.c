/*
 * Windowsn't Update - desklet for the Wine/ReactOS desktop.
 * Reads status from the Linux update helper and writes commands to it.
 * GPL-3.0
 */
#include <windows.h>
#include <commctrl.h>
#include <stdio.h>
#include <string.h>

#define ID_TIMER 1
#define IDC_STATUS 101
#define IDC_PROGRESS 102
#define IDC_CHECK 103
#define IDC_INSTALL 104
#define IDC_RESTART 105
#define IDC_CLOSE 106
#define IDC_VERSION 107

static HWND hStatus, hProgress, hCheck, hInstall, hRestart, hClose, hVersion;
static HFONT hFont, hFontBold;
static char gState[64] = "";
static char gMessage[512] = "";
static char gLatest[64] = "";
static char gInstalled[64] = "";
static int gPercent = 0;
static int gLastPercent = -1;
static int gLastEnabled = -1;

static const char *STATUS_FILE = "Z:\\run\\wn-updated\\status";
static const char *CMD_FILE = "Z:\\run\\wn-updated\\cmd";
static const char *CMD_TMP = "Z:\\run\\wn-updated\\cmd.tmp";
static const char *VERSION_FILE = "Z:\\usr\\lib\\windowsnt\\version";

static int read_file(const char *path, char *buf, int len)
{
    HANDLE h = CreateFileA(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD got = 0;
    if (h == INVALID_HANDLE_VALUE) return 0;
    if (len < 1) { CloseHandle(h); return 0; }
    if (!ReadFile(h, buf, len - 1, &got, NULL)) got = 0;
    CloseHandle(h);
    buf[got] = 0;
    return 1;
}

static void trim(char *s)
{
    int n = (int)strlen(s);
    while (n > 0 && (s[n - 1] == '\n' || s[n - 1] == '\r' || s[n - 1] == ' ' || s[n - 1] == '\t'))
        s[--n] = 0;
}

static int kv_get(const char *buf, const char *key, char *out, int outlen)
{
    size_t klen = strlen(key);
    const char *p = buf;
    out[0] = 0;
    while (p && *p) {
        const char *eol = strchr(p, '\n');
        size_t linelen = eol ? (size_t)(eol - p) : strlen(p);
        if (linelen > klen && strncmp(p, key, klen) == 0 && p[klen] == '=') {
            size_t vlen = linelen - klen - 1;
            if (vlen >= (size_t)outlen) vlen = outlen - 1;
            memcpy(out, p + klen + 1, vlen);
            out[vlen] = 0;
            trim(out);
            return 1;
        }
        p = eol ? eol + 1 : NULL;
    }
    return 0;
}

static void read_installed_version(void)
{
    char buf[128];
    gInstalled[0] = 0;
    if (read_file(VERSION_FILE, buf, sizeof(buf))) {
        trim(buf);
        if (buf[0]) {
            strncpy(gInstalled, buf, sizeof(gInstalled) - 1);
            gInstalled[sizeof(gInstalled) - 1] = 0;
        }
    }
}

static void send_cmd(const char *cmd)
{
    HANDLE h = CreateFileA(CMD_TMP, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD written = 0;
    if (h == INVALID_HANDLE_VALUE) {
        MessageBoxA(NULL, "The update service is not running.", "Windowsn't Update", MB_OK | MB_ICONWARNING);
        return;
    }
    WriteFile(h, cmd, (DWORD)strlen(cmd), &written, NULL);
    WriteFile(h, "\n", 1, &written, NULL);
    CloseHandle(h);
    MoveFileExA(CMD_TMP, CMD_FILE, MOVEFILE_REPLACE_EXISTING);
}

static void refresh_ui(void)
{
    char text[768];
    int busy = 0, can_check = 1, can_install = 0, can_restart = 0;
    int percent = 0;
    int enabled;

    read_installed_version();

    if (!strcmp(gState, "checking")) {
        busy = 1;
        strcpy(text, "Checking GitHub for a new version...");
    } else if (!strcmp(gState, "up_to_date")) {
        snprintf(text, sizeof(text), "You have the latest version (Windowsn't %s).",
                 gLatest[0] ? gLatest : (gInstalled[0] ? gInstalled : "?"));
    } else if (!strcmp(gState, "available")) {
        can_install = 1;
        busy = 1;
        snprintf(text, sizeof(text), "Windowsn't %s is available. Click Install update.",
                 gLatest[0] ? gLatest : "new");
    } else if (!strcmp(gState, "downloading")) {
        can_install = 0;
        busy = 1;
        percent = gPercent;
        snprintf(text, sizeof(text), "Downloading Windowsn't %s... %d%%",
                 Latest[0] ? gLatest : "", gPercent);
    } else if (!strcmp(gState, "verifying")) {
        busy = 1;
        percent = gPercent > 0 ? gPercent : 40;
        strcpy(text, "Checking the download...");
    } else if (!strcmp(gState, "installing")) {
        busy = 1;
        percent = gPercent > 0 ? gPercent : 90;
        snprintf(text, sizeof(text), "Installing Windowsn't %s...", gLatest[0] ? gLatest : "");
    } else if (!strcmp(gState, "done")) {
        can_restart = 1;
        percent = 100;
        snprintf(text, sizeof(text), "Windowsn't %s is installed. Restart to finish.",
                 gLatest[0] ? gLatest : "");
    } else if (!strcmp(gState, "error")) {
        snprintf(text, sizeof(text), "Update failed: %s", gMessage[0] ? gMessage : "unknown error");
    } else if (!strcmp(gState, "idle")) {
        snprintf(text, sizeof(text), "%s", gMessage[0] ? gMessage : "Ready.");
    } else {
        can_check = 0;
        strcpy(text, "The update service is not running.");
    }

    if (strcmp(gState, "idle") && strcmp(gState, "up_to_date") && strcmp(gState, "available") &&
        strcmp(gState, "error") && strcmp(gState, "done") && strcmp(gState, "checking"))
        can_check = 0;

    SetWindowTextA(hStatus, text);
    if (gInstalled[0]) {
        char v[128];
        snprintf(v, sizeof(v), "Installed version: Windowsn't %s", gInstalled);
        SetWindowTextA(hVersion, v);
    } else {
        SetWindowTextA(hVersion, "Windowsn't Update");
    }

    if (percent < 0) percent = 0;
    if (percent > 100) percent = 100;
    if (percent != gLastPercent) {
        SendMessageA(hProgress, PBM_SETPOS, (WPARAM)percent, 0);
        gLastPercent = percent;
    }

    enabled = (can_check << 0) | (can_install << 1) | (can_restart << 2);
    if (enabled != gLastEnabled) {
        EnableWindow(hCheck, can_check);
        EnableWindow(hInstall, can_install);
        EnableWindow(hRestart, can_restart);
        gLastEnabled = enabled;
    }
    (void)busy;
}

static void poll_status(void)
{
    char buf[2048];
    char old_state[64], old_message[512], old_latest[64];
    int old_percent = gPercent;

    strcpy(old_state, gState);
    strcpy(old_message, gMessage);
    strcpy(old_latest, gLatest);

    if (read_file(STATUS_FILE, buf, sizeof(buf))) {
        if (!kv_get(buf, "state", gState, sizeof(gState))) strcpy(gState, "idle");
        if (!kv_get(buf, "message", gMessage, sizeof(gMessage))) gMessage[0] = 0;
        if (!kv_get(buf, "latest", gLatest, sizeof(gLatest))) gLatest[0] = 0;
        {
            char pct[16];
            if (kv_get(buf, "progress", pct, sizeof(pct))) gPercent = atoi(pct);
        }
    } else {
        strcpy(gState, "");
        gMessage[0] = 0;
        gPercent = 0;
    }
    if (strcmp(old_state, gState) || strcmp(old_message, gMessage) || strcmp(old_latest, gLatest) ||
        old_percent != gPercent)
        refresh_ui();
}

static LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    switch (msg) {
    case WM_CREATE: {
        RECT rc;
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left, h = rc.bottom - rc.top;
        HINSTANCE hi = ((LPCREATESTRUCT)lp)->hInstance;
        (void)hi;

        hFont = CreateFontA(-12, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET,
                            OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
                            DEFAULT_PITCH | FF_SWISS, "Tahoma");
        hFontBold = CreateFontA(-18, 0, 0, 0, FW_BOLD, 0, 0, 0, DEFAULT_CHARSET,
                                OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
                                DEFAULT_PITCH | FF_SWISS, "Tahoma");

        hVersion = CreateWindowA("STATIC", "Windowsn't Update", WS_CHILD | WS_VISIBLE,
                                 14, 10, w - 28, 24, hwnd, (HMENU)IDC_VERSION, NULL, NULL);
        hStatus = CreateWindowA("STATIC", "", WS_CHILD | WS_VISIBLE,
                                14, 40, w - 28, 48, hwnd, (HMENU)IDC_STATUS, NULL, NULL);
        hProgress = CreateWindowA(PROGRESS_CLASSA, "", WS_CHILD | WS_VISIBLE,
                                  14, 94, w - 28, 16, hwnd, (HMENU)IDC_PROGRESS, NULL, NULL);

        hCheck = CreateWindowA("BUTTON", "Check for updates", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                               14, 128, 118, 26, hwnd, (HMENU)IDC_CHECK, NULL, NULL);
        hInstall = CreateWindowA("BUTTON", "Install update", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                                 138, 128, 100, 26, hwnd, (HMENU)IDC_INSTALL, NULL, NULL);
        hRestart = CreateWindowA("BUTTON", "Restart now", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                                 244, 128, 100, 26, hwnd, (HMENU)IDC_RESTART, NULL, NULL);
        hClose = CreateWindowA("BUTTON", "Close", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                               176, 164, 76, 26, hwnd, (HMENU)IDC_CLOSE, NULL, NULL);

        SendMessageA(hVersion, WM_SETFONT, (WPARAM)hFontBold, TRUE);
        SendMessageA(hStatus, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hCheck, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hInstall, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hRestart, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hClose, WM_SETFONT, (WPARAM)hFont, TRUE);

        SendMessageA(hProgress, PBM_SETRANGE, 0, MAKELPARAM(0, 100));
        SendMessageA(hProgress, PBM_SETPOS, 0, 0);
        SetTimer(hwnd, ID_TIMER, 500, NULL);
        poll_status();
        refresh_ui();
        return 0;
    }
    case WM_TIMER:
        if (wp == ID_TIMER) poll_status();
        return 0;
    case WM_COMMAND:
        switch (LOWORD(wp)) {
        case IDC_CHECK:
            send_cmd("check");
            break;
        case IDC_INSTALL:
            if (MessageBoxA(hwnd, "Install the new version of Windowsn't now?\nYour files in the home folder stay.",
                            "Windowsn't Update", MB_YESNO | MB_ICONQUESTION) == IDYES)
                send_cmd("update");
            break;
        case IDC_RESTART:
            if (MessageBoxA(hwnd, "Restart the computer now?", "Windowsn't Update",
                            MB_YESNO | MB_ICONQUESTION) == IDYES)
                send_cmd("reboot");
            break;
        case IDC_CLOSE:
            DestroyWindow(hwnd);
            break;
        }
        return 0;
    case WM_DESTROY:
        KillTimer(hwnd, ID_TIMER);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcA(hwnd, msg, wp, lp);
}

int WINAPI WinMain(HINSTANCE hi, HINSTANCE hp, LPSTR cmd, int show)
{
    WNDCLASSA wc;
    HWND hwnd;
    MSG msg;
    RECT wa;
    int x, y;
    INITCOMMONCONTROLSEX icc = { sizeof(icc), ICC_PROGRESS_CLASS | ICC_STANDARD_CLASSES };
    HANDLE mtx;
    (void)hp; (void)cmd; (void)show;

    mtx = CreateMutexA(NULL, TRUE, "WindowsntUpdateDesklet");
    if (mtx && GetLastError() == ERROR_ALREADY_EXISTS) {
        CloseHandle(mtx);
        return 0;
    }
    InitCommonControlsEx(&icc);

    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = WndProc;
    wc.hInstance = hi;
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)(COLOR_BTNFACE + 1);
    wc.lpszClassName = "WindowsntUpdateDesklet";
    wc.hIcon = LoadIcon(NULL, IDI_INFORMATION);
    RegisterClassA(&wc);

    SystemParametersInfoA(SPI_GETWORKAREA, 0, &wa, 0);
    x = wa.right - 340 - 16;
    y = wa.top + 16;
    if (x < 0) x = 0;

    hwnd = CreateWindowExA(WS_EX_TOPMOST, wc.lpszClassName, "Windowsn't Update",
                           WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX,
                           x, y, 340, 240, NULL, NULL, hi, NULL);
    if (!hwnd) return 1;
    ShowWindow(hwnd, SY_SHOW);
    UpdateWindow(hwnd);

    while (GetMessage(&msg, NULL, 0, 0) > 0) {
        if (!IsDialogMessage(hwnd, &msg)) {
            TranslateMessage(&msg);
            DispatchMessage(&msg);
        }
    }
    if (mtx) CloseHandle(mtx);
    return 0;
}
