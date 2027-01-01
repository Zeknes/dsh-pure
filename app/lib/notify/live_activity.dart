// The live activity (native: android/.../notify/LiveActivity.kt): one ongoing
// notification Android 16 promotes to a Live Update — the status bar chip, the
// top of the shade, the lock screen — and HyperOS, ColorOS and MagicOS draw in
// their islands.
//
// Host task and alert state supplies the status; phone control is added
// natively and takes precedence.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../l10n/l10n.dart';
import '../state/app_info.dart';
import '../state/task_models.dart';
import 'chat_alerts.dart' show alertTitle;

enum LiveKind { running, waiting, done, failed }

/// What the live activity says. Equal values are not pushed again.
@immutable
class LiveActivity {
  const LiveActivity({
    required this.kind,
    required this.title,
    required this.text,
    required this.chip,
    required this.publicText,
    required this.mood,
    this.since,
    this.target,
    this.eventId,
    this.focusChip,
    this.requestId,
    this.approveLabel,
    this.declineLabel,
    this.hasActiveRuns,
    this.badgeCount,
  });

  final LiveKind kind;

  /// The conversation's title, masked.
  final String title;
  final String text;

  /// A word or two for the chip and the island.
  final String chip;

  /// Ultra-short 2–5 char label for HyperOS Super Island bigIslandArea.
  final String? focusChip;

  /// The lock screen's line when it hides sensitive content.
  final String publicText;

  /// The status reported to native notifications.
  final TaskStateName mood;

  /// When the run started: the chip counts up from it.
  final DateTime? since;

  /// The conversation a tap opens.
  final TaskTarget? target;

  /// The request it waits on (real host eventId only; never synthetic).
  final String? eventId;

  /// Pending approval request ID when inline Allow/Deny actions are safe to offer.
  final String? requestId;
  final String? approveLabel;
  final String? declineLabel;

  /// True whenever ANY session is still running across connected hosts.
  final bool? hasActiveRuns;

  /// Extra concurrent active runs or pending items beyond the primary one (0 when single).
  final int? badgeCount;

  Map<String, Object?> toMap() => {
    'kind': kind.name,
    'title': title,
    'text': text,
    'chip': chip,
    'publicText': publicText,
    'mood': mood.name,
    'sinceMs': ?since?.millisecondsSinceEpoch,
    if (target case final target?) ...target.toMap(),
    'eventId': ?eventId,
    'focusChip': ?focusChip,
    'requestId': ?requestId,
    'approveLabel': ?approveLabel,
    'declineLabel': ?declineLabel,
    'hasActiveRuns': ?hasActiveRuns,
    'badgeCount': ?badgeCount,
  };

  @override
  bool operator ==(Object other) =>
      other is LiveActivity &&
      other.kind == kind &&
      other.title == title &&
      other.text == text &&
      other.chip == chip &&
      other.focusChip == focusChip &&
      other.publicText == publicText &&
      other.mood == mood &&
      other.since == since &&
      other.target == target &&
      other.eventId == eventId &&
      other.requestId == requestId &&
      other.approveLabel == approveLabel &&
      other.declineLabel == declineLabel &&
      other.hasActiveRuns == hasActiveRuns &&
      other.badgeCount == badgeCount;

  @override
  int get hashCode => Object.hash(
    kind,
    title,
    text,
    chip,
    focusChip,
    publicText,
    mood,
    since,
    target,
    eventId,
    requestId,
    approveLabel,
    declineLabel,
    hasActiveRuns,
    badgeCount,
  );

  @override
  String toString() => 'LiveActivity(${kind.name} "$title" · $text)';
}

/// Extra work beyond the task's runs and requests. A remote wait can also
/// describe a known run, so it can have a kind without adding to the count.
typedef InboxWork = ({int runs, int waits, bool? firstIsQuestion});

