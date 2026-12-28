<?php

namespace App\Http\Controllers;

use App\Invites;
use App\Releases;
use Illuminate\Http\Response as HttpResponse;
use Inertia\Inertia;
use Inertia\Response;

/** The site's own pages beside signing up: invites and what's new. */
class SiteController extends Controller
{
    /**
     * Where an invite link opened in a browser lands: the server it's to,
     * getting Miscord for this device, and signing up with its code.
     */
    public function invite(string $code, Invites $invites, Releases $releases): Response
    {
        $details = $invites->details($code);
        $shown = is_array($details) ? [
            'name' => (string) ($details['name'] ?? ''),
            'topic' => (string) ($details['topic'] ?? ''),
            'members' => (int) ($details['members'] ?? 0),
            'inviter' => (string) ($details['inviter_name'] ?? $details['inviter'] ?? ''),
            'icon' => empty($details['icon_url']) ? null : '/invite/'.$code.'/icon',
            // Its invite code, for signing up here: only for a link that may.
            'signupCode' => empty($details['registration_token']) ? null : (string) $details['registration_token'],
            'registration' => (string) ($details['registration'] ?? 'closed'),
            'link' => (string) ($details['url'] ?? ''),
            // Carried through signing up, to be joined once in.
            'code' => $code,
        ] : null;

        return Inertia::render('Invite', $this->site() + [
            'invite' => $shown,
            // Run out or not working, rather than the box not answering.
            'gone' => $details === null,
            'downloads' => $releases->latest()['downloads'] ?? [],
        ]);
    }

    /** The invited server's icon, from the invites service. */
    public function inviteIcon(string $code, Invites $invites): HttpResponse
    {
        $icon = $invites->icon($code);
        abort_if($icon === null, 404);

        return response($icon->body(), 200, [
            'Content-Type' => $icon->header('Content-Type'),
            'Cache-Control' => 'public, max-age=3600',
            'X-Content-Type-Options' => 'nosniff',
        ]);
    }

    /** What's new in each release, from their notes. */
    public function changelog(Releases $releases): Response
    {
        return Inertia::render('Changelog', $this->site() + ['changes' => $releases->all()]);
    }
}
