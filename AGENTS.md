# AGENTS.md

## Project Overview

A starter kit for building **Model Context Protocol (MCP) servers** with Node.js and TypeScript. Follows the **Tool Spec First** development methodology and is designed to be used with AI development tools such as Kiro and Claude Code.

### Key Components

- **MCP Tools**: Actions that AI can execute (search, compute, API calls)
- **MCP Resources**: Data that AI can reference (documents, records)
- **Vertical Sliced Architecture**: Each feature owns its full stack

### Project Structure

```
├── docs/                           # Detailed documentation
├── env/                            # Environment-specific config files
├── src/                            # Source code (to be generated)
│   ├── server.ts                   # Main server
│   ├── interfaces/                 # Shared interfaces
│   ├── tools/                      # MCP Tools (Vertical Slices)
│   ├── resources/                  # MCP Resources (Vertical Slices)
│   ├── di/container.ts             # Dependency injection
│   └── utils/                      # Shared utilities
├── tool_spec.json                  # Tool spec definition (to be generated)
├── package.json                    # Project configuration
└── tsconfig.json                   # TypeScript configuration
```

## Setup / Environment

### Prerequisites

- Node.js 22+
- npm (or pnpm/yarn)

### Installation

```bash
# Clone the project
git clone <repository-url>
cd nodejs-mcp-server-starter-kit

# Install dependencies
npm install

# Configure environment
cp env/local.env .env
```

### Environment Variables

Refer to the template files in the `env/` directory:

- `env/local.env`: Local development
- `env/dev.env`: Development server
- `env/prod.env`: Production

## Build & Run Commands

### Running the Development Server

```bash
# STDIO mode (default)
npm run dev

# HTTP mode (for debugging)
npm run dev:http
```

### Building for Production

```bash
# Build TypeScript to JavaScript
npm run build

# Run the built server
npm start
```

### Docker

```bash
# Build image
npm run build
docker build -t mcp-server .

# Run container
docker run -p 9001:9001 mcp-server

# Using Docker Compose
docker-compose up -d
```

### Health Check

```bash
# Health check in HTTP mode
curl http://localhost:9001/ping
```

## Testing

### Running Tests

```bash
# Run all tests
npm test

# Watch mode
npm run test:watch

# With coverage
npm run test:coverage
```

### Test Strategy

- **Tool Spec Compliance Tests**: Verify alignment between tool_spec.json and Zod schemas (highest priority)
- **Unit Tests**: Individual components (Controller, Service, Adapter)
- **Integration Tests**: Full Vertical Slice flow
- **E2E Tests**: Actual communication with MCP clients

## Code Style / Conventions

### Language & Tools

- **Language**: TypeScript 5.8+
- **Runtime**: Node.js 22+
- **MCP Framework**: @modelcontextprotocol/sdk
- **Validation**: Zod
- **Logging**: pino
- **Testing**: Vitest
- **Linting**: ESLint + typescript-eslint

### Coding Conventions

- **Architecture**: Vertical Sliced Architecture
- **Naming**: camelCase for variables/functions, PascalCase for classes/types
- **Type Safety**: Strict TypeScript with Zod runtime validation
- **Documentation**: JSDoc on all public functions

### Development Principles

1. **Tool Spec First**: Always write tool_spec.json before implementing code
2. **Spec Compliance**: Zod schemas must exactly match tool_spec.json
3. **Standardized Responses**: Use MCPResponse interface
4. **Structured Logging**: Use pino

## Commit / PR / Release Guidelines

### Commit Message Format

```
<type>(<scope>): <description>

Examples:
feat(tools): add search_products tool
fix(server): resolve dependency injection issue
docs(guide): update implementation guide
test(spec): add tool spec compliance tests
```

### PR Guidelines

- PR title must follow the commit message format
- Include a clear description of changes
- Confirm related documentation is updated
- Ensure all tests pass

## Deployment / Operations

### Deployment Environments

- **Local**: STDIO mode, for development
- **Dev Server**: HTTP mode, for testing
- **Production**: Docker container

### Monitoring

- Health check endpoint: `/ping`
- Monitoring via structured logging (pino)
- Metrics collection and performance monitoring

## Security Considerations

