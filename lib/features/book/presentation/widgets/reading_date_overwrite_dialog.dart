// 이미 적어 둔 시작일·완독일을 오늘로 덮어쓰기 전 확인.
//
// 오늘 날짜를 한 탭에 적는 진입점(서재 길게 누르기 · 홈 [시작한 책 알려주기] ·
// 서재 [책 추가])이 함께 쓴다. 한번 덮으면 예전 날짜를 되돌릴 수 없어서다. 책
// 상세의 날짜 행은 날짜가 있으면 칩을 눌러 직접 고치는 방식이라 해당 없음.

import 'package:flutter/material.dart';

import '../../data/book_repository.dart';
import '../../domain/reading_dates.dart';

/// [bookId]의 [kind] 날짜를 오늘로 적어도 되면 true.
///
/// 다른 날짜가 이미 있으면 그 날짜를 보여 주고 묻는다. [그대로 두기]·바깥 탭·화면
/// 이탈은 false. 날짜 조회 실패는 그대로 던진다 — 모르는 채로 덮어쓰지 않게.
Future<bool> confirmReadingDateToday(
  BuildContext context,
  BookRepository repo, {
  required String bookId,
  required ReadingDateKind kind,
}) async {
  final dates = await repo.getReadingDates(bookId);
  if (!context.mounted) return false;

  final started = kind == ReadingDateKind.started;
  final current = started ? dates.startedAt : dates.finishedAt;
  final today = DateUtils.dateOnly(DateTime.now());
  if (current == null || DateUtils.isSameDay(current, today)) return true;
  // 완독일이 오늘보다 앞이면 시작일을 오늘로 못 바꾼다(DB CHECK) — 물어봐도 실패할
  // 일이라 묻지 않고 저장 단계의 오류 안내에 맡긴다. 기존 날짜는 남는다.
  final finishedAt = dates.finishedAt;
  if (started && finishedAt != null && finishedAt.isBefore(today)) return true;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(started ? '시작일을 오늘로 바꿀까요?' : '완독일을 오늘로 바꿀까요?'),
      content: Text(
        '지금은 ${current.year}년 ${current.month}월 ${current.day}일로 적혀 있어요.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('그대로 두기'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('오늘로 바꾸기'),
        ),
      ],
    ),
  );
  return ok == true && context.mounted;
}
