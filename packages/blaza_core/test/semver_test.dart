import 'package:blaza_core/blaza_core.dart';
import 'package:test/test.dart';

void main() {
  test('compareSemver', () {
    expect(compareSemver('1.0.0', '1.0.1'), lessThan(0));
    expect(compareSemver('v1.1.0', '1.0.9'), greaterThan(0));
    expect(compareSemver('1.0.0', '1.0.0'), 0);
  });

  test('isRemoteNewer', () {
    expect(isRemoteNewer('1.0.1', '1.0.0'), true);
    expect(isRemoteNewer('1.0.0', '1.0.1'), false);
  });
}
