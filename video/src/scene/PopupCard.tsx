import React from "react";
import {
  Img,
  interpolate,
  spring,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";

export type Popup = {
  /** staticFile() path of the screenshot. */
  src: string;
  /** Intrinsic aspect ratio (height / width) so the card never letterboxes. */
  ratio: number;
  /** App chrome label. */
  app: string;
  /** Language chip. */
  lang: string;
  left: number;
  top: number;
  width: number;
  rotate: number;
  from: number;
};

export const PopupCard: React.FC<{ popup: Popup }> = ({ popup }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const enter = spring({
    frame,
    fps,
    config: { damping: 14, mass: 0.7, stiffness: 120 },
    durationInFrames: 22,
  });

  const scale = interpolate(enter, [0, 1], [0.86, 1]);
  const lift = interpolate(enter, [0, 1], [26, 0]);

  return (
    <div
      style={{
        position: "absolute",
        left: popup.left,
        top: popup.top,
        width: popup.width,
        opacity: Math.min(1, enter * 1.6),
        transform: `translateY(${lift}px) scale(${scale}) rotate(${popup.rotate}deg)`,
        transformOrigin: "center center",
        borderRadius: 26,
        overflow: "hidden",
        background: "#141417",
        border: "1px solid rgba(255,255,255,0.14)",
        boxShadow: "0 30px 70px rgba(0,0,0,0.9)",
      }}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          padding: "14px 18px",
          background: "#1d1d21",
          borderBottom: "1px solid rgba(255,255,255,0.08)",
        }}
      >
        <div
          style={{
            color: "#e8e8ec",
            fontSize: 21,
            fontWeight: 600,
            letterSpacing: -0.2,
          }}
        >
          {popup.app}
        </div>
        <div
          style={{
            color: "#9a9aa6",
            fontSize: 17,
            fontWeight: 600,
            letterSpacing: 0.8,
            padding: "4px 10px",
            borderRadius: 8,
            background: "rgba(255,255,255,0.07)",
          }}
        >
          {popup.lang}
        </div>
      </div>
      <Img
        src={popup.src}
        style={{
          display: "block",
          width: "100%",
          height: popup.width * popup.ratio,
          objectFit: "cover",
          objectPosition: "top center",
        }}
      />
    </div>
  );
};
