#include "flutter_window.h"

#include <commctrl.h>
#include <flutter/standard_method_codec.h>
#include <imm.h>

#include <cstring>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr UINT_PTR kImeReconversionSubclassId = 0x53545052;  // 'STPR'
constexpr size_t kMaxReconvertCodeUnits = 256;

std::wstring Utf8ToUtf16(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) {
    return std::wstring();
  }
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      out.data(), needed);
  return out;
}

DWORD RequiredReconvertBytes(size_t str_len) {
  return static_cast<DWORD>(sizeof(RECONVERTSTRING) +
                            (str_len + 1) * sizeof(wchar_t));
}

DWORD FillReconvertBuffer(RECONVERTSTRING* rs, DWORD capacity,
                          const std::wstring& context, size_t sel_start,
                          size_t sel_end) {
  const DWORD required = RequiredReconvertBytes(context.size());
  if (rs == nullptr) {
    return required;
  }
  if (capacity < required) {
    return 0;
  }
  const DWORD str_len = static_cast<DWORD>(context.size());
  const DWORD sel_len = static_cast<DWORD>(sel_end - sel_start);
  const DWORD sel_byte_offset =
      static_cast<DWORD>(sel_start * sizeof(wchar_t));

  rs->dwSize = required;
  rs->dwVersion = 0;
  rs->dwStrLen = str_len;
  rs->dwStrOffset = sizeof(RECONVERTSTRING);
  rs->dwCompStrLen = sel_len;
  rs->dwCompStrOffset = sel_byte_offset;
  rs->dwTargetStrLen = sel_len;
  rs->dwTargetStrOffset = sel_byte_offset;

  auto* dst = reinterpret_cast<wchar_t*>(reinterpret_cast<BYTE*>(rs) +
                                         sizeof(RECONVERTSTRING));
  if (!context.empty()) {
    std::memcpy(dst, context.data(), context.size() * sizeof(wchar_t));
  }
  dst[context.size()] = L'\0';
  return required;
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
  flutter_view_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(flutter_view_hwnd_);
  if (flutter_view_hwnd_ != nullptr) {
    SetWindowSubclass(flutter_view_hwnd_, ImeReconversionSubclassProc,
                      kImeReconversionSubclassId,
                      reinterpret_cast<DWORD_PTR>(this));
  }
  RegisterImeReconversionChannel();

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
  ime_reconversion_channel_.reset();
  has_reconvert_context_ = false;
  reconvert_context_.clear();
  if (flutter_view_hwnd_ != nullptr) {
    RemoveWindowSubclass(flutter_view_hwnd_, ImeReconversionSubclassProc,
                         kImeReconversionSubclassId);
    flutter_view_hwnd_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::RegisterImeReconversionChannel() {
  if (!flutter_controller_ || !flutter_controller_->engine()) {
    return;
  }
  ime_reconversion_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "sousakutsukue/ime_reconversion",
          &flutter::StandardMethodCodec::GetInstance());
  ime_reconversion_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& method = call.method_name();
        if (method == "setContext") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            has_reconvert_context_ = false;
            reconvert_context_.clear();
            result->Success();
            return;
          }
          auto text_it = args->find(flutter::EncodableValue("text"));
          auto start_it = args->find(flutter::EncodableValue("selectionStart"));
          auto end_it = args->find(flutter::EncodableValue("selectionEnd"));
          if (text_it == args->end() || start_it == args->end() ||
              end_it == args->end()) {
            has_reconvert_context_ = false;
            reconvert_context_.clear();
            result->Success();
            return;
          }
          const auto* utf8 = std::get_if<std::string>(&text_it->second);
          const auto* start_i32 = std::get_if<int32_t>(&start_it->second);
          const auto* end_i32 = std::get_if<int32_t>(&end_it->second);
          if (utf8 == nullptr || start_i32 == nullptr || end_i32 == nullptr) {
            has_reconvert_context_ = false;
            reconvert_context_.clear();
            result->Success();
            return;
          }
          std::wstring wide = Utf8ToUtf16(*utf8);
          if (*start_i32 < 0 || *end_i32 <= *start_i32 ||
              static_cast<size_t>(*end_i32) > wide.size() ||
              static_cast<size_t>(*end_i32 - *start_i32) >
                  kMaxReconvertCodeUnits) {
            has_reconvert_context_ = false;
            reconvert_context_.clear();
            result->Success();
            return;
          }
          reconvert_context_ = std::move(wide);
          reconvert_sel_start_ = static_cast<size_t>(*start_i32);
          reconvert_sel_end_ = static_cast<size_t>(*end_i32);
          has_reconvert_context_ = true;
          result->Success();
        } else if (method == "clearContext") {
          has_reconvert_context_ = false;
          reconvert_context_.clear();
          reconvert_sel_start_ = 0;
          reconvert_sel_end_ = 0;
          result->Success();
        } else if (method == "triggerReconversion") {
          const bool ok = TriggerImeReconversion();
          result->Success(flutter::EncodableValue(ok));
        } else {
          result->NotImplemented();
        }
      });
}

