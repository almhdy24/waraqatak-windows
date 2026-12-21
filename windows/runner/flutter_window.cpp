#include "flutter_window.h"

#include <optional>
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
    case WM_EXITSIZEMOVE: {
      RECT rect{};
      const int dpi = static_cast<int>(GetDpiForWindow(hwnd));
      if (dpi && !IsZoomed(hwnd) && !IsIconic(hwnd) && GetWindowRect(hwnd, &rect)) {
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
      info->ptMinTrackSize = {MulDiv(960, dpi, 96), MulDiv(640, dpi, 96)};
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
