<script>
    import { onMount } from 'svelte';
    import Layout from '../components/Layout.svelte';

    let { domain, releases, rulesUrl, username } = $props();

    const address = $derived(`@${username}:${domain}`);
    let copied = $state(false);
    // The download for this device, from what the browser says it is.
    let device = $state(null);

    onMount(() => {
        const ua = navigator.userAgent;
        if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) device = 'iPhone and iPad';
        else if (/Android/.test(ua)) device = 'Android';
        else if (/Windows/.test(ua)) device = 'Windows';
        else if (/Linux|X11/.test(ua)) device = 'Linux';
    });

    async function copy() {
        try {
            await navigator.clipboard.writeText(address);
            copied = true;
            setTimeout(() => (copied = false), 2000);
        } catch {}
    }
</script>

<svelte:head><title>You're in · Miscord on {domain}</title></svelte:head>

<Layout {domain} {rulesUrl}>
    <div class="outer">
        <div class="col">
            <div class="top">
                <div class="tick cut" aria-hidden="true">
                    <svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 5 5 9-10" /></svg>
                </div>
                <h1>You're in, {username}.</h1>
                <p class="muted lede">Your account is ready. Two steps and you're chatting.</p>
            </div>

            <div class="panel address">
                <div class="grow">
                    <div class="label">Your address</div>
                    <div class="value">{address}</div>
                </div>
                <button class="btn" type="button" onclick={copy}>
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="8" y="8" width="13" height="13" rx="2" /><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3" /></svg>
                    <span aria-live="polite">{copied ? 'Copied' : 'Copy'}</span>
                </button>
            </div>

            <ol class="steps">
                <li class="panel cut">
                    <span class="n">1</span>
                    <div class="body">
                        <div><div class="title">Get Miscord</div><div class="muted">{device ? 'This one is for your device. ' : ''}Every download is on the release page.</div></div>
                        <a class="btn primary" href={releases}>
                            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 4v11M7 10l5 5 5-5M5 20h14" /></svg>
                            {device ? `Download for ${device}` : 'Download Miscord'}
                        </a>
                        {#if device === 'iPhone and iPad'}
                            <p class="muted small">The iPhone build is installed with AltStore, SideStore or Sideloadly, which sign it with your own Apple ID.</p>
                        {/if}
                    </div>
                </li>
                <li class="panel cut">
                    <span class="n">2</span>
                    <div class="body">
                        <div class="title">Sign in</div>
                        <div class="muted">Open Miscord, type <strong>{domain}</strong> as your server, and sign in as <strong>{username}</strong>.</div>
                    </div>
                </li>
            </ol>

            <p class="muted small">Already use Element, FluffyChat or another Matrix app? Sign in there with the same address and password.</p>
        </div>
    </div>
</Layout>

<style>
    .outer { flex: 1; display: flex; justify-content: center; padding: 56px 16px 64px; }
    @media (max-width: 480px) { .outer { padding: 32px 16px 40px; } }
    .col { width: 100%; max-width: 560px; display: flex; flex-direction: column; gap: 24px; }
    .top { display: flex; flex-direction: column; gap: 10px; }
    .tick { width: 52px; height: 52px; background: var(--online); color: var(--rail); display: flex; align-items: center; justify-content: center; }
    h1 { margin: 0; font-size: clamp(30px, 6vw, 40px); font-weight: 800; letter-spacing: -0.03em; line-height: 1.1; overflow-wrap: anywhere; }
    .lede { margin: 0; font-size: 17px; }
    .address { padding: 18px 20px; display: flex; flex-wrap: wrap; align-items: center; gap: 12px 16px; }
    .grow { flex: 1 1 220px; min-width: 0; }
    .value { font-size: 20px; font-weight: 700; overflow-wrap: anywhere; }
    .steps { margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 14px; }
    .steps li { --cut: 16px; display: flex; gap: 16px; padding: 20px; }
    .n { flex: 0 0 32px; height: 32px; background: var(--accent); color: var(--on-accent); font-weight: 700; display: flex; align-items: center; justify-content: center; }
    .body { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 12px; align-items: flex-start; }
    .title { font-weight: 700; font-size: 17px; }
    strong { color: var(--text); font-weight: 600; }
    .small { margin: 0; font-size: 14px; }
</style>
