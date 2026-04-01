# MCP 서버 구현 가이드

이 문서는 `@modelcontextprotocol/sdk`를 사용하여 Model Context Protocol (MCP) 서버를 Vertical Sliced Architecture로 구현하는 단계별 가이드입니다.

개발 과정은 tool_spec.json을 먼저 작성하고, 해당 스펙에 맞춰서 코드를 구현하는 순서로 진행합니다.

## 필수 라이브러리

이 구현 가이드는 다음 핵심 라이브러리들을 기반으로 합니다:

- **@modelcontextprotocol/sdk**: MCP 서버 구현을 위한 핵심 프레임워크
- **zod**: 스키마 검증 및 타입 안전성
- **pino**: 구조화된 로깅을 위한 라이브러리
- **vitest**: 테스트 프레임워크
- **dotenv**: 환경 변수 관리

## 1. 프로젝트 구조

### 기본 구조

```
src/
├── server.ts                    # 메인 서버
├── interfaces/                  # 공통 인터페이스
├── tools/                      # MCP Tools (액션)
│   └── feature_name/           # Vertical Slice
├── resources/                  # MCP Resources (데이터)
│   └── resource_name/          # Vertical Slice
├── di/container.ts             # 의존성 주입
├── config/server.ts            # 설정
└── utils/                      # 공통 유틸리티
```

### Vertical Slice 구조

각 기능은 독립적인 완전한 스택을 가집니다:

- **Controller**: MCP 인터페이스
- **Service**: 비즈니스 로직
- **Adapter**: 외부 시스템 연동

## 2. 단계별 구현

### Step 1: 프로젝트 초기화

```bash
mkdir your-mcp-server && cd your-mcp-server
mkdir -p src/{interfaces,tools,resources,di,config,utils}
```

#### 필수 의존성 설치

`package.json`에 다음 의존성들을 추가합니다:

```json
{
  "dependencies": {
    "@modelcontextprotocol/sdk": "^1.12.1",
    "dotenv": "^16.4.7",
    "express": "^5.1.0",
    "pino": "^9.6.0",
    "zod": "^3.24.4"
  },
  "devDependencies": {
    "@types/node": "^22.15.3",
    "tsx": "^4.19.4",
    "typescript": "^5.8.3",
    "vitest": "^3.1.2"
  }
}
```

### Step 2: Tool Specification 작성

**모든 개발은 tool_spec.json 작성부터 시작합니다.**

#### `tool_spec.json` 작성

```json
{
  "tools": [
    {
      "name": "search_products",
      "description": "CAP Retails에서 상품을 검색합니다. 상품명과 카테고리를 기반으로 최대 3개의 상품을 반환합니다. 모든 매개변수는 영어 키워드만 지원합니다.",
      "inputSchema": {
        "type": "object",
        "properties": {
          "name": {
            "type": "string",
            "description": "검색할 상품명 키워드 (영어만 지원)",
            "minLength": 1,
            "maxLength": 100
          },
          "category1": {
            "type": "string",
            "description": "1차 카테고리 (영어만 지원)",
            "enum": ["HOBBIES", "BAGS", "GAMES"]
          },
          "category2": {
            "type": "string",
            "description": "2차 카테고리 (영어만 지원)",
            "enum": ["Collectible Figures & Memorabilia", "Model Building Kits"]
          }
        },
        "required": ["name"]
      }
    }
  ]
}
```

#### Tool Spec 검증 체크리스트

- [ ] 도구 이름이 명확하고 설명적인가?
- [ ] 설명에 제한사항과 예상 결과가 포함되어 있는가?
- [ ] 필수 매개변수가 required 배열에 포함되어 있는가?
- [ ] enum 값들이 실제 비즈니스 로직과 일치하는가?
- [ ] 타입과 제약 조건이 적절히 설정되어 있는가?

자세한 tool_spec.json 작성 가이드는 [Tool Specification 가이드](TOOL_SPEC_GUIDE.md)를 참조하세요.

### Step 3: 기본 인터페이스 정의

#### `src/interfaces/mcp.ts` - MCP 응답 표준화

```typescript
export interface MCPResponse<T = unknown> {
  success: boolean;
  data?: T;
  error?: string;
}

export function successResponse<T>(data: T): MCPResponse<T> {
  return { success: true, data };
}

export function errorResponse(error: string): MCPResponse<never> {
  return { success: false, error };
}
```

#### `src/interfaces/product.ts` - 도메인 모델 정의 (실제 예시)

