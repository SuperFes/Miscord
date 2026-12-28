<?php

namespace Tests\Feature;

use AltchaOrg\Altcha\Algorithm\Pbkdf2;
use AltchaOrg\Altcha\Altcha;
use AltchaOrg\Altcha\Challenge;
use AltchaOrg\Altcha\Payload;
use AltchaOrg\Altcha\SolveChallengeOptions;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Http;
use Inertia\Testing\AssertableInertia;
use Tests\TestCase;

class SignupTest extends TestCase
{
    private const ADMIN = 'http://mas:8081/api/admin/v1';

    /** @var list<Request> */
    private array $sent = [];

    protected function setUp(): void
    {
        parent::setUp();
        $this->withoutVite();
        config([
            'miscord.domain' => 'example.org',
            'miscord.mas.url' => 'http://mas:8080',
            'miscord.mas.admin_url' => 'http://mas:8081',
            'miscord.mas.client_id' => 'client',
            'miscord.mas.client_secret' => 'secret',
            'miscord.altcha_key' => 'test-key',
            'miscord.altcha_cost' => 1,
            'miscord.invites_url' => 'http://invites:8080',
        ]);
        $this->withHeader('User-Agent', 'Mozilla/5.0 (X11; Linux x86_64) Firefox/140.0');
    }

    /** MAS, holding $tokens, with $taken usernames. */
    private function mas(array $tokens = [], array $taken = []): void
    {
        Http::fake(function (Request $request) use ($tokens, $taken) {
            $this->sent[] = $request;
            $url = $request->url();
            if (str_ends_with($url, '/oauth2/token')) {
                return Http::response(['access_token' => 'admin', 'expires_in' => 300]);
            }
            if (str_starts_with($url, self::ADMIN.'/user-registration-tokens') && $request->method() === 'GET') {
                return Http::response(['data' => array_map(fn ($t) => [
                    'type' => 'user-registration_token', 'id' => $t['id'], 'attributes' => $t,
                ], $tokens)]);
            }
            if (preg_match('#/users/by-username/(.+)$#', $url, $m)) {
                return in_array(rawurldecode($m[1]), $taken, true)
                    ? Http::response(['data' => ['id' => 'U1']])
                    : Http::response(['errors' => [['title' => 'not found']]], 404);
            }
            if ($url === self::ADMIN.'/users' && $request->method() === 'POST') {
                return Http::response(['data' => ['type' => 'user', 'id' => 'U2', 'attributes' => ['username' => $request['username']]]], 201);
            }
            if (str_ends_with($url, '/set-password')) {
                return Http::response(null, 204);
            }
            if ($request->method() === 'PUT') {
                return Http::response(['data' => ['id' => 'T1']]);
            }
            if ($url === 'http://invites:8080/invite/AbCd2345.json') {
                return Http::response(['code' => 'AbCd2345', 'name' => 'Game night', 'url' => 'https://matrix.example.org/invite/AbCd2345']);
            }

            fwrite(STDERR, "UNFAKED ".$request->method()." ".$url."\n");

            return Http::response(null, 500);
        });
    }

    private function token(array $overrides = []): array
    {
        return $overrides + [
            'id' => 'T1',
            'token' => 'NIGHT-OWL-7F3K',
            'valid' => true,
            'usage_limit' => 1,
            'times_used' => 0,
            'expires_at' => '2026-12-17T00:00:00Z',
        ];
    }

    /** A check, solved as a browser would. */
    private function solved(): string
    {
        $challenge = Challenge::fromArray($this->getJson('/signup/challenge')->assertOk()->json());
        $altcha = new Altcha(hmacSignatureSecret: 'test-key');
        $solution = $altcha->solveChallenge(new SolveChallengeOptions(algorithm: new Pbkdf2, challenge: $challenge));
        $payload = new Payload($challenge, $solution);

        return base64_encode(json_encode([
            'challenge' => $challenge->toArray(),
            'solution' => ['counter' => $solution->counter, 'derivedKey' => $solution->derivedKey, 'time' => $solution->time],
        ]));
    }

    private function form(array $overrides = []): array
    {
        return $overrides + [
            'code' => 'NIGHT-OWL-7F3K',
            'username' => 'sam',
            'password' => 'correct horse battery staple',
            'agree' => true,
            'altcha' => $this->solved(),
            'started' => Crypt::encryptString((string) (time() - 30)),
            'website' => '',
        ];
    }

