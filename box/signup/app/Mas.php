<?php

namespace App;

use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\RequestException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

/**
 * MAS's admin API: registration tokens, and the accounts they make.
 */
class Mas
{
    /** An admin token from MAS, kept until shortly before it runs out. */
    private function token(): string
    {
        return Cache::remember('mas.token', 240, function () {
            $response = Http::asForm()
                ->withBasicAuth(config('miscord.mas.client_id'), config('miscord.mas.client_secret'))
                ->timeout(10)
                ->post(rtrim(config('miscord.mas.url'), '/').'/oauth2/token', [
                    'grant_type' => 'client_credentials',
                    'scope' => 'urn:mas:admin',
                ])
                ->throw();

            return $response->json('access_token');
        });
    }

    private function admin(): PendingRequest
    {
        return Http::withToken($this->token())
            ->baseUrl(rtrim(config('miscord.mas.admin_url'), '/').'/api/admin/v1')
            ->acceptJson()
            ->timeout(15);
    }

    /**
     * The valid registration token whose text is $code, or null.
     *
     * MAS can't look a token up by its text, so this goes through the valid
     * ones; a box hands out tens or hundreds, not millions.
     *
     * @return array{id: string, token: string, usage_limit: ?int, times_used: int, expires_at: ?string}|null
     */
    public function findToken(string $code): ?array
    {
        $after = null;
        for ($page = 0; $page < 50; $page++) {
            $query = ['filter[valid]' => 'true', 'page[first]' => 100];
            if ($after !== null) {
                $query['page[after]'] = $after;
            }
            $items = $this->admin()->get('/user-registration-tokens', $query)->throw()->json('data') ?? [];
            foreach ($items as $item) {
                $attributes = $item['attributes'] ?? [];
                if (is_string($attributes['token'] ?? null) && hash_equals($attributes['token'], $code)) {
                    return ['id' => $item['id']] + $attributes;
                }
            }
            if (count($items) < 100) {
                return null;
            }
            $after = end($items)['id'];
        }

        return null;
    }

    /** Takes one use off $token: MAS counts only the sign-ups it makes itself. */
    public function useToken(array $token): void
    {
        if ($token['usage_limit'] === null) {
            return;
        }
        $this->admin()->put('/user-registration-tokens/'.$token['id'], [
            'usage_limit' => max(0, $token['usage_limit'] - 1),
            'expires_at' => $token['expires_at'],
        ])->throw();
    }

    public function usernameTaken(string $username): bool
    {
        $response = $this->admin()->get('/users/by-username/'.rawurlencode($username));
        if ($response->notFound()) {
            return false;
        }
        $response->throw();

        return true;
    }

    /**
     * Makes the account, its password already checked here, and returns
     * MAS's ID for it.
     */
    public function createUser(string $username, string $password): string
    {
        $id = $this->admin()->post('/users', ['username' => $username])->throw()->json('data.id');
        try {
            $this->admin()->post("/users/$id/set-password", [
                'password' => $password,
                'skip_password_check' => true,
            ])->throw();
        } catch (RequestException $e) {
            // No account left that nobody can sign in to.
            rescue(fn () => $this->admin()->post("/users/$id/deactivate")->throw(), report: false);
            throw $e;
        }

        return $id;
    }
}
