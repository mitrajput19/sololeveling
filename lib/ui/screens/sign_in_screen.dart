import 'package:arise/domain/system_copy.dart';
import 'package:arise/services/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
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
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 48),
            const Text('ARISE', textAlign: TextAlign.center),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: _busy ? null : () => _run((a) => a.signInWithApple()),
              child: const Text('Sign in with Apple'),
            ),
            const SizedBox(height: 32),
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
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      (a) =>
                          a.signInWithEmail(_email.text.trim(), _password.text),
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
            if (_error != null) Text(_error!, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
