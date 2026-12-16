# 2026 독서 결산 (Wrapped) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 올해 완독한 책으로 5장짜리 결산(표지·표지 모음·월별·남긴 문장·마무리)을 앱에서 넘겨 보고 장별/전체를 PNG로 공유한다.

**Architecture:** 집계는 순수 함수(`computeWrapped`)로 `listMyLibrary()` 결과 + 올해 인용구 날짜 목록에서 계산한다. 각 장은 기존 인용구 카드처럼 1080×1920 절대 크기 위젯이고, 화면은 축소 미리보기 `PageView` + 화면 밖 "캡처 무대"(장마다 `RepaintBoundary`)를 두어 기존 `renderCardPng`로 캡처한다. 진입점은 12/1~1/31에만 보이는 내 정보 타일과 홈 배너.

**Tech Stack:** Flutter 3.47.7 · Riverpod · go_router · share_plus · cached_network_image (모두 기존 의존성, 새 패키지 없음).

**Spec:** `docs/superpowers/specs/2026-12-17-reading-wrapped-design.md`

## Global Constraints

- Flutter는 `C:/Users/sttgp/AppData/Local/Temp/claude/s/239157973070/scratchpad/flutter_sdk/flutter/bin/flutter`(3.47.7). `pub get` 후 바뀌는 `pubspec.lock`·`analysis_options.yaml`은 커밋 전에 `git checkout --`으로 되돌린다.
- 새 패키지 추가 금지. 차트는 직접 그린다.
- 장 크기 `AppCardSize.story`(1080×1920). 장 위젯은 `Theme`/`context.colors`를 읽지 않는다(다크 모드와 무관하게 같은 PNG) — 색은 `AppColors` 상수만.
- 워터마크: 모든 장 하단 `CardWatermark(config: AppWatermark.forUser(displayName), …)`.
- 결산 연도 = 현지 시각 1월이면 전년도, 아니면 올해. 노출 기간 = 현지 시각 12/1~1/31.
- 완독 시점 = `finishedAt ?? addedAt.toLocal()` (상태가 `libraryStatusOf == finished`일 때만).
- 표지 격자 최대 20칸, 21권 이상이면 앞 19권 + 마지막 칸 `+{N-19}`.
- 정확한 문구: `나의 {Y} 독서` · `{N}권` · `총 {X}쪽`(천 단위 쉼표) · `쪽수 확인된 {n}권 기준` · `가장 많이 읽은 달: {M}월 ({K}권)` · `올해 남긴 문장 {Q}개` · `가장 많이 밑줄 그은 책` · `{Y+1}년에도 함께 읽어요` · `도서 정보 제공: YES24` · 빈 상태 `올해 완독한 책을 기록하면 결산을 만들어 드려요` · 홈 배너 `{Y} 독서 결산이 나왔어요` · 내 정보 타일 `{Y} 독서 결산`.
- 공유 텍스트: `나의 {Y} 독서 결산 · 책글귀\nhttps://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote&referrer=utm_source%3Dshare_card%26utm_campaign%3Dwrapped`
- 표지 미리 받기 대기 상한 15초. 못 받은 표지는 제목 전체 글자 칸.

## Review Focus

- 실기기에서 "전체 공유" PNG에 표지가 실제로 찍히는지(화면 밖 캡처 무대 + precache) — 자동 테스트로는 네트워크 이미지를 못 본다 → Task 6에서 내부 테스트 빌드로 대표 확인.
- 아주 긴 제목(40자+)이 글자 칸·남긴 문장 장에서 넘치지 않음 → Task 3 테스트.
- 완독 1권 사용자: 격자 1칸·막대 1개로도 장이 깨지지 않음 → Task 3 테스트.
- 1/1 00:30 KST(= 12/31 UTC)에 담은 날짜 없는 완독 책이 새해로 집계 → Task 1 테스트.
- 비로그인·기간 밖(2월)에는 진입점이 아예 안 보임 → Task 5 테스트.

---

### Task 1: 집계 도메인 (순수 함수)

**Files:**
- Create: `lib/features/wrapped/domain/reading_wrapped.dart`
- Test: `test/features/wrapped/reading_wrapped_test.dart`

