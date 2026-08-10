import React from "react";
import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";

/**
 * Fades and lifts its children in at `from`, and — if `until` is given — back
 * out again. Timings are absolute frames of the beat rather than sequence-local
 * ones, so every cue in Beat 1 can be read off constants.ts in one place.
 */
export const Reveal: React.FC<{
  from: number;
  until?: number;
  lift?: number;
  style?: React.CSSProperties;
  children: React.ReactNode;
}> = ({ from, until, lift = 22, style, children }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const enter = spring({
    frame: frame - from,
    fps,
    config: { damping: 200, mass: 0.7 },
    durationInFrames: 18,
  });

  const exit =
    until === undefined
      ? 0
      : spring({
          frame: frame - until,
          fps,
          config: { damping: 200, mass: 0.6 },
          durationInFrames: 14,
        });

  const y = interpolate(enter, [0, 1], [lift, 0]) - exit * lift * 0.7;

  return (
    <div
      style={{
        ...style,
        opacity: enter * (1 - exit),
        transform: `translateY(${y}px)`,
      }}
    >
      {children}
    </div>
  );
};
