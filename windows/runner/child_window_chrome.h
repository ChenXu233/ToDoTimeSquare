#ifndef RUNNER_CHILD_WINDOW_CHROME_H_
#define RUNNER_CHILD_WINDOW_CHROME_H_

#include <windows.h>

#include <flutter/binary_messenger.h>

namespace tts {

// Registers the |todotimesquare/window_native| handlers for one child engine's
// top-level window. Invoked from DesktopMultiWindowSetWindowCreatedCallback on
// the thread that owns the HWND and services the engine's platform channel.
void RegisterChildWindowNativeChannel(flutter::BinaryMessenger* messenger,
                                      HWND root_hwnd,
                                      HWND view_hwnd);

}  // namespace tts

#endif  // RUNNER_CHILD_WINDOW_CHROME_H_
