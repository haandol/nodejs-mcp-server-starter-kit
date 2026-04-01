# 환경 설정 및 배포 가이드

이 문서는 MCP 서버의 환경 설정, 배포, 운영 가이드입니다.

## 1. 환경 설정

### 1.1 환경별 설정 분리 (env 폴더 구조)

```typescript
// config/environments.ts
import "dotenv/config";

export interface Config {
  debug: boolean;
  logLevel: string;
  opensearchHost: string;
  opensearchUsername: string;
  opensearchPassword: string;
}

export const config: Config = {
  debug: process.env.DEBUG === "true",
  logLevel: process.env.LOG_LEVEL ?? "info",
  opensearchHost: process.env.OPENSEARCH_HOST ?? "localhost:9200",
  opensearchUsername: process.env.OPENSEARCH_USERNAME ?? "",
  opensearchPassword: process.env.OPENSEARCH_PASSWORD ?? "",
};
```

### 1.2 환경 파일 구조

```
project_root/
├── env/
│   ├── local.env    # 로컬 개발 환경
│   ├── dev.env      # 개발 서버 환경
│   └── prod.env     # 운영 환경 (선택사항)
├── .env             # 현재 활성화된 환경 (복사됨)
└── .gitignore       # .env 파일은 제외
```

### 1.3 환경 파일 예시

**env/local.env:**

```env
DEBUG=true
LOG_LEVEL=debug
OPENSEARCH_HOST=localhost:9200
OPENSEARCH_USERNAME=
OPENSEARCH_PASSWORD=
```

**env/dev.env:**

```env
DEBUG=false
LOG_LEVEL=info
OPENSEARCH_HOST=dev-opensearch:9200
OPENSEARCH_USERNAME=dev_user
OPENSEARCH_PASSWORD=dev_password
```

**env/prod.env:**

```env
DEBUG=false
LOG_LEVEL=warn
OPENSEARCH_HOST=prod-opensearch:9200
OPENSEARCH_USERNAME=prod_user
OPENSEARCH_PASSWORD=prod_password
```

### 1.4 환경 설정 방법

```bash
# 로컬 개발 환경 설정
cp env/local.env .env

# 개발 서버 환경 설정
cp env/dev.env .env

# 운영 환경 설정
cp env/prod.env .env
```

## 2. 배포

### 2.1 Docker 배포

**Dockerfile:**

```dockerfile
FROM node:22-slim

WORKDIR /app

COPY package.json pnpm-lock.yaml ./
RUN corepack enable pnpm && pnpm install --frozen-lockfile --prod

COPY dist/ ./dist/

ENV NODE_ENV=production
EXPOSE 9001

CMD ["node", "dist/server.js"]
```

**docker-compose.yml:**

```yaml
version: "3.8"

services:
  mcp-server:
    build: .
    ports:
      - "9001:9001"
    environment:
      - DEBUG=false
      - LOG_LEVEL=info
      - OPENSEARCH_HOST=opensearch:9200
    depends_on:
      - opensearch
    volumes:
      - ./logs:/app/logs

  opensearch:
    image: opensearchproject/opensearch:2.11.0
    environment:
      - discovery.type=single-node
      - DISABLE_SECURITY_PLUGIN=true
    ports:
      - "9200:9200"
    volumes:
      - opensearch_data:/usr/share/opensearch/data

volumes:
  opensearch_data:
```

### 2.2 배포 스크립트

**deploy.sh:**

```bash
#!/bin/bash

ENVIRONMENT=${1:-dev}
echo "배포 환경: $ENVIRONMENT"

# 환경 파일 복사
cp env/${ENVIRONMENT}.env .env

# 빌드
pnpm build

# Docker 이미지 빌드
docker build -t mcp-server:latest .

# 기존 컨테이너 중지 및 제거
docker-compose down

# 새 컨테이너 시작
docker-compose up -d

echo "배포 완료: $ENVIRONMENT"
```

## 3. 모니터링

### 3.1 헬스 체크

```typescript
import express from "express";

app.get("/ping", (_req, res) => {
  res.json({ status: "ok" });
});

app.get("/health", async (_req, res) => {
  try {
    const opensearchStatus = await checkOpenSearchConnection();
    res.json({
      status: "healthy",
      timestamp: new Date().toISOString(),
      services: { opensearch: opensearchStatus },
    });
  } catch (error) {
    res.status(503).json({ status: "unhealthy", error: String(error) });
  }
});
```

### 3.2 메트릭 수집

```typescript
import pino from "pino";

const logger = pino();

function measureTime<T>(fn: () => Promise<T>, name: string): Promise<T> {
  const start = Date.now();
  return fn()
    .then((result) => {
      logger.info({ function: name, durationMs: Date.now() - start, success: true }, "함수 실행 완료");
      return result;
    })
    .catch((error) => {
      logger.error({ function: name, durationMs: Date.now() - start, success: false, error }, "함수 실행 오류");
      throw error;
    });
}
```

### 3.3 로그 관리

```typescript
import pino from "pino";

export const logger = pino({
  level: process.env.LOG_LEVEL ?? "info",
  transport:
    process.env.NODE_ENV !== "production"
      ? { target: "pino-pretty", options: { colorize: true } }
      : undefined,
});
```

## 4. 보안

### 4.1 환경 변수 보안

```bash
# .env 파일 권한 설정
chmod 600 .env

# Git에서 제외
echo ".env" >> .gitignore
```

### 4.2 인증 및 권한

```typescript
app.use("/protected", (req, res, next) => {
  const apiKey = req.headers["x-api-key"];
  if (!apiKey || apiKey !== process.env.API_KEY) {
    res.status(401).json({ error: "Unauthorized" });
    return;
  }
  next();
});
```

## 5. 성능 최적화

### 5.1 연결 풀링

```typescript
import { Client } from "@opensearch-project/opensearch";

const client = new Client({
  node: process.env.OPENSEARCH_HOST,
  auth: {
    username: process.env.OPENSEARCH_USERNAME ?? "",
    password: process.env.OPENSEARCH_PASSWORD ?? "",
  },
  maxRetries: 3,
  requestTimeout: 30_000,
});
```

### 5.2 캐싱 전략

```typescript
const cache = new Map<string, { data: unknown; timestamp: number }>();
const CACHE_TTL = 300_000; // 5분

function withCache<T>(key: string, fn: () => Promise<T>): Promise<T> {
  const cached = cache.get(key);
  if (cached && Date.now() - cached.timestamp < CACHE_TTL) {
    return Promise.resolve(cached.data as T);
  }
  return fn().then((data) => {
    cache.set(key, { data, timestamp: Date.now() });
    return data;
  });
}
```

## 6. 트러블슈팅

### 일반적인 문제

- **연결 오류**: OpenSearch 연결 상태 확인
- **메모리 사용량**: 프로세스 모니터링 필요

### 디버깅

```bash
# 헬스 체크
curl http://localhost:9001/ping

# HTTP 모드에서 MCP 엔드포인트 테스트
curl -X POST http://localhost:9001/mcp \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc": "2.0", "method": "tools/call", "params": {"name": "search_products", "arguments": {"name": "test"}}, "id": 1}'
```

## 관련 문서

- [아키텍처 다이어그램](ARCHITECTURE_DIAGRAMS.md) - 시스템 구조 시각화
- [구현 가이드](IMPLEMENTATION_GUIDE.md) - 단계별 구현 방법
- [MCP 서버 특성](MCP_SERVER.md) - Tool과 Resource 베스트 프랙티스
- [테스트 가이드](TESTING_GUIDE.md) - 테스트 전략 및 구현
