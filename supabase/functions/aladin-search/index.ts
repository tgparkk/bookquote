// Edge Function: aladin-search  (이름은 레거시 — 실제 공급자는 YES24 Open API)
//
// 알라딘 OpenAPI가 2026-10-30 종료돼 내부 호출을 YES24로 바꿨다. 함수 이름과 입출력
// 계약은 그대로 둔다 — 이미 설치된 앱이 `aladin-search`를 부르고 응답을
// `AladinBookDto`로 읽기 때문에, 서버만 재배포하면 구버전 앱도 다시 검색된다.
//
// 클라이언트가 도서 API를 직접 부르지 않고 이 함수를 거치게 한다.
// - 키 노출 방지 (`YES24_API_KEY`는 Supabase secrets에)
// - JWT 강제로 익명·봇 호출 차단 (YES24 한도: 초당 5회 · 일 5,000회)
// - 통일된 에러 envelope `{ error: { code, message } }`
//
// 입력:
//   POST /functions/v1/aladin-search
//   { mode: "search", query: string, page?: number, size?: number }
//   { mode: "lookup", isbn:  string }
//
// 출력 (성공):
//   { items: BookItem[], totalResults, page, size }
// 출력 (실패):
//   { error: { code: BookSourceErrorCode, message } } + HTTP status

import {
  BookSourceError,
  type SearchResult,
  lookupYes24,
  searchYes24,
} from "../_shared/yes24.ts";
import { corsHeaders } from "../_shared/cors.ts";

interface SearchBody {
  mode: "search";
  query: string;
  page?: number;
  size?: number;
}

interface LookupBody {
  mode: "lookup";
  isbn: string;
}

type RequestBody = SearchBody | LookupBody;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return errorResponse("INVALID_INPUT", "POST만 허용", 405);
  }

  const apiKey = Deno.env.get("YES24_API_KEY");
  if (!apiKey) {
    return errorResponse(
      "UPSTREAM",
      "서버에 YES24_API_KEY가 설정되지 않았습니다.",
      500,
    );
  }

  let body: RequestBody;
  try {
    body = await req.json();
  } catch {
    return errorResponse("INVALID_INPUT", "JSON 본문이 잘못됨", 400);
  }

  try {
    const result = await dispatch(body, apiKey);
    return jsonResponse(result, 200);
  } catch (e) {
    if (e instanceof BookSourceError) {
      // RATE_LIMIT은 HTTP 200으로 나가 에러율에 안 잡히므로 로그로 남긴다(검색어는 기록 안 함).
      if (e.code !== "NOT_FOUND") console.warn(`[aladin-search] ${e.code}: ${e.message}`);
      return errorResponse(e.code, e.message, e.status);
    }
    return errorResponse("UPSTREAM", `알 수 없는 오류: ${(e as Error).message}`, 500);
  }
});

async function dispatch(body: RequestBody, apiKey: string): Promise<SearchResult> {
  if (body.mode === "search") {
    const query = (body.query ?? "").trim();
    if (query.length < 2) {
      throw new BookSourceError("INVALID_INPUT", "검색어는 최소 2자.", 400);
    }
    const page = sanitizePage(body.page);
    const size = sanitizeSize(body.size);
    return searchYes24({ apiKey, query, page, size });
  }
  if (body.mode === "lookup") {
    const isbn = (body.isbn ?? "").trim();
    if (!isbn) throw new BookSourceError("INVALID_INPUT", "ISBN 누락.", 400);
    return lookupYes24({ apiKey, isbn });
  }
  throw new BookSourceError("INVALID_INPUT", "mode는 'search' 또는 'lookup'.", 400);
}

function sanitizePage(v: unknown): number {
  const n = Number(v ?? 1);
  if (!Number.isFinite(n) || n < 1) return 1;
  return Math.min(Math.floor(n), 50);
}

function sanitizeSize(v: unknown): number {
  const n = Number(v ?? 20);
  if (!Number.isFinite(n) || n < 1) return 20;
  return Math.min(Math.floor(n), 50); // YES24 pageSize 상한 100, 앱은 20 사용
}

function jsonResponse(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function errorResponse(code: string, message: string, status: number): Response {
  return jsonResponse({ error: { code, message } }, status);
}
