import React from "react";
import { Video } from "@remotion/media";
import { staticFile } from "remotion";
import { BACKDROP, HEIGHT, WIDTH } from "../beat1/constants";

/**
 * Draws one of the background-matted talking-head clips onto the black stage.
 *
 * The matte plate baked into each clip survives h264 a couple of levels away
 * from the CSS backdrop — invisible on its own, but enough to outline the clip
 * as a rectangle against a black frame. So every edge that lands inside the
 * frame gets cross-faded into the stage: stage-coloured at the clip's edge,
 * transparent by the time it reaches the subject. Edges that sit at or beyond
 * the frame boundary need nothing, since there is no stage next to them.
 *
 * Callers size the clip so the subject clears the feathered strips; everything
 * out there is matte anyway.
 */
export const MattedClip: React.FC<{
  src: string;
  left: number;
  top: number;
  width: number;
  height: number;
  feather?: number;
}> = ({ src, left, top, width, height, feather = 110 }) => {
  const edges: React.CSSProperties[] = [];

  if (left > 0) {
    edges.push({
      left,
      top: 0,
      bottom: 0,
      width: feather,
      background: `linear-gradient(to right, ${BACKDROP}, transparent)`,
    });
  }
  if (left + width < WIDTH) {
    edges.push({
      left: left + width - feather,
      top: 0,
      bottom: 0,
      width: feather,
      background: `linear-gradient(to right, transparent, ${BACKDROP})`,
    });
  }
  if (top > 0) {
    edges.push({
      top,
      left: 0,
      right: 0,
      height: feather,
      background: `linear-gradient(to bottom, ${BACKDROP}, transparent)`,
    });
  }
  if (top + height < HEIGHT) {
    edges.push({
      top: top + height - feather,
      left: 0,
      right: 0,
      height: feather,
      background: `linear-gradient(to bottom, transparent, ${BACKDROP})`,
    });
  }

  return (
    <>
      <Video
        src={staticFile(src)}
        objectFit="cover"
        style={{ position: "absolute", left, top, width, height }}
      />
      {edges.map((style, i) => (
        <div key={i} style={{ position: "absolute", ...style }} />
      ))}
    </>
  );
};
