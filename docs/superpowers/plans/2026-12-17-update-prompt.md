# 업데이트 안내 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 앱이 켜질 때(그리고 1시간 넘게 지나 다시 앞으로 올 때) GitHub Pages의 기준 파일과 자기 versionCode를 비교해, 최신보다 낮으면 홈 배너·내 정보 표시로 권하고 최소보다 낮으면 앱 전체를 업데이트 화면으로 막는다.

**Architecture:** 새 기능 폴더 `lib/features/app_update/` — 순수 판정(domain) · HTTP 조회(data) · 앱 전역 Notifier(state) · 게이트/화면/배너(presentation). 게이트는 `MaterialApp.router`의 `builder`에서 라우터 대신 필수 화면을 그린다. 읽기·해석 실패는 언제나 "안내 없음"이고, 이미 내린 판정은 실패로 바뀌지 않는다.

**Tech Stack:** Flutter 3.47.7, Riverpod 3, `http`(이미 의존), `package_info_plus`(이미 의존), `shared_preferences`, `url_launcher`, GitHub Pages(Jekyll, `main` `/docs`).

**Spec:** `docs/superpowers/specs/2026-12-17-update-prompt-design.md`

## Global Constraints

- 기준 파일 주소(앱에 영원히 고정): `https://tgparkk.github.io/bookquote/app-version.json` ← 저장소 `docs/app-version.json`.
- 파일 형식: `{"android": {"latest_version_code": int, "min_version_code": int, "message": string|null}}`. 처음 값 `latest 24, min 0, message null`.
- 비교는 versionCode(`PackageInfo.buildNumber` → `int.tryParse`)만. 버전 이름 비교 금지.
- 조회 타임아웃 5초. 다시 확인 간격 1시간. 안드로이드(웹 아님)에서만 조회.
- fail-open: 네트워크·HTTP·JSON·형식 오류, 현재 버전을 못 읽음 → 판정 바꾸지 않음(처음엔 none). 형식 이상(min > latest, 음수, 타입 불일치, `android` 없음) → 정책 없음.
- 문구(그대로): 필수 화면 제목 `업데이트가 필요해요`, 기본 설명 `이 버전에서 문제가 확인돼 업데이트가 필요해요.\n최신 버전으로 업데이트해 주세요.`, 버튼 `업데이트` · 배너 `새 버전이 나왔어요` + 버튼 `업데이트` + 닫기 툴팁 `닫기` · 내 정보 타일 `새 버전 있음`.
- 스토어 열기: `market://details?id=io.github.tgparkk.bookquote` → 실패 시 `https://play.google.com/store/apps/details?id=io.github.tgparkk.bookquote` → 둘 다 실패면 스낵바 `스토어를 열 수 없어요. 잠시 후 다시 시도해주세요.`(현행 그대로).
- 로컬 Flutter: `FLUTTER=/c/Users/sttgp/AppData/Local/Temp/claude/s/239157973070/scratchpad/flutter_sdk/flutter/bin/flutter` (3.47.7). `pub get`이 바꾸는 `pubspec.lock`·`analysis_options.yaml`은 **커밋하지 않는다**.
- 브랜치 `feat/update-prompt`. 커밋 끝에 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` 와 `Claude-Session: https://claude.ai/code/session_01Bn8xujnJ4DY8FZecULhZcn`.

## Review Focus

1. **앱 시작 때 오프라인·느린 망** → 5초 안에 포기하고 앱은 평소대로(막힘·지연 없음). — Task 2 타임아웃 테스트, Task 3 실패 유지 테스트.
2. **기준 파일을 잘못 고침**(min > latest, 문자열 숫자, 키 오타) → 아무도 막히지 않음. — Task 1 해석 테스트, Task 2 저장소 파일 검사 테스트.
3. **필수 판정 뒤 다시 확인이 실패**(지하철에서 앱 복귀) → 계속 필수 화면. — Task 3.
4. **개발·내부 테스트 빌드가 latest보다 높음**(25 vs 24) → 안내 없음. — Task 1.
5. **안드로이드 아닌 환경(웹·테스트 호스트)** → 네트워크 호출 자체가 없음. — Task 3.