### Environment Variable Security

- `.env` files are excluded from Git
- Sensitive information is managed via environment variables
- Use a secrets management tool in production

### Input Validation

- Strictly enforce tool_spec.json constraints via Zod schemas
- Validate all user inputs at the controller layer
- Prevent security vulnerabilities such as injection attacks

## Agent-specific Instructions

### AI Development Tool Guide

#### Required Documentation (in order)

1. **[TOOL_SPEC_GUIDE.md](docs/TOOL_SPEC_GUIDE.md)** - Starting point for all development
2. **[IMPLEMENTATION_GUIDE.md](docs/IMPLEMENTATION_GUIDE.md)** - Step-by-step implementation guide
3. **[MCP_SERVER.md](docs/MCP_SERVER.md)** - Tool and Resource best practices

#### Development Workflow

1. **Write PRD.md** → Define project requirements
2. **Write tool_spec.json** → Define spec (refer to TOOL_SPEC_GUIDE.md)
3. **Implement code** → Develop according to spec (refer to IMPLEMENTATION_GUIDE.md)
4. **Write tests** → Verify spec compliance (refer to TESTING_GUIDE.md)

#### Important Guidelines for AI Tools

- **Always emphasize the Tool Spec First principle**
- **Provide relevant docs/ files as context**
- **Specify concrete requirements and constraints**
- **Break requests into steps**

#### Prohibited Actions

- Starting code implementation without tool_spec.json
- Ignoring existing architecture patterns
- Deploying code without tests
- Adding features without updating documentation

#### Recommended Automation Scope

- Tool Spec authoring assistance
- Vertical Slice code generation
- Test case generation
- Documentation updates

### Kiro / Claude Code Tips

#### Using Kiro

```
#File docs/TOOL_SPEC_GUIDE.md - use this to write tool_spec.json
#File docs/IMPLEMENTATION_GUIDE.md Step 4 - use this to implement search_products
```

#### Using Claude Code

The `CLAUDE.md` file at the project root contains project instructions, so Claude Code automatically picks up the context.

```bash
# Launch Claude Code
claude

# Example request
"Refer to docs/TOOL_SPEC_GUIDE.md and docs/IMPLEMENTATION_GUIDE.md to write tool_spec.json"
```

## References

### Core Documentation

- **[README.md](README.md)** - Project overview and quick start
- **[TOOL_SPEC_GUIDE.md](docs/TOOL_SPEC_GUIDE.md)** - tool_spec.json authoring guide (required)
- **[IMPLEMENTATION_GUIDE.md](docs/IMPLEMENTATION_GUIDE.md)** - Step-by-step implementation
- **[MCP_SERVER.md](docs/MCP_SERVER.md)** - Tool and Resource best practices

### Supplementary Documentation

- **[ARCHITECTURE_DIAGRAMS.md](docs/ARCHITECTURE_DIAGRAMS.md)** - System architecture diagrams
- **[TESTING_GUIDE.md](docs/TESTING_GUIDE.md)** - Test strategy and implementation
- **[CONFIG_ENVIRONMENT.md](docs/CONFIG_ENVIRONMENT.md)** - Environment configuration and deployment
- **[DOCKER_GUIDE.md](docs/DOCKER_GUIDE.md)** - Docker container guide

### External Resources

- [MCP Official Specification](https://modelcontextprotocol.io/)
- [MCP TypeScript SDK](https://github.com/modelcontextprotocol/typescript-sdk)
- [JSON Schema Official Documentation](https://json-schema.org/)
- [Context7](https://github.com/upstash/context7) - AI tool context management

## Adding New Features

### How to Request from AI Tools

```
"Refer to #File docs/TOOL_SPEC_GUIDE.md and #File docs/IMPLEMENTATION_GUIDE.md to add a new 'user_profile' Tool.
- Start with tool_spec.json (Tool Spec First principle)
- Implement the full Vertical Slice (Controller, Service, Adapter)
- Register in DIContainer and server.ts
- Apply all best practices"
```

### Generated Structure

```
src/tools/user_profile/
├── controller.ts    # MCP interface + Zod schema
├── service.ts       # Business logic
├── adapter.ts       # External system integration
└── index.ts         # Module exports
```
