#include "flutter_window.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cmath>
#include <optional>
#include <string>
#include <variant>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "desktop_multi_window/desktop_multi_window_plugin.h"

#pragma comment(lib, "advapi32.lib")

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int size = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                       static_cast<int>(utf8.size()), nullptr, 0);
  if (size <= 0) {
    return std::wstring();
  }
  std::wstring result(static_cast<size_t>(size), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      result.data(), size);
  return result;
}

bool SystemUsesDarkApps() {
  DWORD value = 1;
  DWORD size = sizeof(value);
  if (RegGetValueW(HKEY_CURRENT_USER,
                   L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
                   L"AppsUseLightTheme", RRF_RT_REG_DWORD, nullptr, &value,
                   &size) == ERROR_SUCCESS) {
    return value == 0;
  }
  return false;
}

// Classic popup menus on Windows 10 1903+ need undocumented uxtheme
// entry points for dark mode. Probe them safely like nativeapi's MenuThemeScope.
class MenuThemeApi {
 public:
  using SetModeFn = int(WINAPI*)(int);
  using RefreshPolicyFn = void(WINAPI*)();
  using FlushMenusFn = void(WINAPI*)();

  MenuThemeApi() {
    using GetVersionFn = void(WINAPI*)(DWORD*, DWORD*, DWORD*);
    const HMODULE ntdll = GetModuleHandleW(L"ntdll.dll");
    if (!ntdll) return;
    const auto get_version =
        reinterpret_cast<GetVersionFn>(GetProcAddress(ntdll, "RtlGetNtVersionNumbers"));
    if (!get_version) return;
    DWORD major = 0, minor = 0, build = 0;
    get_version(&major, &minor, &build);
    build &= 0x0FFFFFFF;
    if (major != 10 || minor != 0 || build < 18362) return;

    module = LoadLibraryExW(L"uxtheme.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!module) return;
    set_mode = reinterpret_cast<SetModeFn>(
        GetProcAddress(module, MAKEINTRESOURCEA(135)));
    refresh_policy = reinterpret_cast<RefreshPolicyFn>(
        GetProcAddress(module, MAKEINTRESOURCEA(104)));
    flush_menus = reinterpret_cast<FlushMenusFn>(
        GetProcAddress(module, MAKEINTRESOURCEA(136)));
    if (!set_mode || !refresh_policy || !flush_menus) {
      FreeLibrary(module);
      module = nullptr;
      set_mode = nullptr;
      refresh_policy = nullptr;
      flush_menus = nullptr;
    }
  }

  ~MenuThemeApi() {
    if (module) FreeLibrary(module);
  }

  bool ready() const { return module != nullptr; }

  HMODULE module = nullptr;
  SetModeFn set_mode = nullptr;
  RefreshPolicyFn refresh_policy = nullptr;
  FlushMenusFn flush_menus = nullptr;
};

const MenuThemeApi& GetMenuThemeApi() {
  static const MenuThemeApi api;
  return api;
}

void ShowTrayMenu(
    HWND owner, const flutter::EncodableList& items,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!owner || !IsWindow(owner)) {
    result->Error("no_window", "Owner window is unavailable.");
    return;
  }
  HMENU menu = CreatePopupMenu();
  if (!menu) {
    result->Success(flutter::EncodableValue(-1));
    return;
  }

  std::vector<int> item_indices;
  for (size_t i = 0; i < items.size(); ++i) {
    const auto* map = std::get_if<flutter::EncodableMap>(&items[i]);
    if (!map) continue;
    auto read_bool = [&](const char* key, bool fallback) {
      const auto it = map->find(flutter::EncodableValue(key));
      if (it == map->end()) return fallback;
      if (const auto* value = std::get_if<bool>(&it->second)) return *value;
      return fallback;
    };
    if (read_bool("separator", false)) {
      AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      continue;
    }
    std::string label;
    const auto label_it = map->find(flutter::EncodableValue("label"));
    if (label_it != map->end()) {
      if (const auto* value = std::get_if<std::string>(&label_it->second)) {
        label = *value;
      }
    }
    const bool enabled = read_bool("enabled", true);
    const UINT flags =
        MF_STRING | (enabled ? MF_ENABLED : (MF_DISABLED | MF_GRAYED));
    const UINT id = static_cast<UINT>(item_indices.size() + 1);
    const std::wstring wide_label = Utf8ToWide(label);
    if (AppendMenuW(menu, flags, id, wide_label.c_str())) {
      item_indices.push_back(static_cast<int>(i));
    }
  }

  if (item_indices.empty()) {
    DestroyMenu(menu);
    result->Success(flutter::EncodableValue(-1));
    return;
  }

  const bool dark = SystemUsesDarkApps();
  const MenuThemeApi& theme = GetMenuThemeApi();
  int previous_mode = 0;
  bool theme_changed = false;
  if (theme.ready()) {
    // 2 = ForceDark, 3 = ForceLight
    previous_mode = theme.set_mode(dark ? 2 : 3);
    theme.refresh_policy();
    theme.flush_menus();
    theme_changed = true;
  }

