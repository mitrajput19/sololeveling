import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/game_controller.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/services/sound_service.dart';
import 'package:arise/state/appearance.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/chat/chat_screen.dart';
import 'package:arise/ui/screens/events.dart';
import 'package:arise/ui/screens/home_screen.dart';
import 'package:arise/ui/screens/progress_screen.dart';
import 'package:arise/ui/screens/settings_screen.dart';
import 'package:arise/ui/screens/stats_screen.dart';
import 'package:arise/ui/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Signed-in shell: bottom navigation over the four main screens.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _index = 0;
  late final AppLifecycleListener _lifecycle;
  late final BgSceneNotifier _scene;

  @override
  void initState() {
    super.initState();
    // Coming back to the app: roll the day over and re-arm notifications.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref
          .read(gameControllerProvider.notifier)
          .refresh()
          .catchError((Object e) => debugPrint('refresh failed: $e')),
    );
    _scene = ref.read(bgSceneProvider.notifier);
    Future.microtask(() => _scene.set(BgScene.home));
    // The gate opens.
    ref.read(appearanceProvider);
    ref.read(soundServiceProvider).play(Sfx.gate);
    // Once per signed-in session; iOS only prompts the first time.
    Future.microtask(() async {
      try {
        await ref.read(notificationServiceProvider).requestPermission();
      } catch (e) {
        debugPrint('requestPermission failed: $e');
      }
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Back to sign-in: show the portal art again.
    final scene = _scene;
    Future.microtask(() => scene.set(BgScene.portal));
    super.dispose();
  }

  void _setMood(GameView? v) {
    if (v == null) return;
    final p = v.player;
    final mood =
        p.todayStatus == TodayStatus.penaltyZone && !v.today.penaltyCleared
        ? BgMood.penalty
        : (p.rank == Rank.national || p.rank == Rank.monarch)
        ? BgMood.monarch
        : BgMood.system;
    ref.read(bgMoodProvider.notifier).set(mood);
  }

  void _maybePresent(GameView? v) {
    if (v == null || v.pendingEvents.isEmpty) return;
    // Only when the shell is on top; the quest runner presents its own.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) presentEvents(context, ref);
    });
  }

  Widget _ask(ChatPage from) => FloatingActionButton(
    heroTag: null,
    tooltip: SystemCopy.askSystem,
    onPressed: () => openChat(context, from),
    shape: const CircleBorder(),
    elevation: 2,
    backgroundColor: AriseColors.accent,
    foregroundColor: Theme.of(context).colorScheme.onPrimary,
    child: const Icon(Icons.forum_outlined),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<GameView>>(gameControllerProvider, (_, next) {
      _setMood(next.value);
      _maybePresent(next.value);
    });
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          HomeScreen(),
          StatsScreen(),
          ProgressScreen(),
          SettingsScreen(),
        ],
      ),
      floatingActionButton: switch (_index) {
        _ when !ref.watch(systemBrainProvider).enabled => null,
        0 => _ask(ChatPage.home),
        1 => _ask(ChatPage.stats),
        2 => _ask(ChatPage.progress),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          ref
              .read(bgSceneProvider.notifier)
              .set(i == 0 ? BgScene.home : BgScene.portal);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield),
            label: SystemCopy.navHome,
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: SystemCopy.navStats,
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: SystemCopy.navProgress,
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: SystemCopy.navSettings,
          ),
        ],
      ),
    );
  }
}
