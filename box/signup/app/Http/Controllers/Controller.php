<?php

namespace App\Http\Controllers;

abstract class Controller
{
    /** What every page knows. */
    protected function site(): array
    {
        return [
            'domain' => config('miscord.domain'),
            'releases' => config('miscord.releases'),
            'rulesUrl' => config('miscord.rules_url'),
        ];
    }
}
