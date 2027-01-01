import 'dart:async';
import 'dart:convert';

import 'package:dsh_app/phone/operator/phone_operator_context.dart';
import 'package:dsh_app/phone/operator/phone_operator_legacy.dart';
import 'package:dsh_app/phone/operator/phone_operator_loop.dart';
import 'package:dsh_app/phone/operator/phone_operator_plan.dart';
import 'package:flutter_test/flutter_test.dart';

PhoneOperatorScreen _screen(int id, String label) => PhoneOperatorScreen('屏幕 s$id · App\n  [1] $label');

class _Run {
  final cancellation = PhoneOperatorCancellation();
  final requests = <String>[];
  final actions = <PhoneOperatorStep>[];
  final aborts = <int>[];
  var time = Duration.zero;

  Future<PhoneOperatorResult> run(
    Stream<String> Function(int round) model,
    FutureOr<PhoneOperatorStepResult> Function(PhoneOperatorStep step, int number) act, {
    int maxSteps = 5,
    Duration budget = const Duration(seconds: 2),
  }) => runPhoneOperator(
    goal: '保存',
    initialScreen: _screen(1, '首页'),
    cancellation: cancellation,
    maxSteps: maxSteps,
    timeBudget: budget,
    now: () => time,
    request: (_, input, round) {
      requests.add(input);
      final number = requests.length;
      round.onCancel(() => aborts.add(number));
      return model(number);
    },
    execute: (step, _, _) async {
      actions.add(step);
      return act(step, actions.length);
    },
  );
}

