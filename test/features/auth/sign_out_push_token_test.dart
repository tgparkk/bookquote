// 로그아웃하면 이 기기의 푸시 토큰이 서버에서 지워지는지.
//
// device_tokens는 로그인한 본인만 지울 수 있다(RLS). 세션이 먼저 사라지면 삭제가 0행으로
// 조용히 끝나서, 로그아웃한 기기에 이전 계정의 알림이 계속 간다.

import 'dart:async';
import 'dart:convert';

import 'package:bookquote/core/supabase/supabase_init.dart';
import 'package:bookquote/features/auth/auth_controller.dart';
import 'package:bookquote/features/notifications/data/push_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _expiresAt =
    DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;

String _part(Map<String, Object> json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
final _userToken = '${_part({'alg': 'HS256', 'typ': 'JWT'})}.'
    '${_part({'sub': 'u1', 'exp': _expiresAt})}.sig';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 서버의 device_tokens.
  late Set<String> serverTokens;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'anon',
      debug: false,
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      httpClient: MockClient((req) async {
        final isOwner = req.headers['Authorization'] == 'Bearer $_userToken';
        if (req.method == 'DELETE' &&
            req.url.path == '/rest/v1/device_tokens' &&
            isOwner) {
          serverTokens
              .remove(req.url.queryParameters['token']!.replaceFirst('eq.', ''));
        }
        return http.Response('', 204, request: req);
      }),
    );
    debugSupabaseReady = true;
  });

  tearDownAll(() async {
    debugSupabaseReady = false;
    await Supabase.instance.dispose();
  });

  setUp(() async {
    serverTokens = {'this-phone', 'other-phone'};
    await supabase.auth.recoverSession(
      jsonEncode({
        'access_token': _userToken,
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': _expiresAt,
        'user': {
          'id': 'u1',
          'aud': 'authenticated',
          'app_metadata': <String, Object>{},
          'user_metadata': <String, Object>{},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
  });

  ProviderContainer containerWith(PushService push) {
    final container = ProviderContainer(
      overrides: [pushServiceProvider.overrideWithValue(push)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('로그아웃하면 이 기기의 토큰만 서버에서 지워진다', () async {
    final container =
        containerWith(PushService.withToken(() async => 'this-phone'));

    await container.read(authControllerProvider.notifier).signOut();

    expect(supabase.auth.currentSession, isNull);
    expect(serverTokens, {'other-phone'});
  });

  test('토큰 조회가 끝나지 않아도 로그아웃은 된다', () {
    final container =
        containerWith(PushService.withToken(() => Completer<String?>().future));

    fakeAsync((async) {
      container.read(authControllerProvider.notifier).signOut();
      async.elapse(const Duration(seconds: 5));

      expect(supabase.auth.currentSession, isNull);
    });
  });
}
