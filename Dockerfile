### ---- Build Stage ----
# Pinned Node: `lts-alpine` floated to a build without corepack on PATH
# (`corepack: not found`, exit 127), which broke every PR build. Pin the
# major that the lockfile/@types/node target (24) and install pnpm via npm
# explicitly instead of relying on the bundled corepack shim.
FROM node:24-alpine AS builder

# Accept build arguments
ARG GTM_ID
ENV NEXT_PUBLIC_GTM_ID=$GTM_ID

# Install git for fumadocs lastModified plugin
RUN apk add --no-cache git

# Install pnpm. Deliberately pnpm 10, not 9: pnpm 9 treats the repo's
# pnpm-workspace.yaml (onlyBuiltDependencies, no `packages:` field) as a
# broken workspace and fails every `pnpm run` with
# "packages field missing or empty" — pnpm 10 handles that file correctly.
# Lockfile is lockfileVersion 9.0, which pnpm 10 reads natively.
RUN npm install -g pnpm@10

WORKDIR /app

# Install dependencies with scripts ignored to avoid "vite" module errors.
# Copy pnpm-workspace.yaml too: the frozen install reads onlyBuiltDependencies
# from it, and the later `pnpm build` needs it present to recognise the
# workspace root.
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile --ignore-scripts

# Copy all source and build the app
COPY . .
RUN pnpm build

### ---- Runtime Stage ----
# Same Node major as the builder (keep in sync; runtime only needs `node server.js`).
FROM node:24-alpine AS runtime

WORKDIR /app

ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1

# Create non-root user
RUN addgroup -g 1001 -S nodejs && \
    adduser -S nextjs -u 1001

# Copy standalone build
COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static

USER nextjs

EXPOSE 3000

ENV PORT=3000
ENV HOSTNAME="0.0.0.0"

CMD ["node", "server.js"]
