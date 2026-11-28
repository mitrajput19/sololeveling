import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/services/auth_service.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/connect_screen.dart';
import 'package:arise/ui/screens/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AriseApp extends StatelessWidget {
  const AriseApp({super.key, this.useGoogleFonts = true});

  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ARISE',
      theme: ariseTheme(useGoogleFonts: useGoogleFonts),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  static const _loading = Scaffold(
    body: Center(child: CircularProgressIndicator()),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authUidProvider);
    return uid.when(
      loading: () => _loading,
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (uid) {
        if (uid != null) {
          return const HomeScreen();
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
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Once per signed-in session; iOS only prompts the first time.
    Future.microtask(
      () => ref.read(notificationServiceProvider).requestPermission(),
    );
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('STATUS')));
}
