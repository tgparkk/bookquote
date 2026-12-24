// 독서 결산 화면 — 축소 미리보기를 넘겨 보고, 장별·전체를 PNG로 공유.
//
// 미리보기(`PageView`)는 보이는 장만 그리므로, 캡처는 화면 밖 "캡처 무대"에 모든 장을
// 1080×1920 그대로 그려 둔 `RepaintBoundary`에서 한다(전체 공유 = 무대의 장 전부).
// 표지는 진입 때 미리 받아 두고(최대 15초 대기), 못 받은 표지는 제목 글자 칸으로 찍힌다.
// 통계가 바뀌어(서재 갱신 등) 새로 보이게 된 표지는 그때 더 받는다.

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_semantic_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_snackbar.dart';
import '../../../core/ui/app_status_view.dart';
import '../../book/state/book_providers.dart';
import '../../book/domain/book.dart';
import '../../card_editor/data/card_renderer.dart';
import '../../card_editor/data/share_service.dart' show CardShareException;
import '../../card_editor/presentation/widgets/card_cover_image.dart';
import '../../profile/data/profile_repository.dart';
import '../data/wrapped_share.dart';
import '../domain/reading_wrapped.dart';
import '../state/wrapped_providers.dart';
import 'slides/covers_slide.dart';
import 'slides/wrapped_slide.dart';

/// 공유 전 표지 대기 상한(인용구 카드 6초보다 길게 — 표지 최대 20장).
const Duration kWrappedCoverWait = Duration(seconds: 15);

/// 미리 받을 표지 URL — 격자에 실제로 보이는 책(최대 20) + 가장 많이 인용한 책.
Set<String> wrappedPrecacheUrls(WrappedStats stats) {
  String? url(Book? b) {
    final u = b?.coverUrl?.trim() ?? '';
    return u.isEmpty ? null : u;
  }

  return <String>{
    for (final b in wrappedVisibleCovers(stats.finishedBooks)) ?url(b),
    ?url(stats.mostQuotedBook),
  };
}

