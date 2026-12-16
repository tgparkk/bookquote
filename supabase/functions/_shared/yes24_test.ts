// yes24.ts 단위 테스트 — 네트워크 없이 fetch를 주입해 매핑·에러 분기를 검증한다.
//
// 실행: npx --yes deno test supabase/functions/_shared/yes24_test.ts

import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";

import {
  BookSourceError,
  lookupYes24,
  mapItem,
  normalizePubDate,
  searchYes24,
  stripHtml,
  toIsbn13,
} from "./yes24.ts";

// ── 픽스처 ──────────────────────────────────────────────

const fullItem = {
  itemId: 11681152,
  title: " 클린 코드 ",
  subTitle: "애자일 소프트웨어 장인 정신",
  author: "로버트 C. 마틴",
  publisher: "인사이트",
  isbn10: "8966260950",
  isbn13: "9788966260959",
  publishDate: "2013-12-24",
  goodsSortNm: "국내도서-IT 모바일",
  cover: "http://image.yes24.com/goods/11681152/XL",
  pages: 584,
  contentDetail: {
    bookIntroduction: "<p>나쁜 코드도 돌아간다.</p><p>하지만<br/>코드가 깨끗하지 못하면 &amp; ...</p>",
    bookSummary: "요약",
    tableOfContents: "1장",
  },
};

function jsonResponse(body: unknown, status = 200, headers: Record<string, string> = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...headers },
  });
}

/** 호출 기록을 남기는 가짜 fetch. responses를 순서대로 돌려준다. */
function fakeFetch(...responses: Response[]) {
  const calls: { url: string; headers: Headers }[] = [];
  const impl = (input: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(input), headers: new Headers(init?.headers) });
    const next = responses.shift();
    if (!next) throw new Error("unexpected extra fetch call");
    return Promise.resolve(next);
  };
  return { impl: impl as typeof fetch, calls };
}

const noSleep = () => Promise.resolve();

// ── 순수 함수 ───────────────────────────────────────────

Deno.test("mapItem: detail=Y 항목을 앱 계약 필드로 매핑", () => {
  assertEquals(mapItem(fullItem), {
    isbn13: "9788966260959",
    isbn10: "8966260950",
    title: "클린 코드",
    author: "로버트 C. 마틴",
    publisher: "인사이트",
    pubDate: "2013-12-24",
    coverUrl: "https://image.yes24.com/goods/11681152/XL",
    description: "나쁜 코드도 돌아간다.\n\n하지만\n코드가 깨끗하지 못하면 &amp; ...",
    categoryName: "국내도서-IT 모바일",
    itemId: "11681152",
    pageCount: 584,
    source: "yes24",
  });
});

Deno.test("mapItem: ISBN13·제목 없으면 버림", () => {
  assertEquals(mapItem({ ...fullItem, isbn13: "" }), null);
  assertEquals(mapItem({ ...fullItem, isbn13: "12345" }), null);
  assertEquals(mapItem({ ...fullItem, isbn13: null }), null);
  assertEquals(mapItem({ ...fullItem, title: "  " }), null);
  assertEquals(mapItem(null), null);
});

Deno.test("mapItem: 비어 있거나 비현실적인 값은 생략", () => {
  const item = mapItem({
    itemId: 1,
    title: "책",
    isbn13: "9788936434595",
    isbn10: "",
    cover: "",
    pages: 0,
    contentDetail: null,
  });
  assertEquals(item, {
    isbn13: "9788936434595",
    title: "책",
    itemId: "1",
    source: "yes24",
  });
});

Deno.test("mapItem: 최상위 분류만 있으면(국내도서) categoryName 생략", () => {
  assertEquals(mapItem({ ...fullItem, goodsSortNm: "국내도서" })?.categoryName, undefined);
  assertEquals(mapItem({ ...fullItem, goodsSortNm: "국내도서>소설" })?.categoryName, "국내도서>소설");
});

Deno.test("mapItem: ISBN13과 맞지 않는 ISBN10은 버림 (isbn10 UNIQUE 충돌 방지)", () => {
  assertEquals(mapItem({ ...fullItem, isbn10: "8936434594" })?.isbn10, undefined);
  assertEquals(mapItem({ ...fullItem, isbn10: "89-6626-095-0" })?.isbn10, "8966260950");
});

