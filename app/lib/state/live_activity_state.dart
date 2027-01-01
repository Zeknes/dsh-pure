import 'dart:async';

import 'package:dsh_remote/dsh_remote.dart' show AttentionStatus;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notify/live_activity.dart';
import '../l10n/l10n.dart';
import 'agent_activity_state.dart';
import 'android_features.dart';
import 'app_info.dart';
import 'appearance_state.dart';
import 'hosts_state.dart';
import 'locale_state.dart';
import 'task_models.dart';
import 'chat_state.dart';
import 'hosts_state.dart';
import 'notify_state.dart';
import 'remote_attention_state.dart';
import 'sessions_state.dart';
import 'task_alerts.dart';
import 'task_runs.dart';

export '../notify/live_activity.dart';

TaskFocus _focusOf(HostRef host, String sessionId, ChatState chat) {
  final approval = chat.openApproval;
  final question = approval == null ? chat.questions.firstOrNull : null;
  return TaskFocus(
    host: host,
    sessionId: sessionId,
    title: chat.title,
    activity: chat.running ? TaskActivity.thinking : TaskActivity.none,
    waitingKey: approval?.eventId ?? question?.eventId,
    waitingQuestion: question != null,
  );
}

final _liveTitlesProvider = Provider<Map<TaskTarget, String>>((ref) => <TaskTarget, String>{});

InboxWork _inboxWork(Ref ref, List<TaskRun> runsList, List<TaskPending> pendingList, NotifyPrefs prefs) {
  final session = ref.watch(remoteAttentionSessionProvider);
  final items = session == null ? null : ref.watch(remoteAttentionItemsProvider(session)).asData?.value;
  if (items == null || items.isEmpty) return (runs: 0, waits: 0, firstIsQuestion: null);
  final host = ref.watch(activeHostProvider);
  final pending = {
    for (final p in pendingList)
      if (p.host == host) p.sessionId,
  };
  final roots = {
    for (final r in runsList)
      if (r.host == host) r.sessionId: r.root,
  };
  String root(String id) => roots[id] ?? id;
  final running = roots.values.toSet();
  final remoteRuns = {
    for (final item in items)
      if (item.mode == 'agent' &&
          item.status == AttentionStatus.running &&
          !(item.isDshChat && (running.contains(root(item.sessionId)) || pending.contains(root(item.sessionId)))))
        item.sessionKey,
  };
  final runs = remoteRuns.length;
  var waits = 0;
  bool? firstIsQuestion;
  for (final item in items) {
    if (!item.waiting || item.mode != 'agent' || (item.isDshChat && pending.contains(root(item.sessionId)))) continue;
    final question = item.status == AttentionStatus.question;
    if (!(question ? prefs.question : prefs.approval)) continue;
    firstIsQuestion ??= question;
    if (remoteRuns.remove(item.sessionKey) || (item.isDshChat && running.remove(root(item.sessionId)))) continue;
    waits++;
  }
  return (runs: runs, waits: waits, firstIsQuestion: firstIsQuestion);
}

// A terminal card is brief and belongs to an observed background turn,
// never to the last historical result restored when opening a conversation.
final _agentResultProvider = NotifierProvider<_AgentResult, AlertKind?>(_AgentResult.new);

class _AgentResult extends Notifier<AlertKind?> {
  @override
  AlertKind? build() {
    final (done, failed) = ref.watch(
      notifyPrefsProvider.select((p) => (p.live && p.allows(AlertKind.done), p.live && p.allows(AlertKind.failed))),
    );
    if (!done && !failed) return null;
    ref.watch(notifyPrefsProvider.select((p) => p.mutedResults));
    Timer? expiry;
    ref.onDispose(() => expiry?.cancel());
    ref.listen(agentActivityProvider, (before, after) {
      final result = agentTurnEnd(before, after);
      if (result == null && sameAgent(before, after) && after?.running == false) return;
      expiry?.cancel();
      state = ref.read(appForegroundProvider) ? null : result;
      if (state != null) expiry = Timer(const Duration(seconds: 6), () => state = null);
    });
    ref.listen(appForegroundProvider, (_, foreground) {
      if (foreground) state = null;
    });
    return null;
  }
}

