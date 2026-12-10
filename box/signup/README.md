# Sign-up page

The box's front page at `https://MISCORD_DOMAIN/`, where people with an
invite code make their account. Laravel 13 on PHP-FPM and nginx, with Svelte 5
pages through Inertia. Turned on with `SIGNUP=true` in the box's `.env`; see
the box's README.

How an account is made (`app/Http/Controllers/SignupController.php`): the
code is looked up among MAS's valid registration tokens, the username checked
with MAS, then the account made and its password set through MAS's admin API
(`app/Mas.php`), and one use taken off the code.

What keeps bots out: the code itself; a proof-of-work check in the browser
(ALTCHA, self-hosted, each solution good once); a field people never see; a
form sent faster than anyone could fill it in; limits per address
(`app/Providers/AppServiceProvider.php`); AI crawlers and bare HTTP clients
turned away by their user agent (`app/Http/Middleware/TurnAwayCrawlers.php`)
and asked to stay out in `public/robots.txt`.

Working on it: `cp .env.example .env`, `php artisan key:generate`, point the
MAS settings at a box, then `npm run dev` and `php artisan serve`. Tests:
`php artisan test` (PHP 8.4; `docker run --rm -v "$PWD":/app -w /app
php:8.4-cli php artisan test` without it).
