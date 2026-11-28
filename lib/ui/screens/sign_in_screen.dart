import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'dart:io' show Platform;

import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AuthService a) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(authServiceProvider));
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = SystemCopy.authErrorMessage(e.code));
    } catch (e) {
      debugPrint('sign-in failed: $e');
      if (mounted) setState(() => _error = SystemCopy.authErrorMessage(null));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AriseSpace.xl),
          children: [
            Text(
              'ARISE',
              textAlign: TextAlign.center,
              style: t.headlineMedium?.copyWith(
                fontSize: 40,
                letterSpacing: 10,
                shadows: const [
                  Shadow(color: AriseColors.accent, blurRadius: 24),
                ],
              ),
            ),
            // Leave the portal art visible above the form.
            SizedBox(height: h * 0.28),
            DecoratedBox(
              // Solid backing so fields stay readable over bright art.
              decoration: BoxDecoration(
                color: const Color(0xE6070C18),
                borderRadius: BorderRadius.circular(AriseRadius.sharp),
              ),
              child: SystemPanel(
                title: '[PLAYER AUTHENTICATION]',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (Platform.isIOS) ...[
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run((a) => a.signInWithApple()),
                        child: const Text('Sign in with Apple'),
                      ),
                      const SizedBox(height: AriseSpace.lg),
                    ],
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password'),
                    ),
                    const SizedBox(height: AriseSpace.lg),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              (a) => a.signInWithEmail(
                                _email.text.trim(),
                                _password.text,
                              ),
                            ),
                      child: const Text('Sign in with email'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              (a) => a.signInWithEmail(
                                _email.text.trim(),
                                _password.text,
                                create: true,
                              ),
                            ),
                      child: const Text('Create account'),
                    ),
                    if (_error != null)
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: t.bodyMedium?.copyWith(
                          color: AriseColors.danger,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
