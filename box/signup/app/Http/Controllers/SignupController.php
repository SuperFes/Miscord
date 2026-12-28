<?php

namespace App\Http\Controllers;

use AltchaOrg\Altcha\Algorithm\Pbkdf2;
use AltchaOrg\Altcha\Altcha;
use AltchaOrg\Altcha\CreateChallengeOptions;
use AltchaOrg\Altcha\VerifySolutionOptions;
use App\Invites;
use App\Mas;
use App\Releases;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;
use Inertia\Inertia;
use Inertia\Response;
use Throwable;
use ZxcvbnPhp\Zxcvbn;

class SignupController extends Controller
{
    /** A Matrix localpart MAS will take: lower case, digits and . _ = - */
    public const USERNAME = '/^[a-z0-9._=-]{2,32}$/';

    /** How strong a password must be (zxcvbn's 0 to 4), as MAS asks. */
    public const STRENGTH = 3;

    /** The quickest a person fills the form in, in seconds. */
    public const QUICKEST = 3;

    public function __construct(private Mas $mas) {}

    public function landing(Releases $releases): Response
    {
        return Inertia::render('Landing', $this->site() + [
            'latest' => $releases->latest(),
            'discord' => config('miscord.discord'),
        ]);
    }

    public function form(Request $request): Response
    {
        return Inertia::render('Signup', $this->site() + [
            'code' => (string) $request->query('code', ''),
            // The invite link this came from, if any: its server is joined next.
            'invite' => self::inviteCode($request->query('invite')),
            'started' => Crypt::encryptString((string) time()),
            'strength' => self::STRENGTH,
        ]);
    }

    public function welcome(Request $request, Releases $releases, Invites $invites): Response|RedirectResponse
    {
        $username = $request->session()->get('made');
        if (! is_string($username)) {
            return redirect('/');
        }
        // The server the invite was to, to join once signed in.
        $code = $request->session()->get('invite');
        $details = is_string($code) ? $invites->details($code) : null;

        return Inertia::render('Welcome', $this->site() + [
            'username' => $username,
            'downloads' => $releases->latest()['downloads'] ?? [],
            'invite' => is_array($details) && ! empty($details['url']) ? [
                'name' => (string) ($details['name'] ?? ''),
                'link' => (string) $details['url'],
            ] : null,
        ]);
    }

    /** An invite link's code, as its address has it, or null. */
    private static function inviteCode(mixed $code): ?string
    {
        return is_string($code) && preg_match('/^[A-Za-z0-9]{4,64}$/', $code) ? $code : null;
    }

    /** A proof-of-work challenge for the form's check. */
    public function challenge(): JsonResponse
    {
        $challenge = $this->altcha()->createChallenge(new CreateChallengeOptions(
            algorithm: new Pbkdf2,
            cost: config('miscord.altcha_cost'),
            counter: random_int(5000, 10000),
            expiresAt: time() + 1200,
        ));

        return response()->json($challenge->toArray())->header('Cache-Control', 'no-store');
    }

    /** Whether an invite code is good, and for how long and how many. */
    public function code(Request $request): JsonResponse
    {
        $code = trim((string) $request->input('code'));
        if ($code === '' || strlen($code) > 128) {
            return response()->json(['valid' => false]);
        }
        $token = $this->mas->findToken($code);
        if ($token === null) {
            return response()->json(['valid' => false]);
        }

        return response()->json([
            'valid' => true,
            'left' => $token['usage_limit'] === null ? null : $token['usage_limit'] - $token['times_used'],
            'expires_at' => $token['expires_at'],
        ]);
    }

    /** Whether a username is free. */
    public function username(Request $request): JsonResponse
    {
        $username = (string) $request->input('username');
        if (! preg_match(self::USERNAME, $username)) {
            return response()->json(['available' => false, 'reason' => 'shape']);
        }

        return response()->json(['available' => ! $this->mas->usernameTaken($username)]);
    }

