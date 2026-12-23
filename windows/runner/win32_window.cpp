#include "win32_window.h"

#include <algorithm>
#include <vector>

#include <dwmapi.h>
#include <flutter_windows.h>

#include "resource.h"
#include "window_placement.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Work areas of the connected monitors, primary first (UX-3).
std::vector<placement::Box> MonitorWorkAreas() {
  std::vector<placement::Box> works;
  EnumDisplayMonitors(
      nullptr, nullptr,
      [](HMONITOR monitor, HDC, LPRECT, LPARAM data) -> BOOL {
        MONITORINFO info{};
        info.cbSize = sizeof(info);
        if (GetMonitorInfoW(monitor, &info)) {
          auto list = reinterpret_cast<std::vector<placement::Box>*>(data);
          const placement::Box box{info.rcWork.left, info.rcWork.top,
                                   info.rcWork.right, info.rcWork.bottom};
          if (info.dwFlags & MONITORINFOF_PRIMARY) {
            list->insert(list->begin(), box);
          } else {
            list->push_back(box);
          }
        }
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&works));
  return works;
}

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  POINT saved{};
  DWORD position_length = sizeof(saved);
  if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Elmahdi Dev\\Waraqatak",
                   L"WindowPosition", RRF_RT_REG_BINARY, nullptr, &saved,
                   &position_length) == ERROR_SUCCESS &&
      position_length == sizeof(saved)) {
    // Even on a monitor that is gone: placement below moves it back.
    target_point = saved;
  }
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  // Restore logical dimensions on the selected monitor and clamp to its work area.
  Size restored = size;
  DWORD length = sizeof(restored);
  const bool has_saved_size =
      RegGetValueW(HKEY_CURRENT_USER, L"Software\\Elmahdi Dev\\Waraqatak",
                   L"WindowSize", RRF_RT_REG_BINARY, nullptr, &restored,
                   &length) == ERROR_SUCCESS && length == sizeof(restored);
  if (!has_saved_size ||
      restored.width < 640 || restored.height < 360 ||
      restored.width > 16384 || restored.height > 16384) {
    restored = size;
  }
  int width = Scale(restored.width, scale_factor);
  int height = Scale(restored.height, scale_factor);
  // UX-3: place the window on the monitor it overlaps most (or the nearest
  // one when its monitor is gone) and keep it inside that work area.
  {
    const std::vector<placement::Box> works = MonitorWorkAreas();
    const placement::Box wanted{target_point.x, target_point.y,
                                target_point.x + width,
                                target_point.y + height};
    const placement::Box placed = placement::Place(
        wanted, works, Scale(static_cast<int>(placement::kMinWidth), scale_factor),
        Scale(static_cast<int>(placement::kMinHeight), scale_factor));
    const int index = placement::PickWorkArea(placed, works);
    if (index >= 0 &&
        placement::StartMaximized(works[static_cast<size_t>(index)],
                                  scale_factor)) {
      // Small screens (1366x768 at 100-150%) always start maximized.
      start_maximized_ = true;
      force_maximized_ = true;
    }
    target_point.x = static_cast<LONG>(placed.left);
    target_point.y = static_cast<LONG>(placed.top);
    width = static_cast<int>(placed.width());
    height = static_cast<int>(placed.height());
  }

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      target_point.x, target_point.y,
      width, height,
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  DWORD maximized = 0;
  DWORD length = sizeof(maximized);
  if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Elmahdi Dev\\Waraqatak",
                   L"WindowMaximized", RRF_RT_REG_DWORD, nullptr, &maximized,
                   &length) == ERROR_SUCCESS &&
      !force_maximized_) {
    start_maximized_ = maximized == 1;
  }
  return ShowWindow(window_handle_,
                    start_maximized_ ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_DESTROY:
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      // UX-3: the suggested rectangle can be larger than the new monitor's
      // work area (moving to a 150% laptop); keep it inside.
      const placement::Box suggested{newRectSize->left, newRectSize->top,
                                     newRectSize->right, newRectSize->bottom};
      const double scale = HIWORD(wparam) / 96.0;
      const placement::Box placed = placement::Place(
          suggested, MonitorWorkAreas(), Scale(static_cast<int>(placement::kMinWidth), scale),
          Scale(static_cast<int>(placement::kMinHeight), scale));
      SetWindowPos(hwnd, nullptr, static_cast<int>(placed.left),
                   static_cast<int>(placed.top),
                   static_cast<int>(placed.width()),
                   static_cast<int>(placed.height()),
                   SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_DISPLAYCHANGE: {
      // A monitor was removed or its resolution changed: bring a restored
      // window back inside the visible work area.
      RECT rect{};
      if (!IsZoomed(hwnd) && !IsIconic(hwnd) && GetWindowRect(hwnd, &rect)) {
        const double scale = GetDpiForWindow(hwnd) / 96.0;
        const placement::Box current{rect.left, rect.top, rect.right,
                                     rect.bottom};
        const placement::Box placed = placement::Place(
            current, MonitorWorkAreas(), Scale(static_cast<int>(placement::kMinWidth), scale),
            Scale(static_cast<int>(placement::kMinHeight), scale));
        if (placed.left != current.left || placed.top != current.top ||
            placed.right != current.right ||
            placed.bottom != current.bottom) {
          SetWindowPos(hwnd, nullptr, static_cast<int>(placed.left),
                       static_cast<int>(placed.top),
                       static_cast<int>(placed.width()),
                       static_cast<int>(placed.height()),
                       SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
      break;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}
