# anim_bench

What Miscord's animations cost, measured: each one shown alone in a real
window for a few seconds, with the process's CPU per thread (UI, raster,
the rest), the GPU's busy time and Flutter's own frame timings.

    ./run.sh            # every scenario; the table goes to bench.md too
    ./run.sh nameplate  # only those whose name contains "nameplate"

Run it in profile mode (run.sh does), on Linux. CPU is a share of one core.
It's a separate app (`app.miscord.anim_bench`) that only draws the app's
widgets: nothing is signed in and no Miscord data is touched.

Each scenario plays its animation over and over, more often than the app
does (decorations and nameplates play there only on hover or arrival), so
read it as the cost while something moves.
