// Which of Miscord's downloads is for this device, from what the browser
// says it is: null when it can't tell (the release page has them all).
export function deviceOf(ua = navigator.userAgent, touch = navigator.maxTouchPoints) {
    if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && touch > 1)) return 'iPhone and iPad';
    if (/Android/.test(ua)) return 'Android';
    if (/Windows/.test(ua)) return 'Windows';
    if (/Linux|X11/.test(ua)) return 'Linux';
    return null;
}

// The file most people on that device want, or the release page.
export function downloadFor(device, downloads, releases) {
    return (device && downloads?.[device]?.[0]?.url) || releases;
}
