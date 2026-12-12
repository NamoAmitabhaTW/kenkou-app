FROM node:24-bookworm-slim
ENV NODE_ENV=production
WORKDIR /service
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund && npm cache clean --force
COPY config.js server.js runtime.js index.js ./
USER node
CMD ["node", "index.js"]
