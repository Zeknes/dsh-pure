import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/artifacts.dart';
import '../../state/chat_state.dart';
import '../../state/sessions_state.dart';
import 'share_panel.dart';

/// An external agent's conversation: 「分享」 inside it shares it, never the
/// DSH chat behind it. Read when 分享 is tapped, so it does not rebuild rows.
class AgentShareScope extends InheritedWidget {
  const AgentShareScope({
    super.key,
    required this.title,
    required this.items,
    required this.turns,
    this.model,
    required super.child,
  });

  final String title;
  final List<ChatItem> items;
  final List<TurnTrace> turns;
  final String? model;

  static AgentShareScope? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<AgentShareScope>();

  @override
  bool updateShouldNotify(AgentShareScope oldWidget) => false;
}

Future<void> shareReply(BuildContext context, AssistantChatItem reply) async {
  if (AgentShareScope.maybeOf(context) case final agent?) {
    final chat = ChatState(items: agent.items, turns: agent.turns, title: agent.title, loading: false);
    return showSharePanel(context, ConversationSubject.agent(chat, model: agent.model, reply: reply));
  }
  final sessionId = ProviderScope.containerOf(context, listen: false).read(currentSessionProvider);
  if (sessionId == null) return;
  return showSharePanel(context, ConversationSubject(sessionId: sessionId, reply: reply));
}

/// 「分享」 on a conversation (the drawer): the panel at 「整段对话」. Works for
/// a conversation that is not open yet: the panel waits for it.
Future<void> shareConversation(BuildContext context, String sessionId) =>
    showSharePanel(context, ConversationSubject(sessionId: sessionId), scope: ShareScope.whole);

Future<void> shareArtifact(BuildContext context, {required String sessionId, required Artifact artifact}) =>
    showSharePanel(
      context,
      ArtifactSubject(
        sessionId: sessionId,
        artifact: artifact,
        container: ProviderScope.containerOf(context, listen: false),
      ),
    );
