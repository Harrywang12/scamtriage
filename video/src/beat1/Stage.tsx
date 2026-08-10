import React from "react";
import { Video } from "@remotion/media";
import {
  Img,
  interpolate,
  Sequence,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import {
  BACKDROP,
  CARD_HEIGHT,
  CARD_LEFT,
  CARD_TOP,
  CARD_WIDTH,
  HARRISON_FRAMES,
  HARRISON_ROLE,
  HARRISON_STILL,
  HARRISON_VIDEO,
  RICHARD_FRAMES,
  RICHARD_FROM,
  RICHARD_ROLE,
  RICHARD_VIDEO,
  SWAP_FRAMES,
  SWAP_FROM,
} from "./constants";

const fill: React.CSSProperties = {
  position: "absolute",
  inset: 0,
  width: "100%",
  height: "100%",
};

/**
 * The plate baked into the matted clips survives h264 two or three levels below
 * the CSS backdrop, which is little but enough to outline the panel as a box on
 * an otherwise black frame. Rather than chase the codec's drift per clip, the
 * two exposed edges are cross-faded into the stage: each strip is stage-coloured
 * at the panel's edge and transparent by the time it reaches the subject, so
 * wherever the seam actually falls, it falls inside a gradient.
 *
 * The top strip is the shallower of the two: it has to clear the role label,
 * which sits in the gap between the panel's edge and the speaker's head.
 */
const FEATHER_RIGHT = 110;
const FEATHER_TOP = 64;

/** Centred over the head, in panel coordinates. */
const ROLE_TOP = 86;

const RoleLabel: React.FC<{ role: string }> = ({ role }) => (
  <div
    style={{
      position: "absolute",
      left: 0,
      right: 0,
      top: ROLE_TOP,
      textAlign: "center",
      fontSize: 21,
      fontWeight: 600,
      letterSpacing: 3,
      textTransform: "uppercase",
      color: "rgba(255,255,255,0.72)",
    }}
  >
    {role}
  </div>
);

/**
 * The panel both founders are framed in. Their rooms are matted out, so it
 * carries no border or shadow — any chrome would draw a box around a subject
 * that is meant to float on the same near-black plate as Beat 2. For the same
 * reason the push transition has no visible edge: what slides in behind each
 * panel is the backdrop the mattes already sit on.
 *
 * Harrison's take runs out at frame 58, so a still of his last frame sits
 * underneath it and holds his panel filled while it slides away.
 */
export const Stage: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const enter = spring({
    frame,
    fps,
    config: { damping: 200, mass: 0.9 },
    durationInFrames: 22,
  });

  const swap = spring({
    frame: frame - SWAP_FROM,
    fps,
    config: { damping: 200, mass: 1 },
    durationInFrames: SWAP_FRAMES,
  });

  return (
    <div
      style={{
        position: "absolute",
        left: CARD_LEFT,
        top: CARD_TOP,
        width: CARD_WIDTH,
        height: CARD_HEIGHT,
        overflow: "hidden",
        background: BACKDROP,
        opacity: enter,
        transform: `scale(${interpolate(enter, [0, 1], [0.985, 1])})`,
      }}
    >
      <div style={{ ...fill, transform: `translateX(${-swap * 100}%)` }}>
        <Img
          src={staticFile(HARRISON_STILL)}
          style={{ ...fill, objectFit: "cover" }}
        />
        <Sequence durationInFrames={HARRISON_FRAMES} premountFor={10}>
          <Video
            src={staticFile(HARRISON_VIDEO)}
            objectFit="cover"
            style={fill}
          />
        </Sequence>
        <RoleLabel role={HARRISON_ROLE} />
      </div>

      <div
        style={{
          ...fill,
          transform: `translateX(${(1 - swap) * 100}%)`,
          background: BACKDROP,
        }}
      >
        <Sequence
          from={RICHARD_FROM}
          durationInFrames={RICHARD_FRAMES}
          premountFor={30}
        >
          <Video
            src={staticFile(RICHARD_VIDEO)}
            objectFit="cover"
            style={fill}
          />
        </Sequence>
        <RoleLabel role={RICHARD_ROLE} />
      </div>

      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: FEATHER_TOP,
          background: `linear-gradient(to bottom, ${BACKDROP}, transparent)`,
        }}
      />
      <div
        style={{
          position: "absolute",
          top: 0,
          bottom: 0,
          right: 0,
          width: FEATHER_RIGHT,
          background: `linear-gradient(to right, transparent, ${BACKDROP})`,
        }}
      />
    </div>
  );
};
