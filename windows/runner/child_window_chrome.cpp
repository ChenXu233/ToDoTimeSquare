#include "child_window_chrome.h"

#include <commctrl.h>
#include <dwmapi.h>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <memory>
#include <string>

#pragma comment(lib, "comctl32.lib")

namespace tts {
namespace {

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif
#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
#ifndef DWMWA_BORDER_COLOR
#define DWMWA_BORDER_COLOR 34
#endif
#ifndef DWMWA_CAPTION_COLOR
#define DWMWA_CAPTION_COLOR 35
#endif
#ifndef DWMWA_SYSTEMBACKDROP_TYPE
#define DWMWA_SYSTEMBACKDROP_TYPE 38
#endif
#ifndef DWMSBT_NONE
#define DWMSBT_NONE 1
#endif

constexpr uint32_t kDwmwaColorNone = 0xFFFFFFFEu;
constexpr int kDwmwcpRound = 2;
constexpr int kDwmncrpUseWindowStyle = 0;
constexpr wchar_t kChildChromeProp[] = L"TtsChildChromeEnabled";
constexpr UINT_PTR kChildChromeSubclassId = 0x54545343u;

enum AccentState {
  kAccentDisabled = 0,
  kAccentEnableBlurBehind = 3,
  kAccentEnableAcrylicBlurBehind = 4,
};

struct AccentPolicy {
  int accent_state;
  int accent_flags;
  uint32_t gradient_color;  // 0xAABBGGRR
  int animation_id;
};

struct WindowCompositionAttributeData {
  int attribute;
  void* data;
  size_t size;
};

using SetWindowCompositionAttributeFn = BOOL(WINAPI*)(
    HWND, WindowCompositionAttributeData*);

SetWindowCompositionAttributeFn GetSetWindowCompositionAttribute() {
  HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
  if (!user32) return nullptr;
  return reinterpret_cast<SetWindowCompositionAttributeFn>(
      ::GetProcAddress(user32, "SetWindowCompositionAttribute"));
}

bool SetAccent(HWND hwnd, int state, int flags, uint32_t abgr) {
  const auto set_wca = GetSetWindowCompositionAttribute();
  if (!set_wca) return false;
  AccentPolicy policy = {state, flags, abgr, 0};
  WindowCompositionAttributeData data = {19, &policy, sizeof(policy)};
  return set_wca(hwnd, &data) != FALSE;
}

// Pack Flutter ARGB (0xAARRGGBB) into the ABGR DWORD expected by ACCENT_POLICY.
uint32_t ToAbgr(uint32_t a, uint32_t r, uint32_t g, uint32_t b) {
  return ((a & 0xFFu) << 24) | ((b & 0xFFu) << 16) | ((g & 0xFFu) << 8) |
         (r & 0xFFu);
}

double GetWindowScale(HWND hwnd) {
  const UINT dpi = ::GetDpiForWindow(hwnd);
  return dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
}

double GetMonitorScale(HMONITOR monitor, HWND fallback_hwnd) {
  using GetDpiForMonitorFn = HRESULT(WINAPI*)(HMONITOR, int, UINT*, UINT*);
  static GetDpiForMonitorFn get_dpi_for_monitor = []() {
    HMODULE shcore = ::LoadLibraryW(L"shcore.dll");
    if (!shcore) return static_cast<GetDpiForMonitorFn>(nullptr);
    return reinterpret_cast<GetDpiForMonitorFn>(
        ::GetProcAddress(shcore, "GetDpiForMonitor"));
  }();
  if (get_dpi_for_monitor && monitor) {
    UINT dpi_x = 96, dpi_y = 96;
    if (SUCCEEDED(get_dpi_for_monitor(monitor, 0, &dpi_x, &dpi_y)) && dpi_x > 0) {
      return static_cast<double>(dpi_x) / 96.0;
    }
  }
  return GetWindowScale(fallback_hwnd);
}

LRESULT CALLBACK ChildChromeProc(HWND hwnd, UINT message, WPARAM wp,
                                 LPARAM lp, UINT_PTR subclass_id,
                                 DWORD_PTR) {
  switch (message) {
    case WM_NCCALCSIZE:
      // Client area covers the entire window rect; DWM still renders native
      // rounded corners and drop shadow from the overlapped window style.
      return 0;
    case WM_NCHITTEST:
      // Keep invisible resize borders from swallowing card/menu clicks.
      return HTCLIENT;
    case WM_ERASEBKGND:
      return 1;
    case WM_NCPAINT:
      return 0;
    case WM_NCDESTROY: {
      ::RemoveWindowSubclass(hwnd, ChildChromeProc, subclass_id);
      ::RemovePropW(hwnd, kChildChromeProp);
      return ::DefSubclassProc(hwnd, message, wp, lp);
    }
    default:
      return ::DefSubclassProc(hwnd, message, wp, lp);
  }
}

void EnsureCustomChrome(HWND hwnd) {
  if (::GetPropW(hwnd, kChildChromeProp) != nullptr) return;
  if (::SetWindowSubclass(hwnd, ChildChromeProc, kChildChromeSubclassId, 0)) {
    ::SetPropW(hwnd, kChildChromeProp, reinterpret_cast<HANDLE>(1));
  }
}

struct BackdropInfo {
  std::string backdrop = "none";
  double corner_radius = 0.0;
};

BackdropInfo ApplyBackdrop(HWND hwnd, bool is_dark) {
  BackdropInfo info;

  int nc_policy = kDwmncrpUseWindowStyle;
  ::DwmSetWindowAttribute(hwnd, DWMWA_NCRENDERING_POLICY, &nc_policy,
                          sizeof(nc_policy));

  // Explicitly disable DWM system backdrop (Mica / system acrylic): it would
  // override the accent policy and samples wallpaper instead of live windows.
  int system_backdrop = DWMSBT_NONE;
  ::DwmSetWindowAttribute(hwnd, DWMWA_SYSTEMBACKDROP_TYPE, &system_backdrop,
                          sizeof(system_backdrop));

  // A 1px top frame margin preserves DWM's native window shadow while client
  // area covers the full window rect via WM_NCCALCSIZE.
  MARGINS margins = {0, 0, 1, 0};
  ::DwmExtendFrameIntoClientArea(hwnd, &margins);

  BOOL dark_value = is_dark ? TRUE : FALSE;
  if (FAILED(::DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE,
                                     &dark_value, sizeof(dark_value)))) {
    ::DwmSetWindowAttribute(hwnd, 19, &dark_value, sizeof(dark_value));
  }

