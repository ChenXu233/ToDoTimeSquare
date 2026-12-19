#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

#include <bitsdojo_window_windows/bitsdojo_window_plugin.h>
auto bdw = bitsdojo_window_configure(BDW_CUSTOM_FRAME | BDW_HIDE_ON_STARTUP);

// Force high performance GPU on Windows
extern "C"
{
  __declspec(dllexport) DWORD NvOptimusEnablement = 0x00000001;
  __declspec(dllexport) int AmdPowerXpressRequestHighPerformance = 1;
}

#include "resource.h"

std::wstring GetLocalizedAppName()
{
  LANGID langId = GetUserDefaultUILanguage();
  int resourceId = IDS_APP_TITLE_EN; // Default to English

  if (PRIMARYLANGID(langId) == LANG_CHINESE)
  {
    resourceId = IDS_APP_TITLE_ZH;
  }

  wchar_t appName[256];
  LoadString(GetModuleHandle(NULL), resourceId, appName, 256);
  return std::wstring(appName);
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command)
{
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent())
  {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // Flutter 3.50.x Windows multi-engine Impeller/ANGLE can race in the shared
  // StateManager11 and crash (flutter/flutter#197347). Use Skia until the
  // upstream fix ships in a stable Flutter release.
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  // TODO: Remove this.
  // This forces Flutter to use a separate thread for Dart.
  // This mode will be removed in a future version of Flutter.
  project.set_ui_thread_policy(flutter::UIThreadPolicy::RunOnSeparateThread);

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"ToDoTimeSquare", origin, size))
  {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0))
  {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
