import 'dart:ffi';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

// Null means the service is absent. A failed query must never look like "off".
(bool, bool)? readStartup(String name) => using((arena) {
      GetLastError(); // Resolve the lazy FFI binding before the first failure.
      final manager = OpenSCManager(nullptr, nullptr, SC_MANAGER_CONNECT);
      if (manager == 0) throw GetLastError();
      try {
        const queryConfig = 0x0001;
        final service = OpenService(
            manager,
            name.toNativeUtf16(allocator: arena),
            queryConfig | SERVICE_QUERY_STATUS);
        if (service == 0) {
          final error = GetLastError();
          if (error == 1060) return null;
          throw error;
        }
        try {
          final config = arena<Uint8>(8192).cast<QUERY_SERVICE_CONFIG>();
          final status = arena<SERVICE_STATUS>();
          if (QueryServiceConfig(service, config, 8192, arena<Uint32>()) == 0 ||
              QueryServiceStatus(service, status) == 0) throw GetLastError();
          return (
            config.ref.dwStartType == SERVICE_START_TYPE.SERVICE_AUTO_START,
            status.ref.dwCurrentState ==
                SERVICE_STATUS_CURRENT_STATE.SERVICE_RUNNING
          );
        } finally {
          CloseServiceHandle(service);
        }
      } finally {
        CloseServiceHandle(manager);
      }
    });

// Only update the existing service's start type. No shell, stop or restart.
Future<void> writeStartup(String name, bool automatic) => Isolate.run(() {
      if (!RegExp(r'^[a-zA-Z0-9_. -]+$').hasMatch(name)) throw 87;
      using((arena) {
        final dir = arena<Uint16>(32768).cast<Utf16>();
        final length = GetSystemDirectory(dir, 32768);
        if (length == 0 || length >= 32768) throw 3;
        final info = arena<SHELLEXECUTEINFO>();
        info.ref
          ..cbSize = sizeOf<SHELLEXECUTEINFO>()
          ..fMask = 0x40 | 0x100 // NOCLOSEPROCESS | NOASYNC
          ..lpVerb = 'runas'.toNativeUtf16(allocator: arena)
          ..lpFile =
              '${dir.toDartString()}\\sc.exe'.toNativeUtf16(allocator: arena)
          ..lpDirectory = dir
          ..lpParameters =
              'config "$name" start= ${automatic ? "auto" : "demand"}'
                  .toNativeUtf16(allocator: arena)
          ..nShow = 0;
        GetLastError();
        if (ShellExecuteEx(info) == 0) throw GetLastError();
        final process = info.ref.hProcess;
        if (process == 0) throw 6;
        try {
          if (WaitForSingleObject(process, 30000) != WAIT_EVENT.WAIT_OBJECT_0)
            throw 1460;
          final exitCode = arena<Uint32>();
          if (GetExitCodeProcess(process, exitCode) == 0) throw GetLastError();
          if (exitCode.value != 0) throw exitCode.value;
        } finally {
          CloseHandle(process);
        }
      });
    });