LRESULT FlutterWindow::HandleImeRequest(WPARAM wparam,
                                        LPARAM lparam) noexcept {
  if (!has_reconvert_context_ || reconvert_context_.empty() ||
      reconvert_sel_end_ <= reconvert_sel_start_) {
    return 0;
  }
  switch (wparam) {
    case IMR_RECONVERTSTRING:
    case IMR_DOCUMENTFEED: {
      auto* rs = reinterpret_cast<RECONVERTSTRING*>(lparam);
      const DWORD capacity = rs != nullptr ? rs->dwSize : 0;
      return static_cast<LRESULT>(FillReconvertBuffer(
          rs, capacity, reconvert_context_, reconvert_sel_start_,
          reconvert_sel_end_));
    }
    case IMR_CONFIRMRECONVERTSTRING: {
      if (lparam == 0) {
        return FALSE;
      }
      const auto* rs = reinterpret_cast<const RECONVERTSTRING*>(lparam);
      const DWORD expected_offset =
          static_cast<DWORD>(reconvert_sel_start_ * sizeof(wchar_t));
      const DWORD expected_len =
          static_cast<DWORD>(reconvert_sel_end_ - reconvert_sel_start_);
      return (rs->dwCompStrOffset == expected_offset &&
              rs->dwCompStrLen == expected_len)
                 ? TRUE
                 : FALSE;
    }
    default:
      return 0;
  }
}

bool FlutterWindow::TriggerImeReconversion() noexcept {
  if (!has_reconvert_context_ || reconvert_context_.empty() ||
      reconvert_sel_end_ <= reconvert_sel_start_ ||
      flutter_view_hwnd_ == nullptr) {
    return false;
  }
  HIMC himc = ImmGetContext(flutter_view_hwnd_);
  if (himc == nullptr) {
    return false;
  }
  const DWORD required = RequiredReconvertBytes(reconvert_context_.size());
  std::vector<BYTE> buffer(required, 0);
  auto* rs = reinterpret_cast<RECONVERTSTRING*>(buffer.data());
  FillReconvertBuffer(rs, required, reconvert_context_, reconvert_sel_start_,
                      reconvert_sel_end_);

  // Allow the active IME to inspect the reconversion range, then lock the
  // range strictly to the author's exact selection before initiating.
  ImmSetCompositionStringW(himc, SCS_QUERYRECONVERTSTRING, rs, required,
                           nullptr, 0);
  FillReconvertBuffer(rs, required, reconvert_context_, reconvert_sel_start_,
                      reconvert_sel_end_);
  const BOOL ok = ImmSetCompositionStringW(himc, SCS_SETRECONVERTSTRING, rs,
                                           required, nullptr, 0);
  ImmReleaseContext(flutter_view_hwnd_, himc);
  return ok != FALSE;
}

LRESULT CALLBACK FlutterWindow::ImeReconversionSubclassProc(
    HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam, UINT_PTR uIdSubclass,
    DWORD_PTR dwRefData) noexcept {
  if (message == WM_IME_REQUEST && dwRefData != 0) {
    auto* self = reinterpret_cast<FlutterWindow*>(dwRefData);
    if (wparam == IMR_RECONVERTSTRING || wparam == IMR_CONFIRMRECONVERTSTRING ||
        wparam == IMR_DOCUMENTFEED) {
      const LRESULT handled = self->HandleImeRequest(wparam, lparam);
      if (handled != 0 || wparam == IMR_CONFIRMRECONVERTSTRING) {
        return handled;
      }
    }
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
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
