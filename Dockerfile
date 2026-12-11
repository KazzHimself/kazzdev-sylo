# syntax=docker/dockerfile:1

# ---- builder: install production dependencies ----
FROM node:22-bookworm-slim AS builder
WORKDIR /app

# Toolchain for compiling better-sqlite3 if no prebuilt binary matches.
RUN apt-get update \
  && apt-get install -y --no-install-recommends python3 make g++ \
  && rm -rf /var/lib/apt/lists/*

COPY package.json package-lock.json ./
RUN npm ci --omit=dev

COPY . .

# Build the V2 dashboard, then remove development dependencies.
RUN npm ci && npm run build:v2 && npm prune --omit=dev

# ---- runtime ----
FROM node:22-bookworm-slim AS runtime
ENV NODE_ENV=production
ENV TZ=Europe/Oslo
WORKDIR /app

# gosu replaces Alpine's su-exec.
# PostgreSQL 18 client is retained using the official PostgreSQL repository.
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg gosu tzdata fonts-dejavu-core \
  && install -d /usr/share/keyrings \
  && curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
    | gpg --dearmor -o /usr/share/keyrings/postgresql.gpg \
  && echo "deb [signed-by=/usr/share/keyrings/postgresql.gpg] https://apt.postgresql.org/pub/repos/apt bookworm-pgdg main" \
    > /etc/apt/sources.list.d/pgdg.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends postgresql-client-18 \
  && groupadd --system sylo \
  && useradd --system --gid sylo --home-dir /app --no-create-home sylo \
  && mkdir -p /app/data \
  && chown sylo:sylo /app/data \
  && rm -rf /var/lib/apt/lists/*

# Application code remains root-owned; only data is writable by Sylo.
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/web-v2/dist ./web-v2/dist
COPY . .
RUN chmod +x /app/docker-entrypoint.sh

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:'+(process.env.WEB_PORT||3000)+'/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

ENTRYPOINT ["/app/docker-entrypoint.sh"]
CMD ["node", "src/index.js"]