```typescript
export interface ProductDoc {
  id: string;
  name: string;
  price: number;
  rating: number;
  category1?: string;
  category2?: string;
  description: string;
}

export const PrimaryCategory = {
  HOBBIES: "Hobbies",
  BAGS: "Bags",
  GAMES: "Games",
} as const;

export type PrimaryCategoryType = (typeof PrimaryCategory)[keyof typeof PrimaryCategory];

export const SecondaryCategory = {
  COLLECTIBLE_FIGURES: "Collectible Figures & Memorabilia",
  MODEL_BUILDING_KITS: "Model Building Kits",
} as const;

export type SecondaryCategoryType = (typeof SecondaryCategory)[keyof typeof SecondaryCategory];
```

### Step 4: Tool 구현 (Vertical Slice - tool_spec.json 기반)

#### `src/tools/search_products/adapter.ts` - OpenSearch 연동

```typescript
import type { PrimaryCategoryType, SecondaryCategoryType } from "../../interfaces/product.js";
import type { OpenSearchClient } from "../../utils/opensearch-client.js";
import { logger } from "../../utils/logger.js";

export class OpenSearchAdapter {
  constructor(
    private readonly opensearchClient: OpenSearchClient,
    private readonly indexName: string,
  ) {}

  async search(
    name: string,
    category1?: PrimaryCategoryType,
    category2?: SecondaryCategoryType,
    limit: number = 3,
  ): Promise<Record<string, unknown>[]> {
    logger.info({ index: this.indexName, name }, "opensearch 검색 실행");

    try {
      const must: Record<string, unknown>[] = [{ match: { name } }];
      if (category1) must.push({ match: { category1 } });
      if (category2) must.push({ match: { category2 } });

      const result = await this.opensearchClient.search({
        index: this.indexName,
        body: { query: { bool: { must } }, size: limit },
      });

      return result.hits.hits.map((hit: { _source: Record<string, unknown> }) => hit._source);
    } catch (error) {
      logger.error({ error }, "opensearch 검색 중 오류");
      throw error;
    }
  }
}
```

#### `src/tools/search_products/service.ts` - 비즈니스 로직

```typescript
import type { OpenSearchAdapter } from "./adapter.js";
import type { PrimaryCategoryType, SecondaryCategoryType } from "../../interfaces/product.js";
import { logger } from "../../utils/logger.js";

export class ProductSearchService {
  constructor(private readonly opensearchAdapter: OpenSearchAdapter) {}

  async searchProducts(
    name: string,
    category1?: PrimaryCategoryType,
    category2?: SecondaryCategoryType,
  ): Promise<Record<string, unknown>[]> {
    logger.info({ name }, "상품 검색 서비스 처리");

    if (!name || !name.trim()) {
      logger.warn("빈 검색어로 인한 검색 요청 거부");
      return [];
    }

    return this.opensearchAdapter.search(name.trim(), category1, category2);
  }
}
```

#### `src/tools/search_products/controller.ts` - MCP 인터페이스 (tool_spec.json 기반)

**중요**: Zod 스키마는 tool_spec.json의 inputSchema와 정확히 일치해야 합니다.

```typescript
import { z } from "zod";
import type { ProductSearchService } from "./service.js";
import { PrimaryCategory, SecondaryCategory } from "../../interfaces/product.js";
import type { PrimaryCategoryType, SecondaryCategoryType } from "../../interfaces/product.js";
import { successResponse, errorResponse, type MCPResponse } from "../../interfaces/mcp.js";
import { logger } from "../../utils/logger.js";

// tool_spec.json과 일치하는 Zod 스키마
export const SearchProductsSchema = z.object({
  name: z.string().min(1).max(100),
  category1: z.enum(["HOBBIES", "BAGS", "GAMES"]).optional(),
  category2: z
    .enum(["Collectible Figures & Memorabilia", "Model Building Kits"])
    .optional(),
});

export type SearchProductsInput = z.infer<typeof SearchProductsSchema>;

export class ProductSearchController {
  constructor(private readonly service: ProductSearchService) {}

  /**
   * CAP Retails에서 상품을 검색합니다.
   *
   * 이 함수는 tool_spec.json의 search_products 도구 스펙을 구현합니다.
   * - 최대 3개의 상품 반환
   * - 영어 키워드만 지원
   * - name은 필수, category1/category2는 선택사항
   */
  async searchProducts(input: SearchProductsInput): Promise<MCPResponse<Record<string, unknown>[]>> {
    const { name, category1, category2 } = input;
    logger.info({ name }, "상품 검색 요청 처리 시작");

    try {
      const category1Value = category1
        ? (PrimaryCategory[category1] as PrimaryCategoryType)
        : undefined;
      const category2Value = category2 as SecondaryCategoryType | undefined;

      const products = await this.service.searchProducts(
        name.trim(),
        category1Value,
        category2Value,
      );
      return successResponse(products);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      logger.error({ error: message }, "상품 검색 요청 처리 중 오류");
      return errorResponse(message);
    }
  }
}
```

