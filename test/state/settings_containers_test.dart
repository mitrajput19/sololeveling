import 'package:arise/domain/wellness.dart';
import 'package:arise/state/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('successive updates to different containers both persist', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final n = c.read(waterContainersProvider.notifier);
    await c.read(waterContainersProvider.future);
    // Fired without awaiting, as two quick row saves would.
    final a = n.updateContainer(0, const WaterContainer('Big', 900));
    final b = n.updateContainer(1, const WaterContainer('Cup', 250));
    await Future.wait([a, b]);
    expect(c.read(waterContainersProvider).value, const [
      WaterContainer('Big', 900),
      WaterContainer('Cup', 250),
    ]);
    final c2 = ProviderContainer();
    addTearDown(c2.dispose);
    expect(await c2.read(waterContainersProvider.future), const [
      WaterContainer('Big', 900),
      WaterContainer('Cup', 250),
    ]);
  });
}
