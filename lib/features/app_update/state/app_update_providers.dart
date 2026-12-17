// 업데이트 안내 — 앱 전역 확인 상태와 배너 닫기 기억.
//
// 확인은 게이트(`AppUpdateGate`)가 앱 시작·앞으로 올 때 부른다. 마지막으로 받아 온
// 지 1시간 안이면 건너뛴다(필수 화면 중엔 매번). 조회에 실패하면 판정을 바꾸지 않고
// 간격도 쓰지 않는다 — 처음엔 "안내 없음"이고, 한 번 필수로 판정됐으면 잠깐 오프라인이
// 됐다고 풀리지 않는다.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../me/state/me_providers.dart';
import '../data/app_version_policy_repository.dart';
import '../domain/app_update.dart';

/// 현재 판정과 그 근거 정책(권장 배너의 latest·필수 화면의 문구에 쓴다).
typedef AppUpdateState = ({AppUpdateStatus status, AppVersionPolicy? policy});

/// 앱이 다시 앞으로 왔을 때 다시 확인하는 최소 간격.
const Duration kAppUpdateRecheckInterval = Duration(hours: 1);

final appVersionPolicyRepositoryProvider = Provider<AppVersionPolicyRepository>(
  (_) => AppVersionPolicyRepository(),
);

/// 확인할 환경인지 — Play로만 배포하므로 안드로이드 앱에서만.
final appUpdateCheckEnabledProvider = Provider<bool>(
  (_) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
);

/// 현재 시각. 테스트에서 다시 확인 간격을 재려고 주입한다.
final appUpdateClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

/// 이 앱의 versionCode(`pubspec.yaml`의 `+N`). 못 읽으면 null.
final currentVersionCodeProvider = FutureProvider<int?>(retry: (_, _) => null, (
  ref,
) async {
  final info = await ref.watch(appVersionProvider.future);
  return int.tryParse(info.buildNumber);
});

class AppUpdateController extends Notifier<AppUpdateState> {
  /// 마지막으로 정책을 **받아 온** 시각 — 실패한 확인은 간격을 쓰지 않는다.
  DateTime? _lastFetchedAt;

  /// 진행 중인 확인 — 같은 순간 여러 번 불려도 조회는 한 번.
  Future<void>? _inFlight;

  @override
  AppUpdateState build() => (status: AppUpdateStatus.none, policy: null);

  /// 기준 파일을 읽어 판정한다. 마지막으로 받아 온 지 [kAppUpdateRecheckInterval]
  /// 안이면 건너뛴다 — 단 [force]이거나 필수 화면 중이면(기준이 풀렸는지 앞으로 올
  /// 때마다 본다) 바로 확인한다.
  Future<void> check({bool force = false}) {
    if (!ref.read(appUpdateCheckEnabledProvider)) return Future.value();
    final now = ref.read(appUpdateClockProvider)();
    final last = _lastFetchedAt;
    final recent =
        last != null && now.difference(last) < kAppUpdateRecheckInterval;
    if (!force && recent && state.status != AppUpdateStatus.required) {
      return Future.value();
    }
    return _inFlight ??= _fetchAndJudge(
      now,
    ).whenComplete(() => _inFlight = null);
  }

  Future<void> _fetchAndJudge(DateTime startedAt) async {
    int? current;
    try {
      current = await ref.read(currentVersionCodeProvider.future);
    } catch (_) {
      current = null;
    }
    final policy = await ref.read(appVersionPolicyRepositoryProvider).fetch();
    if (policy == null || !ref.mounted) return;
    _lastFetchedAt = startedAt;
    state = (status: updateStatusFor(current, policy), policy: policy);
  }
}

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
      AppUpdateController.new,
    );

/// 권장 배너를 닫은 latest versionCode(SharedPreferences).
const String kUpdateBannerDismissedPrefsKey = 'appUpdate.dismissedLatest';

class UpdateBannerDismissedNotifier extends AsyncNotifier<int?> {
  @override
  Future<int?> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(kUpdateBannerDismissedPrefsKey);
  }

  /// [latestVersionCode]에 대한 배너를 다시 띄우지 않는다. 더 높은 latest가 오면 다시 보인다.
  Future<void> dismiss(int latestVersionCode) async {
    state = AsyncData(latestVersionCode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kUpdateBannerDismissedPrefsKey, latestVersionCode);
  }
}

final updateBannerDismissedProvider =
    AsyncNotifierProvider<UpdateBannerDismissedNotifier, int?>(
      UpdateBannerDismissedNotifier.new,
    );