/// What the live activity shows for [task] (the global task state); null: nothing.
///
/// [titles] holds the titles of conversations seen running (unmasked), so a
/// finished one keeps its name for its moment. [showDone] / [showFailed]
/// follow the 「一轮完成」 / 「出错或被停下」 notification switches.
LiveActivity? liveActivityOf({
  required TaskState task,
  required List<TaskRun> runs,
  required List<TaskPending> pending,
  TaskFocus? focus,
  Map<TaskTarget, String> titles = const {},
  bool showDone = true,
  bool showFailed = true,
  bool hideDetails = false,
  bool showStatusChip = false,
  bool allowInboxCard = false,
  InboxWork inbox = (runs: 0, waits: 0, firstIsQuestion: null),
}) {
  final l10n = appL10n;
  final roots = {for (final r in runs) TaskTarget(r.host, r.root)};
  final running = roots.isNotEmpty;
  final fallbackTarget = task.target ?? (running ? roots.first : null);
  final active = roots.length + inbox.runs;
  final waitingBadge =
      math.max(pending.length, {...roots, for (final p in pending) p.target}.length) + inbox.runs + inbox.waits - 1;
  // Inbox items have no inline approval ID. Never reuse another session's
  // target, title or actions, even when that session was previously active.
  LiveActivity? inboxCard() {
    final question = inbox.firstIsQuestion;
    if (!allowInboxCard || (question == null && inbox.runs == 0)) return null;
    final waiting = question != null;
    final publicText = waiting ? l10n.livePublicWaiting : l10n.livePublicRunning;
    final (text, chip, focusChip) = switch (question) {
      true => (l10n.commonWaitingAnswer, l10n.liveChipQuestion, l10n.liveFocusChipQuestion),
      false => (l10n.commonWaitingApproval, l10n.liveChipApproval, l10n.liveFocusChipApproval),
      null => (l10n.liveRunsCount(active), l10n.liveChipWorking, l10n.liveFocusChipWorking),
    };
    return LiveActivity(
      kind: waiting ? LiveKind.waiting : LiveKind.running,
      title: hideDetails ? AppInfo.name : l10n.remoteAttentionTitle,
      text: hideDetails ? publicText : text,
      chip: chip,
      focusChip: focusChip,
      publicText: publicText,
      mood: waiting ? TaskStateName.notification : TaskStateName.working,
      hasActiveRuns: active > 0,
      badgeCount: (waiting ? waitingBadge : active - 1).clamp(0, 99),
    );
  }

  if (fallbackTarget == null ||
      (allowInboxCard &&
          inbox.firstIsQuestion != null &&
          (pending.isEmpty || task.state != TaskStateName.notification))) {
    return inboxCard();
  }

  DateTime? started(TaskTarget t) {
    DateTime? first;
    for (final r in runs) {
      final since = r.since;
      if (r.host != t.host || r.root != t.sessionId || since == null) continue;
      if (first == null || since.isBefore(first)) first = since;
    }
    return first;
  }

  // Its own title while it runs, else the one it last had.
  String titleFor(TaskTarget t) {
    var title = titles[t];
    for (final r in runs) {
      final candidate = r.title;
      if (r.host == t.host && r.root == t.sessionId && candidate != null && candidate.trim().isNotEmpty) {
        title = candidate;
        break;
      }
    }
    // The open chat already follows title changes that an older list misses.
    final focusedTitle = focus?.title;
    if (focus?.target == t && focusedTitle != null && focusedTitle.trim().isNotEmpty) {
      title = focusedTitle;
    }
    return alertTitle(title);
  }

  /// Picks an actually running conversation when [task.target] points at a
  /// finished/unseen conversation whose done/failed card was suppressed.
  TaskTarget? runningTarget() {
    if (!running) return null;
    if (task.target != null && roots.contains(task.target)) return task.target;
    TaskRun? recent;
    for (final r in runs) {
      if (r.subagent) continue;
      if (recent == null || (r.since != null && (recent.since == null || r.since!.isAfter(recent.since!)))) {
        recent = r;
      }
    }
    return recent != null ? TaskTarget(recent.host, recent.root) : roots.first;
  }

  int badgeCountFor(LiveKind kind) => switch (kind) {
    LiveKind.done || LiveKind.failed => (active + inbox.waits).clamp(0, 99),
    LiveKind.waiting => waitingBadge.clamp(0, 99),
    LiveKind.running => (active + inbox.waits - 1).clamp(0, 99),
  };

  // More conversations than the one it names: 「· 3 个对话在跑」.
  String counted(String line) => active > 1 ? '$line · ${l10n.liveRunsCount(active)}' : line;

  LiveActivity make(
    LiveKind kind,
    TaskTarget target,
    String text,
    String chip,
    String focusChip,
    String publicText, {
    String? eventId,
    String? requestId,
  }) => LiveActivity(
    kind: kind,
    title: hideDetails ? AppInfo.name : titleFor(target),
    text: hideDetails ? publicText : text,
    chip: hideDetails && kind == LiveKind.running ? l10n.liveChipWorking : chip,
    focusChip: hideDetails && kind == LiveKind.running ? l10n.liveFocusChipWorking : focusChip,
    publicText: publicText,
    mood: task.state,
    // Android uses the short status when a running card has no chronometer.
    since: kind == LiveKind.waiting || (kind == LiveKind.running && !showStatusChip) ? started(target) : null,
    target: target,
    eventId: eventId,
    requestId: requestId,
    approveLabel: requestId != null ? l10n.liveApprove : null,
    declineLabel: requestId != null ? l10n.liveDecline : null,
    hasActiveRuns: active > 0,
    badgeCount: badgeCountFor(kind),
  );

  LiveActivity? runningAs(TaskStateName state) {
    final target = runningTarget();
    if (target == null) return inboxCard();
    final (text, chip, focusChip) = switch (state) {
      TaskStateName.working => (l10n.liveWorking, l10n.liveChipWorking, l10n.liveFocusChipWorking),
      TaskStateName.juggling => (l10n.liveJuggling, l10n.liveChipJuggling, l10n.liveFocusChipJuggling),
      TaskStateName.sweeping => (l10n.liveSweeping, l10n.liveChipSweeping, l10n.liveFocusChipSweeping),
      _ => (l10n.liveThinking, l10n.liveChipThinking, l10n.liveFocusChipThinking),
    };
    return make(
      LiveKind.running,
      target,
      counted(text),
      showStatusChip ? focusChip : chip,
      focusChip,
      l10n.livePublicRunning,
    );
  }

  switch (pending.isEmpty ? task.state : TaskStateName.notification) {
    case TaskStateName.notification:
      final request = pending.where((p) => p.target == fallbackTarget).firstOrNull ?? pending.firstOrNull;
      final target = request?.target ?? fallbackTarget;
      final question = request?.question ?? false;
      final realEventId = request?.key;
      final requestId = !hideDetails && !question && (request?.approvable ?? false) ? realEventId : null;
      final detail = request?.detail;
      final line = detail != null && detail.isNotEmpty
          ? detail
          : (question ? l10n.commonWaitingAnswer : l10n.commonWaitingApproval);
      return make(
        LiveKind.waiting,
        target,
        counted(line),
        question ? l10n.liveChipQuestion : l10n.liveChipApproval,
        question ? l10n.liveFocusChipQuestion : l10n.liveFocusChipApproval,
        l10n.livePublicWaiting,
        eventId: realEventId,
        requestId: requestId,
      );
    case TaskStateName.attention when !task.foreground && showDone:
      return make(
        LiveKind.done,
        fallbackTarget,
        l10n.statePetDone,
        l10n.liveChipDone,
        l10n.liveFocusChipDone,
        l10n.livePublicDone,
      );
    case TaskStateName.error when !task.foreground && showFailed:
      return make(
        LiveKind.failed,
        fallbackTarget,
        l10n.statePetFailed,
        l10n.liveChipFailed,
        l10n.liveFocusChipFailed,
        l10n.livePublicFailed,
      );
    case TaskStateName.thinking || TaskStateName.working || TaskStateName.juggling || TaskStateName.sweeping:
      return runningAs(task.state);
    default:
      return runningAs(TaskStateName.thinking);
  }
}

/// Remembers titles from [runs] and then the current [focus], newest last,
/// keeping at most [max].
void learnLiveTitles(Map<TaskTarget, String> titles, List<TaskRun> runs, {TaskFocus? focus, int max = 32}) {
  for (final r in runs) {
    final title = r.title;
    if (title == null || title.trim().isEmpty) continue;
    final key = TaskTarget(r.host, r.root);
    titles.remove(key);
    titles[key] = title;
  }
  final focusedTitle = focus?.title;
  if (focus != null && focusedTitle != null && focusedTitle.trim().isNotEmpty) {
    titles.remove(focus.target);
    titles[focus.target] = focusedTitle;
  }
  while (titles.length > max) {
    titles.remove(titles.keys.first);
  }
}