  int corner_pref = kDwmwcpRound;
  const HRESULT hr_corner = ::DwmSetWindowAttribute(
      hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, &corner_pref, sizeof(corner_pref));
  // DWMWCP_ROUND is 8 logical pixels; report it so Flutter draws the exact
  // same corner radius on its card (no crescent gap between layers).
  info.corner_radius = SUCCEEDED(hr_corner) ? 8.0 : 0.0;

  uint32_t color_none = kDwmwaColorNone;
  ::DwmSetWindowAttribute(hwnd, DWMWA_BORDER_COLOR, &color_none,
                          sizeof(color_none));
  ::DwmSetWindowAttribute(hwnd, DWMWA_CAPTION_COLOR, &color_none,
                          sizeof(color_none));

  // ACCENT_ENABLE_ACRYLICBLURBEHIND with accentFlags=2 draws gradientColor as a
  // direct alpha overlay on the blurred backdrop (accentFlags=0 blends through the
  // acrylic luminosity shader which darkens bright backgrounds to gray).
  const uint32_t acrylic_abgr = is_dark
      ? ToAbgr(0xB8, 0x1C, 0x22, 0x2C)
      : ToAbgr(0x59, 0xFA, 0xFC, 0xFF);
  if (SetAccent(hwnd, kAccentEnableAcrylicBlurBehind, 2, acrylic_abgr)) {
    info.backdrop = "acrylic";
    return info;
  }
  if (SetAccent(hwnd, kAccentEnableBlurBehind, 0, 0)) {
    info.backdrop = "blur";
    return info;
  }
  info.backdrop = "none";
  return info;
}

BackdropInfo ConfigureChildWindow(HWND hwnd, bool is_dark, bool topmost) {
  EnsureCustomChrome(hwnd);

  LONG_PTR style = ::GetWindowLongPtrW(hwnd, GWL_STYLE);
  // Keep overlapped caption/thickframe bits so DWM draws rounded corners and
  // native shadow, but remove WS_SYSMENU so no native caption button (the ghost
  // close button at top-right) is created.
  style = (style | WS_OVERLAPPED | WS_CAPTION | WS_THICKFRAME | WS_CLIPCHILDREN) &
          ~(WS_POPUP | WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX);
  ::SetWindowLongPtrW(hwnd, GWL_STYLE, style);

  LONG_PTR ex_style = ::GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  ex_style |= WS_EX_TOOLWINDOW;
  ex_style &= ~(WS_EX_APPWINDOW | WS_EX_LAYERED);
  ::SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style);

