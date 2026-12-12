import 'dart:async';

import 'package:bookquote/app/go_router_refresh_stream.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthRetryableFetchException;

void main() {
  test('auth 스트림 에러(토큰 갱신 5xx)가 처리되지 않은 에러로 새지 않는다', () async {
    final uncaught = <Object>[];
    final controller = StreamController<Object>();
    late GoRouterRefreshStream refresh;
    var notified = 0;

    await runZonedGuarded(
      () async {
        refresh = GoRouterRefreshStream(controller.stream)
          ..addListener(() => notified++);
        controller.addError(
          AuthRetryableFetchException(message: 'error code: 526'),
        );
        await Future<void>.delayed(Duration.zero);
        // 에러 뒤에도 구독이 살아 있어 이벤트를 계속 받는다.
        controller.add(Object());
        await Future<void>.delayed(Duration.zero);
      },
      (error, _) => uncaught.add(error),
    );

    expect(uncaught, isEmpty);
    expect(notified, 1);
    refresh.dispose();
    await controller.close();
  });
}
