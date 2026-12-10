<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="color-scheme" content="dark">
    <meta name="theme-color" content="#0E0F13">
    <meta name="robots" content="noai, noimageai">
    <link rel="icon" href="/icon.png" type="image/png">
    <title>Miscord on {{ config('miscord.domain') }}</title>
    @vite('resources/js/app.js')
    @inertiaHead
</head>
<body>
    @inertia
</body>
</html>
