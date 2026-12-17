// 필수 업데이트 화면 — 기준 파일의 최소 버전보다 낮으면 앱 대신 이것만 보인다.
//
// 다른 탈출구는 없다(뒤로 가기 = 앱 종료). 문구는 기준 파일의 `message`, 없으면 기본 문구.

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_status_view.dart';
import '../../../core/ui/store_listing.dart';

const String kUpdateRequiredDefaultMessage =
    '이 버전에서 문제가 확인돼 업데이트가 필요해요.\n최신 버전으로 업데이트해 주세요.';

class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key, this.message});

  /// 기준 파일의 이유 문구. null이면 [kUpdateRequiredDefaultMessage].
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: AppStatusView(
            icon: Icons.system_update_alt,
            title: '업데이트가 필요해요',
            subtitle: message ?? kUpdateRequiredDefaultMessage,
            gapBeforeActions: AppSpacing.s6,
            actions: <Widget>[
              FilledButton(
                onPressed: () => openStoreListing(context),
                child: const Text('업데이트'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
