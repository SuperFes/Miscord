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
    <meta name="description" content="Servers, channels, voice and video, built on Matrix. Make your account on {{ config('miscord.domain') }} with an invite.">
    <meta property="og:type" content="website">
    <meta property="og:site_name" content="Miscord">
    <meta property="og:title" content="Miscord on {{ config('miscord.domain') }}">
    <meta property="og:description" content="Servers, channels, voice and video, built on Matrix. Got an invite? Make your account.">
    <meta property="og:url" content="{{ url('/') }}">
    <meta property="og:image" content="{{ url('/og.jpg') }}">
    <meta property="og:image:width" content="1200">
    <meta property="og:image:height" content="630">
    <meta name="twitter:card" content="summary_large_image">
    @vite('resources/js/app.js')
    @inertiaHead
</head>
<body>
    @inertia
</body>
</html>
