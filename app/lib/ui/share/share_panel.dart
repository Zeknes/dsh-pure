// Scope and privacy live above the panel's page stack so they apply to
// both text and files even after returning from the file page.

import 'dart:async';
import 'dart:convert';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../share_code/conversation_export.dart';
import '../../share_code/conversation_html.dart';
import '../../share_code/conversation_redact.dart' show markdownWithoutImages, redactText;
import '../../share_code/conversation_share.dart';
import '../../state/app_info.dart';
import '../../state/artifact_files.dart';
import '../../state/artifacts.dart';
import '../../state/chat_state.dart';
import '../../state/regenerate.dart' show sessionImageBytes;
import '../../state/sessions_state.dart';
import '../chat/dsh_ui/dsh_ui.dart' show dshUiPlainText;
import '../common/app_sheet.dart';
import '../common/sheet_navigator.dart';
import '../export/conversation_markdown.dart' show conversationMarkdown;
import '../export/conversation_out.dart';
import 'share_selection.dart';
import 'share_panel_pages.dart';
import 'share_recap.dart';

/// How much of a conversation goes out.
enum ShareScope {
  /// The reply the panel was opened from, and the question above it.
  reply,

  /// Messages picked one by one (or a stretch at once).
  picked,

  /// All of it.
  whole;

  String get label => switch (this) {
    ShareScope.reply => appL10n.viewShareScopeReply,
    ShareScope.picked => appL10n.viewShareScopePicked,
    ShareScope.whole => appL10n.viewShareWhole,
  };
}

/// What a shared conversation carries besides its messages. Set once, true
/// for every way out. Redaction (keys, personal paths) is not a choice: it
/// always applies.
@immutable
class SharePrivacy {
  const SharePrivacy({this.thinking = true, this.tools = true, this.images = true});

  /// The reasoning behind replies.
  final bool thinking;

  /// Tool calls with their results, todos and goals.
  final bool tools;

  /// Pictures attached to prompts.
  final bool images;

  SharePrivacy copyWith({bool? thinking, bool? tools, bool? images}) =>
      SharePrivacy(thinking: thinking ?? this.thinking, tools: tools ?? this.tools, images: images ?? this.images);

  @override
  bool operator ==(Object other) =>
      other is SharePrivacy && other.thinking == thinking && other.tools == tools && other.images == images;

  @override
  int get hashCode => Object.hash(thinking, tools, images);
}

/// What the panel shares.
@immutable
sealed class ShareSubject {
  const ShareSubject();
}

/// A session on the current host or an external agent's independent snapshot.
final class ConversationSubject extends ShareSubject {
  const ConversationSubject({required String this.sessionId, this.reply}) : snapshot = null, model = null;
  const ConversationSubject.agent(ChatState this.snapshot, {this.model, this.reply}) : sessionId = null;
  final String? sessionId;
  final ChatState? snapshot;
  final String? model;
  final AssistantChatItem? reply;
}

/// A file delivered by the host.
final class ArtifactSubject extends ShareSubject {
  const ArtifactSubject({required this.sessionId, required this.artifact, this.container});

  final String sessionId;
  final Artifact artifact;

  /// The providers of the page it is shared from: they may read the file from elsewhere
  /// than the current conversation's Host.
  final ProviderContainer? container;
}

/// Opens the share panel for [subject], at [scope] (default: the reply when
/// there is one, otherwise the whole conversation).
Future<void> showSharePanel(BuildContext context, ShareSubject subject, {ShareScope? scope}) {
  Feel.tick();
  final container = switch (subject) {
    ArtifactSubject(:final container) => container,
    _ => null,
  };
  return showAppSheet<void>(
    context,
    dismissal: SheetDismissal.drag,
    heightFactor: 0.92,
    builder: (_) {
      final panel = SharePanel(subject: subject, scope: scope);
      return container == null ? panel : UncontrolledProviderScope(container: container, child: panel);
    },
  );
}

/// The panel: its model, then its own page stack starting at the first page.
class SharePanel extends ConsumerStatefulWidget {
  const SharePanel({super.key, required this.subject, this.scope, this.clock, this.loadImage});

  final ShareSubject subject;
  final ShareScope? scope;

  /// Export time (tests).
  final DateTime Function()? clock;

  /// Reads a prompt's picture for export (tests); default: from the engine.
  final ExportImageLoader? loadImage;

  @override
  ConsumerState<SharePanel> createState() => _SharePanelState();
}

class _SharePanelState extends ConsumerState<SharePanel> {
  late final SharePanelModel _model;
  ProviderSubscription<ChatState>? _chat;

