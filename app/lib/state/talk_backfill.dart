import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection_state.dart';
import 'fork_prompt_receipt.dart';
import 'hosts_state.dart';
import 'read_list_identity.dart';
import 'talk_days_state.dart';
import 'visit_days_state.dart';

final talkBackfillProvider = Provider<TalkBackfill>(TalkBackfill.new);

class TalkBackfill {
  TalkBackfill(this._ref);

  final Ref _ref;
  Future<void>? _running;


  /// A bound on one host's reading back: pages of history, across its chats.
  static const _pages = 2000;

  Future<void> run() => _running ??= _run().whenComplete(() => _running = null);

  Future<void> _run() async {
    final talk = _ref.read(talkDaysProvider.notifier);
    await talk.ready;
    final now = _ref.read(visitClockProvider)();
    // The heatmap's 53 weeks; counting has covered everything since [to].
    final from = DateTime(now.year, now.month, now.day - 7 * 53);
    final to = talk.since;
    final host = _ref.read(activeHostProvider);
    final hostSource = 'host:${host.kind.name}:${host.id}';
    if (!to.isAfter(from) || talk.filled(hostSource)) return;
    talk.filling = true;
    try {
      await _guard(() => _fillHost(talk, hostSource, host, from, to));
    } finally {
      if (_ref.mounted) talk.filling = false;
    }
  }

  /// A source that fails is left for next time; the others go on.
  static Future<void> _guard(Future<void> Function() read) async {
    try {
      await read();
    } on Object {
      // Not marked as read back: tried again the next time.
    }
  }

  Future<void> _fillHost(
    TalkDaysController talk,
    String source,
    HostRef host,
    DateTime from,
    DateTime to,
  ) async {
    // Read back from [host] only while it is the one connected.
    DshClient? selectedClient() {
      if (!_ref.mounted || _ref.read(activeHostProvider) != host) return null;
      return readListConnection(_ref.read(activeConnectionProvider), host)?.client;
    }

    final client = selectedClient();
    if (client == null) return; // Not connected yet: next time.
    bool current() => identical(client, selectedClient());
    final turns = <int, int>{};
    var pages = 0;
    for (final session in await client.listSessions()) {
      if (!current()) return;
      if (session.blank || session.isSubagent || session.updatedAt.isBefore(from)) continue;
      try {
        pages += await _readSession(client, session.sessionId, from, to, turns, _pages - pages, current);
      } on DshRemoteException catch (error) {
        // Gone from the host: the others still count. Anything else may pass,
        // so the host is read again next time.
        if (error.code != 'session/not-found') rethrow;
      }
      if (!current()) return;
      talk.fill(source, turns);
      // Bounded, so a vast history can't keep it reading: what's past it stays out.
      if (pages >= _pages) break;
    }
    if (current()) talk.fill(source, turns, done: true);
  }

  /// Adds one chat's own prompts in [from, to) to [turns], newest first, and
  /// returns the pages it took.
  static Future<int> _readSession(
    DshClient client,
    String sessionId,
    DateTime from,
    DateTime to,
    Map<int, int> turns,
    int budget,
    bool Function() current,
  ) async {
    final cut = await client.projections(sessionId);
    if (cut == null || cut.asOfSeq < 0) return 0;
    int? before;
    var pages = 0;
    final window = HistoryWindow();
    while (pages < budget && current()) {
      final page = await window.read(client, sessionId, throughSeq: cut.asOfSeq, beforeSeq: before, current: current);
      pages++;
      if (page.events.isEmpty) break;
      final events = [...page.events]..sort((a, b) => b.seq.compareTo(a.seq));
      if (!countOwnPrompts(events, from, to, turns)) break;
      final oldest = events.last.seq;
      if (!page.hasMore || (before != null && oldest >= before)) break;
      before = oldest;
    }
    return pages;
  }
}

/// Adds the person's own prompts among [newestFirst] (a page of one chat's
/// history) sent in [from, to) to [turns], by day. False once the rest is
/// older: copied in by a fork, or before [from].
@visibleForTesting
bool countOwnPrompts(Iterable<SessionLogEvent> newestFirst, DateTime from, DateTime to, Map<int, int> turns) {
  for (final event in newestFirst) {
    if (event.type == forkSeedBoundary || event.time.isBefore(from)) return false;
    if (event is UserMessageEvent && isOwnPrompt(event) && event.time.isBefore(to)) {
      final day = dayKey(event.time.toLocal());
      turns[day] = (turns[day] ?? 0) + 1;
    }
  }
  return true;
}
