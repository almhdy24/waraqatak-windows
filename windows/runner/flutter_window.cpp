#include "flutter_window.h"
#include "window_placement.h"

#include <algorithm>
#include <optional>
#include <shellapi.h>
#include <winhttp.h>
#include "utils.h"
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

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
  flutter::MethodChannel<flutter::EncodableValue> device(
      flutter_controller_->engine()->messenger(), "com.elmahdi.waraqatak/device",
      &flutter::StandardMethodCodec::GetInstance());
  device.SetMethodCallHandler([](const auto& call, auto result) {
    if (call.method_name() == "getDeviceModel") {
      result->Success(flutter::EncodableValue("Windows Desktop"));
    } else if (call.method_name() == "machineGuid") {
      char guid[128] = {};
      DWORD bytes = sizeof(guid);
      if (RegGetValueA(HKEY_LOCAL_MACHINE, "SOFTWARE\\Microsoft\\Cryptography",
                       "MachineGuid", RRF_RT_REG_SZ | RRF_SUBKEY_WOW6464KEY,
                       nullptr, guid, &bytes) == ERROR_SUCCESS && guid[0]) {
        result->Success(flutter::EncodableValue(std::string(guid)));
      } else {
        result->Error("device_unavailable");
      }
    } else {
      result->NotImplemented();
    }
  });
  flutter::MethodChannel<flutter::EncodableValue> proxy(
      flutter_controller_->engine()->messenger(), "com.elmahdi.waraqatak/proxy",
      &flutter::StandardMethodCodec::GetInstance());
  proxy.SetMethodCallHandler([](const auto&, auto result) {
    WINHTTP_CURRENT_USER_IE_PROXY_CONFIG config{};
    flutter::EncodableMap values;
    if (WinHttpGetIEProxyConfigForCurrentUser(&config)) {
      if (config.lpszProxy) {
        values[flutter::EncodableValue("proxy")] =
            flutter::EncodableValue(Utf8FromUtf16(config.lpszProxy));
      }
      if (config.lpszProxyBypass) {
        values[flutter::EncodableValue("bypass")] =
            flutter::EncodableValue(Utf8FromUtf16(config.lpszProxyBypass));
      }
      if (config.lpszProxy) GlobalFree(config.lpszProxy);
      if (config.lpszProxyBypass) GlobalFree(config.lpszProxyBypass);
      if (config.lpszAutoConfigUrl) GlobalFree(config.lpszAutoConfigUrl);
    }
    result->Success(flutter::EncodableValue(values));
  });
  DragAcceptFiles(GetHandle(), TRUE);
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
    case WM_DROPFILES: {
      const auto drop = reinterpret_cast<HDROP>(wparam);
      if (flutter_controller_ && DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0) == 1) {
        const UINT count = DragQueryFileW(drop, 0, nullptr, 0);
        if (count > 0 && count < 32768) {
          std::vector<wchar_t> path(count + 1);
          if (DragQueryFileW(drop, 0, path.data(), count + 1) == count) {
            flutter::MethodChannel<flutter::EncodableValue> channel(
                flutter_controller_->engine()->messenger(),
                "com.elmahdi.waraqatak/drop", &flutter::StandardMethodCodec::GetInstance());
            channel.InvokeMethod("restore", std::make_unique<flutter::EncodableValue>(
                Utf8FromUtf16(path.data())));
          }
        }
      }
      DragFinish(drop);
      return 0;
    }
    case WM_EXITSIZEMOVE: {
      RECT rect{};
      const int dpi = static_cast<int>(GetDpiForWindow(hwnd));
      if (dpi && !IsZoomed(hwnd) && !IsIconic(hwnd) && GetWindowRect(hwnd, &rect)) {
        const POINT position = {rect.left, rect.top};
        RegSetKeyValueW(HKEY_CURRENT_USER, L"Software\\Elmahdi Dev\\Waraqatak",
                        L"WindowPosition", REG_BINARY, &position, sizeof(position));
        const Size size(MulDiv(rect.right - rect.left, 96, dpi),
                        MulDiv(rect.bottom - rect.top, 96, dpi));
        RegSetKeyValueW(HKEY_CURRENT_USER, L"Software\\Elmahdi Dev\\Waraqatak",
                        L"WindowSize", REG_BINARY, &size, sizeof(size));
      }
      break;
    }
    case WM_GETMINMAXINFO: {
      auto info = reinterpret_cast<MINMAXINFO*>(lparam);
      const int dpi = static_cast<int>(GetDpiForWindow(hwnd));
      // UX-3: 900x560 logical, but never larger than the monitor's work
      // area (1366x768 at 150% is only about 911x512 logical).
      const int scale_dpi = dpi > 0 ? dpi : 96;
      int min_w = MulDiv(static_cast<int>(placement::kMinWidth), scale_dpi, 96);
      int min_h =
          MulDiv(static_cast<int>(placement::kMinHeight), scale_dpi, 96);
      MONITORINFO monitor{};
      monitor.cbSize = sizeof(monitor);
      if (GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                          &monitor)) {
        min_w = (std::min)(min_w, static_cast<int>(monitor.rcWork.right -
                                                   monitor.rcWork.left));
        min_h = (std::min)(min_h, static_cast<int>(monitor.rcWork.bottom -
                                                   monitor.rcWork.top));
      }
      info->ptMinTrackSize = {min_w, min_h};
      return 0;
    }
    case WM_SIZE:
      // Remember maximized/restored (not minimized) for the next start.
      // Only once shown: creation sends SIZE_RESTORED for the hidden window.
      if (IsWindowVisible(hwnd) &&
          (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
        const DWORD maximized = wparam == SIZE_MAXIMIZED ? 1 : 0;
        RegSetKeyValueW(HKEY_CURRENT_USER, L"Software\\Elmahdi Dev\\Waraqatak",
                        L"WindowMaximized", REG_DWORD, &maximized,
                        sizeof(maximized));
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
