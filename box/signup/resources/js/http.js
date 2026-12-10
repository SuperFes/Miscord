// A JSON POST with Laravel's CSRF token, from its XSRF-TOKEN cookie.
export async function post(url, body) {
    const token = decodeURIComponent(document.cookie.match(/(?:^|; )XSRF-TOKEN=([^;]*)/)?.[1] ?? '');
    const r = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json', 'X-XSRF-TOKEN': token },
        body: JSON.stringify(body),
        credentials: 'same-origin',
    });
    if (!r.ok) throw new Error(`${r.status}`);
    return r.json();
}