**Interfaces:**
- Produces:
  - `int wrappedYearFor(DateTime nowLocal)`
  - `bool isWrappedSeason(DateTime nowLocal)` — 12월 또는 1월이면 true
  - `typedef QuoteStamp = ({String? bookId, DateTime createdAt});`
  - `enum WrappedSlide { cover, covers, monthly, quotes, outro }`
  - `class WrappedStats { final int year; final List<Book> finishedBooks; /* 완독 시점 오름차순 */ final int totalPages; final int booksWithPages; final List<int> monthly; /* 길이 12, [0]=1월 */ final int? peakMonth; /* 1~12, 0권이면 null */ final int quoteCount; final Book? mostQuotedBook; final int mostQuotedCount; List<WrappedSlide> get slides; }`
  - `WrappedStats computeWrapped({required int year, required List<LibraryEntry> library, required List<QuoteStamp> quotes})`

- [ ] **Step 1: Write the failing tests** — 이름과 단언:
  - `wrappedYearFor`: 2027-01-10 → 2026, 2026-12-17 → 2026, 2026-06-01 → 2026. `isWrappedSeason`: 12/1·1/31 → true, 2/1·11/30 → false.
  - `완독 판정·연도`: finishedAt 2026-03-02 → 포함, finishedAt 2025-12-30 → 제외, startedAt만 있음 → 제외, 날짜 없음 + readingStatus 'finished' + addedAt 2026-05-01 → 포함, 날짜 없음 + 'reading' → 제외.
  - `addedAt UTC 경계`: addedAt `DateTime.utc(2026,12,31,15,30)`, 날짜 없음 + 'finished' → `computeWrapped(year: addedAt.toLocal().year, …)`의 `finishedBooks.length == 1`이고 반대 연도는 0.
  - `순서`: 완독 시점 11월·2월·7월 → finishedBooks 제목 순서 2월·7월·11월.
  - `쪽수`: pageCount 300, null, 120 → totalPages 420, booksWithPages 2.
  - `월별·최다 달`: 3월 2권·8월 2권·1월 1권 → monthly[2]==2, monthly[7]==2, peakMonth == 8(동률이면 늦은 달). 0권 → peakMonth null.
  - `인용구`: 2026 인용구 3개(bookA 2, bookA는 library에 있음, bookId null 1) + 2025 인용구 1개 → quoteCount 3, mostQuotedBook == bookA, mostQuotedCount 2. 동률이면 가장 최근 인용의 책.
  - `slides`: 완독 0권 → `[]`; 완독 ≥1 + 인용구 0 → `[cover, covers, monthly, outro]`; 인용구 ≥1 → 5장 전부.

- [ ] **Step 2: Run test to verify it fails**
  Run: `<flutter> test test/features/wrapped/reading_wrapped_test.dart`
  Expected: FAIL — `reading_wrapped.dart` 없음.

- [ ] **Step 3: Implement** `computeWrapped` 등 위 Interfaces 그대로. 완독 시점 = `libraryStatusOf(e) == ReadingStatus.finished`일 때 `e.finishedAt ?? e.addedAt.toLocal()`. `mostQuotedBook`은 library의 책에서만 찾고 없으면 null(개수는 유지).

- [ ] **Step 4: Run test to verify it passes** — 같은 명령, 전부 PASS.

- [ ] **Step 5: Commit** — `feat(wrapped): 결산 집계 순수 함수 (연도·완독 판정·월별·인용구)`

---

### Task 2: 데이터 연결 (인용구 날짜 조회 + provider)

**Files:**
- Modify: `lib/features/quote/data/quote_repository.dart` (기존 `countMyQuotesByBook` 옆)
- Create: `lib/features/wrapped/state/wrapped_providers.dart`
- Test: `test/features/wrapped/wrapped_providers_test.dart`

