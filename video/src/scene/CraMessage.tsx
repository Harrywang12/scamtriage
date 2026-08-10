import React from "react";
import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";

/**
 * A reconstruction of a CRA impersonation ("smishing") thread, composited from
 * the patterns the Canadian Anti-Fraud Centre publishes in its scam corpus:
 * a fabricated balance owing, a same-day deadline, a threat of legal action,
 * a SIN request and a lookalike domain that is not canada.ca.
 *
 * This is deliberately written from scratch — no real person's message, and no
 * screenshot of one, appears here.
 */
const THREAD = [
  {
    body: "CRA NOTICE: Our records show an unpaid balance of $1,284.00 on your file. Payment must be received today.",
    delay: 0,
  },
  {
    body: "Failure to respond will result in a warrant being issued and your immigration file being flagged for review.",
    delay: 22,
  },
  {
    body: "Settle now to avoid enforcement:\ncra-payment-secure.ca/settle\nReply with your SIN to confirm identity.",
    delay: 44,
  },
];

const Bubble: React.FC<{ body: string; delay: number }> = ({ body, delay }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const enter = spring({
    frame: frame - delay,
    fps,
    config: { damping: 200, mass: 0.6 },
    durationInFrames: 14,
  });

  return (
    <div
      style={{
        opacity: enter,
        transform: `translateY(${interpolate(enter, [0, 1], [18, 0])}px)`,
        alignSelf: "flex-start",
        maxWidth: "88%",
        background: "#2b2b2e",
        color: "#f2f2f4",
        borderRadius: 26,
        borderBottomLeftRadius: 8,
        padding: "22px 26px",
        fontSize: 30,
        lineHeight: 1.34,
        whiteSpace: "pre-line",
        letterSpacing: -0.2,
      }}
    >
      {body}
    </div>
  );
};

/** Designed at 716px wide; `scale` shrinks it to fit the layout. */
export const CraMessage: React.FC<{ scale: number }> = ({ scale }) => {
  return (
    <div
      style={{
        width: 716,
        transform: `scale(${scale})`,
        transformOrigin: "top left",
        display: "flex",
        flexDirection: "column",
        background: "#0d0d0f",
        borderRadius: 34,
        border: "1px solid rgba(255,255,255,0.12)",
        overflow: "hidden",
        boxShadow: "0 40px 90px rgba(0,0,0,0.85)",
      }}
    >
      {/* Fake SMS header */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 18,
          padding: "22px 28px",
          background: "#161619",
          borderBottom: "1px solid rgba(255,255,255,0.08)",
        }}
      >
        <div
          style={{
            width: 56,
            height: 56,
            borderRadius: 28,
            background: "#3a3a40",
            color: "#c9c9d1",
            fontSize: 26,
            fontWeight: 600,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          ?
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ color: "#f2f2f4", fontSize: 28, fontWeight: 600 }}>
            +1 (438) 555-0179
          </div>
          <div style={{ color: "#8a8a94", fontSize: 22 }}>
            Unknown sender &middot; Text Message
          </div>
        </div>
      </div>

      <div
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 14,
          padding: "30px 28px 34px",
        }}
      >
        {THREAD.map((m) => (
          <Bubble key={m.body} body={m.body} delay={m.delay} />
        ))}
      </div>

      {/* Provenance strip — this is a reconstruction, not a real message. */}
      <div
        style={{
          padding: "16px 28px",
          background: "rgba(255,255,255,0.04)",
          borderTop: "1px solid rgba(255,255,255,0.08)",
          color: "#7d7d88",
          fontSize: 19,
          letterSpacing: 0.4,
          textTransform: "uppercase",
        }}
      >
        Reconstruction &middot; composite of CRA impersonation patterns reported
        to the CAFC
      </div>
    </div>
  );
};
