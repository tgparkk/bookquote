// YES24 Open API 클라이언트 + 응답 매퍼.
//
// 알라딘 OpenAPI가 2026-10-30 서비스를 종료해(응답: errorCode 999 "www.aladin.co.kr
// 도메인을 통한 OpenAPI서비스는 종료되었습니다.") 책 검색 공급자를 YES24로 바꿨다.
//
// - 문서: https://developers.yes24.com (샘플: github.com/yes24-AX/yes24-openapi-samples)
// - 인증: `X-Api-Key` 헤더. 한도: 초당 5회 · 일 5,000회(키별, KST 자정 초기화)
// - 응답: `{ success, message, data: { items[], currentPage, pageSize, totalCount }, errorCode }`
//   검색(itemList)·단건 조회(itemDetail) 모두 같은 목록 구조.
//
// 매핑 결과(BookItem)는 알라딘 시절과 같은 필드 이름을 유지한다 — 이미 설치된 앱의
// `AladinBookDto.fromJson`이 그대로 읽을 수 있어야 해서.

const YES24_BASE = "https://apis.yes24.com/v1/goods";
const DEFAULT_TIMEOUT_MS = 8000;
const MAX_DESCRIPTION = 1500;
/// 초당 한도(RATE_001)일 때 한 번만 기다렸다 재시도. Retry-After가 이보다 길면 바로 실패.
const MAX_RETRY_WAIT_MS = 2000;
/// 같은 초에 막힌 요청들이 동시에 재시도해 또 막히지 않도록 더하는 무작위 지연 상한.
const RETRY_JITTER_MS = 500;
const NOT_FOUND_CODES = new Set(["SEARCH_001", "GOODS_001", "GOODS_002"]);

export class BookSourceError extends Error {
  constructor(public code: BookSourceErrorCode, message: string, public status: number = 502) {
    super(message);
    this.name = "BookSourceError";
  }
}

export type BookSourceErrorCode =
  | "RATE_LIMIT"      // 초당·일일 호출 한도 초과
  | "UPSTREAM"        // YES24 5xx·timeout·인증 실패
  | "PARSE"           // 응답 JSON 파싱 실패
  | "NOT_FOUND"       // 결과 0건 (정상 응답이지만 클라이언트가 분기해야 함)
  | "INVALID_INPUT";  // 클라이언트 입력 검증 실패

export interface BookItem {
  isbn13: string;
  isbn10?: string;
  title: string;
  author?: string;
  publisher?: string;
  pubDate?: string;
  coverUrl?: string;
  description?: string;
  categoryName?: string;
  itemId?: string;
  pageCount?: number;
  /// 메타 출처. `books.source`에 그대로 저장된다.
  source: "yes24";
}

export interface SearchResult {
  items: BookItem[];
  totalResults: number;
  page: number;
  size: number;
}

export interface Yes24Deps {
  fetchImpl?: typeof fetch;
  sleep?: (ms: number) => Promise<void>;
  timeoutMs?: number;
}

interface Yes24RawItem {
  itemId?: number | null;
  title?: string | null;
  author?: string | null;
  publisher?: string | null;
  isbn10?: string | null;
  isbn13?: string | null;
  publishDate?: string | null;
  goodsSortNm?: string | null;
  cover?: string | null;
  pages?: number | null;
  contentDetail?: {
    bookIntroduction?: string | null;
    bookSummary?: string | null;
  } | null;
}

interface Yes24Envelope {
  success?: boolean;
  message?: string | null;
  errorCode?: string | null;
  data?: {
    items?: Yes24RawItem[] | null;
    totalCount?: number | null;
  } | null;
}