#### `src/tools/search_products/index.ts` - 모듈 내보내기

```typescript
export { ProductSearchController, SearchProductsSchema } from "./controller.js";
export { ProductSearchService } from "./service.js";
export { OpenSearchAdapter } from "./adapter.js";
```

### Step 5: Resource 구현 (Vertical Slice - tool_spec.json 기반)

#### `src/resources/products/controller.ts`

```typescript
import type { ProductResourceService } from "./service.js";
import { successResponse, errorResponse, type MCPResponse } from "../../interfaces/mcp.js";
import { logger } from "../../utils/logger.js";

export class ProductResourceController {
  constructor(private readonly service: ProductResourceService) {}

  async getProductById(productId: string): Promise<MCPResponse<Record<string, unknown> | null>> {
    logger.info({ productId }, "상품 ID로 개별 상품 조회 요청");

    try {
      const product = await this.service.getProductById(productId);
      if (product) {
        return successResponse(product);
      } else {
        return errorResponse("Product not found");
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      logger.error({ error: message }, "상품 조회 오류");
      return errorResponse(message);
    }
  }
}
```

### Step 6: 의존성 주입 컨테이너 (실제 구현)

#### `src/di/container.ts`

```typescript
import { ProductSearchController, ProductSearchService, OpenSearchAdapter } from "../tools/search_products/index.js";
import { ProductResourceController, ProductResourceService, ProductResourceAdapter } from "../resources/products/index.js";
import type { OpenSearchClient } from "../utils/opensearch-client.js";
import { serverConfig } from "../config/server.js";

export class DIContainer {
  private _opensearchClient?: OpenSearchClient;
  private _productSearchController?: ProductSearchController;
  private _productResourceController?: ProductResourceController;

  get opensearchClient(): OpenSearchClient {
    if (!this._opensearchClient) {
      // OpenSearch 클라이언트 초기화
      this._opensearchClient = new OpenSearchClient({
        host: serverConfig.ossHost,
        awsProfile: serverConfig.awsProfile,
        environment: serverConfig.environment,
      });
    }
    return this._opensearchClient;
  }

  get productSearchController(): ProductSearchController {
    if (!this._productSearchController) {
      const adapter = new OpenSearchAdapter(
        this.opensearchClient,
        serverConfig.ossProductIndex,
      );
      const service = new ProductSearchService(adapter);
      this._productSearchController = new ProductSearchController(service);
    }
    return this._productSearchController;
  }

  get productResourceController(): ProductResourceController {
    if (!this._productResourceController) {
      const adapter = new ProductResourceAdapter(
        this.opensearchClient,
        serverConfig.ossProductIndex,
      );
      const service = new ProductResourceService(adapter);
      this._productResourceController = new ProductResourceController(service);
    }
    return this._productResourceController;
  }
}
```

### Step 7: 서버 설정 (실제 구현)

#### `src/config/server.ts`

```typescript
import "dotenv/config";

export interface ServerConfig {
  ossHost: string;
  ossProductIndex: string;
  awsProfile: string;
  environment: string;
}

export const serverConfig: ServerConfig = {
  ossHost: process.env.OPENSEARCH_HOST ?? "",
  ossProductIndex: process.env.OPENSEARCH_PRODUCT_INDEX ?? "products",
  awsProfile: process.env.AWS_PROFILE ?? "",
  environment: process.env.ENVIRONMENT ?? "local",
};
```

### Step 8: 메인 서버 파일 (tool_spec.json 검증 포함)

#### `src/server.ts`