LiveActivity? _agentCard(AgentActivity? agent, AlertKind? result, NotifyPrefs prefs) {
  if (agent == null) return null;
  final waiting = agent.waiting?.kind;
  final kind = waiting ?? (agent.running ? null : result);
  if (kind == null && !agent.running || kind != null && !prefs.allows(kind)) return null;
  final l = appL10n;
  final (phase, mood, chip, focus, text) = switch (kind) {
    AlertKind.approval => (
      LiveKind.waiting,
      TaskStateName.notification,
      l.liveChipApproval,
      l.liveFocusChipApproval,
      l.commonWaitingApproval,
    ),
    AlertKind.question => (
      LiveKind.waiting,
      TaskStateName.notification,
      l.liveChipQuestion,
      l.liveFocusChipQuestion,
      l.commonWaitingAnswer,
    ),
    AlertKind.done => (LiveKind.done, TaskStateName.attention, l.liveChipDone, l.liveFocusChipDone, l.statePetDone),
    AlertKind.failed || AlertKind.stopped => (
      LiveKind.failed,
      TaskStateName.error,
      l.liveChipFailed,
      l.liveFocusChipFailed,
      kind!.publicText,
    ),
    null => (LiveKind.running, TaskStateName.working, l.liveChipWorking, l.liveFocusChipWorking, l.liveWorking),
  };
  final public = kind?.publicText ?? l.livePublicRunning;
  return LiveActivity(
    kind: phase,
    title: prefs.redact ? AppInfo.name : alertTitle(agent.title),
    text: prefs.redact ? public : text,
    publicText: public,
    chip: chip,
    focusChip: focus,
    mood: mood,
    target: TaskTarget(agent.host, agent.id),
    since: phase == LiveKind.running && !prefs.liveChipStatus ? agent.start : null,
    hasActiveRuns: agent.running,
  );
}

/// The regular conversation and inbox keep priority for pending decisions.
final liveActivityProvider = Provider<LiveActivity?>((ref) {
  ref.watch(appLanguageProvider);
  final runs = ref.watch(taskRunsProvider);
  final alerts = ref.watch(taskAlertsProvider).values.toList();
  final session = ref.watch(currentSessionProvider);
  final host = ref.watch(activeHostProvider);
  final focus = session == null || !ref.exists(chatProvider(session))
      ? null
      : ref.watch(chatProvider(session).select((chat) => _focusOf(host, session, chat)));
  final titles = ref.watch(_liveTitlesProvider);
  learnLiveTitles(titles, runs, focus: focus);
  final pending = [
    for (final alert in alerts)
      if (alert.kind.attention)
        TaskPending(
          host: alert.host,
          sessionId: alert.sessionId,
          key: alert.key,
          question: alert.kind == AlertKind.question,
          approvable: alert.canApprove,
          detail: alert.text,
        ),
  ];
  if (focus?.waitingKey case final key?) {
    if (!pending.any((item) => item.host == host && item.sessionId == session)) {
      pending.insert(0, TaskPending(host: host, sessionId: session!, key: key, question: focus!.waitingQuestion));
    }
  }
  final terminal = alerts.where((a) => !a.kind.attention && a.kind != AlertKind.stopped).lastOrNull;
  final target =
      pending.firstOrNull?.target ??
      (terminal == null ? null : TaskTarget(terminal.host, terminal.sessionId)) ??
      (runs.isEmpty ? null : TaskTarget(runs.first.host, runs.first.root));
  final foreground = ref.watch(appForegroundProvider);
  if (terminal != null) titles[TaskTarget(terminal.host, terminal.sessionId)] = terminal.title;
  final state = pending.isNotEmpty
      ? TaskStateName.notification
      : terminal?.kind == AlertKind.done
      ? TaskStateName.attention
      : terminal?.kind == AlertKind.failed
      ? TaskStateName.error
      : TaskStateName.thinking;
  final prefs = ref.watch(notifyPrefsProvider);
  final muted =
      target != null &&
      (state == TaskStateName.attention || state == TaskStateName.error) &&
      resultMuted(ref, target.host, target.sessionId);
  final android = ref.watch(operatingSystemProvider) == 'android';
  final activity = ref.watch(agentActivityProvider);
  final result = ref.watch(_agentResultProvider);
  final agent = _agentCard(
    activity,
    activity != null && result != null && resultMuted(ref, activity.host, activity.id) ? null : result,
    prefs,
  );
  final regular = liveActivityOf(
    task: TaskState(state: state, target: target, foreground: foreground),
    runs: runs,
    pending: pending,
    focus: focus,
    titles: titles,
    showDone: prefs.done && !muted,
    showFailed: prefs.failed && !muted,
    hideDetails: prefs.redact,
    inbox: _inboxWork(ref, runs, pending, prefs),
    // The iOS and HarmonyOS channels require a routable session. Keep its
    // target and let the existing activity show the additional work.
    allowInboxCard: android,
    showStatusChip: android && prefs.liveChipStatus,
  );
  if (agent == null) return regular;
  if (agent.kind == LiveKind.waiting && regular?.target == agent.target) return agent;
  if (regular?.kind == LiveKind.waiting) return regular;
  if (agent.kind == LiveKind.waiting || agent.kind == LiveKind.running) return agent;
  return regular ?? agent;
});