Deno.test("mapItem: YES24 표지는 XL(791×1200)로 — 기본 L(263×400)은 공유 카드에 흐림", () => {
  const cover = (c: string) => mapItem({ ...fullItem, cover: c })?.coverUrl;
  assertEquals(cover("https://image.yes24.com/goods/108422348/L"), "https://image.yes24.com/goods/108422348/XL");
  assertEquals(cover("https://image.yes24.com/goods/108422348/M"), "https://image.yes24.com/goods/108422348/XL");
  assertEquals(cover("https://image.yes24.com/goods/108422348/XL"), "https://image.yes24.com/goods/108422348/XL");
  assertEquals(cover("https://other.example.com/a/L"), "https://other.example.com/a/L");
});

Deno.test("mapItem: 프로토콜 생략 표지 URL은 https로", () => {
  assertEquals(
    mapItem({ ...fullItem, cover: "//image.yes24.com/goods/1/XL" })?.coverUrl,
    "https://image.yes24.com/goods/1/XL",
  );
});

Deno.test("mapItem: 책 소개가 없으면 요약으로, 너무 길면 잘라냄", () => {
  const summaryOnly = mapItem({
    ...fullItem,
    contentDetail: { bookIntroduction: "", bookSummary: "요약문" },
  });
  assertEquals(summaryOnly?.description, "요약문");

  const long = mapItem({
    ...fullItem,
    contentDetail: { bookIntroduction: "가".repeat(5000) },
  });
  assert(long?.description !== undefined);
  assertEquals(long.description.length, 1501); // 1500자 + 말줄임표
  assert(long.description.endsWith("…"));

  // 이모지(서로게이트 쌍) 한가운데서 자르지 않는다.
  const emoji = mapItem({
    ...fullItem,
    contentDetail: { bookIntroduction: "가".repeat(1499) + "😀" + "나".repeat(100) },
  });
  assertEquals(emoji?.description, "가".repeat(1499) + "…");

  // HTML 엔티티 중간에서 잘리면 조각을 버린다.
  const entity = mapItem({
    ...fullItem,
    contentDetail: { bookIntroduction: "가".repeat(1497) + "&amp;" + "나".repeat(100) },
  });
  assertEquals(entity?.description, "가".repeat(1497) + "…");
});

Deno.test("normalizePubDate: 여러 형식을 YYYY-MM-DD로", () => {
  assertEquals(normalizePubDate("2026-05-12"), "2026-05-12");
  assertEquals(normalizePubDate("20260512"), "2026-05-12");
  assertEquals(normalizePubDate("2026-05-12T00:00:00"), "2026-05-12");
  assertEquals(normalizePubDate("2026년 05월 12일"), "2026-05-12");
  assertEquals(normalizePubDate("2026"), "2026");
  assertEquals(normalizePubDate("2026.05.12"), "2026-05-12");
  assertEquals(normalizePubDate("2026/5/2"), "2026-05-02");
  assertEquals(normalizePubDate("2026-05"), "2026-05");
  assertEquals(normalizePubDate(" 근간 "), "근간"); // pub_date는 자유 형식 text
  assertEquals(normalizePubDate(""), undefined);
  assertEquals(normalizePubDate(undefined), undefined);
});

Deno.test("stripHtml: 줄바꿈 태그는 개행으로, 나머지 태그는 제거, 엔티티는 보존", () => {
  assertEquals(
    stripHtml("<b>굵게</b> 글<br>둘째 줄<BR />셋째 &lt;줄&gt;"),
    "굵게 글\n둘째 줄\n셋째 &lt;줄&gt;",
  );
  assertEquals(stripHtml("<p>하나</p>\n\n\n\n<p>둘</p>"), "하나\n\n둘");
});

Deno.test("stripHtml: 꺾쇠로 감싼 한글 책 제목은 태그가 아니므로 보존", () => {
  assertEquals(
    stripHtml("<채식주의자>의 작가 한강의 신작. <b>강추</b>"),
    "<채식주의자>의 작가 한강의 신작. 강추",
  );
});