export async function searchYes24(
  opts: { apiKey: string; query: string; page: number; size: number },
  deps: Yes24Deps = {},
): Promise<SearchResult> {
  const params = new URLSearchParams({
    query: opts.query,
    category: "BOOK", // 국내도서 (알라딘 SearchTarget=Book과 같은 범위)
    // 인기도순. 정확도순(RELATION)은 실제 비교(2026-12-17)에서 "데미안"에 악보집,
    // "해리 포터"에 파생서가 먼저 나와 사람이 찾는 책이 밀렸다.
    sort: "DEFAULT",
    page: String(opts.page),
    pageSize: String(opts.size),
    // detail=Y: pages(쪽수)·contentDetail(책 소개) 포함 — 등록 직후 두께 시각화용
    detail: "Y",
  });
  const env = await fetchYes24(`${YES24_BASE}/itemList?${params}`, opts.apiKey, deps);
  return toSearchResult(env, opts.page, opts.size);
}

export async function lookupYes24(
  opts: { apiKey: string; isbn: string },
  deps: Yes24Deps = {},
): Promise<SearchResult> {
  const isbn13 = toIsbn13(opts.isbn);
  if (!isbn13) {
    throw new BookSourceError("INVALID_INPUT", "ISBN 형식이 잘못됨.", 400);
  }
  const params = new URLSearchParams({ searchType: "ISBN13", query: isbn13, detail: "Y" });
  const env = await fetchYes24(`${YES24_BASE}/itemDetail?${params}`, opts.apiKey, deps);
  return toSearchResult(env, 1, 1);
}

function toSearchResult(env: Yes24Envelope, page: number, size: number): SearchResult {
  const raw = env.data?.items;
  const items = (Array.isArray(raw) ? raw : []).map(mapItem).filter((b): b is BookItem => b !== null);
  if (items.length === 0) {
    throw new BookSourceError("NOT_FOUND", "결과 없음", 200);
  }
  const total = env.data?.totalCount;
  return {
    items,
    totalResults: typeof total === "number" && total >= items.length ? total : items.length,
    page,
    size,
  };
}

async function fetchYes24(url: string, apiKey: string, deps: Yes24Deps): Promise<Yes24Envelope> {
  const sleep = deps.sleep ?? ((ms: number) => new Promise<void>((r) => setTimeout(r, ms)));

  let res = await request(url, apiKey, deps);
  if (res.status === 429 && res.body?.errorCode === "RATE_001") {
    const waitMs = retryAfterMs(res.retryAfter);
    if (waitMs <= MAX_RETRY_WAIT_MS) {
      await sleep(Math.min(waitMs + Math.random() * RETRY_JITTER_MS, MAX_RETRY_WAIT_MS));
      res = await request(url, apiKey, deps);
    }
  }

  const { status, body } = res;
  if (status >= 200 && status < 300) {
    if (!body) throw new BookSourceError("PARSE", "YES24 응답 파싱 실패");
    if (body.success !== false) return body;
  }
  throw toError(status, body);
}

async function request(
  url: string,
  apiKey: string,
  deps: Yes24Deps,
): Promise<{ status: number; body: Yes24Envelope | null; retryAfter: string | null }> {
  const fetchImpl = deps.fetchImpl ?? fetch;
  const ctrl = new AbortController();
  const timeout = setTimeout(() => ctrl.abort(), deps.timeoutMs ?? DEFAULT_TIMEOUT_MS);
  try {
    const resp = await fetchImpl(url, {
      headers: { "X-Api-Key": apiKey, Accept: "application/json" },
      signal: ctrl.signal,
    });
    const text = await resp.text();
    return { status: resp.status, body: safeParseJson(text), retryAfter: resp.headers.get("Retry-After") };
  } catch (e) {
    throw new BookSourceError("UPSTREAM", `YES24 호출 실패: ${(e as Error).message}`);
  } finally {
    clearTimeout(timeout);
  }
}