```typescript
import "dotenv/config";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { DIContainer } from "./di/container.js";
import { SearchProductsSchema } from "./tools/search_products/index.js";
import { logger } from "./utils/logger.js";

const TRANSPORT = process.env.MCP_TRANSPORT ?? "stdio";
const HOST = process.env.MCP_HOST ?? "0.0.0.0";
const PORT = parseInt(process.env.MCP_PORT ?? "9001", 10);

// MCP 서버 인스턴스 생성
const server = new McpServer({
  name: "ProductSearchServer",
  version: "0.1.0",
});

// 의존성 주입 컨테이너 생성
const container = new DIContainer();

// Tools 등록
function registerTools(): void {
  logger.info("상품 검색 서버 툴 등록 시작...");

  server.tool(
    "search_products",
    "CAP Retails에서 상품을 검색합니다.",
    SearchProductsSchema.shape,
    async (params) => {
      const result = await container.productSearchController.searchProducts(params);
      return {
        content: [{ type: "text", text: JSON.stringify(result) }],
      };
    },
  );

  logger.info("상품 검색 서버 툴 등록 완료");
}

// Resources 등록
function registerResources(): void {
  logger.info("상품 검색 서버 리소스 등록 시작...");

  server.resource(
    "product",
    "product-search://{product_id}",
    async (uri) => {
      const productId = uri.pathname.split("/").pop() ?? "";
      const result = await container.productResourceController.getProductById(productId);
      return {
        contents: [
          {
            uri: uri.href,
            mimeType: "application/json",
            text: JSON.stringify(result),
          },
        ],
      };
    },
  );

  logger.info("상품 검색 서버 리소스 등록 완료");
}

// 서버 실행
async function main(): Promise<void> {
  registerTools();
  registerResources();

  if (TRANSPORT === "stdio") {
    const transport = new StdioServerTransport();
    await server.connect(transport);
    logger.info("MCP 서버가 STDIO 모드로 실행 중입니다.");
  } else if (TRANSPORT === "streamable-http") {
    // HTTP 모드 구현 (express 사용)
    const { StreamableHTTPServerTransport } = await import(
      "@modelcontextprotocol/sdk/server/streamableHttp.js"
    );
    const express = (await import("express")).default;

    const app = express();
    app.use(express.json());

    app.get("/ping", (_req, res) => {
      res.json({ status: "ok" });
    });

    app.all("/mcp", async (req, res) => {
      const transport = new StreamableHTTPServerTransport({ sessionIdGenerator: undefined });
      await server.connect(transport);
      await transport.handleRequest(req, res);
    });

    app.listen(PORT, HOST, () => {
      logger.info({ host: HOST, port: PORT }, "MCP 서버가 HTTP 모드로 실행 중입니다.");
    });
  } else {
    throw new Error(`Unknown transport: ${TRANSPORT}`);
  }
}

main().catch((error) => {
  logger.error({ error }, "서버 시작 중 오류");
  process.exit(1);
});
```

## 3. 도구 설계 원칙 및 체크리스트

### 도구 설계 핵심 원칙

효과적인 MCP 도구를 만들기 위한 핵심 원칙들입니다:

#### 1. 올바른 도구 선택 (Choosing the right tools)

- [ ] 단순 API 엔드포인트를 감싸는 도구는 피한다
- [ ] 실제 **업무 흐름**을 해결하는 고임팩트 도구 위주로 만든다
- [ ] 자주 연결되는 작업들을 **하나의 도구 호출**로 통합한다
- [ ] 컨텍스트 제약을 고려해 **의미 있는 작업 단위**로 설계한다

**예시:**

```typescript
// ❌ 나쁜 예: 단순 API 래핑
async function getAllContacts(): Promise<Contact[]> {
  // 모든 연락처를 반환 (비효율적)
}

// ✅ 좋은 예: 업무 흐름 중심
async function searchContacts(name: string, limit: number = 10): Promise<Contact[]> {
  // 이름으로 연락처 검색 (효율적)
}
```

#### 2. 네임스페이싱 & 구조화 (Namespacing)

- [ ] 서비스/리소스 단위로 도구 이름을 구분한다
- [ ] 공통 접두사/접미사로 관련 도구들을 그룹화한다
- [ ] 에이전트가 혼란 없이 **올바른 도구를 선택**할 수 있게 한다
- [ ] 기능이 겹치거나 목적이 불명확한 도구를 피한다

**네이밍 예시:**

```typescript
// ✅ 좋은 네임스페이싱
async function asanaSearchProjects(query: string): Promise<Project[]> {}
async function asanaSearchUsers(query: string): Promise<User[]> {}
async function jiraSearchIssues(query: string): Promise<Issue[]> {}
```

#### 3. 의미 있는 맥락 반환 (Returning meaningful context)

