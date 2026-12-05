FROM node:22-alpine
ENV NODE_ENV=production
WORKDIR /app
COPY server/package*.json ./
RUN npm install --omit=dev
COPY server/src ./src
COPY server/scripts ./scripts
COPY database/migrations /database/migrations
EXPOSE 3001
CMD ["sh", "-c", "npm run migrate && npm start"]
