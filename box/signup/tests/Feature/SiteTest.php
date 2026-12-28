<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\Http;
use Inertia\Testing\AssertableInertia;
use Tests\TestCase;

class SiteTest extends TestCase
{
    private const INVITES = 'http://invites:8080/invite/';

    protected function setUp(): void
    {
        parent::setUp();
        $this->withoutVite();
        config(['miscord.domain' => 'example.org', 'miscord.invites_url' => 'http://invites:8080']);
        $this->withHeader('User-Agent', 'Mozilla/5.0 (X11; Linux x86_64) Firefox/140.0');
    }

    private function release(string $tag, string $body, array $assets = []): array
    {
        return [
            'tag_name' => $tag, 'published_at' => '2026-12-20T10:00:00Z', 'body' => $body,
            'html_url' => "https://github.com/SuperFes/Miscord/releases/tag/$tag",
            'assets' => array_map(fn ($n) => ['name' => $n, 'browser_download_url' => "https://github.com/SuperFes/Miscord/releases/download/$tag/$n"], $assets),
        ];
    }

    public function test_the_front_page_offers_each_device_its_file(): void
    {
        Http::fake(['api.github.com/*' => Http::response($this->release('v0.48.0', 'New.', [
            'Miscord-0.48.0-aarch64.AppImage', 'Miscord-0.48.0-x86_64.AppImage', 'Miscord-0.48.0-x86_64-profile.AppImage',
            'miscord_0.48.0_amd64.deb', 'Miscord-0.48.0-windows-x64.zip', 'Miscord-0.48.0-windows-x64-setup.exe',
            'Miscord-0.48.0-android-arm64-v8a.apk', 'Miscord-0.48.0-android-universal.apk', 'Miscord-0.48.0-ios-unsigned.ipa',
        ]))]);
        $base = 'https://github.com/SuperFes/Miscord/releases/download/v0.48.0/';
        $this->get('/')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Landing')
            ->where('latest.downloads.Linux.0', ['label' => 'AppImage', 'url' => $base.'Miscord-0.48.0-x86_64.AppImage'])
            ->where('latest.downloads.Linux.1.label', 'Debian and Ubuntu')
            ->where('latest.downloads.Linux.2.label', 'ARM AppImage')
            ->where('latest.downloads.Windows.0.url', $base.'Miscord-0.48.0-windows-x64-setup.exe')
            ->where('latest.downloads.Android', [['label' => 'APK', 'url' => $base.'Miscord-0.48.0-android-universal.apk']])
            ->where('latest.downloads.iPhone and iPad.0.label', 'Unsigned .ipa'));
    }

    public function test_the_changelog_shows_each_release_with_its_notes_made_safe(): void
    {
        Http::fake(['api.github.com/*' => Http::response([
            $this->release('v0.48.0', "Hello <script>alert(1)</script> [x](javascript:alert(1))\n\n## Fixed\n\n- **Calls**"),
            ['tag_name' => 'v0.49.0', 'draft' => true, 'body' => 'Not yet'],
            $this->release('v0.47.0', 'Older.'),
        ])]);
        $this->get('/changelog')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Changelog')
            ->has('changes', 2)
            ->where('changes.0.version', '0.48.0')
            ->where('changes.1.version', '0.47.0')
            ->where('changes.0.notes', function (string $html) {
                return ! str_contains($html, '<script>') && str_contains($html, '&lt;script&gt;')
                    && ! str_contains($html, 'javascript:') && str_contains($html, '<h4>Fixed</h4>')
                    && str_contains($html, '<strong>Calls</strong>');
            }));
    }

    public function test_the_changelog_shows_without_github(): void
    {
        Http::fake(['api.github.com/*' => Http::response(null, 503)]);
        $this->get('/changelog')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Changelog')->where('changes', []));
    }

    public function test_an_invite_shows_its_server_and_its_code_to_sign_up_with(): void
    {
        Http::fake([
            'api.github.com/*' => Http::response(null, 503),
            self::INVITES.'AbCd2345.json' => Http::response([
                'code' => 'AbCd2345', 'url' => 'https://matrix.example.org/invite/AbCd2345', 'name' => 'Game night',
                'topic' => 'Fridays', 'members' => 12, 'inviter' => '@ann:example.org', 'inviter_name' => 'Ann',
                'icon_url' => 'https://matrix.example.org/invite/AbCd2345/icon', 'registration' => 'token',
                'registration_token' => 'tok-1', 'expires_at' => null,
            ]),
        ]);
        $this->get('/invite/AbCd2345')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Invite')
            ->where('gone', false)
            ->where('invite.name', 'Game night')
            ->where('invite.inviter', 'Ann')
            ->where('invite.members', 12)
            ->where('invite.icon', '/invite/AbCd2345/icon')
            ->where('invite.signupCode', 'tok-1')
            ->where('invite.link', 'https://matrix.example.org/invite/AbCd2345')
            ->where('invite.code', 'AbCd2345'));
    }

    public function test_an_invite_run_out_says_so_and_one_unanswered_says_try_again(): void
    {
        Http::fake([
            'api.github.com/*' => Http::response(null, 503),
            self::INVITES.'Gone2345.json' => Http::response(['errcode' => 'M_NOT_FOUND'], 404),
            self::INVITES.'Down2345.json' => Http::response('', 502),
        ]);
        $this->get('/invite/Gone2345')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Invite')->where('invite', null)->where('gone', true));
        $this->get('/invite/Down2345')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Invite')->where('invite', null)->where('gone', false));
        $this->get('/invite/bad!code')->assertNotFound();
    }

    public function test_an_invites_icon_comes_through_and_nothing_else_does(): void
    {
        Http::fake([
            self::INVITES.'AbCd2345/icon' => Http::response('PNG', 200, ['Content-Type' => 'image/png']),
            self::INVITES.'Html2345/icon' => Http::response('<b>', 200, ['Content-Type' => 'text/html']),
        ]);
        $this->get('/invite/AbCd2345/icon')->assertOk()->assertHeader('Content-Type', 'image/png');
        $this->get('/invite/Html2345/icon')->assertNotFound();
    }

    public function test_no_invite_pages_without_invite_links(): void
    {
        config(['miscord.invites_url' => '']);
        Http::fake(['api.github.com/*' => Http::response(null, 503)]);
        $this->get('/invite/AbCd2345')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Invite')->where('gone', true));
        Http::assertNotSent(fn ($r) => str_starts_with($r->url(), 'http://invites'));
    }
}
