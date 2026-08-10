export const FPS = 30;
export const WIDTH = 1920;
export const HEIGHT = 1080;

/** As the app itself titles it, in the Beat 4 screen recordings. */
export const PRODUCT_NAME = "Scam Triage";

/**
 * Sits above each founder's head in the intro panel. Both takes are centred
 * crops, so both labels centre on the same axis as the person under them.
 */
export const HARRISON_ROLE = "Captain · AI developer · UI design";
export const RICHARD_ROLE = "AI and Software developer";

/** Shown beside each name in the intro, and under Harrison's bio lines. */
export const HARRISON_AGE = 17;
export const RICHARD_AGE = 18;
export const SCHOOL = "Appleby College";

/**
 * Written by scripts/prep-beat1.sh from "harrison intro.mov" and
 * "richard intro.mp4": both de-rotated, cropped to a matched 4:3 chest-up
 * frame at 1120x840, loudness-matched, and — for Harrison — cropped clear of
 * the burned-in TikTok watermark. scripts/prep-final.sh then mattes the rooms
 * out behind both of them, the same treatment Beat 2 uses.
 */
export const HARRISON_VIDEO = "beat1-harrison-matted.mp4";
export const RICHARD_VIDEO = "beat1-richard-matted.mp4";

/** Harrison's final frame, so his panel stays filled as it slides away. */
export const HARRISON_STILL = "beat1-harrison-last.png";

/** Harrison's take is 58 frames and he speaks across all of them. */
export const HARRISON_FRAMES = 58;

/**
 * Richard's take is 234 frames. His voice sits between 0.78s and 7.20s, with a
 * breath at 3.5s that splits "I'm Richard. We built X." from "a scam detector
 * that runs entirely on your own computer."
 */
export const RICHARD_FROM = 56;
/** His full take — it has to reach the end of the beat or the card empties. */
export const RICHARD_FRAMES = 234;
/** Absolute frame where Richard's first word lands. */
export const RICHARD_VOICE = RICHARD_FROM + 23;
/** Absolute frame where his second sentence starts. */
export const RICHARD_SENTENCE_2 = RICHARD_FROM + 117;

/**
 * Handover between the two takes, starting as Harrison's runs out. The two
 * shots are framed almost identically, so a cross-dissolve would superimpose
 * two faces in the same spot and read as a morph. Richard's panel is pushed in
 * from the right instead and Harrison's slides out with it.
 */
export const SWAP_FROM = 56;
export const SWAP_FRAMES = 20;

/** Ends the frame Richard's take does: 56 + 234. */
export const BEAT_DURATION = RICHARD_FROM + RICHARD_FRAMES;
export const FADE_FRAMES = 8;

/** Text column cues, all absolute frames. */
export const KICKER_FROM = 4;
export const HARRISON_TEXT_FROM = 8;
export const HARRISON_TEXT_OUT = 50;
export const RICHARD_TEXT_FROM = 64;
export const PRODUCT_FROM = 112;
export const TAGLINE_FROM = RICHARD_SENTENCE_2;
export const CHIPS_FROM = RICHARD_SENTENCE_2 + 30;

/**
 * Stage geometry — the matted speaker on the left, text column on the right.
 * The panel runs off the bottom of the frame so neither torso ends on a hard
 * line, and it is sized to put both founders' eyeline where Beat 2 puts
 * Harrison's, so the cut between the two beats does not jump.
 *
 * It is wider than the gap to the text column, which is fine: everything past
 * the shoulders is matte, so the panel's right edge falls on black.
 *
 * It sits flush to the left and runs off the bottom, leaving only the top and
 * right edges exposed — see FEATHER in Stage.tsx for why those need help.
 */
export const CARD_LEFT = 0;
export const CARD_TOP = 180;
export const CARD_WIDTH = 1200;
export const CARD_HEIGHT = 900;

export const TEXT_LEFT = 1128;
export const TEXT_WIDTH = 660;
export const TEXT_TOP = 300;

export const BLACK = "#000000";
/** Matches the plate baked behind Harrison in Beat 2. */
export const BACKDROP = "#0a0a0c";
export const ACCENT = "#4ade80";
