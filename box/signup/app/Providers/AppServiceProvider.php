<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        // Per address: a few tries at signing up, more at looking a code or
        // a name up as it's typed, and checks enough for a page reloaded.
        RateLimiter::for('signup', fn (Request $request) => [
            Limit::perHour(10)->by($request->ip()),
            Limit::perDay(30)->by($request->ip()),
        ]);
        RateLimiter::for('lookup', fn (Request $request) => Limit::perMinutes(10, 60)->by($request->ip()));
        RateLimiter::for('challenge', fn (Request $request) => Limit::perMinute(20)->by($request->ip()));
    }
}
