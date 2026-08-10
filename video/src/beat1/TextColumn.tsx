import React from "react";
import { Reveal } from "./Reveal";
import {
  ACCENT,
  CHIPS_FROM,
  HARRISON_AGE,
  HARRISON_TEXT_FROM,
  HARRISON_TEXT_OUT,
  KICKER_FROM,
  PRODUCT_FROM,
  PRODUCT_NAME,
  RICHARD_AGE,
  RICHARD_TEXT_FROM,
  TAGLINE_FROM,
  TEXT_LEFT,
  TEXT_TOP,
  TEXT_WIDTH,
} from "./constants";

const NAME: React.CSSProperties = {
  fontSize: 94,
  fontWeight: 700,
  letterSpacing: -3,
  lineHeight: 1,
  color: "#ffffff",
  display: "flex",
  alignItems: "baseline",
  gap: 20,
};

/**
 * Both founders are 17, which is the point of the beat, so the age sits on the
 * name line rather than buried in the detail underneath. It is set smaller and
 * dimmer than the name and split off by a dot, so it reads as an annotation on
 * the name instead of part of it.
 */
const Age: React.FC<{ years: number }> = ({ years }) => (
  <span
    style={{
      fontSize: 44,
      fontWeight: 500,
      letterSpacing: -0.6,
      color: "rgba(255,255,255,0.5)",
      whiteSpace: "nowrap",
    }}
  >
    <span style={{ opacity: 0.55, margin: "0 14px 0 0" }}>·</span>
    {years}
  </span>
);

const DETAIL: React.CSSProperties = {
  fontSize: 31,
  fontWeight: 400,
  lineHeight: 1.42,
  letterSpacing: -0.2,
  color: "rgba(255,255,255,0.58)",
};

const LABEL: React.CSSProperties = {
  fontSize: 19,
  fontWeight: 600,
  letterSpacing: 3.4,
  textTransform: "uppercase",
  color: "rgba(255,255,255,0.42)",
};

const Chip: React.FC<{ label: string; dot?: boolean }> = ({ label, dot }) => (
  <div
    style={{
      display: "flex",
      alignItems: "center",
      gap: 10,
      padding: "10px 18px",
      borderRadius: 999,
      background: "rgba(255,255,255,0.06)",
      border: "1px solid rgba(255,255,255,0.12)",
      color: "rgba(255,255,255,0.78)",
      fontSize: 23,
      fontWeight: 500,
      letterSpacing: -0.1,
      whiteSpace: "nowrap",
    }}
  >
    {dot ? (
      <div
        style={{
          width: 9,
          height: 9,
          borderRadius: 5,
          background: ACCENT,
          boxShadow: `0 0 12px ${ACCENT}`,
        }}
      />
    ) : null}
    {label}
  </div>
);

/** The two name blocks stack on the same origin and cross-fade. */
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

export const TextColumn: React.FC = () => {
  return (
    <>
      {/* Held for the whole beat — only the name underneath it swaps. */}
      <Reveal
        from={KICKER_FROM}
        lift={14}
        style={{
          position: "absolute",
          left: TEXT_LEFT,
          top: TEXT_TOP,
          width: TEXT_WIDTH,
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
          <div
            style={{
              width: 44,
              height: 2,
              background: "rgba(255,255,255,0.3)",
            }}
          />
          <div style={LABEL}>Meet the team</div>
        </div>
      </Reveal>

      <Block>
        <Reveal from={HARRISON_TEXT_FROM} until={HARRISON_TEXT_OUT}>
          <div style={NAME}>
            Harrison
            <Age years={HARRISON_AGE} />
          </div>
          <div style={{ ...DETAIL, marginTop: 26 }}>
            High school student
            <br />
            Oakville, Ontario
          </div>
        </Reveal>
      </Block>

      <Block>
        <Reveal from={RICHARD_TEXT_FROM}>
          <div style={NAME}>
            Richard
            <Age years={RICHARD_AGE} />
          </div>
        </Reveal>

        <Reveal from={PRODUCT_FROM} style={{ marginTop: 46 }}>
          <div style={LABEL}>We built</div>
          <div
            style={{
              fontSize: 74,
              fontWeight: 800,
              letterSpacing: -2.4,
              lineHeight: 1.05,
              color: "#ffffff",
              marginTop: 14,
            }}
          >
            {PRODUCT_NAME}
          </div>
        </Reveal>

        <Reveal from={TAGLINE_FROM} style={{ marginTop: 22 }}>
          <div style={DETAIL}>
            A scam detector that runs entirely on your own computer.
          </div>
        </Reveal>

        <Reveal from={CHIPS_FROM} style={{ marginTop: 30 }}>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 12 }}>
            <Chip label="100% on-device" dot />
            <Chip label="No cloud" />
            <Chip label="Nothing uploaded" />
          </div>
        </Reveal>
      </Block>
    </>
  );
};
