import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/appeal_card.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Can't train today?": tell the System why, and hear its ruling.
class AppealScreen extends ConsumerWidget {
  const AppealScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    return FeaturePage(
      title: SystemCopy.appealPage,
      child: v == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AriseSpace.lg),
              children: [AppealCard(view: v)],
            ),
    );
  }
}
