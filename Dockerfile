FROM public.ecr.aws/docker/library/node:22-slim

WORKDIR /app

RUN apt-get update && apt-get install -y curl dumb-init && rm -rf /var/lib/apt/lists/*

ENV NODE_ENV=production
ENV MCP_TRANSPORT="streamable-http"
ENV MCP_HOST="0.0.0.0"
ENV MCP_PORT="9001"

# Enable pnpm
RUN corepack enable pnpm

# Copy package files
COPY package.json pnpm-lock.yaml ./

# Install dependencies
RUN pnpm install --frozen-lockfile --prod

# Copy environment variables
COPY env/dev.env ./.env

# Copy built application
COPY dist/ ./dist/

# Use dumb-init to handle signals
ENTRYPOINT ["dumb-init", "--"]

EXPOSE 9001

CMD ["node", "dist/server.js"]