**Interfaces:**
- Consumes: Task 1 `computeWrapped`, `QuoteStamp`, `wrappedYearFor`.
- Produces:
  - `Future<List<QuoteStamp>> QuoteRepository.listMyQuoteStamps({required DateTime from, required DateTime to})` — `quotes`에서 `book_id, created_at`만, `user_id = 내 id`, `created_at >= from AND < to`(UTC ISO). 비로그인이면 `[]`. 잠긴 인용구 포함(본문 안 씀).
  - `final wrappedClockProvider = Provider<DateTime Function()>((_) => DateTime.now);`
  - `final wrappedStatsProvider = FutureProvider.autoDispose<WrappedStats>(...)` — 연도 = `wrappedYearFor(clock())`, `myLibraryProvider.future` + `listMyQuoteStamps(from: DateTime(year), to: DateTime(year + 1))`(현지 자정 → `.toUtc()`).

- [ ] **Step 1: Write the failing test** `wrappedStatsProvider — 시계·서재·인용구를 합쳐 계산`: `wrappedClockProvider`를 2027-01-05로, `myLibraryProvider`를 2026 완독 2권 목록으로, `quoteRepositoryProvider`를 `listMyQuoteStamps`가 `from == DateTime(2026).toUtc()`·`to == DateTime(2027).toUtc()`일 때 1건을 돌려주는 가짜로 override → `stats.year == 2026`, `finishedBooks.length == 2`, `quoteCount == 1`.
- [ ] **Step 2: Run** `<flutter> test test/features/wrapped/wrapped_providers_test.dart` → FAIL.
- [ ] **Step 3: Implement** 위 Interfaces.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(wrapped): 올해 인용구 날짜 조회 + 결산 provider`

---

### Task 3: 결산 장 위젯 5종

**Files:**
- Create: `lib/features/wrapped/presentation/slides/wrapped_slide.dart` (디스패처 `WrappedSlideCanvas` + 공용 배경·워터마크 프레임)
- Create: `lib/features/wrapped/presentation/slides/cover_slide.dart`, `covers_slide.dart`, `monthly_slide.dart`, `quotes_slide.dart`, `outro_slide.dart`
- Create: `lib/features/wrapped/presentation/slides/wrapped_cover_tile.dart`
- Test: `test/features/wrapped/wrapped_slides_test.dart`

**Interfaces:**
- Consumes: Task 1 `WrappedStats`, `WrappedSlide`; `cardSharpCoverProvider(url)`, `CardWatermark`, `AppWatermark.forUser`, `AppCardSize.story`, `AppColors`, `AppFonts`.
- Produces:
  - `class WrappedSlideCanvas extends StatelessWidget { const WrappedSlideCanvas({required WrappedSlide slide, required WrappedStats stats, String? displayName, void Function(Book)? onBookTap}); }` — 정확히 1080×1920 `SizedBox`.
  - `class WrappedCoverTile extends StatelessWidget { const WrappedCoverTile({required Book book, required double width, required double height}); }` — `Image(image: cardSharpCoverProvider(url))`, 로딩 중(`frameBuilder`의 frame == null)·실패·URL 없음이면 제목 전체를 줄바꿈해 쓴 글자 칸(넘치면 말줄임).
- 배경: cover·outro = `AppColors.primary900` 바탕 + 밝은 글자, covers·monthly·quotes = `AppColors.secondary300` 바탕 + `primary900` 글자. 제목 글꼴 `AppFonts` 세리프, 숫자 `AppFonts.ui`. 세부 배치는 구현자 재량.
- quotes 장: `mostQuotedBook`이 null(서재에 없는 책)이면 `가장 많이 밑줄 그은 책` 블록 없이 개수만.
- 표지·책 탭: `WrappedSlideCanvas`에 `void Function(Book)? onBookTap`(미리보기에서만 전달, 캡처 무대는 null) — covers 장의 표지 칸과 quotes 장의 책이 이를 호출.

- [ ] **Step 1: Write the failing tests** (각 장을 `tester.view.physicalSize = Size(1080,1920)`, dpr 1로 pump, `tester.takeException()` null):
  - `cover`: 13권 → `나의 2026 독서`, `13권`, 워터마크 `@느긋한 수달 · 책글귀`.
  - `covers`: 3권(pageCount 300/null/120) → `총 420쪽`, `쪽수 확인된 2권 기준`; 25권 → `WrappedCoverTile` 19개 + `+6`; 모든 pageCount null → `총` 텍스트 없음; 1권 → 넘침 없음.
  - `monthly`: peakMonth 8, monthly[7]=4 → `가장 많이 읽은 달: 8월 (4권)`.
  - `quotes`: quoteCount 12, mostQuotedBook 제목 50자 → `올해 남긴 문장 12개`, `가장 많이 밑줄 그은 책`, 넘침 없음.
  - `outro`: year 2026 → `2027년에도 함께 읽어요`.
  - `WrappedCoverTile`: coverUrl null + 제목 `지하로부터의 수기` → 그 제목 전체 텍스트 표시.
- [ ] **Step 2: Run** `<flutter> test test/features/wrapped/wrapped_slides_test.dart` → FAIL.
- [ ] **Step 3: Implement** 위 위젯들. 막대그래프는 `Row` + 높이 비례 `Container` 12개(+ 월 라벨) 정도로 직접.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** — `feat(wrapped): 결산 장 위젯 5종 (1080×1920)`

---

### Task 4: 결산 화면 + 공유

**Files:**
- Create: `lib/features/wrapped/presentation/wrapped_screen.dart`
- Create: `lib/features/wrapped/data/wrapped_share.dart`
- Modify: `lib/app/router.dart` (`/me` 하위에 `wrapped`, `parentNavigatorKey: _rootNavigatorKey`)
- Test: `test/features/wrapped/wrapped_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 `wrappedStatsProvider`, `myProfileProvider`; Task 3 `WrappedSlideCanvas`; `renderCardPng(boundaryKey:, ratio: CardRatio.story)`, `precacheCardImages(context, url)`, `CardShareException`.
- Produces:
  - `class WrappedScreen extends ConsumerStatefulWidget` (route `/me/wrapped`).
  - `const String kWrappedPlayLink = 'https://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote&referrer=utm_source%3Dshare_card%26utm_campaign%3Dwrapped';`
  - `String buildWrappedShareText(int year)` → `'나의 $year 독서 결산 · 책글귀\n$kWrappedPlayLink'`
  - `Future<ShareResult> shareWrappedImages({required List<XFile> files, required String text})` — `SharePlus.instance.share(ShareParams(files: files, text: text))`, 실패는 `CardShareException`.
