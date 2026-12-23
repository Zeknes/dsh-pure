// Reply sharing from the current DSH session and from an external agent.

import 'dart:io';

import 'package:dsh_app/share_code/conversation_share.dart';
import 'package:dsh_app/state/artifacts.dart' show FilesChannel;
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/common/segmented_pill.dart';
import 'package:dsh_app/ui/export/conversation_out.dart';
import 'package:dsh_app/ui/share/share_entry.dart';
import 'package:dsh_app/ui/share/share_panel.dart';
import 'package:dsh_app/ui/share/share_panel_pages.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../chat/support/harness.dart';
import 'support.dart';

class _Out extends ConversationOut {
  _Out(Directory dir) : super(files: const FilesChannel(), cacheRoot: () async => dir);

  final shared = <(File, ConversationFormat)>[];
  final texts = <String>[];

  @override
  Future<void> shareFile(File file, ConversationFormat format) async => shared.add((file, format));

  @override
  Future<void> shareText(String text) async => texts.add(text);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 16));
    if (i > 4 && find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
  await tester.pumpAndSettle();
}

Future<void> _key(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byType(SharePanel), matching: find.byTooltip('返回')));
  await tester.pumpAndSettle();
}

/// From the panel's first page: every way out opens, and back.
Future<void> _everyWayOut(WidgetTester tester, _Out out) async {
  expect(find.byKey(const ValueKey('share-to-link')), findsNothing);
  expect(find.byKey(const ValueKey('share-to-image')), findsNothing);
  await _key(tester, 'share-to-file');
  expect(find.byType(ShareFilePage), findsOneWidget);
  await _key(tester, 'share-file-send');
  expect(out.shared, isNotEmpty);
  await _back(tester);
  await _key(tester, 'share-to-text');
  expect(out.texts, isNotEmpty);
  expect(find.byType(SharePanelHome), findsOneWidget);
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('share-entries'));
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('external agent shares its reply and whole snapshot, not the DSH chat behind it', (tester) async {
    final out = _Out(dir);
    final harness = ChatHarness(session: 's1', states: {'s1': shareChatState()});
    final time = DateTime.utc(2026, 12, 1);
    final reply = AssistantChatItem(id: 'a4', seq: 4, time: time, text: '已核对变更', reasoning: '');
    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(
        AgentShareScope(
          title: '外部会话',
          model: 'agent-model',
          items: [
            UserChatItem(seq: 1, time: time, text: '读取文件', images: const [], files: const []),
            AssistantChatItem(id: 'a2', seq: 2, time: time, text: '文件已读', reasoning: ''),
            UserChatItem(seq: 3, time: time, text: '核对变更', images: const [], files: const []),
            reply,
          ],
          turns: const [],
          child: Builder(
            builder: (context) => GestureDetector(onTap: () => shareReply(context, reply), child: const Text('分享')),
          ),
        ),
        overrides: [...harness.overrides, conversationOutProvider.overrideWithValue(out)],
      ),
    );
    await tester.tap(find.text('分享'));
    await tester.pumpAndSettle();
    await _key(tester, 'share-to-text');
    expect(out.texts.single, reply.text);

    Future<ConversationShare> export() async {
      await _key(tester, 'share-to-file');
      await _key(tester, 'share-file-send');
      final share = decodeConversationFile(out.shared.last.$1.readAsStringSync()).share;
      expect(share.title, '外部会话');
      expect(share.model, 'agent-model');
      expect(share.app, startsWith('DSH Pure '));
      return share;
    }

    final single = await export();
    expect(single.entries.whereType<UserEntry>().map((e) => e.text), ['核对变更']);
    expect(single.entries.whereType<ReplyEntry>().map((e) => e.text), ['已核对变更']);
    await _back(tester);
    await tester.tap(find.text('整段对话'));
    await tester.pumpAndSettle();
    final whole = await export();
    expect(whole.entries.whereType<UserEntry>().map((e) => e.text), ['读取文件', '核对变更']);
    expect(whole.entries.whereType<ReplyEntry>().map((e) => e.text), ['文件已读', '已核对变更']);
  });

  testWidgets('the key under a reply: beside 复制, the same size; the panel at this reply', (tester) async {
    final out = _Out(dir);
    final state = shareChatState();
    final harness = ChatHarness(session: 's1', states: {'s1': state});
    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(const ChatScreen(), overrides: [...harness.overrides, conversationOutProvider.overrideWithValue(out)]),
    );
    await pumpFrames(tester);

    final share = find.byKey(const ValueKey('reply-share')).last;
    final copy = find.byTooltip('复制').last;
    final shareBox = tester.getRect(share);
    final copyBox = tester.getRect(copy);
    expect(shareBox.size, copyBox.size, reason: 'the row\'s 36 keys');
    expect(shareBox.top, copyBox.top);
    expect(shareBox.left, moreOrLessEquals(copyBox.right), reason: 'keys sit box to box, as the row does');
    expect(tester.getSize(find.descendant(of: share, matching: find.byType(Icon))), const Size.square(20));
    expect(find.byTooltip('分享'), findsWidgets);
    expect(find.byTooltip('好的回答'), findsNothing);

    await tester.tap(share);
    await pumpFrames(tester);
    expect(find.byType(SharePanel), findsOneWidget);
    final scope = tester.widget<SegmentedPill<ShareScope>>(find.byType(SegmentedPill<ShareScope>));
    expect(scope.selected, ShareScope.reply);
    await _everyWayOut(tester, out);
  });
}
