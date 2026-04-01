# MCP 서버 베스트 프랙티스

이 문서는 MCP Tool과 Resource 구현에 대한 베스트 프랙티스를 설명합니다.

**중요**: 모든 Tool 개발은 **tool_spec.json 작성부터 시작**하여 스펙에 맞춰 코드를 구현하는 순서로 진행합니다.

## 1. MCP 개요

**Model Context Protocol (MCP)**는 AI 모델과 외부 시스템 간의 표준화된 통신 프로토콜입니다.

### MCP 서버 구성 요소

- **Tools**: AI가 실행할 수 있는 액션 (검색, 계산, API 호출)
- **Resources**: AI가 참조할 수 있는 데이터 (문서, 레코드)
- **Prompts**: 재사용 가능한 프롬프트 템플릿 (선택사항)

### 전송 방식

- **STDIO**: 프로덕션 환경, 낮은 지연시간
- **HTTP**: 개발 환경, 디버깅 용이

## 2. Tools vs Resources

### 2.1 Tools (액션)

**Tools는 AI가 실행할 수 있는 함수입니다.**

#### 언제 Tool을 사용하나?

- 데이터를 **검색**할 때
- 외부 API를 **호출**할 때
- **계산**을 수행할 때
- **상태를 변경**할 때

#### Tool 구현 예시

```typescript
server.tool("search_products", "상품을 검색합니다.", schema, async (params) => {
  try {
    const results = await service.search(params.name, params.category);
    return {
      content: [{ type: "text", text: JSON.stringify(successResponse(results)) }],
    };
  } catch (error) {
    return {
      content: [{ type: "text", text: JSON.stringify(errorResponse(String(error))) }],
    };
  }
});
```

### 2.2 Resources (데이터)

**Resources는 AI가 참조할 수 있는 정적 또는 동적 데이터입니다.**

#### 언제 Resource를 사용하나?

- **개별 레코드**를 조회할 때
- **문서 내용**을 제공할 때
- **설정 정보**를 제공할 때
- **메타데이터**를 제공할 때

#### Resource 구현 예시

```typescript
server.resource("product", "product-search://{product_id}", async (uri) => {
  const productId = uri.pathname.split("/").pop() ?? "";
  const product = await service.getById(productId);
  return {
    contents: [
      {
        uri: uri.href,
        mimeType: "application/json",
        text: JSON.stringify(product),
      },
    ],
  };
});
```

### 2.3 Tools vs Resources 비교

| 구분          | Tools                | Resources          |
| ------------- | -------------------- | ------------------ |
| **목적**      | 액션 실행            | 데이터 제공        |
| **호출 방식** | 함수 호출            | URI 기반 조회      |
| **매개변수**  | 복잡한 매개변수 가능 | 단순한 식별자      |
| **응답**      | 동적 결과            | 정적/반정적 데이터 |
| **캐싱**      | 일반적으로 캐싱 안함 | 캐싱 가능          |
| **예시**      | 검색, 계산, API 호출 | 문서, 레코드, 설정 |

## 3. Tool 구현 베스트 프랙티스

### 3.1 함수 설계 원칙 (Tool Spec First)

#### tool_spec.json 기반 함수 설계

**1단계: tool_spec.json 작성**

```json
{
  "name": "search_products",
  "description": "CAP Retails에서 상품을 검색합니다. 영어 키워드만 지원하며 최대 3개 결과를 반환합니다.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "name": {
        "type": "string",
        "description": "검색할 상품명 키워드 (영어만 지원)",
        "minLength": 1,
        "maxLength": 100
      },
      "category": {
        "type": "string",
        "description": "상품 카테고리",
        "enum": ["HOBBIES", "BAGS", "GAMES"]
      }
    },
    "required": ["name"]
  }
}
```

**2단계: 스펙 기반 Zod 스키마 및 함수 구현**

```typescript
import { z } from "zod";

// tool_spec.json과 일치하는 Zod 스키마
const SearchProductsSchema = z.object({
  name: z.string().min(1).max(100),  // tool_spec.json: minLength: 1, maxLength: 100
  category: z.enum(["HOBBIES", "BAGS", "GAMES"]).optional(),  // tool_spec.json: enum
});

async function searchProducts(input: z.infer<typeof SearchProductsSchema>): Promise<MCPResponse> {
  // tool_spec.json의 제약 조건은 Zod가 자동 검증
  const results = await service.search(input.name.trim(), input.category);
  return successResponse(results);
}
```

### 3.2 에러 처리

#### 표준화된 에러 응답

```typescript
async function searchProducts(input: SearchProductsInput): Promise<MCPResponse> {
  try {
    if (!input.name?.trim()) {
      return errorResponse("검색어는 필수입니다");
    }

    const results = await service.search(input.name.trim());
    return successResponse(results);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return errorResponse(`입력 검증 오류: ${error.message}`);
    }
    logger.error({ error }, "예상치 못한 오류");
    return errorResponse("내부 서버 오류가 발생했습니다");
  }
}
```

#### 로깅 전략

