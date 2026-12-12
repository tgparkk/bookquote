// `GoRouter.refreshListenable`에 Stream을 어댑팅하는 표준 cookbook 패턴.
// auth state stream의 어떤 이벤트든 들어오면 `notifyListeners()`를 호출해
// `redirect`가 재평가되도록 한다.
//
// 출처: go_router 공식 example의 `GoRouterRefreshStream` 클래스.

import 'dart:async';

import 'package:flutter/foundation.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    // Supabase auth 스트림은 토큰 자동 갱신이 일시적으로 실패하면
    // (`AuthRetryableFetchException`, 5xx·네트워크 오류) 세션은 유지한 채
    // 에러 이벤트를 흘린다. onError가 없으면 처리되지 않은 비동기 에러가 되어
    // Crashlytics에 fatal로 기록되므로, 여기서 받아 무시한다 — gotrue가 다음
    // 갱신 틱에서 스스로 재시도한다.
    _subscription = stream.asBroadcastStream().listen(
      (_) => notifyListeners(),
      onError: (Object error, StackTrace stack) {
        if (kDebugMode) debugPrint('[router] auth stream error: $error');
      },
    );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
