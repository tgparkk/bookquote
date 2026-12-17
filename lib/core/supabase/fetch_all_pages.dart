// PostgREST 응답 상한을 넘는 목록을 쪽 단위로 끝까지 받는다.

/// PostgREST 한 번 응답 상한 — `supabase/config.toml`의 `max_rows`(호스팅 기본값도 1000).
/// 이보다 큰 `.limit()`을 줘도 이만큼만 온다.
const int kPostgrestMaxRows = 1000;

/// [fetchPage]로 `[from, to]`(양끝 포함, `.range(from, to)` 그대로) 구간을 차례로 받아
/// 이어 붙인다. 한 쪽이 [pageSize]보다 적게 오면 끝.
///
/// 쪽 사이에 순서가 바뀌지 않도록 [fetchPage]는 유일한 열까지 포함해 정렬해야 한다
/// (예: `created_at, id`).
Future<List<T>> fetchAllPages<T>(
  Future<List<T>> Function(int from, int to) fetchPage, {
  int pageSize = kPostgrestMaxRows,
}) async {
  assert(pageSize > 0);
  final all = <T>[];
  for (var from = 0; ; from += pageSize) {
    final page = await fetchPage(from, from + pageSize - 1);
    all.addAll(page);
    if (page.length < pageSize) return all;
  }
}
