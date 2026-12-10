<script>
    import { onMount } from 'svelte';

    let { releases } = $props();

    // The one for this device, from what the browser says it is.
    let yours = $state(null);
    onMount(() => {
        const ua = navigator.userAgent;
        if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) yours = 'iPhone and iPad';
        else if (/Android/.test(ua)) yours = 'Android';
        else if (/Windows/.test(ua)) yours = 'Windows';
        else if (/Linux|X11/.test(ua)) yours = 'Linux';
    });

    const platforms = [
        { name: 'Linux', note: 'AppImage, updates itself', icon: 'M3 4h18v12H3zM8 20h8M12 16v4' },
        { name: 'Windows', note: 'Zip, unpack and run', icon: 'M3 5.5 10.5 4.5v7H3zM13 4.2 21 3v8.5h-8zM3 13h7.5v7L3 19zM13 13h8v8l-8-1.2z' },
        { name: 'Android', note: 'APK, or through Obtainium', icon: 'M8.5 2h7A2.5 2.5 0 0 1 18 4.5v15a2.5 2.5 0 0 1-2.5 2.5h-7A2.5 2.5 0 0 1 6 19.5v-15A2.5 2.5 0 0 1 8.5 2zM11 18h2' },
        { name: 'iPhone and iPad', note: 'Sideload with AltStore', icon: 'M8 2h8a3 3 0 0 1 3 3v14a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3V5a3 3 0 0 1 3-3zM10 5h4' },
    ];
</script>

<div class="grid">
    {#each platforms as p}
        <a class="tile cut" class:yours={yours === p.name} href={releases}>
            <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d={p.icon} /></svg>
            <span><span class="name">{p.name}{#if yours === p.name}<span class="mine">This device</span>{/if}</span><span class="note">{p.note}</span></span>
        </a>
    {/each}
</div>

<style>
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; }
    .tile { text-decoration: none; color: var(--text); background: var(--chat); border: 1px solid var(--border); padding: 16px 18px; min-height: 44px; display: flex; align-items: center; gap: 14px; transition: background-color 120ms ease; }
    .tile:hover { background: var(--panel); color: var(--text); }
    .tile.yours { border-color: var(--accent); }
    .name { display: flex; align-items: center; gap: 8px; font-weight: 600; }
    .mine { font-size: 11px; font-weight: 700; letter-spacing: 0.04em; text-transform: uppercase; color: var(--on-accent); background: var(--accent); padding: 2px 6px; }
    .note { display: block; color: var(--muted); font-size: 14px; }
</style>
