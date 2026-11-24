# Growth API — production image (works on a VPS with docker compose, or on Railway / Render / Fly).
# Multi-stage: dev dependencies and TypeScript never reach the runtime image.

FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY prisma ./prisma
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npx prisma generate && npm run build

FROM node:22-alpine AS runtime
WORKDIR /app
ENV NODE_ENV=production
COPY package.json package-lock.json ./
# production deps only; prisma CLI is kept for `migrate deploy` at startup
RUN npm ci --omit=dev && npm install --no-save prisma@6 && npm cache clean --force
COPY prisma ./prisma
COPY --from=build /app/node_modules/.prisma ./node_modules/.prisma
COPY --from=build /app/dist ./dist

# run as the unprivileged "node" user
USER node
EXPOSE 4000
HEALTHCHECK --interval=30s --timeout=5s --retries=3 CMD wget -qO- http://localhost:4000/health || exit 1

# apply pending migrations and sync reference data (both idempotent), then start
CMD ["sh", "-c", "npx prisma migrate deploy && node dist/scripts/seed.js && node dist/server.js"]