---

### Task 1: 판정 — 정책 해석과 상태 계산 (순수 함수)

**Files:**
- Create: `lib/features/app_update/domain/app_update.dart`
- Test: `test/features/app_update/app_update_test.dart`

**Interfaces:**
- Produces:
  - `typedef AppVersionPolicy = ({int latestVersionCode, int minVersionCode, String? message});`
  - `enum AppUpdateStatus { none, recommended, required }`
  - `AppVersionPolicy? parseAppVersionPolicy(Object? json, {String platform = 'android'})`
  - `AppUpdateStatus updateStatusFor(int? currentVersionCode, AppVersionPolicy? policy)`

- [ ] **Step 1: 실패하는 테스트 작성**

```dart
group('updateStatusFor', () {
  const p = (latestVersionCode: 24, minVersionCode: 22, message: null);
  test('최소 미만 → required', () => expect(updateStatusFor(21, p), AppUpdateStatus.required));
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
  test('정상', () => expect(
    parseAppVersionPolicy({'android': {'latest_version_code': 24, 'min_version_code': 0, 'message': null}}),
    (latestVersionCode: 24, minVersionCode: 0, message: null)));
  test('message 문자열은 그대로, 빈 문자열·다른 타입은 null', () {
    expect(parseAppVersionPolicy({'android': {'latest_version_code': 24, 'min_version_code': 24, 'message': '검색이 바뀌었어요'}})!.message, '검색이 바뀌었어요');
    expect(parseAppVersionPolicy({'android': {'latest_version_code': 24, 'min_version_code': 0, 'message': '  '}})!.message, isNull);
    expect(parseAppVersionPolicy({'android': {'latest_version_code': 24, 'min_version_code': 0, 'message': 3}})!.message, isNull);
  });
  test('이상한 정책은 null — 아무도 막지 않는다', () {
    for (final bad in <Object?>[
      null, 'x', [], {},
      {'ios': {'latest_version_code': 1, 'min_version_code': 0}},
      {'android': {'latest_version_code': 24, 'min_version_code': 30}}, // min > latest
      {'android': {'latest_version_code': -1, 'min_version_code': 0}},
      {'android': {'latest_version_code': '24', 'min_version_code': 0}},
      {'android': {'latest_version_code': 24}}, // min 없음
      {'android': {'latest_version_code': 24.5, 'min_version_code': 0}},
    ]) {
      expect(parseAppVersionPolicy(bad), isNull, reason: '$bad');
    }
  });
});
```

- [ ] **Step 2: 실패 확인** — `$FLUTTER test test/features/app_update/app_update_test.dart` → 컴파일 실패(정의 없음).
- [ ] **Step 3: 구현** — `app_update.dart`에 위 Interfaces 그대로. 정수 판정은 `is int`(24.5·'24' 거부), min ≥ 0, latest ≥ 0, min ≤ latest. 판정 순서: policy·current 중 null → none, `current < min` → required, `current < latest` → recommended.
- [ ] **Step 4: 통과 확인** — 같은 명령 → All tests passed.
- [ ] **Step 5: 커밋** — `feat(app-update): 기준 버전 해석·판정(순수 함수)`

### Task 2: 기준 파일 + 조회 저장소 + 운영 문서

**Files:**
- Create: `docs/app-version.json`
- Create: `lib/features/app_update/data/app_version_policy_repository.dart`
- Modify: `docs/OPERATIONS.md` (출시 절차 근처에 "업데이트 안내 기준 파일" 절 추가)
- Test: `test/features/app_update/app_version_policy_repository_test.dart`

**Interfaces:**
- Consumes: Task 1 `AppVersionPolicy`, `parseAppVersionPolicy`.
- Produces:
  - `const String kAppVersionPolicyUrl = 'https://tgparkk.github.io/bookquote/app-version.json';`
  - `class AppVersionPolicyRepository { AppVersionPolicyRepository({http.Client? client, Duration timeout = const Duration(seconds: 5)}); Future<AppVersionPolicy?> fetch(); }` — 어떤 실패든 null, 예외를 밖으로 던지지 않음.

