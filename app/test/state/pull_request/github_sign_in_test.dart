import 'dart:convert';

import 'package:dsh_app/remote/secret_store.dart';
import 'package:dsh_app/state/pull_request/pull_request_state.dart';
import 'package:dsh_app/state/workshop_account_state.dart';
import 'package:dsh_app/workshop/workshop_http.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _GitHub extends WorkshopHttp {
  final calls = <String>[];

  @override
  Future<WorkshopResponse> request(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    calls.add('$method $url');
    if (url.path == '/login/device/code') {
      expect(Uri.splitQueryString(utf8.decode(body!))['scope'], 'repo');
    }
    final data = switch (url.path) {
      '/api/workshop/v1/capabilities' => {
        'account': {'origin': url.origin, 'clientId': 'test'},
      },
      '/login/device/code' => {
        'device_code': 'fixture',
        'user_code': 'ABCD',
        'expires_in': 60,
        'verification_uri': 'https://github.com/login/device',
      },
      '/login/oauth/access_token' => {'access_token': 'fixture'},
      '/user' => {'id': 7, 'login': 'octocat'},
      _ => fail('Unexpected endpoint: $url'),
    };
    return WorkshopResponse(status: 200, body: Stream.value(utf8.encode(jsonEncode(data))));
  }
}

void main() {
  test('PR sign-in uses the device flow without checking stars or opening the workshop', () async {
    final http = _GitHub();
    final store = MemorySecretStore();
    final container = ProviderContainer(
      overrides: [
        workshopHttpFactoryProvider.overrideWithValue((_) => http),
        workshopAccountStoreProvider.overrideWithValue(store),
        workshopAccountWaitProvider.overrideWithValue((_) async {}),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(pullRequestAccountProvider.notifier);
    await controller.ready;
    await controller.startSignIn();
    expect(container.read(pullRequestAccountProvider).login, 'octocat');
    expect(store.values.keys, [pullRequestAccountKey]);
    expect(http.calls, [
      'GET https://go.chimneys.ai/api/workshop/v1/capabilities',
      'POST https://github.com/login/device/code',
      'POST https://github.com/login/oauth/access_token',
      'GET https://api.github.com/user',
    ]);
    await controller.signOut();
    expect(store.values, isEmpty);
  });
}
