// 책 데이터 레이어.
//
// 1. `searchBooks(query)` — Edge Function `aladin-search` 호출, AladinBookDto 리스트
//    (함수·DTO 이름은 레거시. 알라딘 OpenAPI 종료(2026-10-30) 후 실제 공급자는 YES24)
// 2. `lookupByIsbn(isbn)` — Edge Function lookup 모드
// 3. `upsertBook(dto)` — Supabase `upsert_book(book jsonb)` RPC, 영속화 후 도메인 Book 반환
// 4. `findCachedByQuery(query)` — `public.books`에서 title/author ilike 사전 조회
// 5. `getById(id)` — `public.books`에서 단건 조회
//
// 외부 호출은 모두 `supabase.functions.invoke` / `supabase.from(...)`. JWT는 SDK가
// 자동 첨부.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/fetch_all_pages.dart';
import '../../../core/supabase/supabase_init.dart';
import '../domain/book.dart';
import '../domain/library_entry.dart';
import '../domain/reading_dates.dart';
import '../domain/user_book_on_day.dart';
import 'aladin_dto.dart';

/// [BookRepository.listMyLibrary] 기본 상한(최근 담은 순).
const int kMyLibraryListLimit = 500;

class BookRepositoryException implements Exception {
  BookRepositoryException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => 'BookRepositoryException($code): $message';
}

/// PR23: 지금 읽고 있는 책 1건 — 책 메타 + 시작일.
typedef CurrentlyReading = ({Book book, DateTime startedAt});

class BookRepository {
  BookRepository(this._client);

  final SupabaseClient _client;

  static const _searchFn = 'aladin-search';
  static const _enrichPageCountFn = 'enrich-book-page-count';
  static const _booksTable = 'books';
  static const _userBooksTable = 'user_books';

  /// 책 검색 (Edge Function 경유 — 공급자 YES24).
  Future<AladinSearchResponse> searchBooks({
    required String query,
    int page = 1,
    int size = 20,
  }) async {
    return _invokeAladin({
      'mode': 'search',
      'query': query,
      'page': page,
      'size': size,
    });
  }

  /// ISBN 단건 조회 (Edge Function lookup).
  Future<AladinSearchResponse> lookupByIsbn(String isbn) {
    return _invokeAladin({'mode': 'lookup', 'isbn': isbn});
  }

  /// 검색 응답 한 건을 `public.books`에 upsert. 반환은 영속화된 도메인 [Book].
  Future<Book> upsertBook(AladinBookDto dto) async {
    final payload = <String, dynamic>{
      'isbn13': dto.isbn13,
      if (dto.isbn10 != null) 'isbn10': dto.isbn10,
      'title': dto.title,
      if (dto.author != null) 'author': dto.author,
      if (dto.publisher != null) 'publisher': dto.publisher,
      if (dto.pubDate != null) 'pub_date': dto.pubDate,
      if (dto.coverUrl != null) 'cover_url': dto.coverUrl,
      if (dto.description != null) 'description': dto.description,
      if (dto.categoryName != null) 'category_name': dto.categoryName,
      'source': 'yes24',
      if (dto.itemId != null) 'source_id': dto.itemId,
      if (dto.pageCount != null) 'page_count': dto.pageCount,
    };
    try {
      final row = await _client.rpc('upsert_book', params: {'book': payload});
      // RPC가 row 단건 또는 List 반환 — supabase_flutter는 보통 Map 반환
      final map = row is List ? row.first as Map<String, dynamic> : row as Map<String, dynamic>;
      final book = Book.fromJson(map);
      // page_count가 비어 있으면 서버에서 Google Books로 비동기 보강. 응답
      // 안 기다림 — 미수집 책은 stack/shelf view의 "두께 미수집" 섹션이 명시적으로
      // 노출하고 사용자가 수동 입력 가능(BottomSheet).
      _fireEnrichPageCount(book);
      return book;
    } on PostgrestException catch (e) {
      throw BookRepositoryException('UPSERT_FAILED', e.message);
    }
  }

  /// 서버측 Edge Function을 호출해 Google Books에서 페이지 수를 받아 채운다.
  /// fire-and-forget — 호출 결과는 무시하며 다음 서재 로드 시 자연 반영.
  /// 외부 API 미수집은 정상 운영 시나리오라 에러로 취급하지 않음.
  void _fireEnrichPageCount(Book book) {
    if (book.pageCount != null) return;
    unawaited(
      _client.functions
          .invoke(_enrichPageCountFn, body: {
            'bookId': book.id,
            'isbn13': book.isbn13,
          })
          .then((_) {}, onError: (_) {}),
    );
  }