  POINT cursor = {0, 0};
  GetCursorPos(&cursor);
  SetForegroundWindow(owner);
  // Tray menus open above and right-aligned with the cursor.
  const UINT command = static_cast<UINT>(TrackPopupMenuEx(
      menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN | TPM_RIGHTALIGN,
      cursor.x, cursor.y, owner, nullptr));
  PostMessageW(owner, WM_NULL, 0, 0);

  if (theme_changed) {
    theme.set_mode(previous_mode);
    theme.flush_menus();
  }
  DestroyMenu(menu);

  int selected = -1;
  if (command >= 1 && command <= item_indices.size()) {
    selected = item_indices[command - 1];
  }
  result->Success(flutter::EncodableValue(selected));
}

void HandleTrayMenuCall(
    HWND owner, const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() != "showTrayMenu") {
    result->NotImplemented();
    return;
  }
  const auto* arguments = call.arguments();
  const auto* args =
      arguments ? std::get_if<flutter::EncodableMap>(arguments) : nullptr;
  if (!args) {
    result->Error("bad_args", "Expected a map of arguments.");
    return;
  }
  const auto items_it = args->find(flutter::EncodableValue("items"));
  const auto* items = items_it == args->end()
                          ? nullptr
                          : std::get_if<flutter::EncodableList>(&items_it->second);
  if (!items) {
    result->Error("bad_args", "Expected an items list.");
    return;
  }
  ShowTrayMenu(owner, *items, std::move(result));
}

void HandleFloatingWindowCall(
    HWND view_hwnd, const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() != "resize") {
    result->NotImplemented();
    return;
  }
  const auto* arguments = call.arguments();
  const auto* args =
      arguments ? std::get_if<flutter::EncodableMap>(arguments) : nullptr;
  if (!args) {
    result->Error("bad_args", "Expected a map of arguments.");
    return;
  }
  auto read_double = [&](const char* key, double fallback) {
    const auto it = args->find(flutter::EncodableValue(key));
    if (it == args->end()) return fallback;
    if (const auto* value = std::get_if<double>(&it->second)) return *value;
    if (const auto* value = std::get_if<int32_t>(&it->second)) {
      return static_cast<double>(*value);
    }
    if (const auto* value = std::get_if<int64_t>(&it->second)) {
      return static_cast<double>(*value);
    }
    return fallback;
  };
  const double width = read_double("width", 0);
  const double height = read_double("height", 0);
  if (!(width > 0) || !(height > 0)) {
    result->Error("bad_args", "Expected positive width and height.");
    return;
  }
  HWND top = GetAncestor(view_hwnd, GA_ROOT);
  if (!top) top = view_hwnd;
  if (!top || !IsWindow(top)) {
    result->Error("no_window", "Floating window is unavailable.");
    return;
  }
  const UINT dpi = GetDpiForWindow(top);
  const double scale = dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
  const int pixel_width = static_cast<int>(std::lround(width * scale));
  const int pixel_height = static_cast<int>(std::lround(height * scale));
  // Runs on the window's own (platform) thread, so resizing does not block the
  // Dart UI thread while the resize grip is dragged.
  const BOOL ok = SetWindowPos(top, nullptr, 0, 0, pixel_width, pixel_height,
                               SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
  if (!ok) {
    result->Error("resize_failed", "Failed to resize the floating window.");
    return;
  }
  result->Success();
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  tray_menu_channel_ =
      std::make_shared<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "todotimesquare/tray_menu",
          &flutter::StandardMethodCodec::GetInstance());
  tray_menu_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HandleTrayMenuCall(GetHandle(), call, std::move(result));
      });
  DesktopMultiWindowSetWindowCreatedCallback([](void* controller) {
    auto* flutter_view_controller =
        reinterpret_cast<flutter::FlutterViewController*>(controller);
    auto* registry = flutter_view_controller->engine();
    RegisterPlugins(registry);
    auto* view = flutter_view_controller->view();
    HWND view_hwnd = view ? view->GetNativeWindow() : nullptr;
    if (view_hwnd) {
      flutter::MethodChannel<flutter::EncodableValue> channel(
          registry->messenger(), "todotimesquare/floating_window",
          &flutter::StandardMethodCodec::GetInstance());
      channel.SetMethodCallHandler(
          [view_hwnd](const flutter::MethodCall<flutter::EncodableValue>& call,
                      std::unique_ptr<
                          flutter::MethodResult<flutter::EncodableValue>>
                          result) {
            HandleFloatingWindowCall(view_hwnd, call, std::move(result));
          });
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (tray_menu_channel_) {
    tray_menu_channel_->SetMethodCallHandler(nullptr);
    tray_menu_channel_.reset();
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
