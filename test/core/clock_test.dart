import 'package:arise/core/clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('FixedClock returns its fixed time', () {
    expect(
      FixedClock(DateTime(2026, 1, 1, 20)).now(),
      DateTime(2026, 1, 1, 20),
    );
  });
}