    public function test_the_front_page_shows(): void
    {
        Http::fake(['api.github.com/*' => Http::response([
            'tag_name' => 'v0.22.0',
            'published_at' => '2026-12-09T22:00:00Z',
            'html_url' => 'https://github.com/SuperFes/Miscord/releases/tag/v0.22.0',
            'body' => "Miscord on the **iPhone**, and [Discord](https://x) servers.\n\n### iPhone\n- More",
        ])]);
        $this->get('/')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Landing')->where('domain', 'example.org')
            ->where('latest.version', '0.22.0')
            ->where('latest.summary', 'Miscord on the iPhone, and Discord servers.'));
    }

    public function test_the_front_page_shows_without_github(): void
    {
        Http::fake(['api.github.com/*' => Http::response(null, 503)]);
        $this->get('/')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Landing')->where('latest', null));
    }

    public function test_the_form_takes_the_code_from_its_link(): void
    {
        $this->get('/signup?code=ABC')->assertOk()->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Signup')->where('code', 'ABC')->has('started'));
    }

    public function test_signing_up_from_an_invite_ends_on_joining_its_server(): void
    {
        $this->get('/signup?code=ABC&invite=AbCd2345')->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Signup')->where('code', 'ABC')->where('invite', 'AbCd2345'));
        $this->get('/signup?code=ABC&invite=no!')->assertInertia(fn (AssertableInertia $page) => $page
            ->where('invite', null));

        $this->mas([$this->token()]);
        $this->post('/signup', $this->form(['invite' => 'AbCd2345']))->assertRedirect('/welcome');
        $this->get('/welcome')->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Welcome')
            ->where('invite.name', 'Game night')
            ->where('invite.link', 'https://matrix.example.org/invite/AbCd2345'));
    }

    public function test_signing_up_without_an_invite_ends_on_signing_in(): void
    {
        $this->mas([$this->token()]);
        $this->post('/signup', $this->form())->assertRedirect('/welcome');
        $this->get('/welcome')->assertInertia(fn (AssertableInertia $page) => $page->where('invite', null));
    }

    public function test_ai_crawlers_and_bare_clients_are_turned_away(): void
    {
        $this->withHeader('User-Agent', 'Mozilla/5.0 (compatible; GPTBot/1.2; +https://openai.com/gptbot)')->get('/')->assertForbidden();
        $this->withHeader('User-Agent', 'python-requests/2.32')->get('/signup')->assertForbidden();
        $this->withHeader('User-Agent', '')->get('/')->assertForbidden();
    }

    public function test_an_account_is_made_and_the_code_used_up(): void
    {
        $this->mas([$this->token()]);
        $this->post('/signup', $this->form())->assertRedirect('/welcome');

        $made = collect($this->sent)->first(fn ($r) => $r->url() === self::ADMIN.'/users' && $r->method() === 'POST');
        $this->assertSame('sam', $made['username']);
        $password = collect($this->sent)->first(fn ($r) => str_ends_with($r->url(), '/users/U2/set-password'));
        $this->assertSame('correct horse battery staple', $password['password']);
        $used = collect($this->sent)->first(fn ($r) => $r->method() === 'PUT');
        $this->assertSame(self::ADMIN.'/user-registration-tokens/T1', $used->url());
        $this->assertSame(0, $used['usage_limit']);
        $this->assertSame('2026-12-17T00:00:00Z', $used['expires_at']);

        $this->get('/welcome')->assertInertia(fn (AssertableInertia $page) => $page
            ->component('Welcome')->where('username', 'sam'));
    }

    public function test_a_code_for_many_loses_one_use(): void
    {
        $this->mas([$this->token(['usage_limit' => 20, 'times_used' => 4])]);
        $this->post('/signup', $this->form())->assertRedirect('/welcome');
        $this->assertSame(19, collect($this->sent)->first(fn ($r) => $r->method() === 'PUT')['usage_limit']);
    }

    public function test_a_code_without_a_limit_stays_as_it_is(): void
    {
        $this->mas([$this->token(['usage_limit' => null])]);
        $this->post('/signup', $this->form())->assertRedirect('/welcome');
        $this->assertNull(collect($this->sent)->first(fn ($r) => $r->method() === 'PUT'));
    }

    public function test_an_unknown_code_makes_nothing(): void
    {
        $this->mas([$this->token(['token' => 'SOMETHING-ELSE'])]);
        $this->post('/signup', $this->form())->assertSessionHasErrors('code');
        $this->assertNull(collect($this->sent)->first(fn ($r) => $r->url() === self::ADMIN.'/users'));
    }

    public function test_a_taken_username_makes_nothing(): void
    {
        $this->mas([$this->token()], taken: ['sam']);
        $this->post('/signup', $this->form())->assertSessionHasErrors('username');
        $this->assertNull(collect($this->sent)->first(fn ($r) => $r->url() === self::ADMIN.'/users'));
    }

    public function test_a_weak_password_is_refused(): void
    {
        $this->mas([$this->token()]);
        $this->post('/signup', $this->form(['password' => 'password1']))->assertSessionHasErrors('password');
    }

    public function test_bots_filling_the_hidden_field_or_rushing_are_refused(): void
    {
        $this->mas([$this->token()]);
        $this->post('/signup', $this->form(['website' => 'https://spam.example']))->assertSessionHasErrors('altcha');
        $this->post('/signup', $this->form(['started' => Crypt::encryptString((string) time())]))->assertSessionHasErrors('altcha');
        $this->post('/signup', $this->form(['started' => 'forged']))->assertSessionHasErrors('altcha');
        $this->assertNull(collect($this->sent)->first(fn ($r) => $r->url() === self::ADMIN.'/users'));
    }

    public function test_a_check_counts_once_and_a_forged_one_not_at_all(): void
    {
        $this->mas([$this->token(['usage_limit' => null])]);
        $form = $this->form();
        $this->post('/signup', $form)->assertRedirect('/welcome');
        $this->post('/signup', ['username' => 'riley'] + $form)->assertSessionHasErrors('altcha');
        $this->post('/signup', $this->form(['altcha' => base64_encode('{"challenge":{},"solution":{}}')]))->assertSessionHasErrors('altcha');
    }

    public function test_a_code_and_a_name_can_be_looked_up(): void
    {
        $this->mas([$this->token(['usage_limit' => 5, 'times_used' => 2])], taken: ['alex']);
        $this->postJson('/signup/code', ['code' => 'NIGHT-OWL-7F3K'])->assertJson(['valid' => true, 'left' => 3]);
        $this->postJson('/signup/code', ['code' => 'nope'])->assertJson(['valid' => false]);
        $this->postJson('/signup/username', ['username' => 'alex'])->assertJson(['available' => false]);
        $this->postJson('/signup/username', ['username' => 'sam'])->assertJson(['available' => true]);
        $this->postJson('/signup/username', ['username' => 'Not Valid'])->assertJson(['available' => false, 'reason' => 'shape']);
    }

    public function test_the_welcome_page_is_only_for_who_just_signed_up(): void
    {
        $this->get('/welcome')->assertRedirect('/');
    }
}