    public function store(Request $request): RedirectResponse
    {
        $fields = $request->validate([
            'code' => ['required', 'string', 'max:128'],
            'username' => ['required', 'string', 'regex:'.self::USERNAME],
            'password' => ['required', 'string', 'min:8', 'max:256'],
            'agree' => ['accepted'],
            'altcha' => ['required', 'string', 'max:8192'],
            'started' => ['required', 'string'],
        ], [
            'code.required' => 'Paste the invite code you were given.',
            'username.required' => 'Pick a username.',
            'username.regex' => 'Use 2 to 32 lower-case letters, digits, dots, dashes or underscores.',
            'password.required' => 'Pick a password.',
            'password.min' => 'Use at least 8 characters.',
            'agree.accepted' => 'Tick this to go on.',
            'altcha.required' => 'Check that you\'re a person first.',
        ]);

        // Bots: a field people can't see, filled in; a form sent faster
        // than anyone types; a check not done, or done before.
        if (filled($request->input('website'))) {
            Log::info('signup: the hidden field was filled in', ['ip' => $request->ip()]);
            throw ValidationException::withMessages(['altcha' => 'That didn\'t work. Reload the page and try again.']);
        }
        try {
            $started = (int) Crypt::decryptString($fields['started']);
        } catch (Throwable) {
            $started = 0;
        }
        $took = time() - $started;
        if ($took < self::QUICKEST || $took > 6 * 3600) {
            throw ValidationException::withMessages(['altcha' => 'That didn\'t work. Reload the page and try again.']);
        }
        $this->verifyHuman($fields['altcha']);

        $username = $fields['username'];
        $password = $fields['password'];
        $score = (new Zxcvbn)->passwordStrength($password, [$username, config('miscord.domain'), 'miscord'])['score'];
        if ($score < self::STRENGTH) {
            throw ValidationException::withMessages(['password' => 'Pick something harder to guess: a few unrelated words work well.']);
        }

        $code = trim($fields['code']);
        // One sign-up at a time per code, so a code good for one makes one.
        $lock = Cache::lock('code:'.hash('sha256', $code), 30);
        if (! $lock->block(10)) {
            throw ValidationException::withMessages(['code' => 'Busy, try again in a moment.']);
        }
        try {
            $token = $this->mas->findToken($code);
            if ($token === null) {
                throw ValidationException::withMessages(['code' => 'That invite code isn\'t valid: it may be used up or out of date.']);
            }
            if ($this->mas->usernameTaken($username)) {
                throw ValidationException::withMessages(['username' => 'Someone already has that one.']);
            }
            $this->mas->createUser($username, $password);
            $this->mas->useToken($token);
        } catch (ValidationException $e) {
            throw $e;
        } catch (Throwable $e) {
            report($e);
            throw ValidationException::withMessages(['form' => 'The server couldn\'t make your account just now. Try again in a few minutes.']);
        } finally {
            $lock->release();
        }

        Log::info('signup: made an account', ['username' => $username, 'token' => $token['id']]);
        $request->session()->regenerate();
        $request->session()->put('made', $username);
        $request->session()->put('invite', self::inviteCode($request->input('invite')));

        return redirect('/welcome');
    }

    private function verifyHuman(string $payload): void
    {
        try {
            $result = $this->altcha()->verifySolution(new VerifySolutionOptions(
                algorithm: new Pbkdf2,
                payload: $payload,
            ));
        } catch (Throwable) {
            $result = null;
        }
        if (! $result?->verified) {
            throw ValidationException::withMessages(['altcha' => 'The check didn\'t go through. Try it again.']);
        }
        // Each check counts once.
        if (! Cache::add('altcha:'.hash('sha256', $payload), true, 1500)) {
            throw ValidationException::withMessages(['altcha' => 'The check didn\'t go through. Try it again.']);
        }
    }

    private function altcha(): Altcha
    {
        $key = config('miscord.altcha_key');

        return new Altcha(hmacSignatureSecret: $key, hmacKeySignatureSecret: $key.':keys');
    }
}
