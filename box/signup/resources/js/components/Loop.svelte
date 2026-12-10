<script>
    import { onMount } from 'svelte';

    // A short looping clip that plays like the GIF it was, or holds still
    // for those who've asked for less motion.
    let { src, poster, label, width, height } = $props();
    let still = $state(false);
    onMount(() => {
        still = matchMedia('(prefers-reduced-motion: reduce)').matches;
    });
</script>

{#if still}
    <video {src} {poster} {width} {height} aria-label={label} controls muted loop playsinline preload="none"></video>
{:else}
    <video {src} {poster} {width} {height} aria-label={label} autoplay muted loop playsinline preload="metadata"></video>
{/if}

<style>
    video { display: block; width: 100%; height: auto; background: var(--chat); }
</style>
