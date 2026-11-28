FROM node:22-bookworm-slim AS build
WORKDIR /app

COPY frontPage/vue-tlias-management/package.json frontPage/vue-tlias-management/package-lock.json ./
RUN npm ci
COPY frontPage/vue-tlias-management/ ./
RUN VITE_GO2RTC_BASE_URL=/go2rtc npm run build

FROM nginx:1.28-alpine
COPY frontPage/vue-tlias-management/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist/ /usr/share/nginx/html/