  BackdropInfo info = ApplyBackdrop(hwnd, is_dark);

  ::SetWindowPos(hwnd, topmost ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  return info;
}

void ResizeWindowToLogical(HWND hwnd, double width_dip, double height_dip,
                           UINT extra_flags) {
  const double scale = GetWindowScale(hwnd);
  const int w_px = std::max(1, static_cast<int>(std::lround(width_dip * scale)));
  const int h_px = std::max(1, static_cast<int>(std::lround(height_dip * scale)));
  ::SetWindowPos(hwnd, nullptr, 0, 0, w_px, h_px,
                 SWP_NOMOVE | SWP_NOZORDER | extra_flags);
}

void SyncChildViewToClient(HWND hwnd, HWND view_hwnd) {
  if (!view_hwnd || !::IsWindow(view_hwnd)) return;
  RECT rc = {};
  ::GetClientRect(hwnd, &rc);
  ::MoveWindow(view_hwnd, rc.left, rc.top, rc.right - rc.left, rc.bottom - rc.top,
               FALSE);
}

void CenterOnMonitor(HWND hwnd) {
  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi = {sizeof(mi)};
  if (!::GetMonitorInfoW(monitor, &mi)) return;
  RECT wr = {};
  ::GetWindowRect(hwnd, &wr);
  const int w = wr.right - wr.left;
  const int h = wr.bottom - wr.top;
  const int x = mi.rcWork.left + ((mi.rcWork.right - mi.rcWork.left) - w) / 2;
  const int y = mi.rcWork.top + ((mi.rcWork.bottom - mi.rcWork.top) - h) / 2;
  ::SetWindowPos(hwnd, nullptr, x, y, 0, 0,
                 SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
}

flutter::EncodableMap BackdropToMap(const BackdropInfo& info) {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("backdrop")] =
      flutter::EncodableValue(info.backdrop);
  map[flutter::EncodableValue("cornerRadius")] =
      flutter::EncodableValue(info.corner_radius);
  return map;
}

double ReadDouble(const flutter::EncodableMap& args, const char* key,
                  double fallback) {
  const auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return fallback;
  if (const auto* v = std::get_if<double>(&it->second)) return *v;
  if (const auto* v = std::get_if<int32_t>(&it->second)) {
    return static_cast<double>(*v);
  }
  if (const auto* v = std::get_if<int64_t>(&it->second)) {
    return static_cast<double>(*v);
  }
  return fallback;
}

bool ReadBool(const flutter::EncodableMap& args, const char* key,
              bool fallback) {
  const auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return fallback;
  if (const auto* v = std::get_if<bool>(&it->second)) return *v;
  return fallback;
}

const flutter::EncodableMap* AsArgs(const flutter::MethodCall<flutter::EncodableValue>& call) {
  const auto* arguments = call.arguments();
  return arguments ? std::get_if<flutter::EncodableMap>(arguments) : nullptr;
}

long ClampLong(long value, long lo, long hi) {
  if (hi < lo) return lo;
  return std::max(lo, std::min(value, hi));
}

void HandleWindowNativeCall(
    HWND root_hwnd, HWND view_hwnd,
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "getWindowHandle") {
    result->Success(flutter::EncodableValue(
        static_cast<int64_t>(reinterpret_cast<intptr_t>(root_hwnd))));
    return;
  }
  if (method == "focusView") {
    ::SetForegroundWindow(root_hwnd);
    if (view_hwnd) ::SetFocus(view_hwnd);
    result->Success(flutter::EncodableValue(true));
    return;
  }
  if (!::IsWindow(root_hwnd)) {
    result->Error("no_window", "Native window is no longer valid.");
    return;
  }

  if (method == "configureChildWindow") {
    const auto* args = AsArgs(call);
    static const flutter::EncodableMap kEmpty;
    const auto& map = args ? *args : kEmpty;
    const bool is_dark = ReadBool(map, "isDark", false);
    const bool topmost = ReadBool(map, "topmost", true);
    const double width = ReadDouble(map, "width", 0);
    const double height = ReadDouble(map, "height", 0);

    BackdropInfo info = ConfigureChildWindow(root_hwnd, is_dark, topmost);
    if (width > 0 && height > 0) {
      ResizeWindowToLogical(root_hwnd, width, height, SWP_NOACTIVATE);
    }
    SyncChildViewToClient(root_hwnd, view_hwnd);
    if (ReadBool(map, "center", false)) {
      CenterOnMonitor(root_hwnd);
    }
    result->Success(flutter::EncodableValue(BackdropToMap(info)));
    return;
  }

