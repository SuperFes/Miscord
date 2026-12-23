<script>
    let { domain, rulesUrl = "", nav = null, children } = $props();
</script>

<div class="page">
    <header>
        <div class="wrap bar">
            <a class="brand" href="/">
                <img src="/icon.png" alt="" width="36" height="36">
                <span>Miscord</span>
            </a>
            {#if nav}{@render nav()}{/if}
        </div>
    </header>
    <main>
        {@render children()}
    </main>
    <footer>
        <div class="wrap foot">
            <span>{domain} runs on Miscord's server in a box. No ads, no analytics, no tracking.</span>
            <a href="/changelog">What's new</a>
            {#if rulesUrl}<a href={rulesUrl}>Rules</a>{/if}
            <a href="https://github.com/SuperFes/Miscord">Source code</a>
        </div>
    </footer>
</div>

<style>
    .page { min-height: 100vh; min-height: 100dvh; display: flex; flex-direction: column; }
    main { flex: 1; display: flex; flex-direction: column; }
    header { border-bottom: 1px solid var(--border); }
    .bar { display: flex; align-items: center; gap: 16px; flex-wrap: wrap; padding-block: 14px; }
    .brand { display: flex; align-items: center; gap: 10px; margin-right: auto; text-decoration: none; color: var(--text); min-height: 44px; }
    .brand span { font-weight: 800; font-size: 20px; letter-spacing: -0.02em; }
    footer { border-top: 1px solid var(--border); }
    .foot { display: flex; flex-wrap: wrap; gap: 12px 24px; align-items: center; padding-block: 24px; color: var(--muted); font-size: 14px; }
    .foot span { margin-right: auto; }
    .foot a { color: var(--muted); }
</style>
