# MCP 서버 테스트 가이드

이 문서는 MCP 서버의 테스트 전략과 구현 방법을 설명합니다.

**중요**: 테스트는 **tool_spec.json 스펙 준수**를 최우선으로 검증하며, 스펙과 구현의 일치성을 보장합니다.

## 1. 테스트 전략

### 테스트 피라미드 (Tool Spec First)

- **스펙 준수 테스트**: tool_spec.json과 구현의 일치성 검증 (최우선)
- **단위 테스트**: 개별 컴포넌트 (Controller, Service, Adapter)
- **통합 테스트**: Vertical Slice 전체 플로우
- **E2E 테스트**: MCP 클라이언트와의 실제 통신

### Tool Spec 기반 테스트 원칙

1. **스펙 우선**: 모든 테스트는 tool_spec.json 기준으로 작성
2. **제약 조건 검증**: inputSchema의 모든 제약 조건 테스트
3. **에러 케이스**: 스펙에 정의된 실패 시나리오 검증
4. **타입 일치성**: Zod 스키마와 스펙의 정확한 일치 확인

### 테스트 환경 설정

```bash
# 테스트 의존성 설치
pnpm add -D vitest

# 테스트 실행
pnpm test
```

## 2. 단위 테스트

### 2.1 Tool Spec 준수 테스트 (최우선)

#### tool_spec.json 제약 조건 테스트

```typescript
import { describe, it, expect, vi } from "vitest";
import { ProductSearchController, SearchProductsSchema } from "../src/tools/search_products/index.js";

describe("Tool Spec Compliance", () => {
  it("required 필드 검증 - name이 없는 경우", () => {
    const result = SearchProductsSchema.safeParse({});
    expect(result.success).toBe(false);
  });

  it("minLength 검증 - 빈 문자열", () => {
    const result = SearchProductsSchema.safeParse({ name: "" });
    expect(result.success).toBe(false);
  });

  it("maxLength 검증 - 100자 초과", () => {
    const result = SearchProductsSchema.safeParse({ name: "a".repeat(101) });
    expect(result.success).toBe(false);
  });

  it("enum 검증 - 유효하지 않은 카테고리", () => {
    const result = SearchProductsSchema.safeParse({
      name: "test",
      category1: "INVALID_CATEGORY",
    });
    expect(result.success).toBe(false);
  });

  it("유효한 입력값 통과", () => {
    const result = SearchProductsSchema.safeParse({
      name: "test",
      category1: "HOBBIES",
    });
    expect(result.success).toBe(true);
  });
});
```

### 2.2 Controller 테스트

#### 성공 케이스 테스트 (tool_spec.json 기반)

```typescript
import { describe, it, expect, vi } from "vitest";
import { ProductSearchController } from "../src/tools/search_products/controller.js";

describe("ProductSearchController", () => {
  it("유효한 입력값으로 검색 성공", async () => {
    const mockService = {
      searchProducts: vi.fn().mockResolvedValue([
        { id: "1", name: "test product", price: 29.99 },
      ]),
    };
    const controller = new ProductSearchController(mockService as any);

    const result = await controller.searchProducts({
      name: "test",
      category1: "HOBBIES",
    });

    expect(result.success).toBe(true);
    expect(result.data).toHaveLength(1);
    expect(result.data![0].name).toBe("test product");
  });
});
```

#### 에러 케이스 테스트 (tool_spec.json 기반)

```typescript
describe("Tool Spec Error Cases", () => {
  it("서비스 예외 처리", async () => {
    const mockService = {
      searchProducts: vi.fn().mockRejectedValue(new Error("Service error")),
    };
    const controller = new ProductSearchController(mockService as any);

    const result = await controller.searchProducts({
      name: "test",
      category1: "HOBBIES",
    });

    expect(result.success).toBe(false);
    expect(result.error).toContain("Service error");
  });
});
```

### 2.3 Service 테스트

#### 비즈니스 로직 테스트

```typescript
import { describe, it, expect, vi } from "vitest";
import { ProductSearchService } from "../src/tools/search_products/service.js";

describe("ProductSearchService", () => {
  it("카테고리와 함께 검색", async () => {
    const mockAdapter = {
      search: vi.fn().mockResolvedValue([{ id: "1", name: "test" }]),
    };
    const service = new ProductSearchService(mockAdapter as any);

    const result = await service.searchProducts("test", "Hobbies");

    expect(result).toHaveLength(1);
    expect(mockAdapter.search).toHaveBeenCalledWith("test", "Hobbies", undefined);
  });

  it("빈 검색어로 인한 빈 결과 반환", async () => {
    const mockAdapter = { search: vi.fn() };
    const service = new ProductSearchService(mockAdapter as any);

    const result = await service.searchProducts("");

    expect(result).toEqual([]);
    expect(mockAdapter.search).not.toHaveBeenCalled();
  });
});
```

### 2.4 Adapter 테스트

#### 외부 시스템 연동 테스트

```typescript
import { describe, it, expect, vi } from "vitest";
import { OpenSearchAdapter } from "../src/tools/search_products/adapter.js";

describe("OpenSearchAdapter", () => {
  it("검색 결과 반환", async () => {
    const mockClient = {
      search: vi.fn().mockResolvedValue({
        hits: {
          hits: [{ _source: { id: "1", name: "test" } }],
        },
      }),
    };
    const adapter = new OpenSearchAdapter(mockClient as any, "test_index");

    const result = await adapter.search("test");

    expect(result).toHaveLength(1);
    expect(result[0].name).toBe("test");
  });
});
```

## 3. 통합 테스트

### 3.1 Vertical Slice 통합 테스트

