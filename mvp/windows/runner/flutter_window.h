#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  static LRESULT CALLBACK ImeReconversionSubclassProc(
      HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam,
      UINT_PTR uIdSubclass, DWORD_PTR dwRefData) noexcept;

  void RegisterImeReconversionChannel();
  LRESULT HandleImeRequest(WPARAM wparam, LPARAM lparam) noexcept;
  bool TriggerImeReconversion() noexcept;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Child HWND of the Flutter view subclassed for WM_IME_REQUEST handling.
  HWND flutter_view_hwnd_ = nullptr;

  // MethodChannel bridging the active selection for native IME reconversion.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      ime_reconversion_channel_;

  bool has_reconvert_context_ = false;
  std::wstring reconvert_context_;
  size_t reconvert_sel_start_ = 0;
  size_t reconvert_sel_end_ = 0;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
