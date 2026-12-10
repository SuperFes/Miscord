# Miscord's front page and sign-up: Laravel on PHP-FPM behind nginx, in one
# container, built by setup.sh when SIGNUP=true.
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-scripts --no-autoloader --prefer-dist
COPY . .
RUN composer dump-autoload --no-dev --optimize --classmap-authoritative

FROM node:22-alpine AS assets
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY vite.config.js ./
COPY resources ./resources
RUN npm run build

FROM php:8.4-fpm-alpine
RUN apk add --no-cache nginx \
    && docker-php-ext-install opcache \
    && mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY docker/nginx.conf /etc/nginx/http.d/default.conf
COPY docker/php.ini "$PHP_INI_DIR/conf.d/miscord.ini"
COPY docker/fpm.conf /usr/local/etc/php-fpm.d/zz-miscord.conf
COPY docker/entrypoint.sh /entrypoint.sh
WORKDIR /app
COPY --from=vendor /app /app
COPY --from=assets /app/public/build /app/public/build
RUN rm -rf node_modules tests .env && chown -R www-data:www-data storage bootstrap/cache
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s CMD wget -qO- --user-agent=healthcheck http://127.0.0.1:8080/up >/dev/null || exit 1
ENTRYPOINT ["/entrypoint.sh"]
