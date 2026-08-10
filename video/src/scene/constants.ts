export const FPS = 30;

/**
 * beat2.mov is stored 1080x1920 but its pixels are rotated 90deg — it is really
 * a 1920x1080 landscape take. scripts/upright-beat2.sh bakes the rotation into
 * public/beat2-upright.mp4, then scripts/black_bg_video.py mattes the room out
 * behind Harrison and replaces it with BACKDROP.
 */
export const VIDEO = "beat2-matted.mp4";
export const WIDTH = 1920;
export const HEIGHT = 1080;

/** The upright file is 26.62s at 30fps. */
export const SCENE_DURATION = 798;

/** The 15s mark, where the shot shrinks into the corner. */
export const SHRINK_START = 15 * FPS;
export const SHRINK_DURATION = 26;

/** Picture-in-picture geometry, bottom right. */
export const PIP_MARGIN = 52;
export const PIP_WIDTH = 470;
export const PIP_HEIGHT = Math.round((PIP_WIDTH * HEIGHT) / WIDTH);

export const BLACK = "#000000";

/**
 * Plate behind Harrison — a few levels above the black frame so his black
 * t-shirt still reads. Baked into the video by scripts/black_bg_video.py; keep
 * the two in sync.
 */
export const BACKDROP = "#0a0a0c";
