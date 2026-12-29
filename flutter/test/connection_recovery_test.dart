import 'package:flutter_hbb/utils/connection_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('background warning requires three misses and clears on recovery', () {
    final status = BackgroundHealth();
    for (final ok in [false, false, true, false, false]) {
      status.sample(ok);
      expect(status.unavailable, isFalse);
    }
    status.sample(false);
    expect(status.unavailable, isTrue);
    status.sample(true);
    expect(status.unavailable, isFalse);
  });

  test('short outages back off with a five second cap and a time budget', () {
    final retry = ReconnectWindow();
    expect(List.generate(5, (_) => retry.nextDelay()), [1, 2, 4, 5, 5]);
    expect(retry.nextDelay(elapsed: const Duration(seconds: 26)), isNull);
    retry.reset();
    expect(retry.nextDelay(), 1);
  });

  testWidgets('manual reconnect, new prompt and close cancel pending retry',
      (tester) async {
    var attempts = 0;
    final retry = ReconnectWindow();
    retry.schedule(1, () => attempts++, bounded: true);
    retry.cancel();
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, 0);
    retry.schedule(1, () => attempts++, bounded: true);
    retry.schedule(2, () => attempts++, bounded: true);
    await tester.pump(const Duration(seconds: 1));
    expect(attempts, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(attempts, 1);
    retry.schedule(1, () => attempts++, bounded: true);
    retry.reset();
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, 1);
  });

  test('direct reconnect accepts timeout but not refused or unknown errors',
      () {
    const prefix = 'Failed to connect to 10.1.2.7:21118: ';
    expect(
        transientTransportFailure(
            '${prefix}deadline has elapsed: Please try later'),
        isTrue);
    expect(transientTransportFailure('${prefix}timed out'), isTrue);
    expect(
        transientTransportFailure(
            '${prefix}connection refused (os error 10061)'),
        isFalse);
    expect(transientTransportFailure('${prefix}unknown'), isFalse);
  });

  test('temporary network errors use exact matches only', () {
    expect(
        transientTransportFailure('Failed to connect to relay server'), isTrue);
    expect(
        transientTransportFailure('Failed to connect to relay server: denied'),
        isFalse);
    expect(transientTransportFailure('Connection not allowed'), isFalse);
  });

  test('explicit refusal, revoked permissions and user disconnect are terminal',
      () {
    for (final reason in [
      'Connection not allowed',
      'Closed manually by the peer',
      'Peer denied',
      'Rejected',
      'Permission revoked',
      'Wrong password',
      'Cancelled'
    ]) {
      expect(stopsRemoteRetry(reason), isTrue, reason: reason);
    }
    for (final reason in [
      'Timeout',
      'Remote desktop is offline',
      'Reset by the peer'
    ]) {
      expect(stopsRemoteRetry(reason), isFalse, reason: reason);
    }
  });
}
