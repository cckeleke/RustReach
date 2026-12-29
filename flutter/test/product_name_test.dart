import 'package:flutter_hbb/common/product_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('standard display brand is independent of the internal name', () {
    for (final name in ['RustDesk', 'RustReach', 'different-id']) {
      expect(productDisplayName(name, custom: false), 'RustReach');
    }
  });

  test('custom names remain unchanged', () {
    expect(productDisplayName('Team', custom: true), 'Team');
  });
}
