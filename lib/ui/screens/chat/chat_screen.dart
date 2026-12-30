import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/chat/system_chat.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The conversation with the System, on a page of its own.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.from, this.about});

  /// The page it was opened from.
  final ChatPage from;

  /// The day or exercise that page showed.
  final String? about;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

/// The chat that is open now, somewhere below or on top.
ModalRoute<void>? _openRoute;

/// Opens the chat, or goes back to it when this page was opened from it.
Future<void> openChat(
  BuildContext context,
  ChatPage from, [
  String? about,
]) async {
  final open = _openRoute;
  final nav = Navigator.of(context);
  if (open != null && open.isActive && open.navigator == nav) {
    nav.popUntil((r) => r == open);
    return;
  }
  await openPage(context, ChatScreen(from: from, about: about));
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  ModalRoute<void>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _openRoute = _route = ModalRoute.of(context);
  }

  final _draft = TextEditingController();

  @override
  void dispose() {
    if (_openRoute == _route) _openRoute = null;
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(gameControllerProvider).value;
    return FeaturePage(
      title: SystemCopy.chatPage,
      child: v == null
          ? const Center(child: CircularProgressIndicator())
          : SystemChat(
              view: v,
              draft: _draft,
              page: widget.from,
              about: widget.about,
            ),
    );
  }
}
