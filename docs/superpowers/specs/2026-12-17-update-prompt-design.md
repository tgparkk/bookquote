# 업데이트 안내 (예전 버전 사용자) — 설계

- 작성: 2026-12-17 · 상태: 승인(2026-12-17)
- 출시: v1.5.5(versionCode 24)에 결산 Minor 정리(#49)와 함께. **12/19까지 준비가 안 되면** 결산 Minor만 먼저 v1.5.5로 내고 이 기능은 v1.5.6.

## 1. 의도와 이유

예전 버전을 쓰는 사용자가 앱을 열면 새 버전이 있다고 알려 업데이트하게 한다. 대표가 말한 이유는 **"혹시 문제가 있을 수 있으니"** — 예전 버전에 문제가 생겼을 때(예: 2026-10 알라딘 종료처럼 서버·외부 사정으로 옛 앱이 고장) 그 버전 사용자를 새 버전으로 옮길 **안전장치**다. 그래서 "새 버전 있음" 안내뿐 아니라, 문제가 생긴 뒤에 **앱 재배포 없이** "이 버전은 꼭 업데이트"를 켤 수 있어야 한다.

성공 기준: 어떤 버전에 문제가 생기면 대표가 기준 파일의 숫자 하나를 바꾸는 것만으로, 그 버전 사용자가 다음에 앱을 열 때 업데이트 화면을 본다 — **Supabase 쪽이 고장 난 경우(키·주소 변경 등)에도**.

## 2. 목표 / 비목표 / 반목표

- **목표**
  - 기준 파일의 **최신 버전**보다 낮으면 → 닫을 수 있는 안내(권장).
  - 기준 파일의 **최소 버전**보다 낮으면 → 앱을 쓸 수 없는 업데이트 화면(필수). 문제 이유 문구를 파일에서 바꿀 수 있음.
  - 업데이트 버튼은 Play 스토어 앱 페이지로.
- **비목표**: Play 인앱 업데이트 API(앱 안에서 다운로드), iOS 처리(파일에 키만 둘 수 있게), 사용자별 앱 버전 수집·통계, 출시 워크플로 자동 갱신(이번엔 수동 — §6.5), 기준 파일 상시 감시(헬스체크 추가는 나중에).
- **반목표**(돌아가도 실패)
  - 서버 장애·설정 오류·오프라인 때문에 앱이 잠김 → **읽기·해석 실패는 항상 "안내 없음"**(fail-open).
  - Play에 아직 없는 버전으로 업데이트하라고 막음(단계적 출시 중이거나 아직 검토 중) → 운영 규칙으로 막는다(§6.5).
  - 앱을 열 때마다 같은 권장 안내로 귀찮게 함 → 최신 버전마다 한 번 닫으면 끝.

## 3. 제약

- 배포는 Google Play(안드로이드)뿐. 패키지 `io.github.tgparkk.bookquote`.
- **이 기능은 v1.5.5부터만 작동**한다 — v1.5.4 이하에는 확인 코드가 없다. 그 사용자에게 닿는 길은 푸시뿐(이번 범위 밖, 단체 푸시 시 "내가누굴거같은데" 제외 규칙).
- **v1.5.5가 읽는 주소는 설치된 앱에 영원히 고정**된다 → `https://tgparkk.github.io/bookquote/app-version.json`. GitHub 사용자명·저장소 이름을 바꾸면 이 주소가 끊긴다(Pages는 이름 변경을 따라가지 않음) — 바꾸지 않는다.
- 비교 기준은 **versionCode**(`pubspec.yaml`의 `+N`, `PackageInfo.buildNumber`) — 전역 단조 증가 정수. 버전 이름(1.5.5)은 비교하지 않는다.
- GitHub Pages는 `main`의 `docs/`를 Jekyll로 빌드(2026-12-17 빌드 복구, #48). 응답은 `Cache-Control: max-age=600` → 값을 바꾸면 빌드(약 1분) + 캐시(최대 10분) 뒤 반영.
- 이미 있는 것: `http` 패키지(`home_widget_service.dart`), `package_info_plus`, `appVersionProvider`(`lib/features/me/state/me_providers.dart`), 스토어 열기(`me_screen.dart`의 `market://` → 웹 폴백 `_openStoreListing`), 홈 상단 배너 패턴(`WrappedHomeBanner`), 앱 루트 `MaterialApp.router`(`lib/main.dart`).

## 4. 접근 방법

| | 방법 | 장점 | 단점 |
|---|---|---|---|
| **A (선택)** | 서버에 최신·최소 versionCode를 두고 앱이 켤 때 비교 | 문제가 생긴 순간 숫자 하나로 "필수"를 켬, 네이티브 추가 없음 | 출시 때마다 최신 값을 올려야 함(안 올려도 해는 없음 — 권장 안내가 안 뜰 뿐) |
| B | Play 인앱 업데이트 API | 서버 불필요, Play가 업데이트 유무 판단 | 출시 뒤 "이 버전은 문제"를 켤 수 없음(우선순위는 업로드 때만), Play 설치본에서만 동작·테스트 어려움 |
| C | A로 판단 + B의 Play 화면으로 업데이트 | 업데이트 화면이 매끄러움 | 네이티브 의존성·테스트 부담 — 지금 단계엔 과함 |

대표가 **A**를 골랐다. A의 기준 값 위치:

| | 위치 | 장점 | 단점 |
|---|---|---|---|
| **A1 (선택)** | GitHub Pages 정적 JSON | Supabase와 무관 — 키·주소가 바뀌어도 동작, DB·RLS·배포 토큰 불필요, 변경 이력이 git에 남음 | 반영 1~10분, Pages 빌드가 깨지면 값 변경이 안 나감(읽기는 이전 값 유지) |
| A2 | Supabase 테이블 | 대시보드에서 즉시 반영 | Supabase 키·주소 변경 고장은 못 막음 — 안전장치가 가장 필요할 때 안 뜸 |
| A3 | 둘 다(Pages 먼저, 실패 시 Supabase) | 가장 튼튼 | 코드·운영 절차·테스트 증가 |

## 5. 결정된 내용 (대표 결정, 2026-12-17)

- 서버 기준 버전 방식(A).
- 기준 값은 **GitHub Pages 파일**(A1).
- v1.5.5에 같이 넣는다. 12/19까지 안 되면 결산 Minor 먼저, 이 기능은 v1.5.6.

## 6. 설계 (빌더 판단 — 대표가 고칠 수 있음)

### 6.1 기준 파일

`docs/app-version.json` → `https://tgparkk.github.io/bookquote/app-version.json`

```json
{
  "android": {
    "latest_version_code": 24,
    "min_version_code": 0,
    "message": null
  }
}
```

- `latest_version_code`: 이보다 낮으면 권장 안내.
- `min_version_code`: 이보다 낮으면 필수 화면. 0 = 꺼짐.
- `message`: 필수 화면에 보일 이유(null이면 기본 문구).
- 처음 값 23 = v1.5.4(지금 100% 출시된 버전) — v1.5.5(24)는 23 이상이라 안내가 안 뜨고, 23 이하는 확인 코드가 없다. v1.5.5가 100% 출시되면 24로 올린다(§6.5). (구현 중 변경: 처음 안 24는 아직 빌드되지 않은 버전이라 §6.5 규칙·검사기(`latest ≤ pubspec 빌드 번호`)와 맞지 않음.)
- 검사: `python tool/check_app_version.py`(형식, `0 ≤ min ≤ latest ≤ pubspec 빌드 번호`) — 커밋 전 로컬, push·PR 때 Actions `App version check`. `flutter test`도 같은 조건을 본다. 형식은 맞는데 숫자가 틀린 값(25 → 250)은 앱이 막을 수 없어 모든 사용자를 잠글 수 있으므로.

### 6.2 판정 (순수 함수)

`updateStatusFor(currentCode, policy)` → `none | recommended | required`
- `current < min` → required, `current < latest` → recommended, 그 외 none.
- 현재 버전 번호를 못 읽음(`int.tryParse` 실패)·정책 없음·**정책이 이상함(min > latest, 음수, 타입 불일치)** → none.

### 6.3 조회

- `AppVersionPolicyRepository.fetch()` — `http.get`, 타임아웃 5초, 200이 아니거나 JSON 해석 실패면 null. `android` 키만 본다. 안드로이드가 아니면 조회하지 않음.
- `appUpdateStatusProvider` — 현재 versionCode + 정책 → 상태. **모든 오류는 none**(자동 재시도 끔).
- 언제: 앱 시작 때, 그리고 앱이 다시 앞으로 올 때(마지막 확인 후 1시간 넘었으면). 며칠씩 켜 둔 앱도 문제 버전이면 결국 막히게.
- 한 번 필수로 판정된 뒤 다시 확인하다 실패하면: 직전 판정을 유지(빌더 판단 — 잠깐 오프라인이 됐다고 풀리지 않게).

### 6.4 화면

**필수(required)** — `MaterialApp.router`의 `builder`에서 게이트: 필수면 라우터 화면 대신 업데이트 화면을 그린다(로그인 여부·현재 화면과 무관).

```
        (책글귀 아이콘)
   업데이트가 필요해요
 [message 또는 기본 문구:
  "이 버전에서 문제가 확인돼 업데이트가 필요해요.
   최신 버전으로 업데이트해 주세요."]

        [ 업데이트 ]        ← Play 스토어
```
- 뒤로 가기 = 앱 종료(평소와 같음). 다른 탈출구 없음.
- 확인 중(앱 시작 직후)에는 막지 않는다 — 결과가 오면 그때 전환.

**권장(recommended)** — 홈 맨 위 한 줄 배너(결산 배너보다 위):

```
 ⬆ 새 버전이 나왔어요            업데이트  ✕
```
- [업데이트] → Play 스토어. [✕] → 그 `latest_version_code`에 대해 다시 안 보임(SharedPreferences). 최신 값이 또 오르면 다시 보임.
- '내 정보 > 앱 버전' 타일에 "새 버전 있음" 표시(닫아도 남음).

스토어 열기(`market://` → 웹 폴백 → 실패 스낵바)는 `me_screen.dart`에서 공용으로 옮겨 세 곳이 함께 쓴다.

### 6.5 운영 (docs/OPERATIONS.md에 추가)

- **값 바꾸기**: `main`의 `docs/app-version.json`을 고쳐 커밋(GitHub 웹 편집 또는 PR) → `pages-build-deployment` 성공 확인 → `curl https://tgparkk.github.io/bookquote/app-version.json`으로 새 값 확인(캐시 최대 10분).
- **출시 후**: 프로덕션 **100%** 출시가 끝나면 `latest_version_code`를 새 versionCode로(단계적 출시 중엔 올리지 않는다 — Play가 아직 안 주는 사용자에게 안내가 뜬다).
- **문제 대응**: 버전 X에 문제 → 고친 버전 Y를 **100% 출시한 뒤에** `min_version_code = Y`, `message = "…"`. Y가 Play에 없는데 최소를 올리면 사용자가 업데이트도 못 하고 잠긴다.
- 되돌리기: `min_version_code = 0`.
- 저장소 이름·GitHub 사용자명 변경 금지(§3).

## 7. 빌더에게 맡김

파일 배치·이름, 배너·화면의 세부 스타일(기존 토큰·`WrappedHomeBanner` 톤), 앞으로 올 때 1시간 간격 구현 방식, 홈 배너 위치 세부, 테스트 구성(판정 함수·정책 해석·게이트·배너 닫기 기억·조회 실패 시 none·기준 파일 형식).
