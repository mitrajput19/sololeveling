import 'package:arise/app.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/ui/screens/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuth implements AuthService {
  @override
  Stream<String?> uidChanges() => Stream.value(null);
  @override
  Future<void> signInWithApple() async {}
  @override
  Future<void> signInWithEmail(String email, String password,
      {bool create = false}) async {}
  @override
  Future<void> signOut() async {}
}

class FakeProbe implements ConnectivityProbe {
  FakeProbe(this.online);
  bool online;
  int calls = 0;
  @override
  Future<bool> isOnline() async {
    calls++;
    return online;
  }
}

Widget app(FakeProbe probe) => ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(FakeAuth()),
        connectivityProvider.overrideWithValue(probe),
      ],
      child: const AriseApp(useGoogleFonts: false),
    );

void main() {
  testWidgets('offline first launch shows connect screen', (tester) async {
    await tester.pumpWidget(app(FakeProbe(false)));
    await tester.pumpAndSettle();
    expect(find.text('Connect to awaken the System'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
  });

  testWidgets('retry re-probes and moves to sign in when online',
      (tester) async {
    final probe = FakeProbe(false);
    await tester.pumpWidget(app(probe));
    await tester.pumpAndSettle();
    probe.online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(probe.calls, 2);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('online with no user shows sign in screen', (tester) async {
    await tester.pumpWidget(app(FakeProbe(true)));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Sign in with Apple'), findsOneWidget);
  });
}
