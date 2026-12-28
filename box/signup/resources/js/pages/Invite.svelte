<script>
    import { onMount } from 'svelte';
    import Layout from '../components/Layout.svelte';
    import { deviceOf, downloadFor } from '../device.js';

    let { domain, releases, rulesUrl, invite = null, gone = false, downloads = {} } = $props();

    let device = $state(null);
    let copied = $state(false);
    onMount(() => (device = deviceOf()));

    // Signing up here with the link's own code, or not at all.
    const signsUp = $derived(invite && invite.signupCode && invite.registration === 'token');
    const open = $derived(invite && invite.registration === 'open');
    const initial = $derived((invite?.name || '?').trim().charAt(0).toUpperCase());

    async function copy() {
        try {
            await navigator.clipboard.writeText(invite.link);
            copied = true;
            setTimeout(() => (copied = false), 2000);
        } catch {}
    }
</script>

<svelte:head>
    <title>{invite ? `Join ${invite.name} on Miscord` : `An invite to ${domain}`}</title>
    {#if invite}
        <meta property="og:title" content={`Join ${invite.name} on Miscord`}>
        <meta property="og:description" content={`${invite.inviter} invited you. ${invite.members} member${invite.members === 1 ? '' : 's'}.`}>
    {/if}
</svelte:head>

<Layout {domain} {rulesUrl}>
    <div class="outer">
        <div class="col">
            {#if invite}
                <div class="server">
                    {#if invite.icon}
                        <img class="icon cut" src={invite.icon} alt="" width="88" height="88">
                    {:else}
                        <div class="icon cut letter" aria-hidden="true">{initial}</div>
                    {/if}
                    <p class="muted">{invite.inviter} invited you to join</p>
                    <h1>{invite.name}</h1>
                    {#if invite.topic}<p class="topic muted">{invite.topic}</p>{/if}
                    <p class="members"><span class="dot"></span>{invite.members} member{invite.members === 1 ? '' : 's'}</p>
                </div>

                <ol class="steps">
                    {#if signsUp}
                        <li class="panel cut">
                            <span class="n">1</span>
                            <div class="body">
                                <div><div class="title">Make your account</div><div class="muted">This invite comes with a place on <strong>{domain}</strong>, and its code is filled in for you.</div></div>
                                <a class="btn primary" href={`/signup?code=${encodeURIComponent(invite.signupCode)}&invite=${encodeURIComponent(invite.code)}`}>Make your account</a>
                            </div>
                        </li>
                    {/if}
                    <li class="panel cut">
                        <span class="n">{signsUp ? 2 : 1}</span>
                        <div class="body">
                            <div><div class="title">Get Miscord</div><div class="muted">{device ? `This one is for ${device}.` : 'For Linux, Windows, Android and iPhone.'} Free, with no ads.{signsUp ? ` Then pick ${domain} and sign in.` : ''}</div></div>
                            <a class="btn {signsUp ? '' : 'primary'}" href={downloadFor(device, downloads, releases)}>
                                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 4v11M7 10l5 5 5-5M5 20h14" /></svg>
                                {device ? `Download for ${device}` : 'Download Miscord'}
                            </a>
                        </div>
                    </li>
                    {#if !signsUp}
                        <li class="panel cut">
                            <span class="n">2</span>
                            <div class="body">
                                {#if open}
                                    <div><div class="title">Make your account</div><div class="muted">Paste the link into Miscord's sign-in screen: it makes your account on <strong>{domain}</strong> and takes you to {invite.name}.</div></div>
                                {:else}
                                    <div><div class="title">Get an account</div><div class="muted">Ask {invite.inviter} or the server's admin for an account on <strong>{domain}</strong>, or use one you have on any Matrix server.</div></div>
                                {/if}
                            </div>
                        </li>
                    {/if}
                    <li class="panel cut">
                        <span class="n">3</span>
                        <div class="body">
                            <div><div class="title">Join {invite.name}</div><div class="muted">Signed in, paste this link into <strong>+</strong> → <strong>Join a server</strong>. Already on Miscord, here or on another server? Do that now.</div></div>
                            <div class="link">
                                <code>{invite.link}</code>
                                <button class="btn" type="button" onclick={copy}>
                                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="8" y="8" width="13" height="13" rx="2" /><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3" /></svg>
                                    <span aria-live="polite">{copied ? 'Copied' : 'Copy link'}</span>
                                </button>
                            </div>
                        </div>
                    </li>
                </ol>
            {:else}
                <div class="server">
                    <h1>{gone ? 'This invite has run out' : 'This invite can’t be looked up just now'}</h1>
                    <p class="muted">
                        {gone
                            ? 'It may have been used up, expired or taken back. Ask whoever sent it for a new one.'
                            : 'The server didn’t answer. Try again in a minute.'}
                    </p>
                    <a class="btn" href="/">What's Miscord?</a>
                </div>
            {/if}
        </div>
    </div>
</Layout>

<style>
    .outer { flex: 1; display: flex; justify-content: center; padding: 56px 16px 64px; }
    @media (max-width: 480px) { .outer { padding: 32px 16px 40px; } }
    .col { width: 100%; max-width: 560px; display: flex; flex-direction: column; gap: 28px; }
    .server { display: flex; flex-direction: column; align-items: center; text-align: center; gap: 8px; }
    .server p { margin: 0; }
    .icon { --cut: 18px; width: 88px; height: 88px; object-fit: cover; margin-bottom: 8px; }
    .letter { background: var(--accent); color: var(--on-accent); display: flex; align-items: center; justify-content: center; font-size: 38px; font-weight: 800; }
    h1 { margin: 0; font-size: clamp(30px, 6vw, 40px); font-weight: 800; letter-spacing: -0.03em; line-height: 1.1; overflow-wrap: anywhere; }
    .topic { max-width: 46ch; overflow-wrap: anywhere; }
    .members { display: inline-flex; align-items: center; gap: 8px; color: var(--muted); font-size: 14px; }
    .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--online); }
    .server .btn { margin-top: 12px; }
    .steps { margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 14px; }
    .steps li { --cut: 16px; display: flex; gap: 16px; padding: 20px; }
    .n { flex: 0 0 32px; height: 32px; background: var(--accent); color: var(--on-accent); font-weight: 700; display: flex; align-items: center; justify-content: center; }
    .body { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 12px; align-items: flex-start; }
    .title { font-weight: 700; font-size: 17px; }
    strong { color: var(--text); font-weight: 600; }
    .link { width: 100%; display: flex; flex-wrap: wrap; gap: 10px; align-items: center; }
    .link code { flex: 1 1 100%; min-width: 0; padding: 10px 12px; background: var(--rail); border: 1px solid var(--border); font-size: 14px; overflow-wrap: anywhere; }
</style>