  @override
  void initState() {
    super.initState();
    _model = SharePanelModel(
      subject: widget.subject,
      ref: ref,
      scope: widget.scope,
      clock: widget.clock ?? DateTime.now,
      loadImage: widget.loadImage,
    );
    if (widget.subject case ConversationSubject(:final sessionId?)) {
      // Held while the panel is up; history read for a whole conversation
      // arrives through it.
      _chat = ref.listenManual(chatProvider(sessionId), (_, _) => _model.chatChanged());
    }
    _model.start();
  }

  @override
  void dispose() {
    _chat?.close();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SharePanelScope(
    model: _model,
    child: SheetNavigator(root: (_) => const SharePanelHome()),
  );
}

/// The panel's model for the pages under it.
class SharePanelScope extends InheritedNotifier<SharePanelModel> {
  const SharePanelScope({super.key, required SharePanelModel model, required super.child}) : super(notifier: model);

  static SharePanelModel of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SharePanelScope>()!.notifier!;
}

/// A file form of what is shared: its text and size.
typedef ShareFileText = ({String text, int bytes});

/// What the panel has made of the current scope and privacy.
class ShareBuild {
  ShareBuild(this.share, this.file);

  final ConversationShare share;

  /// The `.dshgo` file, including its assets.
  final ShareFileText file;

  ShareFileText? _page;
  ShareFileText? _markdown;

  ShareFileText of(ConversationFormat format) => switch (format) {
    ConversationFormat.file => file,
    ConversationFormat.page => _page ??= _sized(conversationHtml(file.text, title: share.title)),
    ConversationFormat.markdown => _markdown ??= _sized(conversationMarkdown(share)),
  };

  /// Over what a file can carry (`maxConversationFileBytes`).
  bool get tooLarge => file.bytes > maxConversationFileBytes;

  static ShareFileText _sized(String text) => (text: text, bytes: utf8.encode(text).length);
}

/// Busy states of the panel's actions.
enum ShareWork { text, saving, sharing }

/// Everything the panel's pages show and do.
class SharePanelModel extends ChangeNotifier {
  SharePanelModel({
    required this.subject,
    required this._ref,
    ShareScope? scope,
    required this._clock,
    this._loadImage,
  }) {
    final conversation = this.conversation;
    _scope = conversation == null
        ? ShareScope.whole
        : (scope ?? (conversation.reply != null ? ShareScope.reply : ShareScope.whole));
    if (!scopes.contains(_scope)) _scope = scopes.last;
  }

  final ShareSubject subject;
  final WidgetRef _ref;
  final DateTime Function() _clock;
  final ExportImageLoader? _loadImage;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _doneTimer?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Starts what the first page needs.
  void start() {
    if (_scope == ShareScope.whole) unawaited(_loadHistory());
  }

  // ── The subject ──────────────────────────────────────────────────────────

  ConversationSubject? get conversation => switch (subject) {
    final ConversationSubject c => c,
    _ => null,
  };

  ArtifactSubject? get artifact => switch (subject) {
    final ArtifactSubject a => a,
    _ => null,
  };

  String? get _sessionId => conversation?.sessionId;

  /// The conversation as it is now.
  ChatState get chat {
    return conversation?.snapshot ?? _ref.read(chatProvider(_sessionId!));
  }

  /// The reply the panel was opened from, as the chat holds it now.
  AssistantChatItem? get anchor {
    final reply = conversation?.reply;
    if (reply == null) return null;
    return chat.items.whereType<AssistantChatItem>().where((i) => i.key == reply.key).firstOrNull ?? reply;
  }

  /// The conversation is still arriving (opened from the drawer).
  bool get loading => conversation != null && chat.loading && chat.items.isEmpty;

  List<ChatItem> get shareable => shareableItems(chat.items);

  /// Nothing to share yet.
  bool get isEmpty => conversation != null && !loading && shareable.isEmpty;

  void chatChanged() {
    _notify();
  }

  // ── Scope and privacy ────────────────────────────────────────────────────

  late ShareScope _scope;
  Set<String>? _picked;
  SharePrivacy _privacy = const SharePrivacy();

  ShareScope get scope => _scope;
  SharePrivacy get privacy => _privacy;

  /// The scopes this conversation offers: 「这条回复」 only with a reply.
  List<ShareScope> get scopes => [
    if (conversation?.reply != null) ShareScope.reply,
    ShareScope.picked,
    ShareScope.whole,
  ];

  /// What 「选中消息」 starts with: the picks so far, else the reply and its
  /// question, else the last exchange.
  Set<String> get pickStart {
    if (_picked case final picked?) return picked;
    final reply = anchor ?? shareable.whereType<AssistantChatItem>().lastOrNull;
    return reply == null ? const {} : initialSelection(chat.items, reply);
  }

  /// `ChatItem.key`s of the messages in scope.
  Set<String> get keys => switch (_scope) {
    ShareScope.reply => initialSelection(chat.items, anchor!),
    ShareScope.picked => _picked ?? pickStart,
    ShareScope.whole => {for (final item in shareable) item.key},
  };

