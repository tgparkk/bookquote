// 업데이트 안내 — 기준 버전 해석과 판정(순수 함수).
import 'package:bookquote/features/app_update/domain/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _android(Map<String, Object?> v) => {'android': v};

void main() {
  group('updateStatusFor', () {
    const p = (latestVersionCode: 24, minVersionCode: 22, message: null);

    test('최소 미만 → required', () {
      expect(updateStatusFor(21, p), AppUpdateStatus.required);
    });

    test('최소 이상·최신 미만 → recommended', () {
      expect(updateStatusFor(22, p), AppUpdateStatus.recommended);
      expect(updateStatusFor(23, p), AppUpdateStatus.recommended);
    });

    test('최신 이상(개발 빌드 25 포함) → none', () {
      expect(updateStatusFor(24, p), AppUpdateStatus.none);
      expect(updateStatusFor(25, p), AppUpdateStatus.none);
    });

    test('현재 버전 모름·정책 없음 → none', () {
      expect(updateStatusFor(null, p), AppUpdateStatus.none);
      expect(updateStatusFor(10, null), AppUpdateStatus.none);
    });
  });

  group('parseAppVersionPolicy', () {
    test('정상', () {
      expect(
        parseAppVersionPolicy(
          _android({
            'latest_version_code': 24,
            'min_version_code': 0,
            'message': null,
          }),
        ),
        (latestVersionCode: 24, minVersionCode: 0, message: null),
      );
    });

    test('message 문자열은 그대로, 빈 문자열·다른 타입은 null', () {
      expect(
        parseAppVersionPolicy(
          _android({
            'latest_version_code': 24,
            'min_version_code': 24,
            'message': '검색이 바뀌었어요',
          }),
        )!.message,
        '검색이 바뀌었어요',
      );
      expect(
        parseAppVersionPolicy(
          _android({
            'latest_version_code': 24,
            'min_version_code': 0,
            'message': '  ',
          }),
        )!.message,
        isNull,
      );
      expect(
        parseAppVersionPolicy(
          _android({
            'latest_version_code': 24,
            'min_version_code': 0,
            'message': 3,
          }),
        )!.message,
        isNull,
      );
    });

    test('message 키가 없어도 된다', () {
      expect(
        parseAppVersionPolicy(
          _android({'latest_version_code': 24, 'min_version_code': 0}),
        ),
        (latestVersionCode: 24, minVersionCode: 0, message: null),
      );
    });

    test('이상한 정책은 null — 아무도 막지 않는다', () {
      for (final bad in <Object?>[
        null,
        'x',
        <Object?>[],
        <String, Object?>{},
        {
          'ios': {'latest_version_code': 1, 'min_version_code': 0},
        },
        {'android': 'x'},
        _android({'latest_version_code': 24, 'min_version_code': 30}),
        _android({'latest_version_code': -1, 'min_version_code': 0}),
        _android({'latest_version_code': 24, 'min_version_code': -1}),
        _android({'latest_version_code': '24', 'min_version_code': 0}),
        _android({'latest_version_code': 24}),
        _android({'latest_version_code': 24.5, 'min_version_code': 0}),
      ]) {
        expect(parseAppVersionPolicy(bad), isNull, reason: '$bad');
      }
    });

    test('다른 플랫폼 키를 고를 수 있다', () {
      expect(
        parseAppVersionPolicy({
          'ios': {'latest_version_code': 3, 'min_version_code': 1},
        }, platform: 'ios'),
        (latestVersionCode: 3, minVersionCode: 1, message: null),
      );
    });
  });
}
