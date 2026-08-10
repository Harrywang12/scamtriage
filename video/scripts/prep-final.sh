#!/usr/bin/env bash
#
# Prepares every source clip the final cut needs, into public/.
#
# Two rules drive this script:
#
#   * No watermarks. Only the two TikTok-sourced clips carry one. The intro is
#     handled by prep-beat1.sh; the outro is handled here, and needs more care
#     because its watermark ALTERNATES between two positions mid-clip — bottom
#     centre (over Harrison's shirt) and top right (over the door). A single
#     crop that excludes both is the only reliable fix.
#
#   * Every filmed clip with a face gets a near-black backdrop, matching the
#     treatment already baked into Beat 2. Screen recordings are left alone.
#
# Beats 3 and 6 are deliberately not built — they were cut from the edit.
#
set -euo pipefail

cd "$(dirname "$0")/.."

PUB="public"
OUT="out"
PY=".venv-bgremove/bin/python"
NORM="highpass=f=90,loudnorm=I=-16:TP=-1.5:LRA=11"
ENC="-c:v libx264 -preset slow -crf 18 -r 30 -pix_fmt yuv420p"

say() { printf '\n=== %s ===\n' "$1"; }

# ---------------------------------------------------------------- beat 4 ----
# Three screen recordings, no faces, so no matting. They were captured at
# 29.97fps and are 13-15 LU quieter than the talking-head takes, which is the
# main thing to fix.
say "beat 4 screen recordings"
i=0
for src in beat4 beat4demofirst beat4demosecond; do
  i=$((i + 1))
  ffmpeg -y -v warning -i "$OUT/$src.mp4" \
    -vf "fps=30" -af "$NORM" \
    $ENC -c:a aac -b:a 192k -ar 48000 \
    "$PUB/beat4-$i.mp4"
done

# ---------------------------------------------------------------- beat 5 ----
# Richard's take is a portrait video pillarboxed into a 1920x1080 frame; crop
# the black bars off before matting so the segmenter only sees real pixels.
say "beat 5 voiceover"
ffmpeg -y -v warning -i "$OUT/beat5voiceover.mp4" \
  -vf "crop=608:1080:656:0,fps=30" -af "$NORM" \
  $ENC -c:a aac -b:a 192k -ar 48000 \
  "$PUB/beat5-richard-raw.mp4"

# The benchmark run in full, as the main display of the beat. Captured at 60fps
# and conformed to 30. Silent by design — the recording carries no audio and
# Richard's voiceover runs over the top of it.
say "beat 5 terminal"
ffmpeg -y -v warning -i "$OUT/beat5demo.mp4" \
  -vf "fps=30" -an \
  $ENC \
  "$PUB/beat5-terminal.mp4"

# ----------------------------------------------------------------- outro ----
# Stored 540x960 with the pixels rotated 90deg, so transpose=2 puts it upright
# at 960x540. The watermark occupies x 435..535 / y 425..540 for the first ~4s
# and x 725..815 / y 5..110 after that, so cropping to the 720x420 window at the
# top left excludes both for the whole clip. Those pixels are not in the output.
say "outro"
ffmpeg -y -v warning -i "$OUT/outro.mov" \
  -vf "transpose=2,crop=720:420:0:0,scale=1440:840:flags=lanczos,fps=30" \
  -af "$NORM" \
  $ENC -c:a aac -b:a 192k -ar 48000 \
  "$PUB/outro-raw.mp4"

# ---------------------------------------------------------------- matting ---
# Everything with a face, through the same segmenter Beat 2 used.
say "matting faces"
$PY scripts/black_bg_video.py "$PUB/beat1-harrison.mp4" "$PUB/beat1-harrison-matted.mp4"
$PY scripts/black_bg_video.py "$PUB/beat1-richard.mp4" "$PUB/beat1-richard-matted.mp4"
$PY scripts/black_bg_video.py "$PUB/beat5-richard-raw.mp4" "$PUB/beat5-richard-matted.mp4"
# The lit desk lamp beside Harrison's shoulder sits right on the segmenter's
# confidence threshold and smears into the plate at the defaults.
$PY scripts/black_bg_video.py "$PUB/outro-raw.mp4" "$PUB/outro-matted.mp4" --lo 0.60 --hi 0.92

# Harrison's Beat 1 take is shorter than his panel is on screen, so the final
# frame is held under it while the panel slides away. Re-taken from the matted
# clip so the backdrop matches.
ffmpeg -y -v warning -sseof -0.1 -i "$PUB/beat1-harrison-matted.mp4" \
  -update 1 -frames:v 1 "$PUB/beat1-harrison-last.png"

say "done"
for f in beat4-1 beat4-2 beat4-3 beat5-richard-matted beat5-terminal outro-matted \
         beat1-harrison-matted beat1-richard-matted; do
  printf '%-26s ' "$f"
  ffprobe -v error -select_streams v:0 -show_entries stream=width,height,nb_frames \
    -of csv=p=0 "$PUB/$f.mp4"
done
