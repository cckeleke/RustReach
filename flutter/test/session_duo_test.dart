import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/utils/session_duo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const view = kOptionToggleViewOnly;
  const cursor = kOptionToggleShowMyCursor;
  late SessionDuo duo;
  late Set<String> flags;
  late List<String> changes;
  setUp(() {
    duo = SessionDuo();
    flags = {};
    changes = [];
  });

  Future<bool> switchMode(bool on, {bool keyboard = true, String? fail}) =>
      duo.setEnabled(on,
          read: flags.contains,
          canControl: () => keyboard,
          toggle: (key) async {
            changes.add(key);
            if (key == fail) return;
            if (!flags.add(key)) flags.remove(key);
          });

  test('view-only precedes pointing and is restored last', () async {
    expect(await switchMode(true), isTrue);
    expect(await switchMode(true), isTrue);
    expect(await switchMode(false), isTrue);
    expect(changes, [view, cursor, cursor, view]);
    expect(flags, isEmpty);
  });
  test('preexisting view-only stays on', () async {
    flags.add(view);
    await switchMode(true);
    await switchMode(false);
    expect(changes, [cursor, cursor]);
    expect(flags, {view});
  });
  test('lost permission prevents control restoration', () async {
    await switchMode(true);
    await switchMode(false, keyboard: false);
    expect(flags, {view});
  });
  test('manual change or new session never restores control', () async {
    await switchMode(true);
    duo.reset();
    await switchMode(false);
    expect(flags, {view});
  });
  test('failed view-only cannot start pointing', () async {
    expect(await switchMode(true, fail: view), isFalse);
    expect(changes, [view]);
  });
  test('cursor failure keeps view-only', () async {
    expect(await switchMode(true, fail: cursor), isFalse);
    expect(flags, {view});
    expect(await switchMode(true), isTrue);
    expect(await switchMode(false, fail: cursor), isFalse);
    expect(flags, {view, cursor});
  });
  test('rejects overlapping switches', () async {
    final start = switchMode(true);
    expect(await switchMode(false), isFalse);
    expect(await start, isTrue);
    expect(changes, [view, cursor]);
  });
}