Deno.test("stripHtml: 주석·style/script 블록 제거, CRLF 정규화", () => {
  assertEquals(stripHtml("앞<!-- a > b -->뒤"), "앞뒤");
  assertEquals(stripHtml("<style>p { color: red }</style><script>x()</script>본문"), "본문");
  assertEquals(stripHtml("하나\r\n\r\n\r\n\r\n둘"), "하나\n\n둘");
});

Deno.test("toIsbn13: ISBN10을 978 접두 + 체크디지트로 변환", () => {
  assertEquals(toIsbn13("8936434594"), "9788936434595");
  assertEquals(toIsbn13("89-3291-724-8"), "9788932917245");
  assertEquals(toIsbn13("9788936434595"), "9788936434595");
  assertEquals(toIsbn13("12345"), null);
});

// ── HTTP 분기 ───────────────────────────────────────────

Deno.test("searchYes24: 성공 — 요청 파라미터·헤더와 결과 매핑", async () => {
  const { impl, calls } = fakeFetch(
    jsonResponse({
      success: true,
      message: "성공",
      data: {
        items: [fullItem, { ...fullItem, isbn13: "" }],
        currentPage: 2,
        pageSize: 10,
        totalCount: 42,
      },
      errorCode: null,
    }),
  );

  const result = await searchYes24(
    { apiKey: "k-123", query: "클린 코드", page: 2, size: 10 },
    { fetchImpl: impl, sleep: noSleep },
  );

  assertEquals(result.totalResults, 42);
  assertEquals(result.page, 2);
  assertEquals(result.size, 10);
  assertEquals(result.items.length, 1);
  assertEquals(result.items[0].isbn13, "9788966260959");

  assertEquals(calls.length, 1);
  const url = new URL(calls[0].url);
  assertEquals(url.origin + url.pathname, "https://apis.yes24.com/v1/goods/itemList");
  assertEquals(url.searchParams.get("query"), "클린 코드");
  assertEquals(url.searchParams.get("category"), "BOOK");
  // 인기도순 — 실제 API 비교(2026-12-17)에서 정확도순(RELATION)은 "데미안"에 악보집,
  // "해리 포터"에 파생서가 먼저 나와 품질이 떨어졌다.
  assertEquals(url.searchParams.get("sort"), "DEFAULT");
  assertEquals(url.searchParams.get("page"), "2");
  assertEquals(url.searchParams.get("pageSize"), "10");
  assertEquals(url.searchParams.get("detail"), "Y");
  assertEquals(calls[0].headers.get("X-Api-Key"), "k-123");
});

Deno.test("searchYes24: 404 SEARCH_001 → NOT_FOUND(200)", async () => {
  const { impl } = fakeFetch(
    jsonResponse({ success: false, message: "검색 결과가 없습니다.", data: null, errorCode: "SEARCH_001" }, 404),
  );
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "없는책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "NOT_FOUND");
  assertEquals(e.status, 200);
});

Deno.test("searchYes24: YES24 코드 없는 404(게이트웨이·경로 변경) → UPSTREAM(502)", async () => {
  const { impl } = fakeFetch(new Response("<html>Not Found</html>", { status: 404 }));
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "UPSTREAM");
  assertEquals(e.status, 502);
});

Deno.test("searchYes24: 200인데 success:false → errorCode대로 분기", async () => {
  const { impl } = fakeFetch(jsonResponse({ success: false, errorCode: "SEARCH_001", data: null }));
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "NOT_FOUND");
});

Deno.test("searchYes24: 결과가 전부 ISBN 없음 → NOT_FOUND", async () => {
  const { impl } = fakeFetch(
    jsonResponse({ success: true, data: { items: [{ ...fullItem, isbn13: "" }], totalCount: 1 } }),
  );
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "세트", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "NOT_FOUND");
});

Deno.test("searchYes24: 일일 한도 RATE_002 → RATE_LIMIT(200 envelope), 재시도 안 함", async () => {
  const { impl, calls } = fakeFetch(
    jsonResponse({ success: false, errorCode: "RATE_002", message: "일일 호출 허용량을 초과했습니다." }, 429, {
      "Retry-After": "3600",
    }),
  );
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "RATE_LIMIT");
  // 2xx여야 앱(_invokeAladin)이 envelope을 읽어 "검색 제한" 안내를 띄운다.
  // 비-2xx는 FunctionException → 'UPSTREAM'으로 뭉개져 "네트워크 확인"으로 보임.
  assertEquals(e.status, 200);
  assertEquals(calls.length, 1);
});

