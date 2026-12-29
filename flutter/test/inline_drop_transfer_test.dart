import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/inline_drop_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  JobProgress job(String name,
          [JobState state = JobState.done, String err = '']) =>
      JobProgress()
        ..jobName = 'C:\\source\\$name'
        ..state = state
        ..err = err;

  test('waits for the entire batch before targeting a window', () {
    expect(completedDropNames([job('one'), job('two', JobState.inProgress)], 2),
        isNull);
    expect(completedDropNames([job('one'), job('文 件.txt')], 2),
        ['one', '文 件.txt']);
  });

  test('skipped existing desktop files are never repositioned', () {
    final skipped = job('old', JobState.done, 'skipped');
    expect(completedDropNames([skipped, job('new')], 2), ['new']);
    expect(completedDropNames([skipped], 1), isEmpty);
  });

  test('cancel or failure does not dispatch to the target app', () {
    for (final bad in [
      job('b', JobState.done, 'cancel'),
      job('b', JobState.error),
      job('b', JobState.done, 'write failed')
    ]) {
      expect(() => completedDropNames([job('a'), bad], 2),
          throwsA(isA<DropFailure>()));
    }
  });

  test('rejects incomplete task creation', () {
    expect(
        () => completedDropNames([job('a')], 2), throwsA(isA<DropFailure>()));
  });
}