  void setScope(ShareScope scope) {
    if (scope == _scope) return;
    _scope = scope;
    _export = null;
    _changed();
    if (scope == ShareScope.whole) unawaited(_loadHistory());
  }

  /// 「选中消息」 with [keys].
  void pick(Set<String> keys) {
    if (keys.isEmpty) return;
    _picked = {...keys};
    _scope = ShareScope.picked;
    _export = null;
    _changed();
  }

  void setPrivacy(SharePrivacy privacy) {
    if (privacy == _privacy) return;
    _privacy = privacy;
    _changed();
  }

  /// What is shared changed: what was made of the old content goes.
  void _changed() {
    _built = null;
    _building = null;
    _error = null;
    _savedFor = null;
    _notify();
  }

  /// Identifies the selection while a file is being built.
  Object get _contentKey => (_scope, (keys.toList()..sort()).join('\n'), _privacy);

  bool get ready => artifact != null || (!loading && !isEmpty);

  /// Messages, tool calls and pictures in scope, for the summary line.
  ({int messages, int tools, int images}) get counts {
    final state = chat;
    final keys = this.keys;
    final picked = [
      for (final item in shareable)
        if (keys.contains(item.key)) item,
    ];
    final whole = _scope == ShareScope.whole;
    final turns = {for (final reply in picked.whereType<AssistantChatItem>()) ?turnOf(state.turns, reply.seq)};
    var tools = 0;
    if (_privacy.tools) {
      for (final item in state.items) {
        if (item is ToolChatItem && (whole || turns.contains(turnOf(state.turns, item.seq)))) tools++;
      }
    }
    var images = 0;
    if (_privacy.images) {
      for (final prompt in picked.whereType<UserChatItem>()) {
        images += prompt.images.length;
      }
    }
    return (messages: picked.length, tools: tools, images: images);
  }

  // ── History (a whole conversation) ───────────────────────────────────────

  Future<void>? _history;

  /// Older history is being read.
  bool get historyLoading => _historyLoading;
  bool _historyLoading = false;

  Future<void> _loadHistory() => _history ??= _readHistory();

  Future<void> _readHistory() async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    _historyLoading = true;
    _notify();
    try {
      final provider = chatProvider(sessionId);
      for (var i = 0; i < 40 && _ref.read(provider).loading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (_disposed) return;
      }
      final notifier = _ref.read(provider.notifier);
      for (var page = 0; page < 60 && _ref.read(provider).hasMoreHistory; page++) {
        final before = _ref.read(provider).items.length;
        await notifier.loadOlder();
        if (_disposed) return;
        if (_ref.read(provider).items.length == before) break;
      }
    } catch (_) {
      // Whatever arrived is shared.
    } finally {
      _historyLoading = false;
      _notify();
    }
  }

  // ── Files ────────────────────────────────────────────────────────────────

  Future<ConversationExport>? _export;
  ShareBuild? _built;
  Future<ShareBuild>? _building;

  /// What the current scope and privacy make (null until [prepare] is done).
  ShareBuild? get built => _built;

  /// Builds the file forms of what is shared; pages that show a size call it.
  Future<ShareBuild> prepare() => _building ??= _build();

  Future<ShareBuild> _build() async {
    final key = _contentKey;
    final export = await (_export ??= _makeExport());
    final whole = _scope == ShareScope.whole;
    final share = export.build(
      only: whole ? null : keys,
      thinking: _privacy.thinking,
      tools: _privacy.tools,
      images: _privacy.images,
      now: _clock(),
      app: '${AppInfo.name} ${AppInfo.version.split('+').first}',
    );
    final built = ShareBuild(share, export.file(share));
    // Changed while building: the newer request answers.
    if (key == _contentKey && !_disposed) {
      _built = built;
      _notify();
    }
    return built;
  }

  Future<ConversationExport> _makeExport() async {
    final source = await _source();
    final export = ConversationExport(source);
    final load = _loadImage ?? _defaultLoader();
    if (load != null) await export.loadImages(load);
    return export;
  }

  ExportImageLoader? _defaultLoader() {
    final sessionId = _sessionId;
    if (sessionId == null) return null;
    return (image) => sessionImageBytes(_ref, sessionId, image);
  }

  /// The conversation with all of its history.
  Future<ConversationSource> _source() async {
    await _loadHistory();
    final sessionId = _sessionId;
    final state = chat;
    if (sessionId == null) {
      return ConversationSource(title: state.title!, items: state.items, turns: state.turns, model: conversation!.model);
    }
    final notifier = _ref.read(chatProvider(sessionId).notifier);
    final listed = _ref.exists(sessionsProvider) ? _ref.read(sessionsProvider).value : null;
    final title =
        state.title ??
        listed?.where((s) => s.sessionId == sessionId).firstOrNull?.projections.title ??
        appL10n.viewShareChat;
    return ConversationSource(
      title: title,
      items: state.items,
      turns: state.turns,
      commands: state.commands,
      events: List.of(notifier.events),
      model: state.model?.model,
    );
  }

