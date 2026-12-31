#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter_windows.h>
#include <windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // Taille adaptée à l'écran : les valeurs de Create sont en pixels logiques
  // puis multipliées par le facteur DPI du moniteur.
  HMONITOR moniteur = MonitorFromPoint({10, 10}, MONITOR_DEFAULTTONEAREST);
  MONITORINFO infos{};
  infos.cbSize = sizeof(MONITORINFO);
  GetMonitorInfo(moniteur, &infos);
  const double facteur = FlutterDesktopGetDpiForMonitor(moniteur) / 96.0;
  const int largeurMax =
      static_cast<int>((infos.rcWork.right - infos.rcWork.left) / facteur) - 24;
  const int hauteurMax =
      static_cast<int>((infos.rcWork.bottom - infos.rcWork.top) / facteur) - 24;
  Win32Window::Point origin(12, 12);
  Win32Window::Size size(std::min(1280, largeurMax), std::min(720, hauteurMax));
  if (!window.Create(L"Memora Prime", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
