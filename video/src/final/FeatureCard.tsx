import React from "react";
import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { loadFont } from "@remotion/google-fonts/Inter";
import { ACCENT, BACKDROP, PRODUCT_NAME } from "../beat1/constants";

const { fontFamily } = loadFont("normal", {
  weights: ["400", "500", "600", "700", "800"],
  subsets: ["latin"],
});

/**
 * The whole feature set, as the closing card.
 *
 * It is on screen for about two seconds, which is nowhere near long enough to
 * read fourteen items — and it is not meant to be. The card is a scale shot:
 * the viewer takes in how much is there, and the labels are sized so the ones
 * their eye lands on are legible in a single pass. So the labels carry the
 * weight and the sub-lines are set small and dim; skipping every one of them
 * still leaves the card working.
 *
 * For the same reason the items stagger in over half a second rather than one
 * at a time — the fill is the effect, not each arrival.
 */
type Feature = { label: string; detail: string; note?: string };

const FEATURES: Feature[] = [
  {
    label: "Text Scam Analysis",
    detail: "Pasted messages and suspicious text",
  },
  {
    label: "Screenshot & Screen OCR",
    detail: "Reads scam content straight off the screen",
  },
  {
    label: "Voice Call Analysis",
    detail: "Whisper transcription, then scam triage",
    // Every other feature on this card is shown working earlier in the video;
    // this one is not, so the card says so rather than letting the list imply
    // that it was demonstrated.
    note: "not demoed",
  },
  {
    label: "Multilingual Detection",
    detail: "English · Français · 简体中文 · العربية · ਪੰਜਾਬੀ",
  },
  {
    label: "Local GenAI Analysis",
    detail: "Qwen2.5-1.5B-Instruct on Intel OpenVINO GenAI",
  },
  {
    label: "Scam Heuristics",
    detail: "Urgency, impersonation, payment, credentials, links",
  },
  {
    label: "Risk Verdicts",
    detail: "Safe · Suspicious · Scam · Uncertain",
  },
  {
    label: "Explainable Warnings",
    detail: "Why it is dangerous, not just a score",
  },
  {
    label: "Recommended Safety Actions",
    detail: "Verify the sender, use an official channel",
  },
  {
    label: "Offline / On-Device",
    detail: "Sensitive content never has to leave the machine",
  },
  {
    label: "Browser Extension",
    detail: "Prototype — page text, DOM, URLs, browser OCR",
  },
  {
    label: "Automatic Screen Monitoring",
    detail: "Re-checks what changed, not what it already saw",
  },
  {
    label: "Privacy-Focused Design",
    detail: "No training on real messages or calls",
  },
  {
    label: "Evaluation System",
    detail: "Scored across scam types, languages and inputs",
  },
];

const COLUMNS = 2;
const ROWS = Math.ceil(FEATURES.length / COLUMNS);

/** Half a second to fill the card, so the last item is not left arriving late. */
const STAGGER_TOTAL = 15;
const STAGGER_STEP = STAGGER_TOTAL / (FEATURES.length - 1);

const Row: React.FC<{ feature: Feature; index: number }> = ({
  feature,
  index,
}) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  // Column-major, so the two columns fill downwards together rather than the
  // left one filling completely before the right one starts.
  const order = (index % ROWS) * COLUMNS + Math.floor(index / ROWS);
  const enter = spring({
    frame: frame - 6 - order * STAGGER_STEP,
    fps,
    config: { damping: 200, mass: 0.5 },
    durationInFrames: 14,
  });

  return (
    <div
      style={{
        display: "flex",
        alignItems: "flex-start",
        gap: 18,
        opacity: enter,
        transform: `translateX(${interpolate(enter, [0, 1], [-16, 0])}px)`,
      }}
    >
      <div
        style={{
          width: 9,
          height: 9,
          borderRadius: 5,
          marginTop: 15,
          flexShrink: 0,
          background: ACCENT,
          boxShadow: `0 0 12px ${ACCENT}`,
        }}
      />
      <div>
        <div
          style={{
            display: "flex",
            alignItems: "baseline",
            gap: 12,
            fontSize: 33,
            fontWeight: 600,
            letterSpacing: -0.7,
            lineHeight: 1.15,
            color: "#ffffff",
          }}
        >
          {feature.label}
          {feature.note ? (
            <span
              style={{
                flexShrink: 0,
                padding: "5px 12px",
                borderRadius: 999,
                border: "1px solid rgba(255,255,255,0.22)",
                fontSize: 17,
                fontWeight: 600,
                letterSpacing: 1.4,
                textTransform: "uppercase",
                color: "rgba(255,255,255,0.6)",
              }}
            >
              {feature.note}
            </span>
          ) : null}
        </div>
        <div
          style={{
            fontSize: 21,
            fontWeight: 400,
            letterSpacing: -0.1,
            lineHeight: 1.3,
            marginTop: 5,
            color: "rgba(255,255,255,0.46)",
          }}
        >
          {feature.detail}
        </div>
      </div>
    </div>
  );
};

export const FeatureCard: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const head = spring({
    frame,
    fps,
    config: { damping: 200, mass: 0.6 },
    durationInFrames: 16,
  });

  return (
    <div
      style={{
        position: "absolute",
        inset: 0,
        background: BACKDROP,
        fontFamily,
        padding: "76px 118px",
        display: "flex",
        flexDirection: "column",
      }}
    >
      <div
        style={{
          opacity: head,
          transform: `translateY(${interpolate(head, [0, 1], [14, 0])}px)`,
          fontSize: 68,
          fontWeight: 800,
          letterSpacing: -2.2,
          lineHeight: 1,
          color: "#ffffff",
        }}
      >
        {PRODUCT_NAME} features
      </div>

      <div
        style={{
          flex: 1,
          display: "grid",
          gridTemplateColumns: `repeat(${COLUMNS}, 1fr)`,
          gridTemplateRows: `repeat(${ROWS}, 1fr)`,
          gridAutoFlow: "column",
          columnGap: 78,
          rowGap: 6,
          alignContent: "center",
          marginTop: 40,
        }}
      >
        {FEATURES.map((feature, i) => (
          <Row key={feature.label} feature={feature} index={i} />
        ))}
      </div>
    </div>
  );
};
