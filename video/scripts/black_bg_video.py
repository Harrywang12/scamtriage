"""Replace the room behind the speaker with a near-black plate.

Pure black loses the speaker's black t-shirt into the background, so the plate
sits a few levels above it — enough for the shoulders to read, still dark enough
to sit inside the black frame. Keep BACKDROP in sync with BACKDROP in
src/scene/constants.ts.

Streams frames through the MediaPipe selfie segmenter and pipes the result
straight into ffmpeg, so no intermediate PNG sequence hits the disk. Audio is
copied from the source file.

    .venv-bgremove/bin/python scripts/black_bg_video.py IN.mp4 OUT.mp4 \
        [--preview N] [--lo F] [--hi F]

--lo/--hi override the matte thresholds for a shot the defaults do not hold up
on. The outro take has a lit desk lamp just off Harrison's shoulder that the
segmenter is not confident about either way; raising --lo drops it.
"""

import subprocess
import sys

import cv2
import mediapipe as mp
import numpy as np
from mediapipe.tasks import python as mp_python
from mediapipe.tasks.python import vision

MODEL = "models/selfie_segmenter.tflite"

# The room is bright and the plate is black, so any background pixel that leaks
# past the matte reads as a light fringe. Pull the edge inward and steepen it
# before feathering, which costs a sliver of hair but kills the halo.
MASK_LO = 0.40
MASK_HI = 0.85
FEATHER = 2.5

# #0a0a0c, as BGR.
BACKDROP = np.array([12, 10, 10], dtype=np.float32)


def main(src, dst, preview=None, lo=MASK_LO, hi=MASK_HI):
    cap = cv2.VideoCapture(src)
    fps = cap.get(cv2.CAP_PROP_FPS)
    width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))

    ffmpeg = subprocess.Popen(
        [
            "ffmpeg", "-v", "error", "-y",
            "-f", "rawvideo", "-pix_fmt", "bgr24",
            "-s", f"{width}x{height}", "-r", str(fps),
            "-i", "-",
            "-i", src,
            "-map", "0:v:0", "-map", "1:a:0?",
            "-c:v", "libx264", "-preset", "medium", "-crf", "16",
            "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "192k",
            "-shortest",
            dst,
        ],
        stdin=subprocess.PIPE,
    )

    options = vision.ImageSegmenterOptions(
        base_options=mp_python.BaseOptions(model_asset_path=MODEL),
        running_mode=vision.RunningMode.VIDEO,
        output_confidence_masks=True,
        output_category_mask=False,
    )

    written = 0
    with vision.ImageSegmenter.create_from_options(options) as segmenter:
        while True:
            ok, frame = cap.read()
            if not ok or (preview and written >= preview):
                break
            rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
            timestamp_ms = int(written * 1000 / fps)
            result = segmenter.segment_for_video(
                mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb), timestamp_ms
            )
            mask = result.confidence_masks[0].numpy_view().squeeze()
            mask = np.clip((mask - lo) / (hi - lo), 0.0, 1.0)
            mask = cv2.GaussianBlur(mask, (0, 0), FEATHER)

            alpha = mask[:, :, None]
            out = frame.astype(np.float32) * alpha + BACKDROP * (1.0 - alpha)
            ffmpeg.stdin.write(np.clip(out, 0, 255).astype(np.uint8).tobytes())

            written += 1
            if written % 100 == 0:
                print(f"{written}/{total}", flush=True)

    cap.release()
    ffmpeg.stdin.close()
    ffmpeg.wait()
    print(f"wrote {written} frames to {dst}")


def take(args, flag, cast):
    if flag not in args:
        return None, args
    i = args.index(flag)
    return cast(args[i + 1]), args[:i] + args[i + 2 :]


if __name__ == "__main__":
    args = sys.argv[1:]
    n, args = take(args, "--preview", int)
    lo, args = take(args, "--lo", float)
    hi, args = take(args, "--hi", float)
    main(args[0], args[1], n, MASK_LO if lo is None else lo,
         MASK_HI if hi is None else hi)
