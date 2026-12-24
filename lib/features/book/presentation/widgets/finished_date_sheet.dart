// "언제 다 읽었나요?" 완독 시기 시트.
//
// 완독일이 없으면 독서 결산이 담은 시각을 완독 시점으로 써서, 작년에 읽은 책을
// 1월에 담으면 새해 책이 된다 — 완독으로 만드는 진입점에서 함께 묻는다.

import 'package:flutter/material.dart';

import '../../../../core/theme/app_semantic_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../domain/reading_dates.dart';

/// 시트의 답. `date`가 null이면 "기억이 안 나요".
typedef FinishedDateChoice = ({DateTime? date});

/// 읽기 날짜 [dates]를 기다렸다가 시트를 띄운다. 책 담기와 길게 누르기 [다 읽음]의
/// 공통 규칙 — 조회 실패는 그대로 던지고, 그 사이 화면이 사라지면 null.
Future<FinishedDateChoice?> askFinishedDate(
  BuildContext context,
  Future<ReadingDates> dates, {
  required String bookTitle,
}) async {
  final current = await dates;
  if (!context.mounted) return null;
  return showFinishedDateSheet(
    context,
    bookTitle: bookTitle,
    current: current.finishedAt,
    // 날짜가 이미 있으면 "날짜 없이"가 성립하지 않는다 — 시작일만 있으면 '읽는 중'으로
    // 남고(libraryStatusOf), 완독일이 있으면 그 날짜가 남는다.
    allowUnknown: current.isEmpty,
  );
}

/// 취소(바깥 탭·뒤로)는 null. [current]는 이미 적혀 있는 완독일.
Future<FinishedDateChoice?> showFinishedDateSheet(
  BuildContext context, {
  required String bookTitle,
  DateTime? current,
  bool allowUnknown = true,
}) {
  return showModalBottomSheet<FinishedDateChoice>(
    context: context,
    backgroundColor: context.colors.surfaceSheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => SafeArea(
      child: _FinishedDateBody(
        bookTitle: bookTitle,
        current: current,
        allowUnknown: allowUnknown,
      ),
    ),
  );
}

class _FinishedDateBody extends StatelessWidget {
  const _FinishedDateBody({
    required this.bookTitle,
    required this.current,
    required this.allowUnknown,
  });

  final String bookTitle;
  final DateTime? current;
  final bool allowUnknown;

  Future<void> _pickDate(BuildContext context) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final initial = current;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial == null || initial.isAfter(today) ? today : initial,
      firstDate: DateTime(1900),
      lastDate: today,
    );
    // 달력에서 취소하면 시트에 남는다.
    if (picked == null || !context.mounted) return;
    Navigator.of(context).pop((date: DateUtils.dateOnly(picked)));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final subtle = textTheme.bodySmall?.copyWith(
      color: context.colors.onSurfaceSubtle,
    );
    final date = current;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: AppSpacing.s3),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: context.colors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
            child: Column(
              children: [
                Text('언제 다 읽었나요?', style: textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  bookTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: subtle,
                ),
                if (date != null) ...[
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    '지금은 ${date.year}년 ${date.month}월 ${date.day}일로 적혀 있어요.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          _ChoiceTile(
            emoji: '✅',
            label: '오늘',
            onTap: () => Navigator.of(context)
                .pop((date: DateUtils.dateOnly(DateTime.now()))),
          ),
          _ChoiceTile(
            emoji: '📅',
            label: '날짜 고르기',
            hint: '완독일을 적으면 그 해 독서 결산에 들어가요',
            onTap: () => _pickDate(context),
          ),
          if (allowUnknown)
            _ChoiceTile(
              emoji: '🤔',
              label: '기억이 안 나요',
              hint: '날짜 없이 완독으로만 담아요',
              onTap: () => Navigator.of(context).pop((date: null)),
            ),
          const SizedBox(height: AppSpacing.s2),
        ],
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.emoji,
    required this.label,
    required this.onTap,
    this.hint,
  });

  final String emoji;
  final String label;
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s4,
          vertical: AppSpacing.s3,
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: AppSpacing.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: textTheme.titleSmall),
                  if (hint != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      hint!,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceSubtle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.iconMuted),
          ],
        ),
      ),
    );
  }
}
