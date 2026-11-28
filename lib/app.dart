import 'package:arise/data/firestore_repository.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/connect_screen.dart';
import 'package:arise/ui/screens/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AriseApp extends StatelessWidget {
  const AriseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ARISE',
      theme: ThemeData.dark(),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  static const _loading =
      Scaffold(body: Center(child: CircularProgressIndicator()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authUidProvider);
    return uid.when(
      loading: () => _loading,
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (uid) {
        if (uid != null) {
          return ProviderScope(
            key: ValueKey(uid),
            overrides: [
              repositoryProvider.overrideWithValue(FirestoreRepository(uid)),
            ],
            child: const HomeScreen(),
          );
        }
        final online = ref.watch(isOnlineProvider);
        return online.when(
          loading: () => _loading,
          error: (_, _) => const ConnectScreen(),
          data: (ok) => ok ? const SignInScreen() : const ConnectScreen(),
        );
      },
    );
  }
}

/// Placeholder; Task 13 builds the real status screen.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('STATUS')));
}
