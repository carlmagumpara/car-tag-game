# syntax=docker/dockerfile:1

# Full-stack image: build the Vite frontend, then serve it from the same Node
# process as Socket.IO so browsers use one origin with no CORS setup.
FROM node:22-alpine AS frontend
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY index.html vite.config.js tailwind.config.js postcss.config.js ./
COPY src ./src
COPY public ./public

# Same-origin defaults: an empty server URL resolves to window.location.origin
# in production. Override these to point the bundle at a separate game server.
ARG VITE_GAME_SERVER_URL=
ARG VITE_GAME_SOCKET_PATH=
ARG VITE_GAME_TRANSPORTS=websocket,polling
ARG VITE_BASE_PATH=./
ARG VITE_VOICE_STUN_URL=stun:stun.l.google.com:19302
ENV VITE_GAME_SERVER_URL=$VITE_GAME_SERVER_URL \
    VITE_GAME_SOCKET_PATH=$VITE_GAME_SOCKET_PATH \
    VITE_GAME_TRANSPORTS=$VITE_GAME_TRANSPORTS \
    VITE_BASE_PATH=$VITE_BASE_PATH \
    VITE_VOICE_STUN_URL=$VITE_VOICE_STUN_URL
RUN npm run build

FROM node:22-alpine AS server-deps
WORKDIR /app/server
COPY server/package.json server/package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

FROM node:22-alpine AS runtime
WORKDIR /app
ENV NODE_ENV=production \
    PORT=3001 \
    STATIC_DIR=/app/public

COPY --from=server-deps --chown=node:node /app/server/node_modules ./server/node_modules
COPY --chown=node:node server/package.json ./server/package.json
COPY --chown=node:node server/src ./server/src
COPY --from=frontend --chown=node:node /app/dist ./public

USER node
EXPOSE 3001

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:' + (process.env.PORT || 3001) + '/health').then((r) => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

CMD ["node", "server/src/index.js"]
