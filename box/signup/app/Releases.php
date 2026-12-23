<?php

namespace App;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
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
        return Cache::remember('release.latest.2', now()->addHours(3), function () {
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
                'downloads' => self::downloads(is_array($release['assets'] ?? null) ? $release['assets'] : []),
            ];
        }) ?: null;
    }

    /**
     * A release's files by device, the one most people want first: for
     * Linux the x86_64 AppImage, for Windows the installer, for Android the
     * APK that runs on any phone, for iPhone the unsigned .ipa.
     *
     * @param  list<array<string, mixed>>  $assets
     * @return array<string, list<array{label: string, url: string}>>
     */
    public static function downloads(array $assets): array
    {
        $kinds = [
            'Linux' => [
                ['/-x86_64\.AppImage$/', 'AppImage'],
                ['/_amd64\.deb$/', 'Debian and Ubuntu'],
                ['/-x86_64\.flatpak$/', 'Flatpak'],
                ['/-aarch64\.AppImage$/', 'ARM AppImage'],
            ],
            'Windows' => [
                ['/-windows-x64-setup\.exe$/', 'Installer'],
                ['/-windows-x64\.zip$/', 'Zip'],
            ],
            'Android' => [
                ['/-android-universal\.apk$/', 'APK'],
            ],
            'iPhone and iPad' => [
                ['/-ios-unsigned\.ipa$/', 'Unsigned .ipa'],
            ],
        ];
        $found = [];
        foreach ($kinds as $device => $patterns) {
            foreach ($patterns as [$pattern, $label]) {
                foreach ($assets as $asset) {
                    $name = (string) ($asset['name'] ?? '');
                    $url = (string) ($asset['browser_download_url'] ?? '');
                    if (preg_match($pattern, $name) && str_starts_with($url, 'https://github.com/')) {
                        $found[$device][] = ['label' => $label, 'url' => $url];
                        break;
                    }
                }
            }
        }

        return $found;
    }

    /**
     * Miscord's releases, newest first, with their notes (the app's own,
     * from app/assets/notes) as HTML: what the changelog shows. Empty when
     * GitHub can't say.
     *
     * @return list<array{version: string, date: string, url: string, notes: string}>
     */
    public function all(): array
    {
        return Cache::remember('release.all', now()->addHours(3), function () {
            try {
                $releases = Http::acceptJson()->timeout(5)->withUserAgent('miscord-signup')
                    ->get('https://api.github.com/repos/'.config('miscord.repo').'/releases', ['per_page' => 30])
                    ->throw()->json();
            } catch (Throwable) {
                return [];
            }
            if (! is_array($releases)) {
                return [];
            }
            $shown = [];
            foreach ($releases as $release) {
                if (! is_array($release) || empty($release['tag_name']) || ! empty($release['draft']) || ! empty($release['prerelease'])) {
                    continue;
                }
                $shown[] = [
                    'version' => ltrim((string) $release['tag_name'], 'v'),
                    'date' => (string) ($release['published_at'] ?? ''),
                    'url' => (string) ($release['html_url'] ?? config('miscord.releases')),
                    'notes' => self::html((string) ($release['body'] ?? '')),
                ];
            }

            return $shown;
        });
    }

    /**
     * Release notes as HTML: Markdown, with any HTML in them shown as text
     * and links only to the web or mail; headings a step down, under the
     * version's own.
     */
    public static function html(string $notes): string
    {
        $html = Str::markdown($notes, [
            'html_input' => 'escape',
            'allow_unsafe_links' => false,
            'max_nesting_level' => 10,
        ]);

        return preg_replace_callback('#<(/?)h([1-5])>#', fn ($m) => '<'.$m[1].'h'.min(6, (int) $m[2] + 2).'>', $html);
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