- [ ] 후속 행동에 필요한 **맥락 정보**를 포함한다
- [ ] 단순 ID 대신 사람이 이해할 수 있는 **이름·URL·타입** 등을 우선 제공한다
- [ ] 기술적 식별자가 필요한 경우 `responseFormat` 옵션 제공한다
- [ ] 자연어 이름, 이미지 URL, 파일 타입 등 직관적 정보 포함한다

#### 4. 토큰 효율성 최적화 (Token efficiency)

- [ ] 페이지네이션, 범위 선택, 필터링을 지원한다
- [ ] 기본값을 문맥 낭비 없이 합리적으로 설정한다
- [ ] 에러 메시지는 **구체적이고 실행 가능한 개선사항**을 담는다
- [ ] 불필요하게 긴 응답을 피한다

#### 5. 명세 & 설명 품질 (Specification design)

- [ ] 도구 설명이 **새 입사자도 이해할 수 있을 만큼 명확**한가?
- [ ] 파라미터 이름이 의미를 명확히 드러내는가? (예: `user` → `userId`)
- [ ] 출력 구조가 일관되고 파싱하기 쉬운가?
- [ ] 용어 정의와 기능 설명이 모호함 없이 기술되어 있는가?
- [ ] 설명 텍스트가 에이전트 컨텍스트에 효율적으로 포함되는가?

## 4. 구현 체크리스트

### Tool Specification

- [ ] `tool_spec.json` - 도구 스펙 정의
- [ ] 스펙 검증 - 비즈니스 요구사항과 일치 확인
- [ ] 제약 조건 정의 - 입력 검증 규칙 명시
- [ ] 에러 케이스 정의 - 예상 실패 시나리오 문서화

### 핵심 구현 (tool_spec.json 기반)

- [ ] `interfaces/mcp.ts` - 표준 응답 형식
- [ ] `interfaces/product.ts` - 도메인 모델 (tool_spec.json enum과 일치)
- [ ] Tool Vertical Slice (tool_spec.json 스펙 구현)
- [ ] Resource Vertical Slice (필요시)
- [ ] `di/container.ts` - 의존성 주입
- [ ] `server.ts` - 메인 서버

### 스펙 일치성 검증

- [ ] Zod 스키마와 inputSchema 일치
- [ ] TypeScript 타입과 JSON enum 값 일치
- [ ] 입력 검증 로직과 제약 조건 일치
- [ ] 에러 메시지와 스펙 설명 일치

### 환경 설정

- [ ] `.env` 파일
- [ ] `package.json` 의존성 (@modelcontextprotocol/sdk, zod, pino, dotenv 포함)

## 5. 새로운 기능 추가 (Tool Spec First)

새로운 기능 추가는 반드시 다음 순서를 따릅니다:

### 1단계: Tool Specification 작성

```json
{
  "tools": [
    {
      "name": "new_feature_tool",
      "description": "새로운 기능에 대한 명확한 설명과 제한사항",
      "inputSchema": {
        "type": "object",
        "properties": {
          "param1": {
            "type": "string",
            "description": "매개변수 설명"
          }
        },
        "required": ["param1"]
      }
    }
  ]
}
```

### 2단계: 스펙 검증

- [ ] 비즈니스 요구사항과 일치하는가?
- [ ] 기존 도구와 중복되지 않는가?
- [ ] 제약 조건이 적절한가?
- [ ] 에러 케이스가 고려되었는가?

### 3단계: 코드 구현

```bash
mkdir -p src/tools/new_feature
# tool_spec.json 기반으로 controller.ts, service.ts, adapter.ts, index.ts 생성
```

### 4단계: 등록 및 테스트

DIContainer와 server.ts에 등록 후 tool_spec.json과 일치성 검증.

## 6. 서버 실행

MCP SDK 기반 서버는 다음과 같이 실행할 수 있습니다:

```bash
# 의존성 설치
npm install

# 로컬 실행 (STDIO 모드 - 기본)
cp env/local.env .env
npm run dev

# HTTP 모드로 실행
npm run dev:http

# 빌드 및 실행
npm run build
npm start

# 테스트 실행
npm test
```

## 관련 문서

- [Tool Specification 가이드](TOOL_SPEC_GUIDE.md) - tool_spec.json 작성 가이드 (필수)
- [아키텍처 다이어그램](ARCHITECTURE_DIAGRAMS.md) - 시스템 구조 시각화
- [MCP 서버 특성](MCP_SERVER.md) - Tool과 Resource 베스트 프랙티스
- [테스트 가이드](TESTING_GUIDE.md) - 테스트 전략 및 구현
- [환경 설정](CONFIG_ENVIRONMENT.md) - 배포 및 운영 가이드
