import '@fontsource-variable/inter';
import '../css/site.css';
import { createInertiaApp } from '@inertiajs/svelte';

const pages = import.meta.glob('./pages/*.svelte');

createInertiaApp({
    resolve: (name) => pages[`./pages/${name}.svelte`](),
    progress: { color: '#7C5CFF' },
});
