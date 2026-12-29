import 'dart:async';

/// Only one scheduled reconnect may own a session at a time.
class ReconnectWindow {
  Timer? _pending;
  final Stopwatch _elapsed = Stopwatch();
  int _step = 0;
  static const _delays = [1, 2, 4, 5];
  static const limit = Duration(seconds: 30);

  int? nextDelay({Duration? elapsed}) {
    if (!_elapsed.isRunning) _elapsed.start();
    final seconds = _delays[_step];
    if ((elapsed ?? _elapsed.elapsed) + Duration(seconds: seconds) > limit) {
      return null;
    }
    if (_step < _delays.length - 1) _step++;
    return seconds;
  }

  void schedule(int seconds, void Function() retry, {required bool bounded}) {
    cancel();
    _pending = Timer(Duration(seconds: seconds), () {
      _pending = null;
      if (!bounded || _elapsed.elapsed <= limit) retry();
    });
  }

  void cancel() {
    _pending?.cancel();
    _pending = null;
  }

  void reset() {
    cancel();
    _step = 0;
    _elapsed
      ..stop()
      ..reset();
  }
}

// These exact transport errors are normally final during initial connection.
// Retry only inside an already established remote desktop.
bool transientTransportFailure(String text) {
  final reason = text.replaceFirst(RegExp(r': Please try later$'), '');
  if (const {
    'Failed to connect via rendezvous server',
    'Failed to connect to rendezvous server',
    'Failed to connect to relay server',
    'Network is unreachable',
    'Network is down',
    'Connection timed out',
  }.contains(reason)) return true;
  // Direct connections wrap the transport timeout with the original endpoint.
  // Never treat a refused connection or an arbitrary login error as a timeout.
  return RegExp(
    r'^Failed to connect to (?:[0-9.]+|\[[0-9a-fA-F:]+\]):[0-9]+: '
    r'(?:deadline has elapsed|timed out|connection timed out|[^\r\n]*\(os error 10060\))$',
    caseSensitive: false,
  ).hasMatch(reason);
}

bool stopsRemoteRetry(String text) {
  final message = text.toLowerCase();
  return const [
    'denied',
    'reject',
    'declined',
    'not allowed',
    'manually',
    'cancelled',
    'canceled',
    'permission',
    'password',
    'restricted',
    'blocked',
    'expired',
    'unauthorized',
    'closed by the peer',
    'disconnected by'
  ].any(message.contains);
}

class BackgroundHealth {
  int _misses = 0;
  bool get unavailable => _misses >= 3;
  void sample(bool responded) {
    _misses = responded ? 0 : _misses + 1;
  }
}