```typescript
import { describe, it, expect, vi } from "vitest";
import { DIContainer } from "../src/di/container.js";

describe("Product Search Integration", () => {
  it("전체 플로우 테스트", async () => {
    // OpenSearch 클라이언트 모킹은 환경에 맞게 설정
    const container = new DIContainer();
    const controller = container.productSearchController;

    const result = await controller.searchProducts({ name: "test" });

    expect(result.success).toBeDefined();
  });
});
```

## 4. E2E 테스트

### 4.1 HTTP 전송 모드 테스트

```typescript
import { describe, it, expect } from "vitest";

describe("HTTP E2E", () => {
  it("헬스 체크 엔드포인트", async () => {
    const response = await fetch("http://localhost:9001/ping");
    const data = await response.json();

    expect(response.status).toBe(200);
    expect(data.status).toBe("ok");
  });
});
```

## 5. 테스트 데이터 관리

### 5.1 픽스처 활용 (Tool Spec 기반)

```typescript
// tests/fixtures.ts
import { readFileSync } from "fs";
import { join } from "path";

export function loadToolSpec() {
  const specPath = join(__dirname, "..", "tool_spec.json");
  return JSON.parse(readFileSync(specPath, "utf-8"));
}

export function validSearchParams() {
  return {
    name: "test product",
    category1: "HOBBIES",
  };
}

export function invalidSearchParams() {
  return {
    emptyName: { name: "", category1: "HOBBIES" },
    longName: { name: "a".repeat(101), category1: "HOBBIES" },
    invalidCategory: { name: "test", category1: "INVALID_CATEGORY" },
  };
}

export function sampleProduct() {
  return {
    id: "PRODUCT_123",
    name: "Test Product",
    price: 29.99,
    rating: 4.5,
    category1: "HOBBIES",
    category2: "Collectible Figures & Memorabilia",
    description: "Test product description",
  };
}
```

## 6. 성능 테스트

### 6.1 부하 테스트

```typescript
import { describe, it, expect } from "vitest";

describe("Performance", () => {
  it("동시 요청 처리", async () => {
    const url = "http://localhost:9001/mcp";
    const requests = Array.from({ length: 100 }, () =>
      fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: "test" }),
      }),
    );

    const start = Date.now();
    const results = await Promise.all(requests);
    const duration = Date.now() - start;

    expect(duration).toBeLessThan(10_000);
    expect(results.every((r) => r.ok)).toBe(true);
  });
});
```

## 7. 테스트 실행 및 리포팅

### 7.1 테스트 실행 명령어

```bash
# 모든 테스트 실행
pnpm test

# 워치 모드
pnpm test:watch

# 커버리지 포함
pnpm test:coverage

# 특정 파일만 실행
npx vitest run tests/controller.test.ts
```

### 7.2 Vitest 설정

```typescript
// vitest.config.ts
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    globals: true,
    environment: "node",
    coverage: {
      provider: "v8",
      reporter: ["text", "html"],
      include: ["src/**/*.ts"],
      exclude: ["src/**/*.d.ts"],
    },
  },
});
```

## 8. Tool Spec 검증 자동화

### 8.1 스펙-구현 일치성 자동 검증

```typescript
import { describe, it, expect } from "vitest";
import { readFileSync } from "fs";
import { join } from "path";
import { SearchProductsSchema } from "../src/tools/search_products/index.js";

describe("Spec-Implementation Consistency", () => {
  const spec = JSON.parse(
    readFileSync(join(__dirname, "..", "tool_spec.json"), "utf-8"),
  );
  const searchTool = spec.tools.find(
    (t: { name: string }) => t.name === "search_products",
  );

  it("required 매개변수가 Zod 스키마에 반영됨", () => {
    const required = searchTool.inputSchema.required;
    for (const paramName of required) {
      const result = SearchProductsSchema.safeParse({});
      expect(result.success).toBe(false);
    }
  });

  it("enum 값이 Zod 스키마와 일치", () => {
    const specEnum = searchTool.inputSchema.properties.category1?.enum;
    if (specEnum) {
      for (const value of specEnum) {
        const result = SearchProductsSchema.safeParse({ name: "test", category1: value });
        expect(result.success).toBe(true);
      }
    }
  });
});
```

## 9. CI/CD 통합

### 9.1 GitHub Actions 예시 (Tool Spec 검증 포함)

```yaml
# .github/workflows/test.yml
name: Tests

on: [push, pull_request]

jobs:
  validate-tool-spec:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Validate tool_spec.json exists
        run: |
          if [ ! -f "tool_spec.json" ]; then
            echo "tool_spec.json 파일이 없습니다."
            exit 1
          fi

      - name: Validate JSON syntax
        run: node -e "JSON.parse(require('fs').readFileSync('tool_spec.json', 'utf-8'))"

  test:
    runs-on: ubuntu-latest
    needs: validate-tool-spec

    steps:
      - uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: "22"

      - name: Install dependencies
        run: corepack enable pnpm && pnpm install --frozen-lockfile

      - name: Lint
        run: pnpm lint

      - name: Run tests with coverage
        run: pnpm test:coverage

      - name: Build
        run: pnpm build
```

## 관련 문서

- [Tool Specification 가이드](TOOL_SPEC_GUIDE.md) - tool_spec.json 작성 가이드 (테스트 기준)
- [아키텍처 다이어그램](ARCHITECTURE_DIAGRAMS.md) - 시스템 구조 시각화
- [구현 가이드](IMPLEMENTATION_GUIDE.md) - 단계별 구현 방법
- [MCP 서버 특성](MCP_SERVER.md) - Tool과 Resource 베스트 프랙티스
- [환경 설정](CONFIG_ENVIRONMENT.md) - 배포 및 운영 가이드