- [ ] **Step 1: 실패하는 테스트 작성** (`package:http/testing.dart`의 `MockClient`)

```dart
test('200 + 정상 JSON → 정책, 주소는 고정 URL', () async {
  Uri? called;
  final repo = AppVersionPolicyRepository(client: MockClient((req) async {
    called = req.url;
    return http.Response('{"android":{"latest_version_code":24,"min_version_code":0,"message":null}}', 200);
  }));
  expect(await repo.fetch(), (latestVersionCode: 24, minVersionCode: 0, message: null));
  expect(called.toString(), kAppVersionPolicyUrl);
});
test('404·깨진 JSON·이상한 정책·예외 → null', () async { /* 각각 MockClient로: Response('nope',404) / Response('{',200) / Response('{"android":{"latest_version_code":1,"min_version_code":5}}',200) / throw http.ClientException('offline') → 모두 isNull */ });
test('응답이 늦으면 타임아웃 → null', () async {
  final repo = AppVersionPolicyRepository(
    client: MockClient((_) => Completer<http.Response>().future),
    timeout: const Duration(milliseconds: 20),
  );
  expect(await repo.fetch(), isNull);
});
test('저장소의 docs/app-version.json은 올바른 정책이다', () {
  final policy = parseAppVersionPolicy(jsonDecode(File('docs/app-version.json').readAsStringSync()));
  expect(policy, isNotNull);
  expect(policy!.minVersionCode, lessThanOrEqualTo(policy.latestVersionCode));
});
```
(한글 응답 대비: 본문은 `utf8.decode(resp.bodyBytes)`로 해석 — 테스트 하나에 `message: '검색이 바뀌었어요'`를 `http.Response.bytes(utf8.encode(...), 200)`로 넣어 그대로 나오는지 확인.)

- [ ] **Step 2: 실패 확인** — `$FLUTTER test test/features/app_update/app_version_policy_repository_test.dart` → 컴파일 실패.
- [ ] **Step 3: 구현** — `docs/app-version.json`은 Global Constraints의 처음 값(2칸 들여쓰기, 끝 줄바꿈). 저장소는 `client.get(Uri.parse(kAppVersionPolicyUrl)).timeout(timeout)`, 200 아니면 null, `utf8.decode(bodyBytes)` → `jsonDecode` → `parseAppVersionPolicy`, 전체를 `try { } catch (_) { return null; }`.
- [ ] **Step 4: 통과 확인** — 같은 명령 → All tests passed.
- [ ] **Step 5: 운영 문서** — `docs/OPERATIONS.md`에 스펙 §6.5 네 가지를 그대로 옮긴다: 값 바꾸기(커밋 → `pages-build-deployment` 성공 → `curl`로 확인, 캐시 최대 10분) · 출시 후 100%에서 latest 올리기(단계적 출시 중 금지) · 문제 대응(고친 버전 100% 뒤에만 min) · 되돌리기 `min_version_code: 0` · 저장소/사용자명 변경 금지. versionCode 표 줄 옆에 "출시 100% 후 `docs/app-version.json` latest 갱신" 한 줄.
- [ ] **Step 6: 커밋** — `feat(app-update): 기준 파일(docs/app-version.json)·조회 저장소·운영 절차`

### Task 3: 앱 전역 상태 — 확인·간격·실패 유지·배너 닫기 기억

**Files:**
- Create: `lib/features/app_update/state/app_update_providers.dart`
- Test: `test/features/app_update/app_update_providers_test.dart`

