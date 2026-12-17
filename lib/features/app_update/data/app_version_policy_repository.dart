// 업데이트 안내 — 기준 파일 조회.
//
// 기준 값은 Supabase와 무관한 GitHub Pages 정적 파일이다(설계 §4 A1) — Supabase 키·주소가
// 바뀌어 옛 앱이 고장 나도 안전장치는 읽혀야 하므로. 이 주소는 설치된 앱에 영원히
// 고정되니 바꾸지 않는다(저장소 이름·GitHub 사용자명 변경 금지).

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/app_update.dart';

/// 기준 파일 — 저장소 `docs/app-version.json`(main `/docs` → GitHub Pages).
const String kAppVersionPolicyUrl =
    'https://tgparkk.github.io/bookquote/app-version.json';

class AppVersionPolicyRepository {
  AppVersionPolicyRepository({
    http.Client? client,
    this.timeout = const Duration(seconds: 5),
  }) : _client = client;

  final http.Client? _client;
  final Duration timeout;

  /// 안드로이드 정책. 네트워크·HTTP·JSON·형식 오류는 모두 null(예외를 던지지 않음).
  Future<AppVersionPolicy?> fetch() async {
    try {
      final uri = Uri.parse(kAppVersionPolicyUrl);
      final client = _client;
      final resp = await (client == null ? http.get(uri) : client.get(uri))
          .timeout(timeout);
      if (resp.statusCode != 200) return null;
      return parseAppVersionPolicy(jsonDecode(utf8.decode(resp.bodyBytes)));
    } catch (_) {
      return null;
    }
  }
}