  // ── Errors and busy keys ─────────────────────────────────────────────────

  ShareWork? _work;
  String? _error;
  double? _progress;

  ShareWork? get work => _work;
  String? get error => _error;

  /// Download progress of a delivered file (0–1), when known.
  double? get progress => _progress;

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  Future<void> _busy(ShareWork work, Future<void> Function() body) async {
    if (_work != null) return;
    _work = work;
    _error = null;
    _progress = null;
    _notify();
    try {
      await body();
    } finally {
      _work = null;
      _progress = null;
      _notify();
    }
  }

  // ── 文字 ─────────────────────────────────────────────────────────────────

  /// The text 「文字」 hands to the share sheet: a reply's own words, or the
  /// picked / whole conversation as Markdown.
  Future<String> shareTextContent() async {
    final reply = anchor;
    if (_scope == ShareScope.reply && reply != null) {
      final text = redactText(dshUiPlainText(reply.text).trim());
      return _privacy.images ? text : markdownWithoutImages(text);
    }
    return (await prepare()).of(ConversationFormat.markdown).text;
  }

  Future<void> shareText() => _busy(ShareWork.text, () async {
    try {
      final text = await shareTextContent();
      await _ref.read(conversationOutProvider).shareText(text);
    } catch (_) {
      _error = appL10n.viewShareOpenFailed;
    }
  });

  // ── 文件 ─────────────────────────────────────────────────────────────────

  ConversationFormat _format = ConversationFormat.file;
  Object? _savedFor;
  Timer? _doneTimer;

  ConversationFormat get format => _format;

  set format(ConversationFormat value) {
    if (value == _format) return;
    _format = value;
    _error = null;
    _savedFor = null;
    _notify();
  }

  /// Just saved: 「已保存」 for a moment.
  bool get fileSaved => _savedFor == _format;
  bool recapSaved(ShareRecap recap) => identical(_savedFor, recap);

  /// The chosen form can't go out: over the size a file can carry.
  bool get fileTooLarge => _format.carriesFile && (_built?.tooLarge ?? false);

  Future<({String name, String text, ConversationFormat format})?> _fileContent(ShareRecap? recap) async {
    if (recap != null) {
      // Only what the person reviewed, even if more history arrived since.
      const format = ConversationFormat.markdown;
      final name = ConversationOut.fileName('${recap.title}-${DateTime.now().millisecondsSinceEpoch}', format);
      return (name: name, text: recap.markdown, format: format);
    }
    final built = await prepare();
    if (_format.carriesFile && built.tooLarge) return null;
    return (name: ConversationOut.fileName(built.share.title, _format), text: built.of(_format).text, format: _format);
  }

  Future<void> saveFile({ShareRecap? recap}) => _busy(ShareWork.saving, () async {
    try {
      if (artifact case final a?) {
        await _ref
            .read(artifactFilesFor(a.sessionId))
            .saveToDownloads(a.sessionId, a.artifact, onProgress: _onProgress);
      } else {
        final out = _ref.read(conversationOutProvider);
        final content = await _fileContent(recap);
        if (content == null) return;
        await out.save(content.name, content.text, content.format);
      }
      Feel.finished();
      _savedFor = recap ?? _format;
      _doneTimer?.cancel();
      _doneTimer = Timer(const Duration(milliseconds: 2400), () {
        _savedFor = null;
        _notify();
      });
    } on PlatformException catch (e) {
      _error = e.code == 'permission' ? appL10n.viewShareNoPermission : appL10n.commonSaveFailedRetry;
    } catch (e) {
      _error = artifact != null ? artifactErrorText(e) : appL10n.commonSaveFailedRetry;
    }
  });

  Future<void> shareFile({ShareRecap? recap}) => _busy(ShareWork.sharing, () async {
    try {
      if (artifact case final a?) {
        await _ref.read(artifactFilesFor(a.sessionId)).share(a.sessionId, a.artifact, onProgress: _onProgress);
      } else {
        final out = _ref.read(conversationOutProvider);
        final content = await _fileContent(recap);
        if (content == null) return;
        final file = await out.write(content.name, content.text);
        await out.shareFile(file, content.format);
      }
    } catch (e) {
      _error = artifact != null && e is! PlatformException ? artifactErrorText(e) : appL10n.viewShareOpenFailed;
    }
  });

  void _onProgress(double? progress) {
    _progress = progress;
    _notify();
  }
}
