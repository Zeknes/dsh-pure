import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notify/live_activity.dart';
import '../l10n/l10n.dart';
import 'android_features.dart';
import 'appearance_state.dart';
import 'locale_state.dart';
import 'task_models.dart';
import 'chat_state.dart';
import 'hosts_state.dart';
import 'notify_state.dart';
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
  return liveActivityOf(
    task: TaskState(state: state, target: target, foreground: foreground),
    runs: runs,
    pending: pending,
    focus: focus,
    titles: titles,
    showDone: prefs.done,
    showFailed: prefs.failed,
  );
});

final livePushProvider = Provider<LivePush>((ref) {
  ref.watch(appLanguageProvider);
  final os = ref.watch(operatingSystemProvider);
  final enabled = ref.watch(notifyPrefsProvider.select((p) => p.enabled && p.live));
  final activity = enabled ? ref.watch(liveActivityProvider) : null;
  final hasActiveRuns = enabled
      ? (activity?.hasActiveRuns ?? ref.watch(taskRunsProvider.select((runs) => runs.isNotEmpty)))
      : false;
  final accentArgb = os == 'android' ? ref.watch(accentProvider).seed.toARGB32() : null;
  final locale = AppLocale.current.languageCode;
  return LivePush(
    enabled: enabled,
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
