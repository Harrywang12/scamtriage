#!/bin/sh
# beat2.mov is stored 1080x1920 with its pixels rotated 90deg counter-clockwise
# and no rotation matrix, so players show it sideways. Bake the rotation in.
set -e
cd "$(dirname "$0")/.."
ffmpeg -i public/beat2.mov \
  -vf transpose=1 \
  -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p \
  -c:a aac -b:a 192k \
  -y public/beat2-upright.mp4
