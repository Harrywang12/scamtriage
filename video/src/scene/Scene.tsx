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
import { loadFont } from "@remotion/google-fonts/Inter";
import { CraMessage } from "./CraMessage";
import { Popup, PopupCard } from "./PopupCard";
import {
  BACKDROP,
  BLACK,
  HEIGHT,
  PIP_HEIGHT,
  PIP_MARGIN,
  PIP_WIDTH,
  SHRINK_DURATION,
  SHRINK_START,
  VIDEO,
  WIDTH,
} from "./constants";

const { fontFamily } = loadFont();

const CRA_FROM = SHRINK_START + 12;

const CRA_SCALE = 0.72;
const CRA_LEFT = 92;
const CRA_TOP = 232;

/**
 * Scattered so nothing lands on the CRA reconstruction (92..608 x 232..830) or
 * on the picture-in-picture rect (1398..1868 x 764..1028).
 */
const POPUPS: Popup[] = [
  {
    src: staticFile("chiense scam message.jpg"),
    ratio: 528 / 473,
    app: "WeChat",
    lang: "ZH",
    left: 668,
    top: 128,
    width: 302,
    rotate: 3,
    from: CRA_FROM + 46,
  },
  {
    src: staticFile("filipino scam message.jpg"),
    ratio: 2208 / 1242,
    app: "Messenger",
    lang: "TL",
    left: 1032,
    top: 116,
    width: 202,
    rotate: -3.5,
    from: CRA_FROM + 92,
  },
  {
    src: staticFile("french scam message.jpeg"),
    ratio: 464 / 661,
    app: "Messages",
    lang: "FR",
    left: 662,
    top: 648,
    width: 344,
    rotate: -2.5,
    from: CRA_FROM + 138,
  },
  {
    src: staticFile("arabic scam message.jpg"),
    ratio: 1382 / 640,
    app: "WhatsApp",
    lang: "AR",
    left: 1288,
    top: 124,
    width: 182,
    rotate: 3.5,
    from: CRA_FROM + 184,
  },
  {
    src: staticFile("images.jpeg"),
    ratio: 660 / 303,
    app: "Messages",
    lang: "EN",
    left: 1548,
    top: 292,
    width: 172,
    rotate: -4,
    from: CRA_FROM + 230,
  },
];

/**
 * beat2.mov fills the frame while Harrison delivers the first line, then at the
 * 15s mark it springs down into the bottom-right corner and the scam messages
 * take the main screen.
 */
const Shot: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const shrink = spring({
    frame: frame - SHRINK_START,
    fps,
    config: { damping: 200, mass: 0.9 },
    durationInFrames: SHRINK_DURATION,
  });

  const left = interpolate(shrink, [0, 1], [0, WIDTH - PIP_WIDTH - PIP_MARGIN]);
  const top = interpolate(
    shrink,
    [0, 1],
    [0, HEIGHT - PIP_HEIGHT - PIP_MARGIN],
  );
  const width = interpolate(shrink, [0, 1], [WIDTH, PIP_WIDTH]);
  const height = interpolate(shrink, [0, 1], [HEIGHT, PIP_HEIGHT]);
  const radius = interpolate(shrink, [0, 1], [0, 26]);

  return (
    <div
      style={{
        position: "absolute",
        left,
        top,
        width,
        height,
        borderRadius: radius,
        overflow: "hidden",
        background: BACKDROP,
        boxShadow:
          shrink > 0.01
            ? `0 ${30 * shrink}px ${80 * shrink}px rgba(0,0,0,0.9)`
            : "none",
        outline:
          shrink > 0.01
            ? `1px solid rgba(255,255,255,${0.16 * shrink})`
            : "none",
      }}
    >
      <Video
        src={staticFile(VIDEO)}
        style={{ width: "100%", height: "100%", objectFit: "cover" }}
      />
    </div>
  );
};

export const Scene: React.FC = () => {
  return (
    <AbsoluteFill style={{ backgroundColor: BLACK, fontFamily }}>
      {/* Popups sit under the shot so the PiP always stays on top. */}
      <Sequence from={CRA_FROM} layout="none">
        <div style={{ position: "absolute", left: CRA_LEFT, top: CRA_TOP }}>
          <CraMessage scale={CRA_SCALE} />
        </div>
      </Sequence>

      {POPUPS.map((popup) => (
        <Sequence key={popup.src} from={popup.from} layout="none">
          <PopupCard popup={popup} />
        </Sequence>
      ))}

      <Shot />
    </AbsoluteFill>
  );
};