function toError(status: number, body: Yes24Envelope | null): BookSourceError {
  const code = body?.errorCode ?? "";
  const detail = `${code || status}${body?.message ? ` ${body.message}` : ""}`;

  if (status === 429 || code.startsWith("RATE_")) {
    // 200 + envelope로 돌려준다 — 앱은 비-2xx를 전부 'UPSTREAM'(네트워크 오류 안내)으로
    // 뭉개므로, 2xx여야 `RATE_LIMIT` 코드를 읽어 "검색 제한" 안내를 띄울 수 있다.
    // NOT_FOUND와 같은 규칙. (구버전 앱도 서버 배포만으로 적용됨)
    return new BookSourceError("RATE_LIMIT", "책 검색 한도를 초과했어요.", 200);
  }
  if (NOT_FOUND_CODES.has(code)) {
    return new BookSourceError("NOT_FOUND", "결과 없음", 200);
  }
  if (status === 401 || code.startsWith("AUTH_")) {
    // 서버 설정 문제(키 누락·폐기) — 사용자 입력과 무관하므로 5xx로.
    return new BookSourceError("UPSTREAM", `YES24 인증 실패 (${detail})`, 500);
  }
  if (status === 400 || code.startsWith("PARAM_")) {
    return new BookSourceError("INVALID_INPUT", `YES24 요청 오류 (${detail})`, 400);
  }
  return new BookSourceError("UPSTREAM", `YES24 오류 (${detail})`, 502);
}

function retryAfterMs(header: string | null): number {
  const sec = Number(header);
  return Number.isFinite(sec) && sec > 0 ? sec * 1000 : 1000;
}

function safeParseJson(text: string): Yes24Envelope | null {
  try {
    const parsed = JSON.parse(text);
    return parsed && typeof parsed === "object" ? parsed : null;
  } catch {
    return null;
  }
}

// ── 매핑 ─────────────────────────────────────────────────

export function mapItem(raw: Yes24RawItem | null | undefined): BookItem | null {
  if (!raw) return null;
  const isbn13 = normalizeIsbn(raw.isbn13 ?? "");
  if (isbn13.length !== 13) return null; // ISBN13 없는 항목(세트 등)은 카탈로그 식별 불가 — 버림
  const title = (raw.title ?? "").trim();
  if (!title) return null;

  // books.isbn10은 UNIQUE — isbn13과 맞지 않는 값이 들어오면 다른 책과 충돌해 등록이 막힌다.
  const isbn10 = normalizeIsbn(raw.isbn10 ?? "");
  const isbn10Valid = isbn10.length === 10 && toIsbn13(isbn10) === isbn13;
  const pages = raw.pages;
  const pageCount = typeof pages === "number" && Number.isFinite(pages) && pages > 0 && pages < 10000
    ? Math.floor(pages)
    : undefined;
  const itemId = typeof raw.itemId === "number" && raw.itemId > 0 ? String(raw.itemId) : undefined;

  const item: BookItem = {
    isbn13,
    isbn10: isbn10Valid ? isbn10 : undefined,
    title,
    author: nonEmpty(raw.author),
    publisher: nonEmpty(raw.publisher),
    pubDate: normalizePubDate(raw.publishDate),
    coverUrl: normalizeCoverUrl(raw.cover),
    description: pickDescription(raw.contentDetail),
    categoryName: pickCategory(raw.goodsSortNm),
    itemId,
    pageCount,
    source: "yes24",
  };
  // undefined 키를 빼서 JSON·비교를 깔끔하게.
  return Object.fromEntries(Object.entries(item).filter(([, v]) => v !== undefined)) as unknown as BookItem;
}

function nonEmpty(v: string | null | undefined): string | undefined {
  const t = v?.trim();
  return t ? t : undefined;
}

/// `goodsSortNm`(관리분류)이 "국내도서"처럼 최상위 값뿐이면 버린다 — 쓸모가 없고,
/// upsert_book이 새 값으로 덮어써 기존(알라딘 시절) 세부 분류를 잃게 하기 때문.
function pickCategory(v: string | null | undefined): string | undefined {
  const name = nonEmpty(v);
  return name && /[->]/.test(name) ? name : undefined;
}

function normalizeCoverUrl(v: string | null | undefined): string | undefined {
  const url = nonEmpty(v);
  if (!url) return undefined;
  let https = url;
  if (https.startsWith("//")) https = `https:${https}`;
  // Android는 기본적으로 cleartext(http) 이미지를 막는다.
  else if (https.startsWith("http://")) https = `https://${https.slice("http://".length)}`;
  // YES24 기본 표지 L은 263×400 — 공유 카드(512px 리사이즈)에 흐려서 XL(791×1200)로.
  return https.replace(/^(https:\/\/image\.yes24\.com\/goods\/\d+)\/(?:S|M|L)$/, "$1/XL");
}