- 화면 구성(스펙 §7): AppBar 제목 `{Y} 독서 결산` + [전체 공유] 액션 · 미리보기 `PageView`(각 페이지 `FittedBox` 안 `WrappedSlideCanvas`) · 페이지 점 · [이 장 공유하기] 버튼 · 하단 `도서 정보 제공: YES24`. 미리보기의 `WrappedSlideCanvas`에 `onBookTap: (b) => context.push('/book/${b.id}')`를 넘겨 표지·책을 누르면 책 상세(YES24 링크 있음)로 이동.
- 캡처 무대: `Stack`의 `Positioned(left: -10000, top: 0)` 안에 `stats.slides`마다 `RepaintBoundary(key: _keys[i], child: WrappedSlideCanvas(...))`(1080×1920 그대로). 장별 공유 = 현재 페이지 인덱스의 key 하나, 전체 공유 = 모든 key 순서대로 `renderCardPng`.
- 표지 대기: `initState` 이후 첫 프레임에 올해 완독 책 `coverUrl` 전부 `precacheCardImages`를 시작해 `Future` 보관. 공유 시 `future.timeout(const Duration(seconds: 15), onTimeout: () {})` 동안 버튼 자리에 진행 표시, 그 뒤 `WidgetsBinding.instance.endOfFrame` 2회 후 캡처.
- 빈 상태(`stats.slides.isEmpty`): 안내 문구 + [서재로] → `context.go('/library')`.

- [ ] **Step 1: Write the failing tests** (`wrappedStatsProvider`를 고정 `WrappedStats`로 override):
  - `완독 3권·인용구 0 → 점 4개, 첫 장 '나의 2026 독서'`, 스와이프 3번 후 `2027년에도 함께 읽어요`, `도서 정보 제공: YES24` 보임.
  - `완독 0권 → 빈 상태 문구와 [서재로]`, `PageView` 없음.
  - `buildWrappedShareText(2026)` == 위 Global Constraints의 공유 텍스트.
