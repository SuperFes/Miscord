<script>
    // A screenshot that opens big when tapped.
    let { src, alt, width, height, eager = false } = $props();
    let dialog = $state();
</script>

<button class="shot" type="button" onclick={() => dialog.showModal()} aria-label="Show bigger: {alt}">
    <img {src} {alt} {width} {height} loading={eager ? 'eager' : 'lazy'} decoding="async">
</button>

<dialog bind:this={dialog} onclick={(e) => e.target === dialog && dialog.close()} aria-label={alt}>
    <img {src} {alt} {width} {height}>
    <button class="close" type="button" onclick={() => dialog.close()} aria-label="Close">
        <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18" /></svg>
    </button>
</dialog>

<style>
    .shot { display: block; width: 100%; padding: 0; border: 0; background: none; cursor: zoom-in; }
    .shot img { display: block; width: 100%; height: auto; }
    dialog { padding: 0; border: 0; background: transparent; max-width: min(96vw, 1440px); max-height: 94vh; overflow: visible; }
    dialog::backdrop { background: rgba(8, 9, 12, 0.88); }
    dialog img { display: block; max-width: 100%; max-height: 94vh; width: auto; height: auto; border: 1px solid var(--border); }
    .close { position: absolute; top: -14px; right: -14px; width: 44px; height: 44px; border: 0; border-radius: 50%; background: var(--panel); color: var(--text); cursor: pointer; display: flex; align-items: center; justify-content: center; }
    @media (max-width: 600px) { .close { top: 8px; right: 8px; } }
</style>