**Interfaces:**
- Consumes: Task 1 전부, Task 2 `AppVersionPolicyRepository`, 기존 `appVersionProvider`(`lib/features/me/state/me_providers.dart`).
- Produces:
  - `typedef AppUpdateState = ({AppUpdateStatus status, AppVersionPolicy? policy});`
  - `const Duration kAppUpdateRecheckInterval = Duration(hours: 1);`
  - `final appVersionPolicyRepositoryProvider = Provider<AppVersionPolicyRepository>(...)`
  - `final appUpdateCheckEnabledProvider = Provider<bool>(...)` — `!kIsWeb && defaultTargetPlatform == TargetPlatform.android`
  - `final appUpdateClockProvider = Provider<DateTime Function()>((_) => DateTime.now);`
  - `final currentVersionCodeProvider = FutureProvider<int?>(...)` — `appVersionProvider`의 `buildNumber`를 `int.tryParse`
  - `class AppUpdateController extends Notifier<AppUpdateState> { Future<void> check({bool force = false}); }` + `final appUpdateControllerProvider = NotifierProvider<AppUpdateController, AppUpdateState>(AppUpdateController.new);` — 처음 상태 `(status: none, policy: null)`
  - `const String kUpdateBannerDismissedPrefsKey = 'appUpdate.dismissedLatest';`
  - `class UpdateBannerDismissedNotifier extends AsyncNotifier<int?> { Future<void> dismiss(int latestVersionCode); }` + `final updateBannerDismissedProvider = AsyncNotifierProvider<UpdateBannerDismissedNotifier, int?>(UpdateBannerDismissedNotifier.new);`

- [ ] **Step 1: 실패하는 테스트 작성** — 가짜 저장소(`class _FakeRepo implements AppVersionPolicyRepository`, 호출 수 기록, 돌려줄 값 큐)와 `ProviderContainer` overrides: `appVersionPolicyRepositoryProvider`, `appUpdateCheckEnabledProvider`(true), `currentVersionCodeProvider.overrideWith((ref) async => 23)`, `appUpdateClockProvider`(바꿀 수 있는 시계).

```dart
test('최신 24·현재 23 → recommended, 정책 보관', () async {
  await container.read(appUpdateControllerProvider.notifier).check();
  final s = container.read(appUpdateControllerProvider);
  expect(s.status, AppUpdateStatus.recommended);
  expect(s.policy?.latestVersionCode, 24);
});
test('1시간 안의 재확인은 조회하지 않고, 지나면 조회 / force는 항상', () async {
  // check() → calls 1, now += 59분 → check() → 1, now += 2분 → check() → 2, check(force: true) → 3
});
test('필수로 판정된 뒤 조회 실패(null)면 필수 유지', () async {
  // 큐: min 24 정책 → null. 첫 check → required, now += 2시간, check → 여전히 required
});
test('처음 조회 실패면 none', () async { /* 큐: null → none, calls 1 */ });
test('안드로이드가 아니면 조회 자체를 안 한다', () async {
  // appUpdateCheckEnabledProvider false → check() 후 calls 0, status none
});
test('현재 버전을 못 읽으면(null) none', () async { /* currentVersionCodeProvider → null */ });
test('같은 순간 두 번 불러도 조회는 한 번', () async {
  // Future.wait([check(), check()]) → calls 1
});
test('배너 닫기 — 닫은 latest를 기억하고 새 컨테이너에서도 읽힌다', () async {
  SharedPreferences.setMockInitialValues({});
  // dismiss(24) → state 24, prefs.getInt(kUpdateBannerDismissedPrefsKey) == 24, 새 ProviderContainer의 future == 24
});
```

- [ ] **Step 2: 실패 확인** — `$FLUTTER test test/features/app_update/app_update_providers_test.dart` → 컴파일 실패.
- [ ] **Step 3: 구현** — `check`: 꺼져 있으면 return → `force`가 아니고 마지막 확인 후 `kAppUpdateRecheckInterval` 안이면 return → **await 전에** 마지막 확인 시각 기록(동시 호출 1회) → 현재 버전(`currentVersionCodeProvider.future`, 실패 시 null)·정책 조회 → 정책 null이면 상태 그대로 return → 아니면 `(status: updateStatusFor(current, policy), policy: policy)`. `currentVersionCodeProvider`는 자동 재시도 끔(`retry: (_, _) => null`). `UpdateBannerDismissedNotifier.build`는 `SharedPreferences.getInt(kUpdateBannerDismissedPrefsKey)`.
- [ ] **Step 4: 통과 확인** — 같은 명령 → All tests passed.
- [ ] **Step 5: 커밋** — `feat(app-update): 확인 상태(1시간 간격·실패 시 판정 유지)·배너 닫기 기억`