- [ ] **Step 2: Run** `<flutter> test test/features/wrapped/wrapped_screen_test.dart` → FAIL.
- [ ] **Step 3: Implement** 위 내용 + 라우트.
- [ ] **Step 4: Run** → PASS. 추가로 `<flutter> analyze lib/features/wrapped` → No issues.
- [ ] **Step 5: Commit** — `feat(wrapped): 결산 화면 — 넘겨 보기·장별/전체 공유·YES24 출처`

---

### Task 5: 진입점 (내 정보 타일 + 홈 배너, 12/1~1/31)

**Files:**
- Create: `lib/features/wrapped/presentation/wrapped_entry.dart`
- Modify: `lib/features/me/me_screen.dart` ("내 데이터" 섹션, 서재 타일 아래), `lib/features/home/home_screen.dart` (`_scrollHeader`의 `RecallCard` 앞)
- Test: `test/features/wrapped/wrapped_entry_test.dart` (+ 필요 시 `test/features/me/me_screen_test.dart`의 기존 override에 시계 추가)

**Interfaces:**
- Consumes: Task 1 `isWrappedSeason`, `wrappedYearFor`; Task 2 `wrappedClockProvider`, `wrappedStatsProvider`; `currentSessionProvider`.
- Produces:
  - `class WrappedMeTile extends ConsumerWidget` — 로그인 + 시즌이면 `_ActionTile`과 같은 모양의 `ListTile`(아이콘 `Icons.auto_awesome_outlined`, 제목 `{Y} 독서 결산`) → `context.push('/me/wrapped')`, 아니면 `SizedBox.shrink()`.
  - `class WrappedHomeBanner extends ConsumerWidget` — 로그인 + 시즌 + `wrappedStatsProvider`의 `finishedBooks.isNotEmpty`일 때만 한 줄 카드 `{Y} 독서 결산이 나왔어요` + `→`, 탭 → `/me/wrapped`. 로딩·에러·0권이면 `SizedBox.shrink()`.

- [ ] **Step 1: Write the failing tests:**
  - 시계 2026-12-17 + 로그인 → 타일 `2026 독서 결산` 보임; 시계 2027-01-20 → `2026 독서 결산`; 시계 2027-02-01 → 안 보임; 비로그인 → 안 보임.
  - 배너: 시즌 + 완독 1권 → `2026 독서 결산이 나왔어요`; 시즌 + 0권 → 없음; 2월 → 없음.
- [ ] **Step 2: Run** `<flutter> test test/features/wrapped/wrapped_entry_test.dart` → FAIL.
- [ ] **Step 3: Implement** 두 위젯 + me_screen·home_screen에 배치.
- [ ] **Step 4: Run** 전체 `<flutter> test` → 기존 포함 전부 PASS(홈·내 정보 테스트가 시계 override 없이도 깨지지 않게 — 기본 시계는 실제 시각이라 12/17 실행 시 배너가 나타날 수 있으니, 기존 테스트가 텍스트 개수에 민감하면 그 테스트에 `wrappedClockProvider`를 2월로 override).
- [ ] **Step 5: Commit** — `feat(wrapped): 진입점 — 내 정보 타일·홈 배너 (12/1~1/31)`

---

### Task 6: 출시 (v1.5.4)

**Files:**
- Modify: `pubspec.yaml` (`version: 1.5.3+22` → `1.5.4+23`), `docs/OPERATIONS.md`(최신 versionCode 줄), `docs/STAGES.md`(성장 4주 W1에 결산 출시 메모)

- [ ] **Step 1:** 전체 `<flutter> test` PASS, `<flutter> analyze lib` 신규 이슈 0, `pubspec.lock`·`analysis_options.yaml` 되돌림.
- [ ] **Step 2:** feat 브랜치 PR → 머지 → 릴리스 브랜치 PR(버전) → 머지 (SSH push, `gh pr merge --merge`).
- [ ] **Step 3:** `gh workflow run play-release.yml --ref main -f action=internal -f release_notes="2026 독서 결산이 나왔어요. 올해 완독한 책을 넘겨 보고 이미지로 공유해 보세요."` → 성공 확인.
- [ ] **Step 4:** 대표 실기기 확인 요청 — 결산 화면, 장별·전체 공유 PNG에 **표지가 찍히는지**(Review Focus 1). 확인 후 프로덕션 승격은 대표 승인 받고 `-f action=promote -f rollout=1`.
