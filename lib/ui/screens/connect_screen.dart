import 'package:arise/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ConnectScreen extends ConsumerWidget {
  const ConnectScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Connect to awaken the System'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => ref.invalidate(isOnlineProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