### Task 4: 스토어 열기 공용화 + 필수 화면 + 게이트 연결

**Files:**
- Create: `lib/core/ui/store_listing.dart` (me_screen.dart에서 옮김)
- Modify: `lib/features/me/me_screen.dart:36-42, 209-215, 499` (상수·`_openStoreListing` 제거 → 공용 함수 사용. `_tryLaunch`·`_openUri`는 이용약관 등에 계속 쓰므로 남김)
- Create: `lib/features/app_update/presentation/update_required_screen.dart`
- Create: `lib/features/app_update/presentation/app_update_gate.dart`
- Modify: `lib/main.dart:144-155` (`MaterialApp.router`에 `builder: (context, child) => AppUpdateGate(child: child ?? const SizedBox.shrink())`)
- Test: `test/features/app_update/app_update_gate_test.dart`; 기존 `test/features/me/me_screen_test.dart`의 앱 버전 타일 테스트가 그대로 통과해야 함

**Interfaces:**
- Consumes: Task 3 `appUpdateControllerProvider`, `AppUpdateState`.
- Produces:
  - `const String kStoreMarketUrl`, `const String kStoreWebUrl`, `Future<void> openStoreListing(BuildContext context)` (현행 동작·문구 그대로)
  - `class UpdateRequiredScreen extends StatelessWidget { const UpdateRequiredScreen({super.key, this.message}); final String? message; }`
  - `class AppUpdateGate extends ConsumerStatefulWidget { const AppUpdateGate({super.key, required this.child}); final Widget child; }` — 첫 프레임 뒤 `check()`, `AppLifecycleListener(onResume: check)`, 필수면 `child` 대신 `UpdateRequiredScreen(message: policy?.message)` (child를 트리에서 뺀다 → 뒤로 가기 = 앱 종료)

- [ ] **Step 1: 실패하는 테스트 작성** — 고정 상태 컨트롤러(`class _Fixed extends AppUpdateController { _Fixed(this.s); final AppUpdateState s; @override AppUpdateState build() => s; @override Future<void> check({bool force = false}) async { checks++; } }`)를 override하고 `MaterialApp(builder: (c, child) => AppUpdateGate(child: child!), home: const Scaffold(body: Text('앱 화면')))`.

```dart
testWidgets('none → 앱 화면 그대로, 첫 프레임 뒤 확인 1회', ...);          // find.text('앱 화면') 1, checks == 1
testWidgets('recommended → 앱 화면 그대로(막지 않음)', ...);
testWidgets('required + message → 앱 화면 대신 필수 화면과 그 문구', ...); // '업데이트가 필요해요', '검색이 바뀌었어요', find.text('앱 화면') 없음
testWidgets('required + message 없음 → 기본 문구', ...);                  // '이 버전에서 문제가 확인돼 업데이트가 필요해요.\n최신 버전으로 업데이트해 주세요.'
testWidgets('[업데이트] → market 후 웹 폴백, 실패면 스낵바', ...);        // me_screen_test의 _FakeUrlLauncher 패턴 복사
testWidgets('앱이 다시 앞으로 오면 확인', ...);                         // handleAppLifecycleStateChanged(inactive) → (resumed) 후 checks == 2 (간격 판단은 컨트롤러 몫)
```

