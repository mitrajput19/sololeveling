import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract class AuthService {
  Stream<String?> uidChanges();
  Future<void> signInWithApple();
  Future<void> signInWithEmail(
    String email,
    String password, {
    bool create = false,
  });
  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;
  final FirebaseAuth _auth;

  /// Email, display name, or a generic Apple label; null when signed out.
  String? get accountLabel {
    final u = _auth.currentUser;
    if (u == null) return null;
    return u.email ?? u.displayName ?? 'Apple ID';
  }

  @override
  Stream<String?> uidChanges() => _auth.authStateChanges().map((u) => u?.uid);

  @override
  Future<void> signInWithApple() =>
      _auth.signInWithProvider(AppleAuthProvider());

  @override
  Future<void> signInWithEmail(
    String email,
    String password, {
    bool create = false,
  }) async {
    if (create) {
      await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } else {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}

abstract class ConnectivityProbe {
  Future<bool> isOnline();
}

class DnsConnectivityProbe implements ConnectivityProbe {
  const DnsConnectivityProbe();

  @override
  Future<bool> isOnline() async {
    try {
      final r = await InternetAddress.lookup(
        'firebase.google.com',
      ).timeout(const Duration(seconds: 3));
      return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}

final authServiceProvider = Provider<AuthService>(
  (ref) => FirebaseAuthService(),
);

/// Optional account label for Settings; null for test fakes.
final accountLabelProvider = Provider<String?>((ref) {
  ref.watch(authUidProvider);
  final a = ref.watch(authServiceProvider);
  return a is FirebaseAuthService ? a.accountLabel : null;
});

final connectivityProvider = Provider<ConnectivityProbe>(
  (ref) => const DnsConnectivityProbe(),
);

final authUidProvider = StreamProvider<String?>(
  (ref) => ref.watch(authServiceProvider).uidChanges(),
);

/// Re-probe by invalidating this provider.
final isOnlineProvider = FutureProvider<bool>(
  (ref) => ref.watch(connectivityProvider).isOnline(),
);
