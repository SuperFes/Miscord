<script>
    import { onMount } from 'svelte';
    import { useForm } from '@inertiajs/svelte';
    import Layout from '../components/Layout.svelte';
    import { post } from '../http.js';

    let { domain, rulesUrl, code = '', invite = null, started, strength: needed } = $props();

    const form = useForm({
        code,
        invite,
        username: '',
        password: '',
        agree: false,
        altcha: '',
        started,
        website: '',
    });

    // The invite code, checked as it's typed.
    let codeState = $state(null); // null, 'checking', {valid, left, expires_at}
    // The username: free or not.
    let nameState = $state(null); // null, 'checking', 'free', 'taken', 'shape'
    // The password's strength, 0 to 4, once zxcvbn has loaded.
    let score = $state(null);
    let zxcvbn = null;

    function debounce(fn, ms) {
        let t;
        return (...args) => { clearTimeout(t); t = setTimeout(() => fn(...args), ms); };
    }

    const checkCode = debounce(async (value) => {
        if (!value.trim()) { codeState = null; return; }
        codeState = 'checking';
        try {
            const r = await post('/signup/code', { code: value.trim() });
            if (form.code === value) codeState = r;
        } catch { codeState = null; }
    }, 400);

    const checkName = debounce(async (value) => {
        if (!value) { nameState = null; return; }
        if (!/^[a-z0-9._=-]{2,32}$/.test(value)) { nameState = 'shape'; return; }
        nameState = 'checking';
        try {
            const r = await post('/signup/username', { username: value });
            if (form.username === value) nameState = r.available ? 'free' : 'taken';
        } catch { nameState = null; }
    }, 400);

    function typedCode(e) {
        form.code = e.target.value;
        checkCode(form.code);
    }

    function typedName(e) {
        // What a Matrix username can hold: lower case, and no spaces.
        const value = e.target.value.toLowerCase().replace(/\s+/g, '');
        e.target.value = value;
        form.username = value;
        checkName(value);
    }

    async function typedPassword(e) {
        form.password = e.target.value;
        if (!zxcvbn) return;
        score = form.password ? zxcvbn(form.password, [form.username, domain, 'miscord']).score : null;
    }

    const words = ['Very weak', 'Weak', 'Could be better', 'Strong', 'Very strong'];

    function when(iso) {
        return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
    }

    let widget = $state();

    onMount(async () => {
        if (code) checkCode(code);

        // The proof-of-work check, its worker from this site.
        await import('altcha/external');
        await import('altcha/altcha.css');
        const { default: Pbkdf2Worker } = await import('altcha/workers/pbkdf2?worker');
        for (const name of ['PBKDF2/SHA-256', 'PBKDF2/SHA-384', 'PBKDF2/SHA-512']) {
            globalThis.$altcha.algorithms.set(name, () => new Pbkdf2Worker());
        }
        widget?.addEventListener('statechange', (e) => {
            form.altcha = e.detail?.state === 'verified' ? (e.detail.payload ?? '') : '';
        });

        // Password strength, as the server will judge it.
        const [{ zxcvbn: score_, zxcvbnOptions }, common] = await Promise.all([
            import('@zxcvbn-ts/core'),
            import('@zxcvbn-ts/language-common'),
        ]);
        zxcvbnOptions.setOptions({ dictionary: common.dictionary, graphs: common.adjacencyGraphs });
        zxcvbn = score_;
        if (form.password) typedPassword({ target: { value: form.password } });
    });

    function submit(e) {
        e.preventDefault();
        form.post('/signup', {
            preserveScroll: true,
            onError: () => {
                // A used check can't be sent again.
                widget?.reset?.();
                form.altcha = '';
            },
        });
    }
</script>

<svelte:head><title>Sign up · Miscord on {domain}</title></svelte:head>