- [ ] **Step 2: 실패 확인** — `$FLUTTER test test/features/app_update/app_update_gate_test.dart` → 컴파일 실패.
- [ ] **Step 3: 구현** — `store_listing.dart`는 me_screen의 상수·`_tryLaunch`·`_openStoreListing` 내용을 공개 이름으로 옮김. 필수 화면은 `Scaffold` + 가운데 `AppStatusView`(아이콘 `Icons.system_update_alt`, title/subtitle/`FilledButton('업데이트')` → `openStoreListing`). 게이트 `build`: `ref.watch(appUpdateControllerProvider).status == AppUpdateStatus.required` 분기. `main.dart`에 builder 연결.
- [ ] **Step 4: 통과 확인** — `$FLUTTER test test/features/app_update test/features/me` → All tests passed.
- [ ] **Step 5: 커밋** — `feat(app-update): 필수 업데이트 화면·앱 게이트, 스토어 열기 공용화`

### Task 5: 권장 안내 — 홈 배너 + 내 정보 "새 버전 있음"

**Files:**
- Create: `lib/features/app_update/presentation/update_available_banner.dart`
- Modify: `lib/features/home/home_screen.dart:241-242` (`const WrappedHomeBanner()` 바로 위에 `const UpdateAvailableBanner()`)
- Modify: `lib/features/me/me_screen.dart` `_AppVersionTile` (권장 상태면 버전 값 앞에 `새 버전 있음`)
- Test: `test/features/app_update/update_available_banner_test.dart`; `test/features/me/me_screen_test.dart`에 1건 추가

**Interfaces:**
- Consumes: Task 3 `appUpdateControllerProvider`, `updateBannerDismissedProvider`, `kUpdateBannerDismissedPrefsKey`; Task 4 `openStoreListing`.
- Produces: `class UpdateAvailableBanner extends ConsumerWidget { const UpdateAvailableBanner({super.key}); }` — 보임 조건: `status == recommended && policy.latestVersionCode != 닫은 값`.

- [ ] **Step 1: 실패하는 테스트 작성** (고정 상태 컨트롤러 override, `SharedPreferences.setMockInitialValues`)

```dart
testWidgets('recommended(latest 24) → 배너, [업데이트]는 스토어로', ...); // '새 버전이 나왔어요', '업데이트' 탭 → fake.launched.first == kStoreMarketUrl
testWidgets('✕(닫기) → 사라지고 24를 기억', ...);                       // tap tooltip '닫기' → 배너 없음, prefs int == 24
testWidgets('24를 닫았어도 latest 25가 오면 다시 보임', ...);            // 초기 prefs {kUpdateBannerDismissedPrefsKey: 24}, 상태 latest 25 → 배너 있음
testWidgets('none·required → 배너 없음', ...);
// me_screen_test.dart:
testWidgets('권장 상태면 앱 버전 타일에 "새 버전 있음"', ...);           // pumpMe에 appUpdateControllerProvider override 추가
```

- [ ] **Step 2: 실패 확인** — `$FLUTTER test test/features/app_update/update_available_banner_test.dart test/features/me/me_screen_test.dart` → 실패.
- [ ] **Step 3: 구현** — 배너는 `WrappedHomeBanner`와 같은 틀(패딩·`Material`·`AppRadius.md`·`accentContainer` 계열 색), 왼쪽 `Icons.system_update_alt`, 문구, `TextButton('업데이트')`, `IconButton(Icons.close, tooltip: '닫기')` → `dismiss(latest)`. 내 정보 타일은 상태만 읽어 trailing에 작은 강조 글자 추가.
- [ ] **Step 4: 통과 확인** — `$FLUTTER test` (전체) → All tests passed; `$FLUTTER analyze` → 새 파일 경고 0(기존 `quote_repository.dart` 5건은 무관).
- [ ] **Step 5: 커밋** — `feat(app-update): 권장 안내 — 홈 배너·내 정보 "새 버전 있음"`

---

## 마무리 (계획 밖, 세션에서 진행)

PR 생성 → 머지 후 `pages-build-deployment` 성공 + `curl https://tgparkk.github.io/bookquote/app-version.json` 값 확인 → #49와 함께 v1.5.5+24 릴리스 PR → 내부 테스트 빌드(프로덕션 승격은 대표 확인 후).
