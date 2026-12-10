#!/bin/sh
# The front page's pictures, from the app's screenshot tests and the
# README's animations, made small: WebP stills, and the GIFs as looping
# videos (a tenth of the size). Run again when the screenshots change.
set -eu
cd "$(dirname "$0")/.."
root=../..
out=public/shots
mkdir -p "$out"
for name in home_desktop home_phone home_phone_dms emoji_panel_phone call_dm_desktop profile_desktop events_desktop link_previews; do
    cwebp -quiet -q 82 -m 6 "$root/app/test/screenshots/goldens/$name.png" -o "$out/$name.webp"
done
for name in themes super-reaction; do
    ffmpeg -loglevel error -y -i "$root/docs/media/$name.gif" -movflags +faststart -pix_fmt yuv420p \
        -vf 'scale=trunc(iw/2)*2:trunc(ih/2)*2' -c:v libx264 -crf 26 -preset slow "$out/$name.mp4"
    ffmpeg -loglevel error -y -i "$root/docs/media/$name.gif" -vframes 1 -q:v 4 "$out/$name.jpg" 2>/dev/null ||
        ffmpeg -loglevel error -y -i "$root/docs/media/$name.gif" -vframes 1 "$out/$name.jpg"
done
# The picture a link to the site shows in chats and on social sites.
magick "$root/app/test/screenshots/goldens/home_desktop.png" -resize 1200x750 -gravity center -crop 1200x630+0+0 +repage -quality 85 public/og.jpg
