// 업데이트 안내 — 앱 전역 확인 상태(간격·실패 시 판정 유지)와 배너 닫기 기억.
import 'package:bookquote/features/app_update/data/app_version_policy_repository.dart';
import 'package:bookquote/features/app_update/domain/app_update.dart';
import 'package:bookquote/features/app_update/state/app_update_providers.dart';
import 'package:bookquote/features/me/state/me_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo implements AppVersionPolicyRepository {
  _FakeRepo(this.results);

  /// 차례로 돌려줄 값. 다 쓰면 마지막 값을 반복.
  final List<AppVersionPolicy?> results;
  int calls = 0;

  @override
  Future<AppVersionPolicy?> fetch() async {
    final r = results[calls < results.length ? calls : results.length - 1];
    calls++;
    return r;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppVersionPolicy _policy({int latest = 24, int min = 0, String? message}) =>
    (latestVersionCode: latest, minVersionCode: min, message: message);

void main() {
  late DateTime now;
  setUp(() => now = DateTime(2026, 12, 20, 9));

  ProviderContainer container(
    _FakeRepo repo, {
    bool enabled = true,
    int? current = 23,
  }) {
    final c = ProviderContainer(
      overrides: [
        appVersionPolicyRepositoryProvider.overrideWithValue(repo),
        appUpdateCheckEnabledProvider.overrideWithValue(enabled),
        currentVersionCodeProvider.overrideWith((ref) async => current),
        appUpdateClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  AppUpdateController controller(ProviderContainer c) =>
      c.read(appUpdateControllerProvider.notifier);

  test('처음 상태는 안내 없음', () {
    final c = container(_FakeRepo([_policy()]));
    final s = c.read(appUpdateControllerProvider);
    expect(s.status, AppUpdateStatus.none);
    expect(s.policy, isNull);
  });

  test('최신 24·현재 23 → recommended, 정책 보관', () async {
    final c = container(_FakeRepo([_policy()]));
    await controller(c).check();
    final s = c.read(appUpdateControllerProvider);
    expect(s.status, AppUpdateStatus.recommended);
    expect(s.policy?.latestVersionCode, 24);
  });

  test('최소 24·현재 23 → required, 문구 보관', () async {
    final c = container(_FakeRepo([_policy(min: 24, message: '검색이 바뀌었어요')]));
    await controller(c).check();
    final s = c.read(appUpdateControllerProvider);
    expect(s.status, AppUpdateStatus.required);
    expect(s.policy?.message, '검색이 바뀌었어요');
  });

  test('1시간 안의 재확인은 조회하지 않고, 지나면 조회 / force는 항상', () async {
    final repo = _FakeRepo([_policy()]);
    final c = container(repo);
    await controller(c).check();
    expect(repo.calls, 1);

    now = now.add(const Duration(minutes: 59));
    await controller(c).check();
    expect(repo.calls, 1);

    now = now.add(const Duration(minutes: 2));
    await controller(c).check();
    expect(repo.calls, 2);

    await controller(c).check(force: true);
    expect(repo.calls, 3);
  });

  test('필수로 판정된 뒤 조회 실패(null)면 필수 유지', () async {
    final repo = _FakeRepo([_policy(min: 24), null]);
    final c = container(repo);
    await controller(c).check();
    expect(
      c.read(appUpdateControllerProvider).status,
      AppUpdateStatus.required,
    );

    now = now.add(const Duration(hours: 2));
    await controller(c).check();
    expect(repo.calls, 2);
    expect(
      c.read(appUpdateControllerProvider).status,
      AppUpdateStatus.required,
    );
  });

  test('기준이 풀리면(min 0) 다시 확인할 때 안내 없음으로', () async {
    final repo = _FakeRepo([_policy(min: 24), _policy(latest: 23)]);
    final c = container(repo);
    await controller(c).check();
    now = now.add(const Duration(hours: 2));
    await controller(c).check();
    expect(c.read(appUpdateControllerProvider).status, AppUpdateStatus.none);
  });

  test('조회가 실패하면 간격을 기다리지 않고 다음 확인 때 다시 조회', () async {
    final repo = _FakeRepo([null, _policy()]);
    final c = container(repo);
    await controller(c).check();
    expect(repo.calls, 1);

    now = now.add(const Duration(minutes: 1));
    await controller(c).check();
    expect(repo.calls, 2);
    expect(
      c.read(appUpdateControllerProvider).status,
      AppUpdateStatus.recommended,
    );
  });

  test('필수 화면 중엔 간격 없이 다시 조회 — 기준이 풀리면 바로 해제', () async {
    final repo = _FakeRepo([_policy(min: 24), _policy(latest: 23)]);
    final c = container(repo);
    await controller(c).check();
    expect(
      c.read(appUpdateControllerProvider).status,
      AppUpdateStatus.required,
    );

    now = now.add(const Duration(minutes: 1));
    await controller(c).check();
    expect(repo.calls, 2);
    expect(c.read(appUpdateControllerProvider).status, AppUpdateStatus.none);
  });

  test('처음 조회 실패면 안내 없음', () async {
    final repo = _FakeRepo([null]);
    final c = container(repo);
    await controller(c).check();
    expect(repo.calls, 1);
    expect(c.read(appUpdateControllerProvider).status, AppUpdateStatus.none);
  });

  test('안드로이드가 아니면 조회 자체를 안 한다', () async {
    final repo = _FakeRepo([_policy(min: 24)]);
    final c = container(repo, enabled: false);
    await controller(c).check(force: true);
    expect(repo.calls, 0);
    expect(c.read(appUpdateControllerProvider).status, AppUpdateStatus.none);
  });

  test('현재 버전을 못 읽으면 안내 없음', () async {
    final c = container(_FakeRepo([_policy(min: 24)]), current: null);
    await controller(c).check();
    expect(c.read(appUpdateControllerProvider).status, AppUpdateStatus.none);
  });

  test('같은 순간 두 번 불러도 조회는 한 번', () async {
    final repo = _FakeRepo([_policy()]);
    final c = container(repo);
    await Future.wait([controller(c).check(), controller(c).check()]);
    expect(repo.calls, 1);
  });

  test('현재 versionCode = 빌드 번호(숫자 아니면 null)', () async {
    Future<int?> codeFor(String build) async {
      final c = ProviderContainer(
        overrides: [
          appVersionProvider.overrideWith(
            (ref) async => (version: '1.5.5', buildNumber: build),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c.read(currentVersionCodeProvider.future);
    }

    expect(await codeFor('24'), 24);
    expect(await codeFor('abc'), isNull);
  });

  group('배너 닫기 기억', () {
    test('처음엔 닫은 값 없음', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await c.read(updateBannerDismissedProvider.future), isNull);
    });

    test('닫은 latest를 기억하고 새 컨테이너에서도 읽힌다', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(updateBannerDismissedProvider.future);

      await c.read(updateBannerDismissedProvider.notifier).dismiss(24);

      expect(c.read(updateBannerDismissedProvider).value, 24);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(kUpdateBannerDismissedPrefsKey), 24);

      final fresh = ProviderContainer();
      addTearDown(fresh.dispose);
      expect(await fresh.read(updateBannerDismissedProvider.future), 24);
    });
  });
}
