#pragma once

#include <commctrl.h>
#include <shellapi.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#pragma comment(lib, "comctl32.lib")

namespace {
using DropValue = flutter::EncodableValue;
using DropChannel = flutter::MethodChannel<DropValue>;

LRESULT CALLBACK OnExplorerDrop(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                UINT_PTR id, DWORD_PTR data) {
  auto channel = reinterpret_cast<DropChannel*>(data);
  if (msg == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, OnExplorerDrop, id);
    delete channel;
  } else if (msg == WM_DROPFILES) {
    auto drop = reinterpret_cast<HDROP>(wp);
    POINT p{};
    flutter::EncodableList paths;
    const UINT count = DragQueryFileW(drop, 0xffffffff, nullptr, 0);
    if (DragQueryPoint(drop, &p) && count && count <= 64) {
      for (UINT i = 0; i < count; ++i) {
        wchar_t name[32768];
        UINT n = DragQueryFileW(drop, i, name, 32768);
        if (!n || n >= 32767) break;
        int bytes = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, name,
                                        n, nullptr, 0, nullptr, nullptr);
        if (!bytes) break;
        std::string path(bytes, '\0');
        WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, name, n,
                            &path[0], bytes, nullptr, nullptr);
        paths.emplace_back(path);
      }
    }
    DragFinish(drop);
    if (paths.size() != count) paths.clear();
    channel->InvokeMethod("drop", std::make_unique<DropValue>(
        flutter::EncodableList{DropValue(double(p.x)), DropValue(double(p.y)),
                               DropValue(paths)}));
    return 0;
  }
  return DefSubclassProc(hwnd, msg, wp, lp);
}

void RegisterExplorerDrop(flutter::FlutterViewController* controller) {
  HWND hwnd = controller->view()->GetNativeWindow();
  auto channel = std::make_unique<DropChannel>(
      controller->engine()->messenger(), "rustreach/explorer",
      &flutter::StandardMethodCodec::GetInstance());
  if (!SetWindowSubclass(hwnd, OnExplorerDrop, 1,
                         reinterpret_cast<DWORD_PTR>(channel.get()))) return;
  channel->SetMethodCallHandler([hwnd](const auto& call, auto result) {
    if (call.method_name() == "enable") {
      DragAcceptFiles(hwnd, TRUE);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  channel.release();
}
}
