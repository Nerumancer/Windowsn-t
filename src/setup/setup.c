/*
 * Windowsn't Setup - retro graphical installer front end.
 * Runs under Wine on the live ISO and talks to wn-install.sh by files
 * in Z:\\tmp\\wn-live.
 * GPL-3.0
 */
#include <windows.h>
#include <commctrl.h>
#include <stdio.h>
#include <string.h>
#include <ctype.h>

#define ID_TIMER 1
#define IDC_BACK 201
#define IDC_NEXT 202
#define IDC_CANCEL 203
#define IDC_LIST 204
#define IDC_HOSTNAME 205
#define IDC_USERNAME 206
#define IDC_STATUS 207
#define IDC_PROGRESS 208
#define IDC_BODY 209

#define LIVE_DIR "Z:\\tmp\\wn-live\\"
#define INFO_FILE LIVE_DIR "info.txt"
#define DISKS_FILE LIVE_DIR "disks.txt"
#define ANSWERS_FILE LIVE_DIR "answers.txt"
#define ANSWERS_TMP LIVE_DIR "answers.txt.tmp"
#define PROGRESS_FILE LIVE_DIR "progress.txt"
#define CMD_FILE LIVE_DIR "cmd"

enum { PG_WELCOME, PG_DISK, PG_USER, PG_CONFIRM, PG_PROGRESS, PG_DONE };

static HWND hBody, hList, hHost, hUser, hLblHost, hLblUser, hStatus, hProgress;
static HWND hBack, hNext, hCancel;
static HFONT hFont, hFontBold, hFontBanner, hFontSmall;
static int gPage = PG_WELCOME;
static char gArch[32] = "amd64", gVersion[32] = "0.1", gCpu[160] = "unknown", gMode[32] = "bios";
static char gDisks[16][200];
static int gDiskCount = 0;
static int gSelDisk = -1;
static int gInstallRunning = 0;
static int gLastPercent = -1;
static char gErr[512] = "";

