import 'package:arise/domain/wellness.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/settings.dart';
import 'package:arise/ui/screens/settings_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('invalid ml reverts only ml; edited name is kept', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authServiceProvider.overrideWithValue(_FakeAuth())],
        child: MaterialApp(
          theme: ariseTheme(useGoogleFonts: false),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('container0'));
    final fields = find.descendant(of: row, matching: find.byType(TextField));
    await tester.ensureVisible(row);
    await tester.enterText(fields.at(0), 'Flask');
    await tester.enterText(fields.at(1), '99999');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields.at(0)).controller!.text, 'Flask');
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, '750');
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
    expect(
      c.read(waterContainersProvider).value!.first,
      const WaterContainer('Flask', 750),
    );
  });
}

class _FakeAuth implements AuthService {
  @override
  Stream<String?> uidChanges() => Stream.value('u1');
  @override
  Future<void> signInWithApple() async {}
  @override
  Future<void> signInWithEmail(
    String e,
    String p, {
    bool create = false,
  }) async {}
  @override
  Future<void> signOut() async {}
}
