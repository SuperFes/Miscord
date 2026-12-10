#!/bin/sh
# Laravel's config from signup.env, cached for the PHP workers (which don't
# see the container's environment), then PHP-FPM and nginx.
set -e
cd /app
php artisan package:discover >/dev/null
php artisan config:cache >/dev/null
php artisan route:cache >/dev/null
php artisan view:cache >/dev/null
chown -R www-data:www-data storage bootstrap/cache
php-fpm -D
exec nginx -g 'daemon off;'
