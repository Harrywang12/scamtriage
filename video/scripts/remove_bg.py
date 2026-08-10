import sys
import cv2
import numpy as np
import mediapipe as mp
from mediapipe.tasks import python as mp_python
from mediapipe.tasks.python import vision


def main(in_dir, out_dir, frame_count, model_path, feather=5):
    base_options = mp_python.BaseOptions(model_asset_path=model_path)
    options = vision.ImageSegmenterOptions(
        base_options=base_options,
        running_mode=vision.RunningMode.IMAGE,
        output_category_mask=False,
        output_confidence_masks=True,
    )
    with vision.ImageSegmenter.create_from_options(options) as segmenter:
        for i in range(1, frame_count + 1):
            name = f"frame_{i:05d}.png"
            img = cv2.imread(f"{in_dir}/{name}")
            if img is None:
                print(f"missing {name}", file=sys.stderr)
                continue
            rgb = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
            mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb)
            result = segmenter.segment(mp_image)
            mask = result.confidence_masks[0].numpy_view().squeeze()
            mask = cv2.GaussianBlur(mask, (0, 0), feather)
            mask3 = np.dstack([mask, mask, mask])
            black = np.zeros_like(img)
            out = (img.astype(np.float32) * mask3 + black.astype(np.float32) * (1 - mask3))
            out = np.clip(out, 0, 255).astype(np.uint8)
            cv2.imwrite(f"{out_dir}/{name}", out)
    print("done")


if __name__ == "__main__":
    in_dir, out_dir, frame_count, model_path = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
    main(in_dir, out_dir, frame_count, model_path)
