import 'dart:ffi';
import 'dart:isolate';

Future<int> authorizeDirectIpFirewall(int port) => Isolate.run(() {
      final authorize = DynamicLibrary.open('librustdesk.dll')
          .lookupFunction<Int32 Function(Uint16), int Function(int)>(
        'rustdesk_authorize_direct_ip_firewall',
      );
      return authorize(port);
    });
