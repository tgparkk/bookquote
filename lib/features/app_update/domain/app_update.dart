// 업데이트 안내 — 기준 버전 해석과 판정(순수 함수).
//
// 설계: docs/superpowers/specs/2026-12-17-update-prompt-design.md §6.1~6.2.
// 비교는 versionCode(전역 단조 증가 정수)만 한다. 기준이 이상하면 "정책 없음"으로
// 보고 아무도 막지 않는다(fail-open).

/// 기준 파일(`docs/app-version.json`)의 한 플랫폼 값.
typedef AppVersionPolicy = ({
  int latestVersionCode,
  int minVersionCode,
  String? message,
});

/// 판정 결과 — 안내 없음 / 권장(닫을 수 있음) / 필수(앱을 막음).
enum AppUpdateStatus { none, recommended, required }

/// 기준 파일 JSON에서 [platform] 값을 꺼낸다. 형식이 하나라도 어긋나면 null.
///
/// 정수는 JSON 정수만(`'24'`·`24.5` 거부), 둘 다 0 이상, `min ≤ latest`.
/// `message`는 비어 있지 않은 문자열일 때만 쓰고 그 외엔 null(정책은 유효).
AppVersionPolicy? parseAppVersionPolicy(
  Object? json, {
  String platform = 'android',
}) {
  if (json is! Map) return null;
  final entry = json[platform];
  if (entry is! Map) return null;
  final latest = entry['latest_version_code'];
  final min = entry['min_version_code'];
  if (latest is! int || min is! int) return null;
  if (latest < 0 || min < 0 || min > latest) return null;
  final message = entry['message'];
  return (
    latestVersionCode: latest,
    minVersionCode: min,
    message: message is String && message.trim().isNotEmpty ? message : null,
  );
}

/// 현재 versionCode와 정책으로 판정. 둘 중 하나라도 모르면 [AppUpdateStatus.none].
AppUpdateStatus updateStatusFor(
  int? currentVersionCode,
  AppVersionPolicy? policy,
) {
  if (currentVersionCode == null || policy == null) {
    return AppUpdateStatus.none;
  }
  if (currentVersionCode < policy.minVersionCode) {
    return AppUpdateStatus.required;
  }
  if (currentVersionCode < policy.latestVersionCode) {
    return AppUpdateStatus.recommended;
  }
  return AppUpdateStatus.none;
}
