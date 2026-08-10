import React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame } from "remotion";
import { loadFont } from "@remotion/google-fonts/Inter";
import { Reveal } from "../beat1/Reveal";
import {
  BEAT_DURATION,
  FADE_FRAMES,
  HARRISON_AGE,
  HARRISON_TEXT_FROM,
  HARRISON_TEXT_OUT,
  RICHARD_AGE,
  RICHARD_TEXT_FROM,
  SCHOOL,
  TEXT_LEFT,
  TEXT_TOP,
  TEXT_WIDTH,
} from "../beat1/constants";

const { fontFamily } = loadFont("normal", {
  weights: ["400", "500", "700"],
  subsets: ["latin"],
});

/**
 * Adds the founders' ages and school to the intro of the finished export.
 *
 * The names and bio lines are already burned into submission-base.mp4, so this
 * cannot re-typeset them — it can only draw alongside them. Rather than guess
 * at coordinates, it rebuilds the original text column exactly (same origin,
 * same type, same reveal cues) and renders every line that is already on the
 * plate in `transparent`. Those invisible lines still take up their real space,
 * so the age lands hard against the end of the name and the school lands on the
 * next line of the bio, both to the pixel, without measuring anything.
 *
 * Checked against the export: the names occupy x=1134..1497 (Harrison) and
 * x=1134..1454 (Richard), and appear on frames 8 and 64 — which is what this
 * geometry and these cues reproduce.
 */
const NAME: React.CSSProperties = {
  fontSize: 94,
  fontWeight: 700,
  letterSpacing: -3,
  lineHeight: 1,
  display: "flex",
  alignItems: "baseline",
  gap: 20,
};

/** Occupies the space of text that is already in the frame, without redrawing it. */
const Ghost: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <span style={{ color: "transparent" }}>{children}</span>
);

/** The dot that splits each annotation off from what precedes it. */
const Dot: React.FC = () => (
  <span style={{ opacity: 0.55, margin: "0 13px" }}>·</span>
);

/**
 * Age and school, on the name line rather than under it.
 *
 * The school has to go here because of Richard: his block runs straight from
 * the name into "WE BUILT / Scam Triage", leaving 46px of clear space — not
 * enough for a bio line. Harrison has room underneath, but putting his school
 * there and Richard's up here would move the same fact between two places in
 * panels that cross-fade on the same spot, which reads as a mistake. So both
 * carry it in the same place.
 *
 * The school is set smaller than the age so the line descends in steps —
 * name, age, school — instead of reading as one run of equal annotations.
 */
const Annotation: React.FC<{ years: number; school: string }> = ({
  years,
  school,
}) => (
  <span
    style={{
      fontWeight: 500,
      letterSpacing: -0.6,
      color: "rgba(255,255,255,0.5)",
      whiteSpace: "nowrap",
    }}
  >
    <span style={{ fontSize: 44 }}>
      <Dot />
      {years}
    </span>
    <span style={{ fontSize: 30, color: "rgba(255,255,255,0.42)" }}>
      <Dot />
      {school}
    </span>
  </span>
);

const Block: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div
    style={{
      position: "absolute",
      left: TEXT_LEFT,
      top: TEXT_TOP + 62,
      width: TEXT_WIDTH,
    }}
  >
    {children}
  </div>
);

export const IntroOverlay: React.FC = () => {
  const frame = useCurrentFrame();

  // The beat under this one dips in and out as a whole, on top of each line's
  // own reveal. Without matching it, the ages would sit at full strength over
  // names that are already fading.
  const fade = interpolate(
    frame,
    [0, FADE_FRAMES, BEAT_DURATION - FADE_FRAMES * 2, BEAT_DURATION - 1],
    [0, 1, 1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
  );

  return (
    <AbsoluteFill style={{ fontFamily, opacity: fade }}>
      <Block>
        <Reveal from={HARRISON_TEXT_FROM} until={HARRISON_TEXT_OUT}>
          <div style={NAME}>
            <Ghost>Harrison</Ghost>
            <Annotation years={HARRISON_AGE} school={SCHOOL} />
          </div>
        </Reveal>
      </Block>

      <Block>
        <Reveal from={RICHARD_TEXT_FROM}>
          <div style={NAME}>
            <Ghost>Richard</Ghost>
            <Annotation years={RICHARD_AGE} school={SCHOOL} />
          </div>
        </Reveal>
      </Block>
    </AbsoluteFill>
  );
};