function pickDescription(detail: Yes24RawItem["contentDetail"]): string | undefined {
  const raw = nonEmpty(detail?.bookIntroduction) ?? nonEmpty(detail?.bookSummary);
  if (!raw) return undefined;
  const text = stripHtml(raw);
  if (!text) return undefined;
  return text.length > MAX_DESCRIPTION ? `${truncate(text, MAX_DESCRIPTION)}…` : text;
}

function truncate(text: string, max: number): string {
  let cut = text.slice(0, max);
  const last = cut.charCodeAt(cut.length - 1);
  if (last >= 0xd800 && last <= 0xdbff) cut = cut.slice(0, -1); // 서로게이트 쌍 반쪽
  return cut.replace(/&[#\w]*$/, "").trimEnd(); // 잘린 HTML 엔티티 조각
}

/// 출간일을 `YYYY-MM-DD`(연·월만 있으면 `YYYY-MM`, 연도만 있으면 `YYYY`)로.
/// 모르는 형식은 원문 그대로 — `pub_date`는 자유 형식 text이고 화면은 앞 4자만 연도로 쓴다.
export function normalizePubDate(v: string | null | undefined): string | undefined {
  const s = v?.trim();
  if (!s) return undefined;
  const pad = (n: string) => n.padStart(2, "0");
  let m = s.match(/^(\d{4})[-./](\d{1,2})[-./](\d{1,2})/);
  if (m) return `${m[1]}-${pad(m[2])}-${pad(m[3])}`;
  m = s.match(/^(\d{4})(\d{2})(\d{2})$/);
  if (m) return `${m[1]}-${m[2]}-${m[3]}`;
  m = s.match(/^(\d{4})[-./](\d{1,2})$/);
  if (m) return `${m[1]}-${pad(m[2])}`;
  m = s.match(/^(\d{4})\s*년\s*(\d{1,2})\s*월(?:\s*(\d{1,2})\s*일)?/);
  if (m) {
    const mm = m[2].padStart(2, "0");
    return m[3] ? `${m[1]}-${mm}-${m[3].padStart(2, "0")}` : `${m[1]}-${mm}`;
  }
  return s;
}

/// 책 소개 HTML을 평문으로. 줄바꿈 태그는 개행으로 바꾸고 나머지 태그는 지운다.
/// HTML 엔티티(&amp; 등)는 앱의 `decodeHtmlEntities`가 화면에서 푼다 — 여기선 보존.
/// 태그로 보는 건 `<` 다음이 영문자·`/`인 경우(+ `<!-- -->` 주석)만 — 한국어 소개글은 책 제목을
/// `<채식주의자>`처럼 꺾쇠로 감싸는 일이 흔해서, 그건 본문으로 남긴다.
export function stripHtml(html: string): string {
  return html
    .replace(/\r\n?/g, "\n")
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, "")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|div|li|h[1-6])\s*>/gi, "\n\n")
    .replace(/<\/?[a-z][^<>]*>/gi, "")
    .replace(/[ \t]+\n/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

export function normalizeIsbn(input: string): string {
  return input.replace(/[^0-9X]/gi, "").toUpperCase();
}

/// ISBN10 → ISBN13 (978 접두 + 체크디지트 재계산). ISBN13은 그대로. 그 외 null.
/// YES24 itemDetail은 ISBN13·상품번호로만 조회된다.
export function toIsbn13(input: string): string | null {
  const isbn = normalizeIsbn(input);
  if (/^\d{13}$/.test(isbn)) return isbn;
  if (!/^\d{9}[\dX]$/.test(isbn)) return null;
  const body = `978${isbn.slice(0, 9)}`;
  const sum = [...body].reduce((acc, d, i) => acc + Number(d) * (i % 2 === 0 ? 1 : 3), 0);
  return `${body}${(10 - (sum % 10)) % 10}`;
}
