import 'package:arise/app.dart';
import 'package:arise/data/firestore_repository.dart';
import 'package:arise/firebase_options.dart';
import 'package:arise/services/notification_service.dart';
import 'package:arise/services/system_brain.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/state/settings.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on UnsupportedError catch (e) {
    runApp(SetupRequiredApp(message: e.message ?? '$e'));
    return;
  }
  FirestoreRepository.configure();
  final notifications = NotificationService(
    awakeningEnabled: await loadAwakeningEnabled(),
  );
  try {
    await notifications.init();
  } catch (_) {
    // Notifications are best-effort; the app works without them.
  }
  runApp(
    ProviderScope(
      overrides: [
        notificationServiceProvider.overrideWithValue(notifications),
        systemBrainProvider.overrideWithValue(GeminiSystemBrain()),
      ],
      child: const AriseApp(),
    ),
  );
}

class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Setup required\n\n$message',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );
}
