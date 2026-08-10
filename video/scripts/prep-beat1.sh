#!/usr/bin/env bash
#
# Prepares the two Beat 1 talking-head clips.
#
#   public/harrison intro.mov  ->  public/beat1-harrison.mp4
#   public/richard intro.mp4   ->  public/beat1-richard.mp4
#
# Both come out as matched 4:3 chest-up shots at 1120x840 / 30fps so the Beat 1
# stage can cross-dissolve between them without the framing jumping.
#
# Harrison's take needs two fixes the others don't:
#   1. It is stored 540x960 but the pixels are rotated 90deg, so it is really a
#      960x540 landscape take. transpose=2 rotates it counter-clockwise upright.
#   2. It carries a burned-in TikTok watermark (@bigwang65). After the rotation
#      the watermark occupies x 435..535, y 429..540 -- the bottom strip -- so
#      cropping to y 0..420 removes it outright. No blur or patch is involved:
#      the watermarked pixels are simply not in the output.
#
set -euo pipefail

cd "$(dirname "$0")/.."

PUBLIC="public"

# 960x540 upright -> 560x420 window (4:3) centred on Harrison's face at x~530,
# stopping 9px above the watermark. Then upscaled with lanczos to match Richard.
ffmpeg -y -v warning -i "$PUBLIC/harrison intro.mov" \
  -vf "transpose=2,crop=560:420:250:0,scale=1120:840:flags=lanczos,format=yuv420p" \
  -af "highpass=f=90,loudnorm=I=-16:TP=-1.5:LRA=11" \
  -c:v libx264 -preset slow -crf 18 -r 30 \
  -c:a aac -b:a 192k -ar 48000 \
  "$PUBLIC/beat1-harrison.mp4"

# 1080x1920 upright -> 1080x810 window (4:3) centred on Richard's face at y~760.
ffmpeg -y -v warning -i "$PUBLIC/richard intro.mp4" \
  -vf "crop=1080:810:0:355,scale=1120:840:flags=lanczos,format=yuv420p" \
  -af "highpass=f=90,loudnorm=I=-16:TP=-1.5:LRA=11" \
  -c:v libx264 -preset slow -crf 18 -r 30 \
  -c:a aac -b:a 192k -ar 48000 \
  "$PUBLIC/beat1-richard.mp4"

# Harrison's clip is only 58 frames long but his card stays on screen through
# the cross-dissolve into Richard. Freezing on a still of his final frame keeps
# the card filled without remounting the video element.
ffmpeg -y -v warning -sseof -0.1 -i "$PUBLIC/beat1-harrison.mp4" \
  -update 1 -frames:v 1 "$PUBLIC/beat1-harrison-last.png"

echo "Beat 1 sources ready:"
ffprobe -v error -show_entries stream=codec_type,width,height,nb_frames \
  -of default=noprint_wrappers=1 "$PUBLIC/beat1-harrison.mp4"
ffprobe -v error -show_entries stream=codec_type,width,height,nb_frames \
  -of default=noprint_wrappers=1 "$PUBLIC/beat1-richard.mp4"
