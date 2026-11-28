import 'package:arise/app.dart';
import 'package:arise/data/firestore_repository.dart';
import 'package:arise/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
  } on UnsupportedError catch (e) {
    runApp(SetupRequiredApp(message: e.message ?? '$e'));
    return;
  }
  FirestoreRepository.configure();
  runApp(const ProviderScope(child: AriseApp()));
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
              child: Text('Setup required\n\n$message',
                  textAlign: TextAlign.center),
            ),
          ),
        ),
      );
}