  if (method == "applyBackdrop") {
    const auto* args = AsArgs(call);
    static const flutter::EncodableMap kEmpty;
    const auto& map = args ? *args : kEmpty;
    BackdropInfo info = ApplyBackdrop(root_hwnd, ReadBool(map, "isDark", false));
    result->Success(flutter::EncodableValue(BackdropToMap(info)));
    return;
  }

  if (method == "resizeWindow") {
    const auto* args = AsArgs(call);
    if (!args) {
      result->Error("bad_args", "Expected width and height.");
      return;
    }
    const double width = ReadDouble(*args, "width", 0);
    const double height = ReadDouble(*args, "height", 0);
    if (!(width > 0) || !(height > 0)) {
      result->Error("bad_args", "Expected positive width and height.");
      return;
    }
    ResizeWindowToLogical(root_hwnd, width, height, SWP_NOACTIVATE);
    SyncChildViewToClient(root_hwnd, view_hwnd);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "positionChildWindow") {
    const auto* args = AsArgs(call);
    static const flutter::EncodableMap kEmpty;
    const auto& map = args ? *args : kEmpty;
    const double x = ReadDouble(map, "x", 0);
    const double y = ReadDouble(map, "y", 0);
    const double scale = GetWindowScale(root_hwnd);
    const int px = static_cast<int>(std::lround(x * scale));
    const int py = static_cast<int>(std::lround(y * scale));
    ::SetWindowPos(root_hwnd, HWND_TOPMOST, px, py, 0, 0,
                   SWP_NOSIZE | SWP_NOACTIVATE);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "positionAtCursor") {
    const auto* args = AsArgs(call);
    static const flutter::EncodableMap kEmpty;
    const auto& map = args ? *args : kEmpty;
    const double width = ReadDouble(map, "width", 0);
    const double height = ReadDouble(map, "height", 0);
    POINT cursor = {};
    ::GetCursorPos(&cursor);
    HMONITOR monitor = ::MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi = {sizeof(mi)};
    ::GetMonitorInfoW(monitor, &mi);
    const double scale = GetMonitorScale(monitor, root_hwnd);
    const int w_px = std::max(1, static_cast<int>(std::lround(width * scale)));
    const int h_px = std::max(1, static_cast<int>(std::lround(height * scale)));
    const int margin = static_cast<int>(std::lround(8.0 * scale));

    const RECT& work = mi.rcWork;
    const int avail_w = (work.right - work.left) - margin * 2;
    const int avail_h = (work.bottom - work.top) - margin * 2;
    const int left = avail_w >= w_px
        ? ClampLong(cursor.x - w_px, work.left + margin,
                    work.right - margin - w_px)
        : work.left + margin;
    const int top = avail_h >= h_px
        ? ClampLong(cursor.y - h_px, work.top + margin,
                    work.bottom - margin - h_px)
        : work.top + margin;
    ::SetWindowPos(root_hwnd, HWND_TOPMOST, left, top, w_px, h_px,
                   SWP_NOACTIVATE);
    SyncChildViewToClient(root_hwnd, view_hwnd);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "showWindow") {
    const auto* args = AsArgs(call);
    static const flutter::EncodableMap kEmpty;
    const auto& map = args ? *args : kEmpty;
    const bool activate = ReadBool(map, "activate", true);
    SyncChildViewToClient(root_hwnd, view_hwnd);
    ::ShowWindow(root_hwnd, activate ? SW_SHOWNORMAL : SW_SHOWNOACTIVATE);
    if (activate) {
      ::SetForegroundWindow(root_hwnd);
      if (view_hwnd) ::SetFocus(view_hwnd);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "hideWindow") {
    ::ShowWindow(root_hwnd, SW_HIDE);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "startWindowDrag") {
    ::ReleaseCapture();
    ::SendMessageW(root_hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}

}  // namespace

void RegisterChildWindowNativeChannel(flutter::BinaryMessenger* messenger,
                                      HWND root_hwnd,
                                      HWND view_hwnd) {
  if (!messenger || !root_hwnd) return;
  auto channel = std::make_shared<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "todotimesquare/window_native",
      &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler(
      [channel, root_hwnd, view_hwnd](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
              result) {
        // Keep the channel object alive for as long as its handler is registered.
        HandleWindowNativeCall(root_hwnd, view_hwnd, call, std::move(result));
      });
}

}  // namespace tts