  /// 사용자가 BottomSheet에서 직접 입력한 페이지 수를 books 카탈로그에 반영.
  /// 1 이상이어야 하며 10,000 미만(DB CHECK 동일).
  Future<void> setBookPageCount(String bookId, int pageCount) async {
    if (pageCount < 1 || pageCount >= 10000) {
      throw BookRepositoryException('VAL_PAGE_COUNT', '쪽수는 1~9999 사이여야 해요.');
    }
    try {
      await _client
          .from(_booksTable)
          .update({'page_count': pageCount})
          .eq('id', bookId);
    } on PostgrestException catch (e) {
      throw BookRepositoryException('SET_PAGE_COUNT_FAILED', e.message);
    }
  }

  /// 캐시된 books 테이블에서 title/author 부분일치로 미리 찾는다 (외부 API 호출 절감).
  Future<List<Book>> findCachedByQuery(String query, {int limit = 5}) async {
    final pattern = '%${_escapeLike(query.trim())}%';
    try {
      final rows = await _client
          .from(_booksTable)
          .select()
          .or('title.ilike.$pattern,author.ilike.$pattern')
          .limit(limit);
      return rows.map((r) => Book.fromJson(r)).toList();
    } on PostgrestException catch (e) {
      throw BookRepositoryException('CACHE_QUERY_FAILED', e.message);
    }
  }

  Future<Book?> getById(String id) async {
    try {
      final row = await _client.from(_booksTable).select().eq('id', id).maybeSingle();
      if (row == null) return null;
      return Book.fromJson(row);
    } on PostgrestException catch (e) {
      throw BookRepositoryException('FETCH_FAILED', e.message);
    }
  }

  // ── 내 서재 ──────────────────────────────────────────

  /// 현재 로그인 사용자의 서재에 책을 추가한다. 이미 있으면 idempotent.
  /// [status]를 주면 `reading_status`에도 기록(담을 때 고른 상태 — 서재 상태
  /// 필터용). [startedAt]·[finishedAt]도 같은 요청에 실어 반쯤 저장되지 않게 한다.
  /// 안 준 값은 기존 것을 건드리지 않는다. 날짜 범위 거절은 'VAL_DATE_RANGE',
  /// 비로그인 상태면 [BookRepositoryException] 'NOT_AUTHENTICATED'.
  Future<void> addToLibrary(
    String bookId, {
    ReadingStatus? status,
    DateTime? startedAt,
    DateTime? finishedAt,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw BookRepositoryException('NOT_AUTHENTICATED', '로그인이 필요해요.');
    }
    try {
      await _client.from(_userBooksTable).upsert(
        {
          'user_id': uid,
          'book_id': bookId,
          'reading_status': ?status?.name,
          if (startedAt != null) 'started_at': formatReadingDate(startedAt),
          if (finishedAt != null) 'finished_at': formatReadingDate(finishedAt),
        },
        onConflict: 'user_id,book_id',
      );
    } on PostgrestException catch (e) {
      if (e.code == '23514') throw _dateRangeError();
      throw BookRepositoryException('ADD_LIBRARY_FAILED', e.message);
    }
  }

