// 업데이트 안내 — 기준 파일 조회(GitHub Pages)와 저장소의 기준 파일 형식.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bookquote/features/app_update/data/app_version_policy_repository.dart';
import 'package:bookquote/features/app_update/domain/app_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AppVersionPolicyRepository _repo(http.Response response) =>
    AppVersionPolicyRepository(client: MockClient((_) async => response));

void main() {
  test('200 + 정상 JSON → 정책, 주소는 고정 URL', () async {
    Uri? called;
    final repo = AppVersionPolicyRepository(
      client: MockClient((req) async {
        called = req.url;
        return http.Response(
          '{"android":{"latest_version_code":24,"min_version_code":0,"message":null}}',
          200,
        );
      }),
    );

    expect(await repo.fetch(), (
      latestVersionCode: 24,
      minVersionCode: 0,
      message: null,
    ));
    expect(called.toString(), kAppVersionPolicyUrl);
    expect(
      kAppVersionPolicyUrl,
      'https://tgparkk.github.io/bookquote/app-version.json',
    );
  });

  test('한글 문구는 UTF-8 그대로', () async {
    final repo = _repo(
      http.Response.bytes(
        utf8.encode(
          '{"android":{"latest_version_code":25,"min_version_code":25,'
          '"message":"검색이 바뀌었어요"}}',
        ),
        200,
      ),
    );
    expect((await repo.fetch())?.message, '검색이 바뀌었어요');
  });

  test('404·깨진 JSON·이상한 정책 → null', () async {
    expect(await _repo(http.Response('nope', 404)).fetch(), isNull);
    expect(await _repo(http.Response('{', 200)).fetch(), isNull);
    expect(
      await _repo(
        http.Response(
          '{"android":{"latest_version_code":1,"min_version_code":5}}',
          200,
        ),
      ).fetch(),
      isNull,
    );
  });

  test('네트워크 예외 → null (밖으로 던지지 않음)', () async {
    final repo = AppVersionPolicyRepository(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(await repo.fetch(), isNull);
  });

  test('응답이 늦으면 타임아웃 → null', () async {
    final repo = AppVersionPolicyRepository(
      client: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 20),
    );
    expect(await repo.fetch(), isNull);
  });

  test('저장소의 docs/app-version.json은 올바른 정책이다 — latest는 pubspec 빌드 번호 이하', () {
    final json = jsonDecode(File('docs/app-version.json').readAsStringSync());
    final policy = parseAppVersionPolicy(json);
    expect(policy, isNotNull);
    expect(policy!.minVersionCode, lessThanOrEqualTo(policy.latestVersionCode));
    // 형식은 맞는데 숫자가 틀린 값(25 → 250)은 앱이 막을 수 없다 — 아직 없는 버전 금지.
    final build = int.parse(
      RegExp(
        r'^version:\s*[\d.]+\+(\d+)\s*$',
        multiLine: true,
      ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!,
    );
    expect(policy.latestVersionCode, lessThanOrEqualTo(build));
  });
}
