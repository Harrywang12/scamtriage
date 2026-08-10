import { BEAT_DURATION as BEAT1_FRAMES } from "../beat1/constants";
import { SCENE_DURATION as BEAT2_FRAMES } from "../scene/constants";

export { BEAT1_FRAMES, BEAT2_FRAMES };

/**
 * Beats 3 and 6 were cut from the edit, so the running order is
 * 1 -> 2 -> 4 -> 5 -> outro. Every length below is the real frame count of the
 * prepared clip, checked with ffprobe; nothing here is rounded from seconds.
 */
export const BEAT4A_FRAMES = 540; // paste an English CRA text, get a verdict
export const BEAT4B_FRAMES = 354; // same flow in Chinese
export const BEAT4C_FRAMES = 664; // live screen protection catching a message
/** The benchmark recording, uncut. It outruns Richard's voiceover. */
export const BEAT5_FRAMES = 866;
/** Richard's take, uncut, running as picture-in-picture over the top of it. */
export const BEAT5_VOICE_FRAMES = 752;
export const OUTRO_FRAMES = 261;
/**
 * The closing feature card. Roughly the two seconds it was asked for: the fades
 * at either end are shortened to FEATURES_FADE so most of that time is spent
 * fully legible rather than dipping in and out.
 */
export const FEATURES_FRAMES = 72;
export const FEATURES_FADE = 7;

/**
 * The delivered export, played straight through as the base of SubmissionCut.
 *
 * The file holds 3513 frames at 30000/1001fps — 117.2171s — which is 3516 of
 * this project's 30fps frames. `<Video>` maps by time rather than by frame
 * index, so the two frame rates do not need reconciling anywhere else.
 */
export const BASE_VIDEO = "submission-base.mp4";
export const BASE_FRAMES = 3516;
/** Dips the export out before the feature card. Lands after the last word. */
export const BASE_FADE = 8;

export const SUBMISSION_DURATION = BASE_FRAMES + FEATURES_FRAMES;

export const BEAT1_FROM = 0;
export const BEAT2_FROM = BEAT1_FROM + BEAT1_FRAMES;
export const BEAT4A_FROM = BEAT2_FROM + BEAT2_FRAMES;
export const BEAT4B_FROM = BEAT4A_FROM + BEAT4A_FRAMES;
export const BEAT4C_FROM = BEAT4B_FROM + BEAT4B_FRAMES;
export const BEAT5_FROM = BEAT4C_FROM + BEAT4C_FRAMES;
export const OUTRO_FROM = BEAT5_FROM + BEAT5_FRAMES;
export const FEATURES_FROM = OUTRO_FROM + OUTRO_FRAMES;

export const FINAL_DURATION = FEATURES_FROM + FEATURES_FRAMES;

/**
 * Beat 5 is laid out like Beat 2: the demo owns the screen and the speaker sits
 * in the bottom-right corner over it. Same margin, radius and outline as Beat
 * 2's picture-in-picture, but portrait, because Richard's take is.
 *
 * Richard's clip and the corner are both 9:16, so he scales into it without
 * being re-cropped, and he lands at the same on-screen head size Harrison has
 * in Beat 2's corner.
 *
 * The corner clears the terminal's longest line (which ends around x=1450) by
 * a comfortable margin, so no output is ever hidden behind him.
 */
export const PIP_MARGIN = 52;
export const PIP_WIDTH = 324;
export const PIP_HEIGHT = 576;
export const PIP_LEFT = 1920 - PIP_WIDTH - PIP_MARGIN;
export const PIP_TOP = 1080 - PIP_HEIGHT - PIP_MARGIN;

/** A beat of terminal before he appears, and a fade as his take runs out. */
export const PIP_IN = 6;
export const PIP_OUT = 20;

/** Long enough to read as a breath between beats, short enough not to drag. */
export const JUNCTION_FADE = 9;
