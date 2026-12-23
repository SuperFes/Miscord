<?php

// The box's own settings, from signup.env (written by setup.sh).
return [
    // Accounts are @name:domain.
    'domain' => env('MISCORD_DOMAIN', 'example.org'),

    // MAS: tokens from its OAuth endpoint, accounts through its admin API
    // (on the box's network only).
    'mas' => [
        'url' => env('MAS_URL', 'http://mas:8080'),
        'admin_url' => env('MAS_ADMIN_URL', 'http://mas:8081'),
        'client_id' => env('MAS_CLIENT_ID', ''),
        'client_secret' => env('MAS_CLIENT_SECRET', ''),
    ],

    // The proof-of-work check's signing key.
    'altcha_key' => env('ALTCHA_KEY', ''),
    // Its PBKDF2 rounds per try: about a second's work in a phone's browser.
    'altcha_cost' => (int) env('ALTCHA_COST', 5000),

    // Where the app's downloads are, and its latest version from GitHub.
    'repo' => env('MISCORD_REPO', 'SuperFes/Miscord'),
    'releases' => env('MISCORD_RELEASES', 'https://github.com/SuperFes/Miscord/releases/latest'),

    // Whether this box brings Discord servers over (the FAQ says so).
    'discord' => (bool) env('MISCORD_DISCORD', false),

    // The invites service (invites/invites.py) on the box's network, when
    // invite links are on: what an invite link opened in a browser shows.
    'invites_url' => env('INVITES_URL', ''),

    // The server's rules, linked from the form when there are some.
    'rules_url' => env('SIGNUP_RULES_URL', ''),
];