class WrappedScreen extends ConsumerStatefulWidget {
  const WrappedScreen({super.key});

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen> {
  final _pageController = PageController();
  final _captureKeys = <WrappedSlide, GlobalKey>{
    for (final s in WrappedSlide.values) s: GlobalKey(),
  };
  int _index = 0;
  bool _sharing = false;

  /// 지금 공유 중인 것이 [전체 공유]인지 — 진행 표시를 누른 버튼 자리에 띄운다.
  bool _sharingAll = false;

  /// 미리 받기를 시작한 표지 URL — 같은 표지는 다시 받지 않는다.
  final _precachedUrls = <String>{};
  Future<void>? _covers;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// 격자에 보이는 표지(+ 가장 많이 인용한 책) 중 아직 안 받은 것을 미리 받기 시작한다.
  /// 공유는 지금까지 시작한 것 전부를 기다린다([_covers]).
  void _precacheCovers(WrappedStats stats) {
    final fresh = wrappedPrecacheUrls(stats).difference(_precachedUrls);
    if (fresh.isEmpty) return;
    _precachedUrls.addAll(fresh);
    // build 중에 precacheImage(context)를 부르지 않도록 다음 프레임에 시작.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final earlier = _covers;
      _covers = Future.wait<void>([
        ?earlier,
        for (final u in fresh) precacheCardImages(context, u),
      ]);
    });
  }

  void _retry() {
    // 서재 조회가 실패했으면 그것부터 다시 — 결산은 그 결과를 기다린다.
    ref.invalidate(myLibraryProvider);
    ref.invalidate(wrappedStatsProvider);
  }

  Future<void> _share(
    WrappedStats stats,
    List<WrappedSlide> slides, {
    required bool all,
  }) async {
    if (_sharing) return;
    setState(() {
      _sharing = true;
      _sharingAll = all;
    });
    try {
      await (_covers ?? Future<void>.value()).timeout(
        kWrappedCoverWait,
        onTimeout: () {},
      );
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      final files = <XFile>[];
      for (final s in slides) {
        files.add(
          await renderCardPng(
            boundaryKey: _captureKeys[s]!,
            ratio: CardRatio.story,
          ),
        );
      }
      await shareWrappedImages(
        files: files,
        text: buildWrappedShareText(stats.year),
      );
    } on CardRenderException {
      if (mounted) showAppSnackBar(context, '이미지를 만들지 못했어요. 다시 시도해 주세요.');
    } on CardShareException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } catch (e, st) {
      // 예상 못 한 오류도 사용자에겐 알리고, 진단은 Crashlytics에 non-fatal로
      // (FlutterError.onError는 fatal로 기록해 크래시 없는 비율을 깎는다).
      if (mounted) showAppSnackBar(context, '공유하지 못했어요. 다시 시도해 주세요.');
      _recordNonFatal(e, st);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final year = wrappedYearFor(ref.watch(wrappedClockProvider)());
    final statsAsync = ref.watch(wrappedStatsProvider);
    final displayName = ref.watch(myProfileProvider).value?.displayName;
    final stats = statsAsync.value;
    final slides = stats?.slides ?? const <WrappedSlide>[];

    return Scaffold(
      appBar: AppBar(
        title: Text('$year 독서 결산'),
        actions: <Widget>[
          if (stats != null && slides.isNotEmpty && !statsAsync.hasError)
            TextButton(
              onPressed: _sharing
                  ? null
                  : () => _share(stats, slides, all: true),
              child: _sharing && _sharingAll
                  ? const _SharingSpinner()
                  : const Text('전체 공유'),
            ),
        ],
      ),
      body: statsAsync.when(
        // 서재가 바뀌어 다시 계산하는 동안엔 보던 결산을 그대로 — 캡처 무대가 사라지면
        // 진행 중인 공유가 실패한다.
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => AppStatusView(
          subtitle: '결산을 불러오지 못했어요.',
          gapBeforeActions: AppSpacing.s3,
          actions: <Widget>[
            OutlinedButton(onPressed: _retry, child: const Text('다시 시도')),
          ],
        ),
        data: (stats) {
          if (stats.slides.isEmpty) {
            return _EmptyView(
              year: year,
              // 1월 — 결산은 작년 것이라, 오늘 날짜로 담으면 채워지지 않는다.
              isLastYear: year < ref.read(wrappedClockProvider)().year,
            );
          }
          _precacheCovers(stats);
          return _body(stats, displayName);
        },
      ),
    );
  }

  Widget _body(WrappedStats stats, String? displayName) {
    final slides = stats.slides;
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    return Stack(
      children: <Widget>[
        // 캡처 무대 — 화면 밖, 장마다 1080×1920 그대로.
        Positioned(
          left: -10000,
          top: 0,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final s in slides)
                    RepaintBoundary(
                      key: _captureKeys[s],
                      child: WrappedSlideCanvas(
                        slide: s,
                        stats: stats,
                        displayName: displayName,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Column(
          children: <Widget>[
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.all(AppSpacing.s4),
                  child: Center(
                    child: FittedBox(
                      child: WrappedSlideCanvas(
                        slide: slides[i],
                        stats: stats,
                        displayName: displayName,
                        onBookTap: (b) => context.push('/book/${b.id}'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            WrappedPageDots(count: slides.length, index: _index),
            const SizedBox(height: AppSpacing.s3),
            FilledButton.icon(
              onPressed: _sharing
                  ? null
                  : () => _share(stats, [
                      slides[_index.clamp(0, slides.length - 1)],
                    ], all: false),
              icon: _sharing && !_sharingAll
                  ? const _SharingSpinner()
                  : const Icon(Icons.ios_share, size: 18),
              label: const Text('이 장 공유하기'),
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(
              '도서 정보 제공: YES24',
              style: textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceSubtle,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
          ],
        ),
      ],
    );
  }
}

/// 처리한 오류를 Crashlytics에 non-fatal로. Firebase가 없으면(웹·테스트) 조용히 넘어간다.
void _recordNonFatal(Object error, StackTrace stack) {
  if (kIsWeb) return;
  try {
    FirebaseCrashlytics.instance
        .recordError(error, stack, reason: 'wrapped share', fatal: false)
        .ignore();
  } catch (_) {}
}

/// 공유 중 표시 — 누른 버튼 자리에 작게.
class _SharingSpinner extends StatelessWidget {
  const _SharingSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 16,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// 페이지 점(● ○ ○).
class WrappedPageDots extends StatelessWidget {
  const WrappedPageDots({super.key, required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        for (var i = 0; i < count; i++)
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == index ? colors.onSurface : colors.border,
            ),
          ),
      ],
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.year, required this.isLastYear});

  final int year;
  final bool isLastYear;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '$year년에 다 읽은 책을 담으면 결산을 만들어 드려요',
              textAlign: TextAlign.center,
              style: textTheme.bodyLarge,
            ),
            if (isLastYear) ...[
              const SizedBox(height: AppSpacing.s2),
              Text(
                '작년에 읽은 책은 완독일을 $year년 날짜로 골라 주세요.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: AppSpacing.s4),
            FilledButton(
              onPressed: () => context.go('/library'),
              child: const Text('서재로'),
            ),
          ],
        ),
      ),
    );
  }
}
