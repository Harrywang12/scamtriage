import React from "react";
import { Video } from "@remotion/media";
import {
  AbsoluteFill,
  interpolate,
  Sequence,
  staticFile,
  useCurrentFrame,
} from "remotion";
import { BACKDROP, BEAT_DURATION } from "../beat1/constants";
import { Subtitles } from "../captions/Subtitles";
import { FeatureCard } from "./FeatureCard";
import { IntroOverlay } from "./IntroOverlay";
import {
  BASE_FADE,
  BASE_FRAMES,
  BASE_VIDEO,
  FEATURES_FADE,
  FEATURES_FRAMES,
} from "./constants";

/**
 * The submitted export, edited in place.
 *
 * The cut itself is not reassembled here — public/submission-base.mp4 is the
 * finished video and is played straight through, untouched. Everything this
 * composition adds sits on top of it or after it, so nothing about the existing
 * edit, its pacing or its audio can drift.
 */
const Base: React.FC = () => {
  const frame = useCurrentFrame();

  // The export ends on a bright room shot with no fade of its own, and the
  // feature card that follows is near-black. This dips the last beat out so
  // that join is not a hard cut. The last word lands on frame 3512, so the
  // fade starts after the speech, not over it.
  const opacity = interpolate(
    frame,
    [BASE_FRAMES - BASE_FADE, BASE_FRAMES - 1],
    [1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
  );

  return (
    <AbsoluteFill style={{ opacity }}>
      <Video
        src={staticFile(BASE_VIDEO)}
        objectFit="cover"
        style={{
          position: "absolute",
          inset: 0,
          width: "100%",
          height: "100%",
        }}
      />
    </AbsoluteFill>
  );
};

export const SubmissionCut: React.FC = () => {
  return (
    <AbsoluteFill style={{ backgroundColor: BACKDROP }}>
      <Sequence durationInFrames={BASE_FRAMES}>
        <Base />
      </Sequence>

      {/* Ages and school, drawn against the intro already in the export. */}
      <Sequence durationInFrames={BEAT_DURATION}>
        <IntroOverlay />
      </Sequence>

      <Sequence durationInFrames={BASE_FRAMES}>
        <Subtitles transcript="submission" />
      </Sequence>

      <Sequence from={BASE_FRAMES} durationInFrames={FEATURES_FRAMES}>
        <FeatureCardSegment />
      </Sequence>
    </AbsoluteFill>
  );
};

/** Kept separate so the fade reads next to the card it applies to. */
const FeatureCardSegment: React.FC = () => {
  const frame = useCurrentFrame();
  const opacity = interpolate(
    frame,
    [0, FEATURES_FADE, FEATURES_FRAMES - FEATURES_FADE, FEATURES_FRAMES - 1],
    [0, 1, 1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
  );

  return (
    <AbsoluteFill style={{ opacity }}>
      <FeatureCard />
    </AbsoluteFill>
  );
};