Deno.test("searchYes24: 초당 한도 RATE_001 → 한 번 기다렸다 재시도", async () => {
  const slept: number[] = [];
  const { impl, calls } = fakeFetch(
    jsonResponse({ success: false, errorCode: "RATE_001" }, 429, { "Retry-After": "1" }),
    jsonResponse({ success: true, data: { items: [fullItem], totalCount: 1 } }),
  );
  const result = await searchYes24(
    { apiKey: "k", query: "책", page: 1, size: 20 },
    { fetchImpl: impl, sleep: (ms) => (slept.push(ms), Promise.resolve()) },
  );
  assertEquals(result.items.length, 1);
  assertEquals(calls.length, 2);
  assertEquals(slept.length, 1);
  // 동시 재시도 충돌을 피하려 Retry-After(1s)에 지터를 더한다 (상한 2s).
  assert(slept[0] >= 1000 && slept[0] <= 2000, `slept ${slept[0]}`);
});

Deno.test("searchYes24: Retry-After가 길면 재시도하지 않고 RATE_LIMIT", async () => {
  const { impl, calls } = fakeFetch(
    jsonResponse({ success: false, errorCode: "RATE_001" }, 429, { "Retry-After": "5" }),
  );
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "RATE_LIMIT");
  assertEquals(calls.length, 1);
});

Deno.test("searchYes24: 인증 실패 AUTH_002 → UPSTREAM(500)", async () => {
  const { impl } = fakeFetch(
    jsonResponse({ success: false, errorCode: "AUTH_002", message: "유효하지 않은 API Key입니다." }, 401),
  );
  const e = await assertRejects(
    () => searchYes24({ apiKey: "bad", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "UPSTREAM");
  assertEquals(e.status, 500);
  assert(e.message.includes("AUTH_002"));
});

Deno.test("searchYes24: JSON이 아닌 응답 → UPSTREAM", async () => {
  const { impl } = fakeFetch(new Response("<html>502 Bad Gateway</html>", { status: 502 }));
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "UPSTREAM");
  assertEquals(e.status, 502);
});

Deno.test("searchYes24: 200인데 본문이 JSON이 아님 → PARSE", async () => {
  const { impl } = fakeFetch(new Response("not json", { status: 200 }));
  const e = await assertRejects(
    () => searchYes24({ apiKey: "k", query: "책", page: 1, size: 20 }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "PARSE");
});

Deno.test("lookupYes24: ISBN10도 ISBN13으로 바꿔 itemDetail 조회", async () => {
  const { impl, calls } = fakeFetch(
    jsonResponse({ success: true, data: { items: [fullItem], totalCount: 1 } }),
  );
  const result = await lookupYes24({ apiKey: "k", isbn: "89-3643-459-4" }, { fetchImpl: impl, sleep: noSleep });
  assertEquals(result.items.length, 1);

  const url = new URL(calls[0].url);
  assertEquals(url.pathname, "/v1/goods/itemDetail");
  assertEquals(url.searchParams.get("searchType"), "ISBN13");
  assertEquals(url.searchParams.get("query"), "9788936434595");
  assertEquals(url.searchParams.get("detail"), "Y");
});

Deno.test("lookupYes24: 잘못된 ISBN → INVALID_INPUT(400), 호출 안 함", async () => {
  const { impl, calls } = fakeFetch();
  const e = await assertRejects(
    () => lookupYes24({ apiKey: "k", isbn: "123" }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "INVALID_INPUT");
  assertEquals(e.status, 400);
  assertEquals(calls.length, 0);
});

Deno.test("lookupYes24: GOODS_002 → NOT_FOUND", async () => {
  const { impl } = fakeFetch(
    jsonResponse({ success: false, errorCode: "GOODS_002", message: "ISBN13에 해당하는 상품을 찾을 수 없습니다." }, 404),
  );
  const e = await assertRejects(
    () => lookupYes24({ apiKey: "k", isbn: "9788936434595" }, { fetchImpl: impl, sleep: noSleep }),
    BookSourceError,
  );
  assertEquals(e.code, "NOT_FOUND");
});
