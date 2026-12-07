#!/bin/sh
# Renders the README's animations into docs/media from sample data, as the
# screenshot tests do: the super reaction from frames the app draws, the
# themes from their screenshots. Needs ffmpeg and Python with Pillow.
set -eu
cd "$(dirname "$0")/.."
media=docs/media
frames=$media/frames
goldens=app/test/screenshots/goldens

rm -rf "$frames"
(cd app && MISCORD_README_MEDIA=1 flutter test test/screenshots/screens_test.dart --plain-name readme)

# The chat column around the reaction, 25 frames a second.
ffmpeg -v error -y -framerate 25 -i "$frames/super_%03d.png" \
    -vf "crop=620:380:326:305,split[a][b];[a]palettegen=max_colors=160:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
    -loop 0 "$media/super-reaction.gif"
# A pause before it starts and after it ends.
python3 -I - "$media/super-reaction.gif" <<'PY'
import sys
from PIL import Image, ImageSequence
path = sys.argv[1]
frames = [f.copy() for f in ImageSequence.Iterator(Image.open(path))]
durations = [40] * len(frames)
durations[0], durations[-1] = 600, 1400
frames[0].save(path, save_all=True, append_images=frames[1:], duration=durations, loop=0, optimize=True, disposal=1)
PY

# The desktop in a few of the themes.
themes=$(mktemp -d)
i=0
for t in home_desktop theme_nord theme_catppuccin-latte theme_aurora theme_gruvbox-dark theme_cotton-candy \
    theme_miscord-light theme_fuchsia; do
    cp "$goldens/$t.png" "$themes/$(printf %02d $i).png"
    i=$((i + 1))
done
ffmpeg -v error -y -framerate 0.6 -i "$themes/%02d.png" \
    -vf "scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=200[p];[b][p]paletteuse=dither=sierra2_4a" \
    -loop 0 "$media/themes.gif"
rm -rf "$themes" "$frames"
ls -l "$media"/*.gif
