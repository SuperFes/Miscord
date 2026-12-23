<script>
    import Layout from '../components/Layout.svelte';

    let { domain, releases, rulesUrl, changes = [] } = $props();

    function when(iso) {
        return iso ? new Date(iso).toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' }) : '';
    }
</script>

<svelte:head><title>What's new in Miscord</title></svelte:head>

<Layout {domain} {rulesUrl}>
    {#snippet nav()}
        <nav aria-label="Main" class="nav">
            <a class="link" href="/">Home</a>
            <a class="btn primary" href="/signup">Sign up</a>
        </nav>
    {/snippet}

    <div class="wrap page">
        <h1>What's new</h1>
        <p class="muted lede">Every release of Miscord, newest first. Each comes for Linux, Windows, Android and iPhone.</p>

        {#if changes.length}
            {#each changes as release, i}
                <article class="release" id={`v${release.version}`}>
                    <header>
                        <h2><a href={`#v${release.version}`}>{release.version}</a></h2>
                        {#if i === 0}<span class="tag">Latest</span>{/if}
                        <span class="muted">{when(release.date)}</span>
                        <a class="files" href={release.url}>Downloads</a>
                    </header>
                    <div class="notes">{@html release.notes}</div>
                </article>
            {/each}
        {:else}
            <p class="panel cut empty">The releases can't be fetched just now. They're all on <a href={releases}>GitHub</a>.</p>
        {/if}
    </div>
</Layout>

<style>
    .nav { display: flex; align-items: center; gap: 8px 20px; flex-wrap: wrap; }
    .nav .link { color: var(--muted); text-decoration: none; min-height: 44px; display: inline-flex; align-items: center; }
    .nav .link:hover { color: var(--text); }
    .page { max-width: 760px; padding-block: 48px 64px; }
    h1 { margin: 0 0 8px; font-size: clamp(32px, 6vw, 44px); font-weight: 800; letter-spacing: -0.03em; }
    .lede { margin: 0 0 32px; }
    .release { padding-block: 28px; border-top: 1px solid var(--border); }
    .release header { display: flex; flex-wrap: wrap; align-items: baseline; gap: 6px 14px; margin-bottom: 12px; }
    h2 { margin: 0; font-size: 26px; font-weight: 800; letter-spacing: -0.02em; }
    h2 a { text-decoration: none; }
    .tag { font-size: 11px; font-weight: 700; letter-spacing: 0.04em; text-transform: uppercase; color: var(--on-accent); background: var(--accent); padding: 2px 6px; }
    .files { margin-left: auto; color: var(--muted); font-size: 14px; }
    .notes { color: var(--muted); overflow-wrap: anywhere; }
    .notes :global(h3), .notes :global(h4), .notes :global(h5), .notes :global(h6) { color: var(--text); font-size: 16px; margin: 20px 0 6px; }
    .notes :global(p) { margin: 0 0 12px; }
    .notes :global(ul), .notes :global(ol) { margin: 0 0 12px; padding-left: 22px; }
    .notes :global(li) { margin: 4px 0; }
    .notes :global(strong) { color: var(--text); }
    .notes :global(code) { font-size: 0.9em; background: var(--panel); padding: 1px 5px; }
    .notes :global(a) { color: var(--text); }
    .empty { padding: 20px; }
</style>
