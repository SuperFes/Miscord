<?php

namespace App;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Throwable;

/**
 * Miscord's latest release on GitHub: its version, date and what's new,
 * asked for at most every few hours, and nothing when GitHub can't say.
 */
class Releases
{
    /** @return array{version: string, date: string, url: string, summary: string}|null */
    public function latest(): ?array
    {
        return Cache::remember('release.latest', now()->addHours(3), function () {
            try {
                $release = Http::acceptJson()->timeout(5)->withUserAgent('miscord-signup')
                    ->get('https://api.github.com/repos/'.config('miscord.repo').'/releases/latest')
                    ->throw()->json();
            } catch (Throwable) {
                // Remembered too, so a GitHub that's down isn't asked on every visit.
                return false;
            }
            if (! is_array($release) || empty($release['tag_name'])) {
                return false;
            }

            return [
                'version' => ltrim($release['tag_name'], 'v'),
                'date' => (string) ($release['published_at'] ?? ''),
                'url' => (string) ($release['html_url'] ?? config('miscord.releases')),
                'summary' => self::summary((string) ($release['body'] ?? '')),
            ];
        }) ?: null;
    }

    /** The notes' first paragraph, as plain text. */
    public static function summary(string $notes): string
    {
        foreach (preg_split('/\R\s*\R/', trim($notes)) as $paragraph) {
            $paragraph = trim($paragraph);
            if ($paragraph === '' || str_starts_with($paragraph, '#') || str_starts_with($paragraph, '-')) {
                continue;
            }
            $text = preg_replace(['/\[([^\]]+)\]\([^)]+\)/', '/[*_`]+/', '/\s+/'], ['$1', '', ' '], $paragraph);

            return mb_strimwidth($text, 0, 320, '…');
        }

        return '';
    }
}