static int read_file(const char *path, char *buf, int len)
{
    HANDLE h = CreateFileA(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD got = 0;
    if (h == INVALID_HANDLE_VALUE) return 0;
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

static int write_atomic(const char *path, const char *tmp, const char *data)
{
    HANDLE h = CreateFileA(tmp, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD w = 0;
    if (h == INVALID_HANDLE_VALUE) return 0;
    if (!WriteFile(h, data, (DWORD)strlen(data), &w, NULL)) { CloseHandle(h); return 0; }
    CloseHandle(h);
    return MoveFileExA(tmp, path, MOVEFILE_REPLACE_EXISTING) != 0;
}

static void load_info(void)
{
    char buf[2048];
    if (read_file(INFO_FILE, buf, sizeof(buf))) {
        kv_get(buf, "arch", gArch, sizeof(gArch));
        kv_get(buf, "version", gVersion, sizeof(gVersion));
        kv_get(buf, "cpu", gCpu, sizeof(gCpu));
        kv_get(buf, "mode", gMode, sizeof(gMode));
    }
    if (read_file(DISKS_FILE, buf, sizeof(buf))) {
        char *p = buf;
        gDiskCount = 0;
        while (p && *p && gDiskCount < 16) {
            char *eol = strchr(p, '\n');
            if (eol) *eol = 0;
            trim(p);
            if (*p) {
                strncpy(gDisks[gDiskCount], p, sizeof(gDisks[0]) - 1);
                gDisks[gDiskCount][sizeof(gDisks[0]) - 1] = 0;
                gDiskCount++;
            }
            p = eol ? eol + 1 : NULL;
        }
    }
}

/* format a disk line "dev|size|model" for the list box */
static void disk_display(const char *line, char *out, int outlen)
{
    char dev[64] = "", size[64] = "", model[96] = "";
    const char *a = strchr(line, '|');
    const char *b = a ? strchr(a + 1, '|') : NULL;
    if (a && b) {
        int n = (int)(a - line);
        if (n > 63) n = 63;
        memcpy(dev, line, n); dev[n] = 0;
        n = (int)(b - a - 1);
        if (n > 63) n = 63;
        memcpy(size, a + 1, n); size[n] = 0;
        strncpy(model, b + 1, sizeof(model) - 1);
        trim(model);
        snprintf(out, outlen, "%s  -  %s  (%s)", size, model, dev);
    } else {
        strncpy(out, line, outlen - 1);
        out[outlen - 1] = 0;
    }
}

static int valid_name(const char *s)
{
    int i, n = (int)strlen(s);
    if (n < 1 || n > 20) return 0;
    if (!isalpha((unsigned char)s[0])) return 0;
    for (i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];
        if (!(isalnum(c) || c == '-' || c == '_')) return 0;
    }
    return 1;
}

static void set_text(HWND h, const char *s)
{
    SetWindowTextA(h, s);
}

static void show_controls(void)
{
    ShowWindow(hList, gPage == PG_DISK ? SW_SHOW : SW_HIDE);
    ShowWindow(hHost, gPage == PG_USER ? SW_SHOW : SW_HIDE);
    ShowWindow(hUser, gPage == PG_USER ? SW_SHOW : SW_HIDE);
    ShowWindow(hLblHost, gPage == PG_USER ? SW_SHOW : SW_HIDE);
    ShowWindow(hLblUser, gPage == PG_USER ? SW_SHOW : SW_HIDE);
    ShowWindow(hStatus, gPage == PG_PROGRESS ? SW_SHOW : SW_HIDE);
    ShowWindow(hProgress, gPage == PG_PROGRESS ? SW_SHOW : SW_HIDE);
    ShowWindow(hBack, (gPage == PG_DISK || gPage == PG_USER || gPage == PG_CONFIRM) ? SW_SHOW : SW_HIDE);
    ShowWindow(hNext, (gPage == PG_WELCOME || gPage == PG_DISK || gPage == PG_USER ||
                       gPage == PG_CONFIRM || gPage == PG_DONE) ? SW_SHOW : SW_HIDE);
    ShowWindow(hCancel, (gPage != PG_DONE) ? SW_SHOW : SW_HIDE);
}

static void go_page(int page)
{
    char body[4096];
    gPage = page;
    body[0] = 0;

    switch (page) {
    case PG_WELCOME:
        snprintf(body, sizeof(body),
                 "Welcome to Windowsn't Setup\r\n\r\n"
                 "This will install Windowsn't version %s (%s) on this computer.\r\n\r\n"
                 "Processor: %s\r\n"
                 "Boot mode: %s\r\n\r\n"
                 "The installer will erase one disk and copy a ready-made system.\r\n"
                 "Nothing is compiled. You can pick a disk and a user name on the next pages.",
                 gVersion, gArch, gCpu, strcmp(gMode, "uefi") == 0 ? "UEFI" : "BIOS");
        break;
    case PG_DISK:
        snprintf(body, sizeof(body),
                 "Select the disk to erase and install Windowsn't on.\r\n\r\n"
                 "WARNING: All data on the selected disk will be lost.");
        break;
    case PG_USER:
        snprintf(body, sizeof(body),
                 "Choose a computer name and a user name.\r\n\r\n"
                 "Use letters, numbers, '-' and '_' only. The user logs in automatically.");
        break;
    case PG_CONFIRM: {
        char dev[64] = "?";
        if (gSelDisk >= 0 && gSelDisk < gDiskCount) {
            const char *bar = strchr(gDisks[gSelDisk], '|');
            int n = bar ? (int)(bar - gDisks[gSelDisk]) : (int)strlen(gDisks[gSelDisk]);
            if (n > 63) n = 63;
            memcpy(dev, gDisks[gSelDisk], n);
            dev[n] = 0;
        }
        {
            char host[64], user[64];
            GetWindowTextA(hHost, host, sizeof(host));
            GetWindowTextA(hUser, user, sizeof(user));
            snprintf(body, sizeof(body),
                     "Ready to install Windowsn't %s (%s).\r\n\r\n"
                     "Disk to erase: %s\r\n"
                     "Computer name: %s\r\n"
                     "User name: %s\r\n\r\n"
                     "Click Install to start. The disk will be erased.",
                     gVersion, gArch, dev, host, user);
        }
        break;
    }
    case PG_PROGRESS:
        strcpy(body, "");
        break;
    case PG_DONE:
        snprintf(body, sizeof(body),
                 "Setup is complete.\r\n\r\n"
                 "Windowsn't %s is installed on the disk.\r\n"
                 "Remove the USB stick or disc, then click Restart.",
                 gVersion);
        break;
    }
    set_text(hBody, body);

    if (page == PG_DISK) {
        char disp[256];
        SendMessageA(hList, LB_RESETCONTENT, 0, 0);
        for (int i = 0; i < gDiskCount; i++) {
            disk_display(gDisks[i], disp, sizeof(disp));
            SendMessageA(hList, LB_ADDSTRING, 0, (LPARAM)disp);
        }
        if (gSelDisk >= 0) SendMessageA(hList, LB_SETCURSEL, gSelDisk, 0);
        EnableWindow(hNext, gSelDisk >= 0);
    } else if (page == PG_USER) {
        char host[64], user[64];
        GetWindowTextA(hHost, host, sizeof(host));
        GetWindowTextA(hUser, user, sizeof(user));
        EnableWindow(hNext, valid_name(host) && valid_name(user));
    } else {
        EnableWindow(hNext, TRUE);
    }

    if (page == PG_WELCOME) set_text(hNext, "Next >");
    else if (page == PG_CONFIRM) set_text(hNext, "Install");
    else if (page == PG_DONE) set_text(hNext, "Restart");
    else if (page == PG_PROGRESS) set_text(hNext, "");
    else set_text(hNext, "Next >");
    set_text(hCancel, "Cancel");
    show_controls();
    InvalidateRect(hStatus, NULL, TRUE);
}

static void start_progress_poll(void)
{
    gLastPercent = -1;
    gErr[0] = 0;
    SendMessageA(hProgress, PBM_SETPOS, 0, 0);
    go_page(PG_PROGRESS);
    set_text(hStatus, "Starting setup...");
}

static void poll_progress(void)
{
    char buf[2048], state[64] = "", msg[512] = "", pct[32] = "";
    int percent = 0;
    if (gPage != PG_PROGRESS) return;
    if (!read_file(PROGRESS_FILE, buf, sizeof(buf))) return;
    kv_get(buf, "state", state, sizeof(state));
    kv_get(buf, "message", msg, sizeof(msg));
    kv_get(buf, "percent", pct, sizeof(pct));
    percent = atoi(pct);
    if (percent < 0) percent = 0;
    if (percent > 100) percent = 100;
    if (percent != gLastPercent) {
        SendMessageA(hProgress, PBM_SETPOS, (WPARAM)percent, 0);
        gLastPercent = percent;
    }
    if (msg[0]) set_text(hStatus, msg);
    if (!strcmp(state, "done")) {
        gInstallRunning = 0;
        go_page(PG_DONE);
    } else if (!strcmp(state, "error")) {
        gInstallRunning = 0;
        snprintf(gErr, sizeof(gErr), "Setup failed:\r\n%s", msg[0] ? msg : "Unknown error.");
        set_text(hStatus, gErr);
        set_text(hCancel, "Close");
    }
}

static void finish_and_exit(void)
{
    PostQuitMessage(0);
}

static void on_next(void)
{
    char host[64], user[64];
    switch (gPage) {
    case PG_WELCOME:
        go_page(PG_DISK);
        break;
    case PG_DISK:
        gSelDisk = (int)SendMessageA(hList, LB_GETCURSEL, 0, 0);
        if (gSelDisk < 0) return;
        go_page(PG_USER);
        break;
    case PG_USER:
        GetWindowTextA(hHost, host, sizeof(host));
        GetWindowTextA(hUser, user, sizeof(user));
        if (!valid_name(host) || !valid_name(user)) {
            MessageBoxA(NULL, "Use 1-20 letters, numbers, '-' or '_' for both names, starting with a letter.",
                        "Windowsn't Setup", MB_OK | MB_ICONWARNING);
            return;
        }
        go_page(PG_CONFIRM);
        break;
    case PG_CONFIRM: {
        char ans[512], dev[64];
        const char *bar = strchr(gDisks[gSelDisk], '|');
        int n = bar ? (int)(bar - gDisks[gSelDisk]) : 0;
        if (n > 63) n = 63;
        memcpy(dev, gDisks[gSelDisk], n); dev[n] = 0;
        GetWindowTextA(hHost, host, sizeof(host));
        GetWindowTextA(hUser, user, sizeof(user));
        snprintf(ans, sizeof(ans), "disk=%s\nhostname=%s\nusername=%s\narch=%s\nversion=%s\nmode=%s\n",
                 dev, host, user, gArch, gVersion, gMode);
        if (!write_atomic(ANSWERS_FILE, ANSWERS_TMP, ans)) {
            MessageBoxA(NULL, "Cannot talk to the installer helper.", "Windowsn't Setup", MB_OK | MB_ICONERROR);
            return;
        }
        gInstallRunning = 1;
        start_progress_poll();
        break;
    }
    case PG_DONE: {
        HANDLE h = CreateFileA(CMD_FILE, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
        DWORD w = 0;
        if (h != INVALID_HANDLE_VALUE) {
            WriteFile(h, "reboot\n", 7, &w, NULL);
            CloseHandle(h);
        }
        if (h == INVALID_HANDLE_VALUE) {
            MessageBoxA(NULL, "Remove the install media and restart the computer by hand.", "Windowsn't Setup", MB_OK);
            finish_and_exit();
        }
        break;
    }
    }
}

static void on_back(void)
{
    if (gPage == PG_DISK) go_page(PG_WELCOME);
    else if (gPage == PG_USER) go_page(PG_DISK);
    else if (gPage == PG_CONFIRM) go_page(PG_USER);
}

static void on_cancel(void)
{
    if (gPage == PG_PROGRESS) {
        finish_and_exit();
        return;
    }
    if (MessageBoxA(NULL, "Exit Windowsn't Setup?", "Windowsn't Setup", MB_YESNO | MB_ICONQUESTION) == IDYES)
        finish_and_exit();
}

static LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    switch (msg) {
    case WM_CREATE: {
        RECT rc;
        GetClientRect(hwnd, &rc);
        int w = rc.right - rc.left, h = rc.bottom - rc.top;
        int bx;

        hFont = CreateFontA(-13, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET,
                            OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
                            DEFAULT_PITCH | FF_SWISS, "Tahoma");
        hFontBold = CreateFontA(-24, 0, 0, 0, FW_BOLD, 0, 0, 0, DEFAULT_CHARSET,
                                OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
                                DEFAULT_PITCH | FF_SWISS, "Tahoma");
        hFontSmall = CreateFontA(-11, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET,
                                 OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY,
                                 DEFAULT_PITCH | FF_SWISS, "Tahoma");
        (void)hFontBanner;

        hBody = CreateWindowA("STATIC", "", WS_CHILD | WS_VISIBLE,
                              22, 84, w - 44, 150, hwnd, (HMENU)IDC_BODY, NULL, NULL);
        hList = CreateWindowExA(WS_EX_CLIENTEDGE, "LISTBOX", "",
                                WS_CHILD | WS_VISIBLE | WS_VSCROLL | LBS_NOTIFY | WS_TABSTOP,
                                22, 150, w - 44, 86, hwnd, (HMENU)IDC_LIST, NULL, NULL);
        hLblHost = CreateWindowA("STATIC", "Computer name:", WS_CHILD | WS_VISIBLE,
                                 22, 150, 160, 20, hwnd, NULL, NULL, NULL);
        hHost = CreateWindowExA(WS_EX_CLIENTEDGE, "EDIT", "windowsnt-pc",
                                WS_CHILD | WS_VISIBLE | WS_TABSTOP | ES_AUTOHSCROLL,
                                190, 148, 190, 24, hwnd, (HMENU)IDC_HOSTNAME, NULL, NULL);
        hLblUser = CreateWindowA("STATIC", "User name:", WS_CHILD | WS_VISIBLE,
                                 22, 190, 160, 20, hwnd, NULL, NULL, NULL);
        hUser = CreateWindowExA(WS_EX_CLIENTEDGE, "EDIT", "user",
                                WS_CHILD | WS_VISIBLE | WS_TABSTOP | ES_AUTOHSCROLL,
                                190, 188, 190, 24, hwnd, (HMENU)IDC_USERNAME, NULL, NULL);
        hStatus = CreateWindowA("STATIC", "", WS_CHILD,
                                22, 150, w - 44, 70, hwnd, (HMENU)IDC_STATUS, NULL, NULL);
        hProgress = CreateWindowA(PROGRESS_CLASSA, "", WS_CHILD,
                                  22, 224, w - 44, 18, hwnd, (HMENU)IDC_PROGRESS, NULL, NULL);

        bx = w - 22 - 90;
        hNext = CreateWindowA("BUTTON", "Next >", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_DEFPUSHBUTTON,
                              bx, h - 42, 90, 28, hwnd, (HMENU)IDC_NEXT, NULL, NULL);
        hBack = CreateWindowA("BUTTON", "< Back", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                              bx - 100, h - 42, 90, 28, hwnd, (HMENU)IDC_BACK, NULL, NULL);
        hCancel = CreateWindowA("BUTTON", "Cancel", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
                                bx - 200, h - 42, 90, 28, hwnd, (HMENU)IDC_CANCEL, NULL, NULL);

        SendMessageA(hBody, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hList, WM_SETFONT, (WPARAM)hFontSmall, TRUE);
        SendMessageA(hLblHost, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hLblUser, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hHost, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hUser, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hStatus, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hNext, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hBack, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hCancel, WM_SETFONT, (WPARAM)hFont, TRUE);
        SendMessageA(hProgress, PBM_SETRANGE, 0, MAKELPARAM(0, 100));

        load_info();
        go_page(PG_WELCOME);
        SetTimer(hwnd, ID_TIMER, 400, NULL);
        return 0;
    }
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC hdc = BeginPaint(hwnd, &ps);
        RECT rc;
        HBRUSH br = CreateSolidBrush(RGB(0, 0, 128));
        HFONT old;
        GetClientRect(hwnd, &rc);
        SetRect(&rc, 0, 0, rc.right, 64);
        FillRect(hdc, &rc, br);
        DeleteObject(br);
        old = (HFONT)SelectObject(hdc, hFontBold);
        SetBkMode(hdc, TRANSPARENT);
        SetTextColor(hdc, RGB(255, 255, 255));
        {
            RECT tr = { 22, 13, 600, 54 };
            char title[64];
            snprintf(title, sizeof(title), "Windowsn't Setup");
            DrawTextA(hdc, title, -1, &tr, DT_LEFT | DT_VCENTER | DT_SINGLELINE);
        }
        SelectObject(hdc, hFontSmall);
        SetTextColor(hdc, RGB(200, 200, 255));
        {
            RECT tr = { 180, 13, 600, 54 };
            char sub[96];
            snprintf(sub, sizeof(sub), "version %s  -  %s", gVersion, gArch);
            DrawTextA(hdc, sub, -1, &tr, DT_RIGHT | DT_VCENTER | DT_SINGLELINE);
        }
        SelectObject(hdc, old);
        EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_TIMER:
        if (wp == ID_TIMER) poll_progress();
        return 0;
    case WM_COMMAND:
        switch (LOWORD(wp)) {
        case IDC_NEXT:
            on_next();
            break;
        case IDC_BACK:
            on_back();
            break;
        case IDC_CANCEL:
            on_cancel();
            break;
        case IDC_LIST:
            if (HIWORD(wp) == LBN_SELCHANGE) {
                gSelDisk = (int)SendMessageA(hList, LB_GETCURSEL, 0, 0);
                EnableWindow(hNext, gSelDisk >= 0);
            }
            break;
        case IDC_HOSTNAME:
        case IDC_USERNAME:
            if (HIWORD(wp) == EN_CHANGE && gPage == PG_USER) {
                char host[64], user[64];
                GetWindowTextA(hHost, host, sizeof(host));
                GetWindowTextA(hUser, user, sizeof(user));
                EnableWindow(hNext, valid_name(host) && valid_name(user));
            }
            break;
        }
        return 0;
    case WM_CLOSE:
        on_cancel();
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
    int w = 560, h = 390, x, y;
    INITCOMMONCONTROLSEX icc = { sizeof(icc), ICC_PROGRESS_CLASS | ICC_STANDARD_CLASSES };
    (void)hp; (void)cmd; (void)show;

    InitCommonControlsEx(&icc);
    memset(&wc, 0, sizeof(wc));
    wc.lpfnWndProc = WndProc;
    wc.hInstance = hi;
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)(COLOR_BTNFACE + 1);
    wc.lpszClassName = "WindowsntSetup";
    wc.hIcon = LoadIcon(NULL, IDI_APPLICATION);
    RegisterClassA(&wc);

    SystemParametersInfoA(SPI_GETWORKAREA, 0, &wa, 0);
    x = (wa.left + wa.right - w) / 2;
    y = (wa.top + wa.bottom - h) / 2;
    if (x < 0) x = 0;
    if (y < 0) y = 0;

    hwnd = CreateWindowExA(0, wc.lpszClassName, "Windowsn't Setup",
                           WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX,
                           x, y, w, h, NULL, NULL, hi, NULL);
    if (!hwnd) return 1;
    ShowWindow(hwnd, SW_SHOW);
    UpdateWindow(hwnd);

    while (GetMessage(&msg, NULL, 0, 0) > 0) {
        if (!IsDialogMessage(hwnd, &msg)) {
            TranslateMessage(&msg);
            DispatchMessage(&msg);
        }
    }
    (void)gInstallRunning;
    return 0;
}
