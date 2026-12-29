import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

Future<int> authorizeDirectIpFirewall(int port) => Isolate.run(() {
      final authorize = DynamicLibrary.open('librustdesk.dll')
          .lookupFunction<Int32 Function(Uint16), int Function(int)>(
        'rustdesk_authorize_direct_ip_firewall',
      );
      return authorize(port);
    });

// A local listener cannot prove reachability from another machine.
// Read the owning process without opening a test session or asking for UAC.
Future<String> checkDirectIpListener(int port) async {
  if (!Platform.isWindows || port < 1 || port > 65535) return 'unknown';
  final root = Platform.environment['SystemRoot'];
  if (root == null) return 'unknown';
  const query = r'''
$ErrorActionPreference='Stop'
$env:PSModulePath=Join-Path $PSHOME 'Modules'
Import-Module (Join-Path $env:PSModulePath 'NetTCPIP\NetTCPIP.psd1')
$items=@(Get-NetTCPConnection -State Listen | Where-Object {
  $_.LocalPort -eq [int]$env:RR_CHECK_PORT -and $_.LocalAddress -in @('::','0.0.0.0')
})
if(!$items.Count){'stopped';exit}
$paths=@($items | ForEach-Object {(Get-Process -Id $_.OwningProcess).Path})
if($paths -contains $env:RR_CHECK_EXE){'listening'}
elseif($paths -contains $null -or !$paths.Count){'unknown'}
else{'other'}
''';
  final result = await Process.run(
    '$root\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
    ['-NoProfile', '-NonInteractive', '-Command', query],
    environment: {
      'RR_CHECK_PORT': '$port',
      'RR_CHECK_EXE': Platform.resolvedExecutable
    },
  ).timeout(const Duration(seconds: 12));
  return result.exitCode == 0 ? result.stdout.toString().trim() : 'unknown';
}