void main() {
  test('handoffs keep known model failure reasons private and cancellation wins', () async {
    for (final (code, reason) in [
      ('timeout', '模型请求超时'),
      ('incomplete', '模型响应未完整返回'),
      ('invalid_response', '模型响应格式错误'),
      ('network_error', '模型连接失败'),
      ('private provider text', '模型请求中断'),
      ('cancel', '已停止'),
    ]) {
      final run = _Run();
      Stream<String> failRequest(int _) async* {
        if (code == 'cancel') run.cancellation.cancel();
        throw PhoneOperatorModelError(code);
      }

      final result = await run.run(failRequest, (_, _) => fail('must not dispatch'));
      expect(result.reason, contains(reason));
      expect(result.reason, isNot(contains('private')));
      expect(result.completed, isFalse);
    }
  });

  test('a predicted row completes in the action response after its first number changes', () async {
    final run = _Run();
    const actual = '    [2] 文本 Saved';
    final result = await run.run(
      (_) => Stream.value(
        '{"do":"tap","on":{"text":"保存","role":"button"}}\n'
        '{"done":true,"evidence_rows":[" [1] 文本 Saved "]}\n',
      ),
      (_, _) => PhoneOperatorStepResult(
        PhoneOperatorOutcome.done,
        PhoneOperatorScreen('屏幕 s2 · App\n  [1] 文本 Other\n$actual'),
      ),
    );
    expect(result.completed, true);
    expect(result.evidence, [actual]);
    expect(result.confirmedActions, ['tap']);
    expect(run.actions, hasLength(1));
    expect(run.requests, hasLength(1));
  });

  test('number-independent completion waits for a clean response and respects cancellation', () async {
    for (final ending in ['complete', 'error', 'trailing', 'cancel']) {
      final run = _Run();
      final waiting = Completer<void>();
      final release = Completer<void>();
      Stream<String> model() async* {
        yield '{"do":"read"}\n{"done":true,"evidence_rows":["[9] Saved"]}\n';
        waiting.complete();
        await release.future;
        if (ending == 'error') throw StateError('missing provider stop');
        if (ending == 'trailing') yield '{"do":"key","key":"back"}\n';
      }

      final future = run.run(
        (_) => model(),
        (_, _) => PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(2, 'Saved')),
      );
      try {
        await Future.any([
          waiting.future,
          future.then((_) => fail('completion must wait for the end of the response')),
        ]);
        if (ending == 'cancel') run.cancellation.cancel();
      } finally {
        release.complete();
      }
      final result = await future;
      expect(result.completed, ending == 'complete', reason: ending);
      expect(run.actions, hasLength(1));
      expect(run.requests, hasLength(1));
      if (ending == 'complete') expect(result.evidence, ['  [1] Saved']);
      if (ending == 'error') expect(result.reason, contains('模型请求中断'));
      if (ending == 'trailing') expect(result.reason, contains('计划格式错误'));
      if (ending == 'cancel') expect(result.reason, contains('已停止'));
    }
  });

  test('number-independent completion accepts native tap confirmation and respects disclosure checks', () async {
    const before = '屏幕 s1 · App · 竖屏 · 键盘收起 · 共 1 项\n  [1] 按钮 Send';
    const after = '屏幕 s2 · App · 竖屏 · 键盘收起 · 共 2 项\n  [1] 文本 Other\n  [2] 文本 Completed';
    for (final mode in ['verified', 'missing-expect', 'already-met', 'protected', 'restricted']) {
      var nativeCalls = 0, requests = 0;
      final adapter = PhoneOperatorLegacy(
        supportsRun: true,
        call: (name, _) async {
          nativeCalls++;
          expect(name, 'run');
          return PhoneOperatorToolOutput(
            'native receipt',
            targetSensitive: true,
            expectMetAtDispatch: mode == 'already-met',
            readRestricted: mode == 'restricted',
            postScreenConfirmed: true,
            planResult: {
              'outcome': 'done',
              'stopped_at': null,
              'candidates': <Object?>[],
              'screen': mode == 'protected' ? after.replaceFirst('\n', '\n安全窗口（禁止截屏 / 读取）。要操作请 handoff。\n') : after,
              'steps': [
                {'step': 1, 'do': 'tap', 'skipped': false, 'resolved': null, 'completed': true},
              ],
            },
          );
        },
      );
      final command = {
        'do': 'tap',
        'on': {'text': 'Send'},
        if (mode != 'missing-expect')
          'expect': {
            'exists': {'text': 'Completed'},
          },
      };
      final result = await runPhoneOperator(
        goal: 'Send once',
        initialScreen: PhoneOperatorScreen(before),
        maxSteps: 3,
        timeBudget: const Duration(seconds: 2),
        cancellation: PhoneOperatorCancellation(),
        execute: adapter.execute,
        request: (_, _, _) {
          requests++;
          return Stream.value('${jsonEncode(command)}\n{"done":true,"evidence_rows":["[1] 文本 Completed"]}\n');
        },
      );
      // An expectation that already held before the tap cannot show the send happened.
      final confirmed = const {'verified', 'missing-expect'}.contains(mode);
      expect(result.completed, confirmed, reason: mode);
      expect(nativeCalls, 1);
      expect(requests, 1);
      if (mode == 'already-met') {
        expect(result.confirmedActions, ['tap']);
        expect(result.reason, contains('效果未核实'));
      }
      if (confirmed) expect(result.evidence, ['  [2] 文本 Completed']);
      if (mode == 'protected') expect(result.screen.text, isEmpty);
      if (!confirmed) expect(result.evidence, isEmpty);
    }
  });

  test('a nested relative expectation can refer to a different observation on each attempt', () async {
    final run = _Run();
    final result = await run.run(
      (round) => Stream.value(
        round <= 2
            ? '{"do":"wait","until":{"exists":{"text":"X"}},"expect":{"all":[{"changed":true},{"app":"app"}]}}\n'
            : '{"handoff":"new observation"}\n',
      ),
      (_, n) => PhoneOperatorStepResult(PhoneOperatorOutcome.expectFailed, _screen(n + 1, 'Clock $n')),
    );
    expect(run.requests, hasLength(3));
    expect(run.actions, hasLength(2));
    expect(result.reason, 'new observation');
  });

  test('a full earlier history leaves all 32 steps of a new invocation available', () async {
    final calls = <Map>[];
    var reads = 0;
    final result = await runPhoneOperator(
      goal: '继续检查',
      hint: '继续',
      initialScreen: _screen(1, '本次初屏'),
      previousCompletedSteps: List.filled(32, 'tap'),
      maxSteps: 32,
      cancellation: PhoneOperatorCancellation(),
      timeBudget: const Duration(seconds: 5),
      request: (_, input, _) {
        calls.add(jsonDecode(input) as Map);
        return Stream.value('{"do":"read"}\n' * (calls.length == 1 ? 30 : 3));
      },
      execute: (_, _, _) async =>
          PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(reads + 2, '当前页面 ${++reads}')),
    );
    expect(reads, 32);
    expect(result.reason, contains('步数预算'));
    expect(result.confirmedActions, List.filled(32, 'read'));
    expect(calls.map((c) => (c['steps'] as List).length), [0, PhoneOperatorContext.maxModelSteps]);
    expect(calls[1]['earlier_steps_summary'], contains('较早 14 步摘要'));
    expect(calls.every((c) => (c['previous_completed_steps'] as List).length == 32), true);
  });

  test('each round validates selectors against its actual main or background screen', () async {
    for (final screenId in ['b1', 's1']) {
      final dispatched = <PhoneOperatorStep>[];
      final initial = PhoneOperatorScreen('屏幕 b1 · App\n  [1] 首页');
      final result = await runPhoneOperator(
        goal: '检查后台屏幕',
        initialScreen: initial,
        request: (_, _, _) => Stream.value('{"do":"tap","on":{"screen":"$screenId","id":1}}\n'),
        execute: (step, _, _) async {
          dispatched.add(step);
          return PhoneOperatorStepResult(PhoneOperatorOutcome.unknown, initial);
        },
        cancellation: PhoneOperatorCancellation(),
        maxSteps: 5,
        timeBudget: const Duration(seconds: 2),
      );
      expect(result.completed, isFalse);
      expect(dispatched.length, screenId == 'b1' ? 1 : 0);
    }
  });

  test('stream cleanup failure cannot replace the chosen handoff context', () async {
    final run = _Run();
    final chunks = StreamController<String>(
      onCancel: () async {
        throw StateError('cleanup failed');
      },
    );
    final result = run.run(
      (_) => chunks.stream,
      (_, _) => PhoneOperatorStepResult(PhoneOperatorOutcome.denied, _screen(2, '拒绝页面')),
    );
    chunks.add('{"do":"read"}\n{"do":"key","key":"home"}\n');
    final end = await result;
    await chunks.close();
    expect(end.completed, isFalse);
    expect(end.message, contains('保存'));
    expect(end.screen.text, contains('拒绝页面'));
    expect(end.steps.single, contains('denied'));
    expect(run.actions, hasLength(1));
  });

  test('first step dispatches while the third step has not been generated', () async {
    final run = _Run();
    final chunks = StreamController<String>();
    final dispatched = Completer<void>();
    var produced = 0;
    final result = run.run((_) => chunks.stream, (step, n) {
      if (n == 1) {
        expect(produced, 1);
        dispatched.complete();
      }
      return PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(n + 1, '页面$n'));
    });
    chunks.add('{"do":"re');
    chunks.add('ad"}\n');
    produced++;
    await dispatched.future;
    chunks.add('{"do":"read"}\n');
    chunks.add('{"do":"read"}\n{"done":true,"evidence":["[1] 页面3"]}\n');
    produced += 2;
    await chunks.close();
    final end = await result;
    expect(end.completed, isTrue);
    expect(end.evidence, ['  [1] 页面3']);
    expect(run.actions.length, 3);
    expect(run.requests.length, 1);
  });

  for (final recoverable in [PhoneOperatorOutcome.timeout, PhoneOperatorOutcome.ambiguous]) {
    test('a ${recoverable.name} result retires buffered steps and replans from its actual new screen', () async {
      final run = _Run();
      final returned = _screen(2, '实际返回的新屏');
      final result = await run.run(
        (round) => Stream.value(
          round == 1
              ? '{"do":"tap","on":{"text":"目标"}}\n{"do":"key","key":"home"}\n'
              : '{"do":"key","key":"back"}\n{"done":true,"evidence":["[1] 已确认"]}\n',
        ),
        (_, n) => n == 1
            ? PhoneOperatorStepResult(recoverable, returned, detail: '重新选择目标')
            : PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(3, '已确认')),
      );
      expect(result.completed, isTrue);
      expect(run.requests, hasLength(2));
      expect(run.actions.map((step) => step.action), ['tap', 'key']);
      expect(run.actions.last.json['key'], 'back');
      expect((jsonDecode(run.requests.last) as Map)['screens'].last, returned.text);
      expect((jsonDecode(run.requests.last) as Map)['steps'].single, contains(recoverable.name));
      expect(result.confirmedActions, ['key']);
      expect(run.aborts, [1, 2]);
    });
  }

  for (final recoverable in [
    PhoneOperatorOutcome.expectFailed,
    PhoneOperatorOutcome.notFound,
    PhoneOperatorOutcome.timeout,
    PhoneOperatorOutcome.ambiguous,
  ]) {
  }

  test('the second replan may recover an unchanged failed expectation', () async {
    final run = _Run();
    final result = await run.run(
      (_) => Stream.value(
        '{"do":"tap","on":{"text":"目标"},"expect":{"changed":true}}\n'
        '{"done":true,"evidence":["[1] 已确认"]}\n',
      ),
      (_, n) => PhoneOperatorStepResult(
        n < 3 ? PhoneOperatorOutcome.expectFailed : PhoneOperatorOutcome.done,
        _screen(n + 1, n < 3 ? '首页' : '已确认'),
      ),
    );
    expect(result.completed, isTrue);
    expect(run.requests, hasLength(3));
    expect(run.actions, hasLength(3));
    expect(result.confirmedActions, ['tap']);
  });

  for (final verifiesWrite in [false, true]) {
  }

  for (final blocked in [
    PhoneOperatorOutcome.denied,
    PhoneOperatorOutcome.sensitive,
    PhoneOperatorOutcome.stopped,
    PhoneOperatorOutcome.unknown,
  ]) {
    test('a ${blocked.name} first step discards two buffered actions and hands off', () async {
      final run = _Run();
      final entered = Completer<void>();
      final receipt = Completer<PhoneOperatorStepResult>();
      final chunks = StreamController<String>();
      final result = run.run((_) => chunks.stream, (_, n) {
        entered.complete();
        return receipt.future;
      });
      chunks.add('{"do":"read"}\n');
      await entered.future;
      chunks.add('{"do":"key","key":"home"}\n{"do":"read"}\n');
      receipt.complete(PhoneOperatorStepResult(blocked, _screen(2, '当前页面')));
      final end = await result;
      await chunks.close();
      expect(run.actions.length, 1);
      expect(run.aborts, [1]);
      expect(run.requests.length, 1);
      expect(end.completed, isFalse);
      expect(end.message, contains(_screen(2, '当前页面').text));
      expect(end.steps.single, contains(blocked.name));
    });
  }

  test('a reused number on a different page can fail once without retiring its next plan', () async {
    final run = _Run();
    final end = await run.run((n) {
      if (n == 3) return Stream.value('{"handoff":"交回主模型"}\n');
      return Stream.value('{"do":"tap","on":{"screen":"s$n","id":1},"expect":{"changed":true}}\n');
    }, (_, n) => PhoneOperatorStepResult(PhoneOperatorOutcome.expectFailed, _screen(n + 1, '第$n页')));
    expect(run.requests.length, 3);
    expect(run.actions, hasLength(2));
    expect(end.reason, '交回主模型');
  });

  test('fake elapsed time stops a buffered step exactly at the deadline', () async {
    final run = _Run();
    final end = await run.run((_) => Stream.value('{"do":"read"}\n{"do":"read"}\n'), (_, n) {
      run.time = const Duration(seconds: 2);
      return PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(n + 1, '当前页面'));
    });
    expect(end.reason, contains('时间预算'));
    expect(end.steps, hasLength(1));
    expect(run.aborts, [1]);
  });

  test('stop aborts an in-flight request before any model output', () async {
    final cancellation = PhoneOperatorCancellation();
    final begun = Completer<void>();
    final chunks = StreamController<String>(onListen: begun.complete);
    var aborted = false;
    final result = runPhoneOperator(
      goal: '保存',
      initialScreen: _screen(1, '首页'),
      maxSteps: 5,
      timeBudget: const Duration(minutes: 1),
      cancellation: cancellation,
      request: (_, _, round) {
        round.onCancel(() {
          aborted = true;
          unawaited(chunks.close());
        });
        return chunks.stream;
      },
      execute: (_, _, _) => fail('unexpected action'),
    );
    await begun.future;
    cancellation.cancel();
    final end = await result;
    expect(end.completed, isFalse);
    expect(end.reason, contains('已停止'));
    expect(aborted, isTrue);
  });

  test('stop during a native action drains its receipt and retires queued actions', () async {
    final run = _Run();
    final entered = Completer<void>();
    final receipt = Completer<PhoneOperatorStepResult>();
    final ended = Completer<void>();
    final result = run
        .run((_) => Stream.value('{"do":"read"}\n{"do":"key","key":"back"}\n'), (_, _) {
          entered.complete();
          return receipt.future;
        })
        .whenComplete(ended.complete);
    await entered.future;
    run.cancellation.cancel();
    expect(ended.isCompleted, isFalse);
    receipt.complete(PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(2, '新屏')));
    final end = await result;
    expect(end.completed, isFalse);
    expect(end.steps, hasLength(1));
    expect(end.screen.text, contains('新屏'));
    expect(run.actions, hasLength(1));
  });

  test('an unconfirmed native write is recorded once without redispatch', () async {
    final run = _Run();
    final end = await run.run(
      (_) => Stream.value('{"do":"type","text":"private","submit":true}\n{"do":"read"}\n'),
      (_, _) => throw StateError('unknown native commit'),
    );
    expect(end.completed, isFalse);
    expect(end.steps.single, contains('unknown'));
    expect(end.message, isNot(contains('private')));
    expect(run.requests, hasLength(1));
    expect(run.actions, hasLength(1));
  });

  for (final finish in [true, false]) {
    test('collections remain available on ${finish ? 'completion' : 'handoff'} outside evidence and history', () async {
      final run = _Run();
      final end = await run.run(
        (n) {
          if (n == 1) {
            return Stream.value('{"do":"collect","on":{"role":"list"}}\n{"do":"collect","on":{"role":"list"}}\n');
          }
          if (n == 2) return Stream.value('{"do":"read"}\n');
          final quote = finish ? '[1] 页面3' : '[7] 仅采集到的数据';
          return Stream.value('{"done":true,"evidence":["$quote"]}\n');
        },
        (step, n) => PhoneOperatorStepResult(
          PhoneOperatorOutcome.done,
          _screen(n + 1, '页面$n'),
          data: step.action == 'collect' ? (n == 1 ? '[7] 仅采集到的数据' : '第二批数据') : null,
        ),
      );
      final next = jsonDecode(run.requests[1]) as Map;
      expect(next['collected_data'], ['[7] 仅采集到的数据', '第二批数据']);
      expect(next['steps'].join(' '), isNot(contains('数据')));
      expect(next['screens'].join(' '), isNot(contains('数据')));
      final last = jsonDecode(run.requests.last) as Map;
      expect(last.containsKey('collected_data'), isFalse);
      expect((last['collected_summary'] as List).join(' '), contains('仅采集到的数据'));
      expect(last['steps'].join(' '), isNot(contains('数据')));
      expect(last['screens'].join(' '), isNot(contains('数据')));
      expect(end.completed, finish);
      expect(end.collected, ['[7] 仅采集到的数据', '第二批数据']);
      expect(end.evidence, finish ? ['  [1] 页面3'] : isEmpty);
      expect(end.message, contains('采集数据（资料）：\n[7] 仅采集到的数据\n\n第二批数据'));
    });
  }

  for (final field in ['evidence', 'evidence_rows']) {
    test('a $field quote from the old screen cannot confirm the action', () async {
      final run = _Run();
      final end = await run.run(
        (_) => Stream.value('{"do":"read"}\n{"done":true,"$field":["[1] 首页"]}\n'),
        (_, _) => PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(2, '另一页')),
      );
      expect(end.completed, isFalse);
      expect(end.reason, contains('缺少完成证据'));
    });
  }

  test('repeated screen stays inject soft stall_warning without killing the task and reset on progress', () async {
    final run = _Run();
    final end = await run.run(
      (round) {
        if (round <= 3) return Stream.value('{"do":"tap","on":{"text":"无响应按钮"}}\n');
        if (round == 4) return Stream.value('{"do":"tap","on":{"text":"换入口"}}\n');
        return Stream.value('{"done":true,"evidence":["[1] 目标页"]}\n');
      },
      (_, n) => n <= 3
          ? PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(n + 1, '首页'))
          : PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(n + 1, '目标页')),
      maxSteps: 10,
    );
    expect(end.completed, isTrue);
    expect(end.evidence, ['  [1] 目标页']);
    expect(run.requests, hasLength(5));

    // Rounds 1..3 have <3 repeated stays -> no stall_warning yet.
    expect((jsonDecode(run.requests[2]) as Map).containsKey('stall_warning'), isFalse);
    // Round 4 sees 3 repeated stays -> soft stall_warning injected, task keeps running!
    final round4 = jsonDecode(run.requests[3]) as Map;
    expect(round4['stall_warning'], contains('禁止重复同一动作'));
    // Round 5 after advancing to new screen -> stall_warning automatically cleared.
    final round5 = jsonDecode(run.requests[4]) as Map;
    expect(round5.containsKey('stall_warning'), isFalse);
  });

  test('consecutive recoverable failures inject stall_warning and failed_attempts and clear after recovery', () async {
    final run = _Run();
    final end = await run.run(
      (round) {
        if (round <= 2) return Stream.value('{"do":"tap","on":{"text":"旧按钮"}}\n');
        if (round == 3) return Stream.value('{"do":"tap","on":{"text":"新入口"}}\n');
        return Stream.value('{"done":true,"evidence":["[1] 已完成"]}\n');
      },
      (_, n) => n <= 2
          ? PhoneOperatorStepResult(PhoneOperatorOutcome.notFound, _screen(n + 1, '首页'), detail: '未找到旧按钮')
          : PhoneOperatorStepResult(PhoneOperatorOutcome.done, _screen(n + 1, '已完成')),
      maxSteps: 10,
    );
    expect(end.completed, isTrue);
    expect(run.requests, hasLength(4));

    final round3 = jsonDecode(run.requests[2]) as Map;
    expect(round3['stall_warning'], contains('连续失败 2 次'));
    expect((round3['failed_attempts'] as List).join(' '), contains('未找到旧按钮'));

    final round4 = jsonDecode(run.requests[3]) as Map;
    expect(round4.containsKey('stall_warning'), isFalse);
    expect(round4.containsKey('failed_attempts'), isFalse);
  });
}