final livePushProvider = Provider<LivePush>((ref) {
  ref.watch(appLanguageProvider);
  final os = ref.watch(operatingSystemProvider);
  final prefs = ref.watch(notifyPrefsProvider);
  final enabled = prefs.enabled && prefs.live;
  final activity = enabled ? ref.watch(liveActivityProvider) : null;
  final hasActiveRuns = enabled
      ? (activity?.hasActiveRuns ?? ref.watch(taskRunsProvider.select((runs) => runs.isNotEmpty)))
      : false;
  final accentArgb = os == 'android' ? ref.watch(accentProvider).seed.toARGB32() : null;
  final locale = AppLocale.current.languageCode;
  return LivePush(
    enabled: enabled,
    hideDetails: prefs.loaded ? prefs.hideDetails : null,
    activity: activity,
    focusChip: activity?.focusChip,
    requestId: activity?.requestId,
    approveLabel: activity?.approveLabel,
    declineLabel: activity?.declineLabel,
    hasActiveRuns: hasActiveRuns,
    accentArgb: accentArgb,
    badgeCount: activity?.badgeCount,
    locale: locale,
  );
});

/// iOS also draws the theme colours and labels.
typedef IosLive = ({LivePush push, int tint, int tintDark, String locale});

final iosLiveProvider = Provider<IosLive>((ref) {
  ref.watch(appLanguageProvider);
  final push = ref.watch(livePushProvider);
  final accent = ref.watch(accentProvider);
  return (
    push: push,
    tint: accent.seed.toARGB32(),
    tintDark: accent.seedDark.toARGB32(),
    locale: AppLocale.current.languageCode,
  );
});

/// Re-offering a live notice from settings.
Future<void> refreshLiveActivity(ProviderContainer ref) =>
    ref.read(notifyChannelProvider).refreshLive(ref.read(livePushProvider));

/// Watch it to keep the live activity fed. Equal pushes are not sent twice.
final liveActivityBridgeProvider = Provider<void>((ref) {
  final os = ref.read(operatingSystemProvider);
  if (os == 'ios') {
    final sender = _IosLiveSender(ref);
    ref.listen<IosLive>(iosLiveProvider, (previous, next) {
      if (previous != next) sender.send(next);
    }, fireImmediately: true);
    return;
  }
  // Only OH owns an ordinary fallback here. Android keeps its original
  // native live-activity lifecycle and receives no extra disposal message.
  if (os == 'ohos') {
    final channel = ref.read(notifyChannelProvider);
    ref.onDispose(() => unawaited(channel.live(const LivePush(enabled: false))));
    ref.listen<LivePush>(livePushProvider, (previous, next) {
      if (previous == next) return;
      unawaited(channel.live(next));
    }, fireImmediately: true);
    return;
  }
  ref.listen<LivePush>(livePushProvider, (previous, next) {
    if (previous == next) return;
    unawaited(ref.read(notifyChannelProvider).live(next));
  }, fireImmediately: true);
});

class _IosLiveSender {
  _IosLiveSender(this.ref);

  final Ref ref;
  Future<void> _tail = Future.value();

  void send(IosLive live) => _tail = _tail.then((_) => _send(live)).catchError((Object _) {});

  Future<void> _send(IosLive live) async {
    if (!ref.mounted) return;
    final push = live.push;
    final activity = push.activity;
    if (push.hideDetails == false && ref.read(notifyPrefsProvider).redact) return;
    final l10n = appL10n;
    await ref.read(notifyChannelProvider).liveWith(push, {
      'tint': live.tint,
      'tintDark': live.tintDark,
      'canStop': false,
      'locale': live.locale,
      'hasActiveRuns': push.hasActiveRuns ?? activity?.hasActiveRuns ?? false,
      'requestId': ?activity?.requestId,
      'approveLabel': ?activity?.approveLabel,
      'declineLabel': ?activity?.declineLabel,
      'badgeCount': ?activity?.badgeCount,
      'labels': {'stop': l10n.liveStop, 'stale': l10n.liveStale},
      'artKey': null,
    });
  }
}

/// What the phone offers; re-read with `ref.invalidate` when the app comes back.
final liveSystemStatusProvider = FutureProvider<LiveSystemStatus>(
  (ref) => ref.watch(notifyChannelProvider).liveStatus(fresh: true),
);
