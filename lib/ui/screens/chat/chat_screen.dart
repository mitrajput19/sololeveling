import 'package:arise/domain/chat.dart';
import 'package:arise/domain/system_copy.dart';
import 'package:arise/state/providers.dart';
import 'package:arise/ui/screens/chat/system_chat.dart';
import 'package:arise/ui/widgets/feature_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The conversation with the System, on a page of its own.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.from});

  /// The page it was opened from.
  final ChatPage from;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _draft = TextEditingController();

  @override
  void dispose() {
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
          : SystemChat(view: v, draft: _draft, page: widget.from),
    );
  }
}