  /// 서재 책의 `reading_status`만 바꾼다(길게 누르기 [읽고 싶은 책으로] ·
  /// [다 읽음]의 "기억이 안 나요"). 읽기 날짜가 있으면 판정은 날짜가 우선이라
  /// (`libraryStatusOf`) 호출자는 날짜 없는 책에만 쓴다.
  Future<void> setReadingStatus(String bookId, ReadingStatus status) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw BookRepositoryException('NOT_AUTHENTICATED', '로그인이 필요해요.');
    }
    try {
      await _client
          .from(_userBooksTable)
          .update({'reading_status': status.name})
          .eq('user_id', uid)
          .eq('book_id', bookId);
    } on PostgrestException catch (e) {
      throw BookRepositoryException('SET_STATUS_FAILED', e.message);
    }
  }

  /// 서재에서 제거.
  Future<void> removeFromLibrary(String bookId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      await _client
          .from(_userBooksTable)
          .delete()
          .eq('user_id', uid)
          .eq('book_id', bookId);
    } on PostgrestException catch (e) {
      throw BookRepositoryException('REMOVE_LIBRARY_FAILED', e.message);
    }
  }

  /// 이 책이 내 서재에 담겨 있는지 (EXISTS — 한 행만 조회). `listMyLibrary`는 상한이 있어
  /// 아주 큰 서재에선 누락될 수 있으니 정확 판정은 이쪽으로. 비로그인이면 false.
  Future<bool> isInLibrary(String bookId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final rows = await _client
          .from(_userBooksTable)
          .select('book_id')
          .eq('user_id', uid)
          .eq('book_id', bookId)
          .limit(1);
      return rows.isNotEmpty;
    } on PostgrestException catch (e) {
      throw BookRepositoryException('FETCH_FAILED', e.message);
    }
  }

  /// 내 서재 목록 — 책 + 담은 시각·읽기 날짜·상태·별점. added_at desc.
  /// 서재 [책] 탭의 상태 필터 권수·정렬이 전체 기준이어야 해서 상한을 넉넉히
  /// (구 50 → 500, 2026-09-26). 꽉 차 있으면([kMyLibraryListLimit]권) 잘렸을 수 있다 —
  /// 전체가 꼭 필요한 곳(결산)은 [listMyLibraryAll].
  Future<List<LibraryEntry>> listMyLibrary({
    int limit = kMyLibraryListLimit,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final rows = await _client
          .from(_userBooksTable)
          .select(_libraryColumns)
          .eq('user_id', uid)
          .order('added_at', ascending: false)
          .limit(limit);
      return [for (final r in rows) _libraryEntryFromRow(r)];
    } on PostgrestException catch (e) {
      throw BookRepositoryException('LIST_LIBRARY_FAILED', e.message);
    }
  }

  /// 내 서재 전체 — 상한 없이 쪽 단위로 끝까지. 담은 순(오래된 것부터, 같으면 book_id).
  /// 서재가 [kMyLibraryListLimit]권 이상인 드문 경우에만 쓴다(독서 결산).
  /// 받는 사이 새로 담긴 책은 끝에 붙으므로 앞 쪽이 밀리지 않고, 그래도 겹치면 한 번만.
  Future<List<LibraryEntry>> listMyLibraryAll() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final rows = await fetchAllPages(
        (start, end) => _client
            .from(_userBooksTable)
            .select(_libraryColumns)
            .eq('user_id', uid)
            .order('added_at', ascending: true)
            .order('book_id', ascending: true)
            .range(start, end),
      );
      final seen = <String>{};
      return [
        for (final r in rows)
          if (seen.add((r['book'] as Map<String, dynamic>)['id'] as String))
            _libraryEntryFromRow(r),
      ];
    } on PostgrestException catch (e) {
      throw BookRepositoryException('LIST_LIBRARY_FAILED', e.message);
    }
  }

  static const _libraryColumns =
      'added_at, started_at, finished_at, reading_status, rating, '
      'book:books(*)';

  static LibraryEntry _libraryEntryFromRow(Map<String, dynamic> r) => (
    book: Book.fromJson(r['book'] as Map<String, dynamic>),
    addedAt: DateTime.parse(r['added_at'] as String),
    startedAt: parseReadingDate(r['started_at'] as String?),
    finishedAt: parseReadingDate(r['finished_at'] as String?),
    readingStatus: (r['reading_status'] as String?) ?? 'reading',
    rating: (r['rating'] as num?)?.toInt(),
  );

  /// 내 서재 책 권수. 비로그인이면 0. ('내 정보' 화면 요약용 — `listMyLibrary`는
  /// 상한이 있어 `.length`로는 부정확할 수 있으니 count 쿼리로.)
  Future<int> countMyLibrary() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return 0;
    try {
      final res = await _client
          .from(_userBooksTable)
          .select('book_id')
          .eq('user_id', uid)
          .count(CountOption.exact);
      return res.count;
    } on PostgrestException catch (e) {
      throw BookRepositoryException('COUNT_FAILED', e.message);
    }
  }

  /// 친구의 공개 서재 책 목록 (PR18-C 친구 프로필 책 탭).
  /// `user_books_friends_read` RLS(`auth.uid()` follower + 친구 `is_library_public=true`)가
  /// 게이트 — 정책 통과 못하면 0 row. 클라이언트엔 단순 `eq('user_id', userId)` 쿼리만.
  Future<List<Book>> listFriendBooks(String userId, {int limit = 50}) async {
    try {
      final rows = await _client
          .from(_userBooksTable)
          .select('book:books(*)')
          .eq('user_id', userId)
          .order('added_at', ascending: false)
          .limit(limit);
      return rows
          .map((r) => Book.fromJson(r['book'] as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      throw BookRepositoryException('LIST_FRIEND_LIBRARY_FAILED', e.message);
    }
  }

  Future<Book?> getByIsbn(String isbn13) async {
    try {
      final row = await _client
          .from(_booksTable)
          .select()
          .eq('isbn13', isbn13)
          .maybeSingle();
      if (row == null) return null;
      return Book.fromJson(row);
    } on PostgrestException catch (e) {
      throw BookRepositoryException('FETCH_FAILED', e.message);
    }
  }

  // ── 별점 ────────────────────────────────────────────

  /// 내가 이 책에 매긴 별점 (1~5). 안 매겼거나 비로그인이면 null.
  Future<int?> getMyRating(String bookId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return null;
    try {
      final row = await _client
          .from(_userBooksTable)
          .select('rating')
          .eq('user_id', uid)
          .eq('book_id', bookId)
          .maybeSingle();
      return (row?['rating'] as num?)?.toInt();
    } on PostgrestException catch (e) {
      throw BookRepositoryException('FETCH_FAILED', e.message);
    }
  }

  /// 별점을 매긴다(1~5). 그 책이 서재에 없으면 자동으로 추가된다.
  /// [rating]이 null이면 별점을 지운다(서재에는 그대로 둔다). 비로그인이면 'NOT_AUTHENTICATED'.
  Future<void> setMyRating(String bookId, int? rating) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw BookRepositoryException('NOT_AUTHENTICATED', '로그인이 필요해요.');
    }
    if (rating != null && (rating < 1 || rating > 5)) {
      throw BookRepositoryException('VAL_INVALID', '별점은 1~5 사이여야 해요.');
    }
    try {
      if (rating == null) {
        await _client
            .from(_userBooksTable)
            .update({'rating': null})
            .eq('user_id', uid)
            .eq('book_id', bookId);
      } else {
        await _client.from(_userBooksTable).upsert(
          {'user_id': uid, 'book_id': bookId, 'rating': rating},
          onConflict: 'user_id,book_id',
        );
      }
    } on PostgrestException catch (e) {
      throw BookRepositoryException('SET_RATING_FAILED', e.message);
    }
  }

  // ── 독서 시작/완독일 (PR17-A) ─────────────────────────────

  /// 이 책의 내 시작·완독일. 비로그인이거나 서재에 없으면 빈 ReadingDates.
  Future<ReadingDates> getReadingDates(String bookId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const ReadingDates();
    try {
      final row = await _client
          .from(_userBooksTable)
          .select('started_at, finished_at')
          .eq('user_id', uid)
          .eq('book_id', bookId)
          .maybeSingle();
      if (row == null) return const ReadingDates();
      return ReadingDates.fromRow(row);
    } on PostgrestException catch (e) {
      throw BookRepositoryException('FETCH_FAILED', e.message);
    }
  }

  /// 시작일/완독일을 set 또는 unset(date=null). 그 책이 서재에 없으면 자동으로
  /// 추가된다 (`setMyRating`과 같은 upsert + auto-add 패턴). 비로그인이면
  /// 'NOT_AUTHENTICATED'. DB CHECK 위반(`finished_at < started_at`)은
  /// 'VAL_DATE_RANGE'로 매핑.
  Future<void> setReadingDate({
    required String bookId,
    required ReadingDateKind kind,
    DateTime? date,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw BookRepositoryException('NOT_AUTHENTICATED', '로그인이 필요해요.');
    }
    final column = kind == ReadingDateKind.started ? 'started_at' : 'finished_at';
    final value = date == null ? null : formatReadingDate(date);
    try {
      await _client.from(_userBooksTable).upsert(
        {'user_id': uid, 'book_id': bookId, column: value},
        onConflict: 'user_id,book_id',
      );
    } on PostgrestException catch (e) {
      if (e.code == '23514') throw _dateRangeError();
      throw BookRepositoryException('SET_READING_DATE_FAILED', e.message);
    }
  }

  /// PR23: 지금 읽고 있는 책 — `started_at IS NOT NULL AND finished_at IS NULL`.
  /// 홈 NowReadingRow 가로 스크롤용. 최근 시작순 limit. partial index
  /// `user_books_started_idx`(20260517 마이그레이션)로 풀 스캔 회피.
  Future<List<CurrentlyReading>> listCurrentlyReading({int limit = 7}) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final rows = await _client
          .from(_userBooksTable)
          .select('started_at, book:books(*)')
          .eq('user_id', uid)
          .not('started_at', 'is', null)
          .filter('finished_at', 'is', null)
          .order('started_at', ascending: false)
          .limit(limit);
      return rows
          .map(
            (r) => (
              book: Book.fromJson(r['book'] as Map<String, dynamic>),
              startedAt: parseReadingDate(r['started_at'] as String?) ??
                  DateTime.now(),
            ),
          )
          .toList();
    } on PostgrestException catch (e) {
      throw BookRepositoryException('LIST_CURRENTLY_READING_FAILED', e.message);
    }
  }

  /// 캘린더 마커용 — `(user_id, started_at∪finished_at in [first, next))`인 user_books
  /// row를 books join + 별점과 함께 가져온다. provider가 `buildCalendarMarkers`로
  /// 날짜별 grouping. partial index 2개로 풀 스캔 회피(20260517 마이그레이션 참조).
  Future<List<UserBookReadingRow>> listCalendarMarkers({
    required int year,
    required int month,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const [];

    final firstDay = formatReadingDate(DateTime(year, month, 1));
    final nextMonth = formatReadingDate(DateTime(year, month + 1, 1));

    try {
      final rows = await _client
          .from(_userBooksTable)
          .select('rating, started_at, finished_at, book:books(*)')
          .eq('user_id', uid)
          .or(
            'and(started_at.gte.$firstDay,started_at.lt.$nextMonth),'
            'and(finished_at.gte.$firstDay,finished_at.lt.$nextMonth)',
          );

      return rows
          .map(
            (r) => UserBookReadingRow(
              book: Book.fromJson(r['book'] as Map<String, dynamic>),
              startedAt: parseReadingDate(r['started_at'] as String?),
              finishedAt: parseReadingDate(r['finished_at'] as String?),
              rating: (r['rating'] as num?)?.toInt(),
            ),
          )
          .toList();
    } on PostgrestException catch (e) {
      throw BookRepositoryException('LIST_CALENDAR_FAILED', e.message);
    }
  }

  Future<AladinSearchResponse> _invokeAladin(Map<String, dynamic> body) async {
    final FunctionResponse res;
    try {
      res = await _client.functions.invoke(_searchFn, body: body);
    } on FunctionException catch (e) {
      // Edge Function은 실패 시 non-2xx + `{error: {code, message}}`를 보낸다
      // (예: 알라딘 한도 초과 → 429 RATE_LIMIT). 그 code를 살려야 UI가
      // 한도 초과 안내를 띄울 수 있다. envelope이 없으면 UPSTREAM.
      final details = e.details;
      if (details is Map && details['error'] is Map) {
        final err = EdgeError.fromJson(
          Map<String, dynamic>.from(details['error'] as Map),
        );
        throw BookRepositoryException(err.code, err.message);
      }
      throw BookRepositoryException(
        'UPSTREAM',
        details?.toString() ?? e.toString(),
      );
    }

    final data = res.data;
    if (data is Map<String, dynamic>) {
      // Edge Function이 status 200 + {error: ...}로 감싸 보내는 경우도 방어
      if (data['error'] is Map<String, dynamic>) {
        final err = EdgeError.fromJson(data['error'] as Map<String, dynamic>);
        throw BookRepositoryException(err.code, err.message);
      }
      return AladinSearchResponse.fromJson(data);
    }
    throw BookRepositoryException('PARSE', 'Unexpected response shape: $data');
  }

  static BookRepositoryException _dateRangeError() =>
      BookRepositoryException('VAL_DATE_RANGE', '완독일은 시작일 이후여야 해요.');

  String _escapeLike(String input) =>
      input.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}');
}

final bookRepositoryProvider = Provider<BookRepository>((ref) {
  return BookRepository(supabase);
});