```typescript
async function searchProducts(input: SearchProductsInput): Promise<MCPResponse> {
  logger.info({ name: input.name }, "상품 검색 요청 시작");

  try {
    const results = await service.search(input.name);
    logger.info({ count: results.length }, "상품 검색 완료");
    return successResponse(results);
  } catch (error) {
    logger.error({ name: input.name, error }, "상품 검색 오류");
    return errorResponse(String(error));
  }
}
```

### 3.3 입력 검증 (tool_spec.json 기반)

#### Zod를 활용한 tool_spec.json 제약 조건 구현

```typescript
// tool_spec.json의 제약 조건을 Zod 스키마로 직접 표현
const SearchProductsSchema = z.object({
  name: z
    .string()
    .min(1, "검색어는 최소 1자 이상이어야 합니다")  // minLength: 1
    .max(100, "검색어는 최대 100자까지 가능합니다"),   // maxLength: 100
  category: z
    .enum(["HOBBIES", "BAGS", "GAMES"], {
      errorMap: () => ({ message: "유효하지 않은 카테고리입니다" }),
    })
    .optional(),
});
```

### 3.4 성능 최적화

#### 결과 제한

```typescript
async function searchProducts(
  input: SearchProductsInput & { limit?: number },
): Promise<MCPResponse> {
  const limit = Math.min(input.limit ?? 10, 100);
  const results = await service.search(input.name, limit);
  return successResponse(results);
}
```

#### 타임아웃 설정

```typescript
async function searchProducts(input: SearchProductsInput): Promise<MCPResponse> {
  try {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 30_000);

    const results = await service.search(input.name, { signal: controller.signal });
    clearTimeout(timeout);
    return successResponse(results);
  } catch (error) {
    if (error instanceof DOMException && error.name === "AbortError") {
      return errorResponse("검색 시간이 초과되었습니다");
    }
    throw error;
  }
}
```

## 4. Resource 구현 베스트 프랙티스

### 4.1 URI 스키마 설계

#### 명확한 URI 패턴

```typescript
// 좋은 예시
server.resource("product", "product-search://{product_id}", handler);
server.resource("user", "user-profile://{user_id}", handler);
server.resource("document", "document://{doc_id}", handler);

// 나쁜 예시
server.resource("data", "data://{id}", handler);  // 너무 일반적
server.resource("get_product", "get_product/{id}", handler);  // 동사 사용
```

### 4.2 MIME 타입 활용

```typescript
// JSON 데이터
{ mimeType: "application/json" }

// 텍스트 문서
{ mimeType: "text/plain" }

// 마크다운 문서
{ mimeType: "text/markdown" }
```

### 4.3 캐싱 전략

```typescript
class ProductResourceService {
  private cache = new Map<string, { data: Record<string, unknown>; timestamp: number }>();
  private readonly cacheTtl = 300_000; // 5분

  async getProductById(productId: string): Promise<Record<string, unknown> | null> {
    const cached = this.cache.get(productId);
    if (cached && Date.now() - cached.timestamp < this.cacheTtl) {
      return cached.data;
    }

    const data = await this.adapter.getById(productId);
    if (data) {
      this.cache.set(productId, { data, timestamp: Date.now() });
    }
    return data;
  }
}
```

## 5. 공통 베스트 프랙티스

### 5.1 응답 형식 표준화

#### MCPResponse 사용

```typescript
// 성공 응답
return successResponse(results);

// 에러 응답
return errorResponse("오류 메시지");

// 빈 결과
return successResponse([]);
```

### 5.2 로깅 전략

#### 구조화된 로깅

```typescript
import pino from "pino";

const logger = pino({ level: process.env.LOG_LEVEL ?? "info" });

async function searchProducts(input: SearchProductsInput): Promise<MCPResponse> {
  logger.info({ action: "search_products", name: input.name }, "상품 검색 시작");

  try {
    const results = await service.search(input.name);
    logger.info({ action: "search_products", resultCount: results.length }, "상품 검색 완료");
    return successResponse(results);
  } catch (error) {
    logger.error({ action: "search_products", error }, "상품 검색 오류");
    return errorResponse(String(error));
  }
}
```

### 5.3 보안 고려사항

#### 입력 검증 및 새니타이징

```typescript
import { z } from "zod";

// Zod 스키마로 입력 검증을 자동화
const SafeStringSchema = z
  .string()
  .max(100)
  .regex(/^[a-zA-Z0-9\s\-_]+$/, "유효하지 않은 문자가 포함되어 있습니다");
```

## 관련 문서

- [Tool Specification 가이드](TOOL_SPEC_GUIDE.md) - tool_spec.json 작성 가이드 (필수 선행 문서)
- [아키텍처 다이어그램](ARCHITECTURE_DIAGRAMS.md) - 시스템 구조 시각화
- [구현 가이드](IMPLEMENTATION_GUIDE.md) - 단계별 구현 방법
- [테스트 가이드](TESTING_GUIDE.md) - 테스트 전략 및 구현
- [환경 설정](CONFIG_ENVIRONMENT.md) - 배포 및 운영 가이드