<Layout {domain} {rulesUrl}>
    <div class="outer">
        <form class="panel card cut" onsubmit={submit} novalidate>
            <div class="head">
                <h1>Make your account</h1>
                <p class="muted">You'll sign in with it in the Miscord app, or any Matrix app.</p>
            </div>

            {#if form.errors.form}
                <div class="alert" role="alert">{form.errors.form}</div>
            {/if}

            <div class="field">
                <label class="label" for="code">Invite code</label>
                <input id="code" class="input mono" value={form.code} oninput={typedCode} autocomplete="off" spellcheck="false" aria-invalid={!!form.errors.code || codeState?.valid === false} aria-describedby="code-note">
                <div id="code-note" class="note" aria-live="polite">
                    {#if form.errors.code}
                        <span class="bad">{form.errors.code}</span>
                    {:else if codeState === 'checking'}
                        <span class="muted">Checking…</span>
                    {:else if codeState?.valid}
                        <span class="ok">
                            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m5 12 5 5 9-10" /></svg>
                            Good{codeState.left === null ? '' : codeState.left === 1 ? ' for one account' : ` for ${codeState.left} accounts`}{codeState.expires_at ? `, until ${when(codeState.expires_at)}` : ''}
                        </span>
                    {:else if codeState?.valid === false}
                        <span class="bad">That code isn't valid: it may be used up or out of date.</span>
                    {:else}
                        <span class="muted">From whoever invited you.</span>
                    {/if}
                </div>
            </div>

            <div class="field">
                <label class="label" for="username">Username</label>
                <div class="input at" class:invalid={!!form.errors.username || nameState === 'taken' || nameState === 'shape'}>
                    <span aria-hidden="true">@</span>
                    <input id="username" value={form.username} oninput={typedName} autocomplete="username" autocapitalize="none" spellcheck="false" maxlength="32" aria-describedby="name-note">
                </div>
                <div id="name-note" class="note" aria-live="polite">
                    {#if form.errors.username}
                        <span class="bad">{form.errors.username}</span>
                    {:else if nameState === 'taken'}
                        <span class="bad">Someone already has that one.</span>
                    {:else if nameState === 'shape'}
                        <span class="bad">Use 2 to 32 lower-case letters, digits, dots, dashes or underscores.</span>
                    {:else}
                        <span class="muted">People will find you as <strong>@{form.username || 'you'}:{domain}</strong>{nameState === 'free' ? ', and it\'s free' : ''}. It can't be changed later; your display name can.</span>
                    {/if}
                </div>
            </div>

            <div class="field">
                <label class="label" for="password">Password</label>
                <input id="password" class="input" type="password" value={form.password} oninput={typedPassword} autocomplete="new-password" maxlength="256" aria-invalid={!!form.errors.password} aria-describedby="pw-note">
                {#if score !== null}
                    <div class="meter" aria-hidden="true">
                        {#each [0, 1, 2, 3] as i}<span class:lit={i < Math.max(1, score)} class:good={score >= needed}></span>{/each}
                    </div>
                {/if}
                <div id="pw-note" class="note" aria-live="polite">
                    {#if form.errors.password}
                        <span class="bad">{form.errors.password}</span>
                    {:else if score !== null}
                        <span class={score >= needed ? 'ok' : 'muted'}>{words[score]}.{score < needed ? ' A few unrelated words strung together work well.' : ''}</span>
                    {:else}
                        <span class="muted">At least 8 characters. A few unrelated words strung together work well.</span>
                    {/if}
                </div>
            </div>

            <!-- Left empty by people, who never see it. -->
            <div class="trap" aria-hidden="true">
                <label for="website">Website</label>
                <input id="website" tabindex="-1" autocomplete="off" bind:value={form.website}>
            </div>

            <div class="field">
                <altcha-widget bind:this={widget} challenge="/signup/challenge" name="altcha-field" type="checkbox"></altcha-widget>
                <div class="note">
                    {#if form.errors.altcha}
                        <span class="bad">{form.errors.altcha}</span>
                    {:else}
                        <span class="muted">Your browser does a moment's maths to show it's not a bot. No tracking, no puzzles.</span>
                    {/if}
                </div>
            </div>

            <div class="field">
                <label class="agree">
                    <input type="checkbox" bind:checked={form.agree}>
                    <span>{#if rulesUrl}I've read the <a href={rulesUrl} target="_blank" rel="noopener">server rules</a> and I'm{:else}I'm{/if} 13 or older.</span>
                </label>
                {#if form.errors.agree}<div class="note"><span class="bad">{form.errors.agree}</span></div>{/if}
            </div>

            <button class="btn primary big" type="submit" disabled={form.processing}>
                {form.processing ? 'Making your account…' : 'Make my account'}
            </button>

            <p class="muted foot">Already have one? Sign in from the app.</p>
        </form>
    </div>
</Layout>

<style>
    .outer { flex: 1; display: flex; justify-content: center; align-items: flex-start; padding: 56px 16px 64px; }
    @media (max-width: 480px) { .outer { padding: 24px 12px 40px; } }
    .card { --cut: 22px; width: 100%; max-width: 460px; padding: clamp(22px, 6vw, 40px); display: flex; flex-direction: column; gap: 20px; }
    .head { display: flex; flex-direction: column; gap: 6px; }
    h1 { margin: 0; font-size: 28px; font-weight: 800; letter-spacing: -0.02em; }
    .head p { margin: 0; }
    .field { display: flex; flex-direction: column; gap: 8px; }
    .note { font-size: 14px; }
    .note span { display: inline-flex; align-items: center; gap: 6px; }
    .note strong { color: var(--text); font-weight: 600; overflow-wrap: anywhere; }
    .mono { font-family: ui-monospace, 'SF Mono', Menlo, monospace; letter-spacing: 0.04em; }
    .at { display: flex; align-items: center; padding: 0 0 0 14px; }
    .at span { color: var(--muted); }
    .at input { flex: 1; min-width: 0; min-height: 46px; font: inherit; color: var(--text); background: transparent; border: 0; padding: 12px 14px 12px 2px; outline: none; }
    .at:focus-within { border-color: var(--accent); }
    .at.invalid { border-color: var(--danger); }
    .meter { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 4px; }
    .meter span { height: 4px; background: var(--border); }
    .meter span.lit { background: var(--warning); }
    .meter span.lit.good { background: var(--online); }
    .trap { position: absolute; left: -10000px; width: 1px; height: 1px; overflow: hidden; }
    .agree { display: flex; gap: 12px; align-items: flex-start; color: var(--muted); font-size: 14px; cursor: pointer; }
    .agree input { width: 20px; height: 20px; margin: 1px 0 0; accent-color: var(--accent); flex: 0 0 auto; }
    .alert { padding: 12px 14px; background: rgba(242, 66, 75, 0.12); border: 1px solid rgba(242, 66, 75, 0.4); color: #FFB3B7; }
    .foot { margin: 0; text-align: center; font-size: 14px; }
</style>
