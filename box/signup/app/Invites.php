<?php

namespace App;

use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;
use Throwable;

/**
 * Invite links, from the box's invites service (invites/invites.py) on its
 * own network: what a link's server is, for the page a browser lands on.
 */
class Invites
{
    /** A link's code: letters and digits. */
    public const CODE = '/^[A-Za-z0-9]{4,64}$/';

    /**
     * What a link shows: its server's name, topic, members and who invited,
     * the invite code that signs up with it; null when it's run out or
     * doesn't work, false when the service can't say.
     *
     * @return array<string, mixed>|null|false
     */
    public function details(string $code): array|null|false
    {
        if (! $this->on() || ! preg_match(self::CODE, $code)) {
            return null;
        }
        try {
            $response = Http::acceptJson()->timeout(5)->get($this->url($code).'.json');
        } catch (Throwable) {
            return false;
        }
        if ($response->status() === 404) {
            return null;
        }
        if (! $response->ok() || ! is_array($response->json())) {
            return false;
        }

        return $response->json();
    }

    /** The server's icon, as the service has it; null without one. */
    public function icon(string $code): ?Response
    {
        if (! $this->on() || ! preg_match(self::CODE, $code)) {
            return null;
        }
        try {
            $response = Http::timeout(5)->get($this->url($code).'/icon');
        } catch (Throwable) {
            return null;
        }

        return $response->ok() && str_starts_with((string) $response->header('Content-Type'), 'image/') ? $response : null;
    }

    public function on(): bool
    {
        return config('miscord.invites_url') !== '';
    }

    private function url(string $code): string
    {
        return rtrim(config('miscord.invites_url'), '/').'/invite/'.$code;
    }
}
