// A small snapshot of the loaded conversation. Both the preview and Markdown
// use these same fields; neither needs to open attachments or fetch history.
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/l10n.dart';
import '../../share_code/conversation_redact.dart' show markdownWithoutImages, redactText;
import '../../state/app_notes.dart';
import '../chat/dsh_ui/dsh_ui.dart';
import '../chat/run_info.dart' show formatSpan;

final _recapImage = RegExp(
  r'\[!\[([^\]\n]*)\]\(((?:[^()\n]|\([^()\n]*\))*)\)\]\([^)\n]*\)|!\[([^\]\n]*)\]\(((?:[^()\n]|\([^()\n]*\))*)\)',
);
final _recapFence = RegExp(r'^\s{0,3}(`{3,}|~{3,})(.*)$');

bool _recapCloses(String line, String fence) {
  final close = _recapFence.firstMatch(line);
  return close != null &&
      close.group(1)![0] == fence[0] &&
      close.group(1)!.length >= fence.length &&
      close.group(2)!.trim().isEmpty;
}

bool _isRecapPrompt(ChatItem item) =>
    item is UserChatItem &&
    (item.text.trim().isNotEmpty || item.images.isNotEmpty) &&
    dshUiReplyChip(item.text) == null;

List<ChatItem> _shareableItems(List<ChatItem> items) => [
  for (final item in items)
    if (_isRecapPrompt(item))
      item
    else if (item is AssistantChatItem && !item.streaming && item.text.trim().isNotEmpty)
      item,
];

String _shareQuestionText(UserChatItem item) =>
    redactText(withoutAppNotes(item.text)).replaceAll(RegExp(r'\n\s*\n+'), '\n').trim();

String _shareMarkdown(String markdown) {
  final masked = redactText(dshUiPlainText(markdown));
  final out = <String>[];
  String? fence;
  for (final line in masked.split('\n')) {
    if (fence != null) {
      if (_recapCloses(line, fence)) fence = null;
      out.add(line);
      continue;
    }
    if (_recapFence.firstMatch(line) case final open?) {
      fence = open.group(1);
      out.add(line);
      continue;
    }
    out.add(
      line.replaceAllMapped(_recapImage, (m) {
        final alt = (m.group(1) ?? m.group(3) ?? '').trim();
        return alt.isEmpty ? '' : appL10n.viewShareAltMarker(alt);
      }),
    );
  }
  return out.join('\n').trim();
}

class ShareRecap {
  ShareRecap._(this.title, this.hint, this.facts, this.excerpts);

  final String title;
  final String hint;
  final List<String> facts;
  final List<({String label, String text})> excerpts;

  factory ShareRecap(List<ChatItem> items, {required bool tools, required L10n l10n}) {
    final messages = _shareableItems(items);
    final facts = [l10n.viewShareMessageCount(messages.length)];
    DateTime? start, end;
    for (final item in messages) {
      final time = switch (item) {
        UserChatItem() => item.time,
        AssistantChatItem() => item.time,
        _ => null,
      };
      if (time == null) continue;
      if (start == null || time.isBefore(start)) start = time;
      if (end == null || time.isAfter(end)) end = time;
    }
    if (start != null && end != null && end.isAfter(start)) {
      facts.add('${l10n.viewShareRecapSpan} · ${formatSpan(end.difference(start))}');
    }

    if (tools) {
      var total = 0, commands = 0, writes = 0, failures = 0;
      for (final item in items.whereType<ToolChatItem>()) {
        if (item.status == ToolStatus.streaming) continue;
        total++;
        if (item.name == 'bash' || item.name == 'pwsh') commands++;
        if (item.status == ToolStatus.succeeded && (item.name == 'write' || item.name == 'edit')) writes++;
        if (item.status == ToolStatus.failed) failures++;
      }
      facts.addAll([
        l10n.viewShareToolCount(total),
        if (commands > 0) '${l10n.viewShareRecapCommands} · $commands',
        if (writes > 0) '${l10n.viewShareRecapWrites} · $writes',
        if (failures > 0) '${l10n.viewShareRecapFailures} · $failures',
      ]);
    }

    final prompt = messages.whereType<UserChatItem>().where((m) => m.sourceKind == 'user').firstOrNull;
    final reply = messages.whereType<AssistantChatItem>().lastOrNull;
    final excerpts = <({String label, String text})>[];
    if (prompt != null) {
      final text = _excerpt(markdownWithoutImages(_shareQuestionText(prompt)));
      if (text.isNotEmpty) excerpts.add((label: l10n.viewShareRecapPrompt, text: text));
    }
    if (reply != null) {
      final text = _excerpt(_shareMarkdown(reply.text));
      final label = [l10n.viewShareRecapReply, if (reply.interrupted) l10n.chatInterrupted].join(' · ');
      if (text.isNotEmpty) excerpts.add((label: label, text: text));
    }
    return ShareRecap._(l10n.viewShareRecap, l10n.viewShareRecapHint, facts, excerpts);
  }

  // Redact before shortening, so that a partially clipped key cannot escape.
  static String _excerpt(String text) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final prefix = line.characters.take(320).toString();
    return line.length == prefix.length ? line : '$prefix…';
  }

  // Keep excerpts literal: a message may itself contain links, HTML or Markdown.
  String get markdown => [
    '# $title',
    hint,
    facts.map((fact) => '- $fact').join('\n'),
    for (final entry in excerpts) '## ${entry.label}\n\n    ${entry.text}',
  ].join('\n\n');
}
