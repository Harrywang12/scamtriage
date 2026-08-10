import React from "react";
import { Video } from "@remotion/media";
import {
  AbsoluteFill,
  interpolate,
  Sequence,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import { Beat1 } from "../beat1/Beat1";
import { BACKDROP } from "../beat1/constants";
import { Scene } from "../scene/Scene";
import { MattedClip } from "./MattedClip";
import {
  BEAT1_FRAMES,
  BEAT1_FROM,
  BEAT2_FRAMES,
  BEAT2_FROM,
  BEAT4A_FRAMES,
  BEAT4A_FROM,
  BEAT4B_FRAMES,
  BEAT4B_FROM,
  BEAT4C_FRAMES,
  BEAT4C_FROM,
  BEAT5_FRAMES,
  BEAT5_FROM,
  BEAT5_VOICE_FRAMES,
  JUNCTION_FADE,
  OUTRO_FRAMES,
  OUTRO_FROM,
  PIP_HEIGHT,
  PIP_IN,
  PIP_LEFT,
  PIP_OUT,
  PIP_TOP,
  PIP_WIDTH,
} from "./constants";

/**
 * Dips a segment in and out through the backdrop so every join between beats
 * reads the same way. Beat 1 already carries its own fade, so it opts out.
 */
const Segment: React.FC<{
  durationInFrames: number;
  fade?: number;
  children: React.ReactNode;
}> = ({ durationInFrames, fade = JUNCTION_FADE, children }) => {
  const frame = useCurrentFrame();
  const opacity = interpolate(
    frame,
    [0, fade, durationInFrames - fade, durationInFrames - 1],
    [0, 1, 1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
  );
  return <AbsoluteFill style={{ opacity }}>{children}</AbsoluteFill>;
};

/** A screen recording, played full-frame. */
const ScreenCapture: React.FC<{ src: string }> = ({ src }) => (
  <Video
    src={staticFile(src)}
    objectFit="cover"
    style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }}
  />
);

/**
 * Beat 5, laid out like Beat 2: the benchmark run owns the screen for its full
 * length and Richard voices it over from the bottom-right corner. Neither clip
 * is trimmed — his take simply runs out first, leaving the finished RESULT
 * block on screen to be read.
 *
 * The corner needs its plate and outline. Richard is matted onto near-black and
 * so is the PowerShell window behind him, so without the card he would read as
 * a head floating in the terminal's output.
 */
const Beat5: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const enter = spring({
    frame: frame - PIP_IN,
    fps,
    config: { damping: 200, mass: 0.8 },
    durationInFrames: 20,
  });
  const exit = interpolate(
    frame,
    [BEAT5_VOICE_FRAMES - PIP_OUT, BEAT5_VOICE_FRAMES],
    [1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" },
  );

  return (
    <>
      <ScreenCapture src="beat5-terminal.mp4" />

      <Sequence durationInFrames={BEAT5_VOICE_FRAMES} premountFor={30}>
        <div
          style={{
            position: "absolute",
            left: PIP_LEFT,
            top: PIP_TOP,
            width: PIP_WIDTH,
            height: PIP_HEIGHT,
            borderRadius: 26,
            overflow: "hidden",
            background: BACKDROP,
            outline: "1px solid rgba(255,255,255,0.16)",
            boxShadow: "0 30px 80px rgba(0,0,0,0.9)",
            opacity: enter * exit,
            transform: `scale(${interpolate(enter, [0, 1], [0.9, 1])})`,
            transformOrigin: "bottom right",
          }}
        >
          <Video
            src={staticFile("beat5-richard-matted.mp4")}
            objectFit="cover"
            style={{
              position: "absolute",
              inset: 0,
              width: "100%",
              height: "100%",
            }}
          />
        </div>
      </Sequence>
    </>
  );
};

/**
 * The finished cut: beats 1, 2, 4, 5 and the outro, in order. Beats 3 and 6
 * were dropped from the edit.
 *
 * Beats 1 and 2 are rendered from their own components rather than from the
 * mp4s already sitting in out/, so neither picks up a second generation of
 * compression on the way into this timeline.
 */
export const FinalCut: React.FC = () => {
  return (
    <AbsoluteFill style={{ backgroundColor: BACKDROP }}>
      <Sequence from={BEAT1_FROM} durationInFrames={BEAT1_FRAMES}>
        <Beat1 />
      </Sequence>

      <Sequence
        from={BEAT2_FROM}
        durationInFrames={BEAT2_FRAMES}
        premountFor={30}
      >
        <Segment durationInFrames={BEAT2_FRAMES}>
          <Scene />
        </Segment>
      </Sequence>

      <Sequence
        from={BEAT4A_FROM}
        durationInFrames={BEAT4A_FRAMES}
        premountFor={30}
      >
        <Segment durationInFrames={BEAT4A_FRAMES}>
          <ScreenCapture src="beat4-1.mp4" />
        </Segment>
      </Sequence>

      <Sequence
        from={BEAT4B_FROM}
        durationInFrames={BEAT4B_FRAMES}
        premountFor={30}
      >
        <Segment durationInFrames={BEAT4B_FRAMES}>
          <ScreenCapture src="beat4-2.mp4" />
        </Segment>
      </Sequence>

      <Sequence
        from={BEAT4C_FROM}
        durationInFrames={BEAT4C_FRAMES}
        premountFor={30}
      >
        <Segment durationInFrames={BEAT4C_FRAMES}>
          <ScreenCapture src="beat4-3.mp4" />
        </Segment>
      </Sequence>

      <Sequence
        from={BEAT5_FROM}
        durationInFrames={BEAT5_FRAMES}
        premountFor={30}
      >
        <Segment durationInFrames={BEAT5_FRAMES}>
          <Beat5 />
        </Segment>
      </Sequence>

      <Sequence
        from={OUTRO_FROM}
        durationInFrames={OUTRO_FRAMES}
        premountFor={30}
      >
        <Segment durationInFrames={OUTRO_FRAMES} fade={16}>
          {/* Harrison sits right of centre in the watermark-safe crop, so the
              clip is pushed left to put him on the frame's axis, and sized to
              run off the bottom rather than fade out across his chest. */}
          <MattedClip
            src="outro-matted.mp4"
            left={-184}
            top={147}
            width={1600}
            height={933}
          />
        </Segment>
      </Sequence>
    </AbsoluteFill>
  );
};
