# Production image for the web app. Built by deploy/deploy.sh on the server.
FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# Vite bakes the WebSocket address into the page, so it must be known at build time
ARG VITE_WEBSOCKET_URI
RUN test -n "$VITE_WEBSOCKET_URI" && npm run build

FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production MODE=production
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY src ./src
COPY --from=build /app/dist ./dist
# tls/ and the history dir are mounted from the host
USER node
CMD ["node", "src/server.mjs"]
