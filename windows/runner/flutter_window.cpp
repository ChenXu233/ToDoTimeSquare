#include "flutter_window.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cmath>
#include <cstdint>
#include <memory>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "desktop_multi_window/desktop_multi_window_plugin.h"

namespace {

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
  DesktopMultiWindowSetWindowCreatedCallback([](void* controller) {
    auto* flutter_view_controller =
        reinterpret_cast<flutter::FlutterViewController*>(controller);
    auto* registry = flutter_view_controller->engine();
    RegisterPlugins(registry);
    auto* view = flutter_view_controller->view();
    HWND view_hwnd = view ? view->GetNativeWindow() : nullptr;
    if (view_hwnd) {
      flutter::MethodChannel<flutter::EncodableValue> floating_channel(
          registry->messenger(), "todotimesquare/floating_window",
          &flutter::StandardMethodCodec::GetInstance());
      floating_channel.SetMethodCallHandler(
          [view_hwnd](const flutter::MethodCall<flutter::EncodableValue>& call,
                      std::unique_ptr<
                          flutter::MethodResult<flutter::EncodableValue>>
                          result) {
            HandleFloatingWindowCall(view_hwnd, call, std::move(result));
          });

      // Each child engine may find its own top-level window directly instead
      // of guessing by class name when floating and menu windows coexist.
      HWND root_hwnd = GetAncestor(view_hwnd, GA_ROOT);
      if (!root_hwnd) root_hwnd = view_hwnd;
      flutter::MethodChannel<flutter::EncodableValue> native_channel(
          registry->messenger(), "todotimesquare/window_native",
          &flutter::StandardMethodCodec::GetInstance());
      native_channel.SetMethodCallHandler(
          [root_hwnd, view_hwnd](
              const flutter::MethodCall<flutter::EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                  result) {
            if (call.method_name() == "getWindowHandle") {
              result->Success(flutter::EncodableValue(
                  static_cast<int64_t>(reinterpret_cast<intptr_t>(root_hwnd))));
              return;
            }
            if (call.method_name() == "focusView") {
              // window.focus() activates the top-level window on the Dart
              // thread; keyboard messages only reach Flutter when its child
              // view owns Win32 focus on this window thread.
              SetForegroundWindow(root_hwnd);
              SetFocus(view_hwnd);
              result->Success(flutter::EncodableValue(true));
              return;
            }
            result->NotImplemented();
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
