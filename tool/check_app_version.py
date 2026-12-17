"""업데이트 안내 기준 파일(docs/app-version.json) 검사.

앱은 이상한 값을 무시(fail-open)하지만, 형식은 맞는데 숫자가 틀린 값
(예: 25 대신 250)은 막을 수 없다 — min이 모든 사용자를 잠근다. 그래서 커밋 전·push 후
여기서 0 <= min <= latest <= pubspec.yaml 빌드 번호(+N)를 확인한다.

사용: python tool/check_app_version.py [app-version.json] [pubspec.yaml]
실패하면 이유를 출력하고 종료 코드 1.
"""

import json
import re
import sys


def _is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def check(policy_path, pubspec_path):
    errors = []
    with open(policy_path, encoding="utf-8") as f:
        try:
            data = json.load(f)
        except json.JSONDecodeError as e:
            return [f"JSON 해석 실패: {e}"]
    with open(pubspec_path, encoding="utf-8") as f:
        m = re.search(r"^version:\s*[\d.]+\+(\d+)\s*$", f.read(), re.M)
    if not m:
        return [f"{pubspec_path}에서 'version: x.y.z+N'을 못 찾음"]
    build = int(m.group(1))

    android = data.get("android") if isinstance(data, dict) else None
    if not isinstance(android, dict):
        return ['"android" 객체가 없음']
    latest = android.get("latest_version_code")
    minimum = android.get("min_version_code")
    message = android.get("message")
    if not _is_int(latest):
        errors.append(f"latest_version_code가 정수가 아님: {latest!r}")
    if not _is_int(minimum):
        errors.append(f"min_version_code가 정수가 아님: {minimum!r}")
    if message is not None and not (isinstance(message, str) and message.strip()):
        errors.append(f"message는 null 또는 비어 있지 않은 문자열: {message!r}")
    if errors:
        return errors
    if minimum < 0:
        errors.append(f"min_version_code < 0: {minimum}")
    if minimum > latest:
        errors.append(f"min_version_code({minimum}) > latest_version_code({latest})")
    if latest > build:
        errors.append(
            f"latest_version_code({latest}) > pubspec 빌드 번호({build}) — "
            "아직 없는 버전. 오타(예: 25 → 250)면 모든 사용자가 잠길 수 있음"
        )
    return errors


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8")  # Windows 콘솔(cp949)에서도 한글·기호 출력
    policy_path = argv[1] if len(argv) > 1 else "docs/app-version.json"
    pubspec_path = argv[2] if len(argv) > 2 else "pubspec.yaml"
    errors = check(policy_path, pubspec_path)
    if errors:
        for e in errors:
            print(f"FAIL {policy_path}: {e}")
        return 1
    print(f"OK {policy_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
