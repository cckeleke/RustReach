import 'package:flutter_hbb/desktop/widgets/stage1_peer_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recognizes literal IP endpoints without mistaking IDs for addresses', () {
    for (final address in [
      '192.0.2.12:21118',
      '192.0.2.12',
      '2001:db8::12',
      '[2001:db8::12]:21118',
    ]) {
      expect(isStage1DirectIp(address), isTrue, reason: address);
    }
    for (final id in [
      '123456789',
      '123456789@server.example',
      'host.example:21118',
      '192.0.2.999:21118',
      '[2001:db8:::12]:21118',
    ]) {
      expect(isStage1DirectIp(id), isFalse, reason: id);
    }
  });
}
