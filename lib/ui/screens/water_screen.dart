import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/wellness_cards.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Water drunk today against the target.
class WaterScreen extends ConsumerWidget {
  const WaterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(gameControllerProvider).value;
    return FeaturePage(
      title: SystemCopy.waterPage,
      child: v == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AriseSpace.lg),
              children: [WaterCard(view: v)],
            ),
    );
  }
}
