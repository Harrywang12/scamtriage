import React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { loadFont } from "@remotion/google-fonts/Inter";
import { Stage } from "./Stage";
import { TextColumn } from "./TextColumn";
import { BACKDROP, BEAT_DURATION, FADE_FRAMES } from "./constants";

const { fontFamily } = loadFont("normal", {
  weights: ["400", "500", "600", "700", "800"],
  subsets: ["latin"],
});

/**
 * Beat 1 — the two founders introduce themselves.
 *
 *   HARRISON: "I'm Harrison, a high school student in Oakville, Ontario."
 *   RICHARD:  "I'm Richard. We built [NAME], a scam detector that runs
 *              entirely on your own computer."
 *
 * Both takes are framed in one shared 4:3 card, and Richard's panel pushes in
 * at frame 56 so the handover lands on Harrison's last word. The name block on
 * the right swaps with it, and Richard's half builds out the product name and
 * its claims in step with the sentence he is saying.
 */
export const Beat1: React.FC = () => {
  const frame = useCurrentFrame();

  // Harrison's first word lands on frame 0, so the fade in is short enough to
  // read as a cut-in rather than a dip.
  const fade = interpolate(
    frame,
    [0, FADE_FRAMES, BEAT_DURATION - FADE_FRAMES * 2, BEAT_DURATION - 1],
    [0, 1, 1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
  );

  return (
    // The plate the mattes were rendered against, so the panel edges vanish.
    <AbsoluteFill style={{ backgroundColor: BACKDROP, fontFamily }}>
      {/* Deliberately flat. Any gradient behind the stage lights the plate but
          not the panel drawn on top of it, which draws a box around a subject
          whose whole point is that there is no box. */}
      <AbsoluteFill style={{ opacity: fade }}>
        <Stage />
        <TextColumn />
      </AbsoluteFill>
    </AbsoluteFill>
  );
};
