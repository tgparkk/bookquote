// PostgREST 응답 상한을 넘는 목록 — 쪽 단위로 끝까지 받는다.
import 'package:bookquote/core/supabase/fetch_all_pages.dart';
import 'package:flutter_test/flutter_test.dart';

/// 0..total-1 을 담은 서버 흉내 — `.range(from, to)`처럼 양끝 포함.
({Future<List<int>> Function(int, int) fetch, List<(int, int)> calls}) _server(
  int total,
) {
  final calls = <(int, int)>[];
  Future<List<int>> fetch(int from, int to) async {
    calls.add((from, to));
    return [for (var i = from; i <= to && i < total; i++) i];
  }

  return (fetch: fetch, calls: calls);
}

void main() {
  test('상한을 넘으면 다음 쪽을 이어 받는다 (2,345행 → 3쪽)', () async {
    final s = _server(2345);
    final all = await fetchAllPages(s.fetch);
    expect(all, hasLength(2345));
    expect(all.first, 0);
    expect(all.last, 2344);
    expect(s.calls, [(0, 999), (1000, 1999), (2000, 2999)]);
  });

  test('딱 맞게 떨어지면 빈 쪽을 한 번 더 보고 끝', () async {
    final s = _server(2000);
    expect(await fetchAllPages(s.fetch), hasLength(2000));
    expect(s.calls, hasLength(3));
  });

  test('한 쪽이 안 차면 한 번만 부른다 (빈 목록 포함)', () async {
    final few = _server(7);
    expect(await fetchAllPages(few.fetch), hasLength(7));
    expect(few.calls, [(0, 999)]);

    final none = _server(0);
    expect(await fetchAllPages(none.fetch), isEmpty);
    expect(none.calls, hasLength(1));
  });

  test('쪽 크기를 줄 수 있다', () async {
    final s = _server(5);
    expect(await fetchAllPages(s.fetch, pageSize: 2), [0, 1, 2, 3, 4]);
    expect(s.calls, [(0, 1), (2, 3), (4, 5)]);
  });
}
