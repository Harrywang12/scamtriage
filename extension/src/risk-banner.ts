import type { ScamAnalysisResultPayload } from "./protocol";
import { browserUILanguage, directionForLanguage, message, type MessageKey } from "./i18n";

const HOST_ID = "scam-triage-risk-banner-host";

const verdictMessage: Record<ScamAnalysisResultPayload["verdict"], MessageKey> = {
  SCAM: "verdict_scam",
  SUSPICIOUS: "verdict_suspicious",
  SAFE: "verdict_safe",
  UNCERTAIN: "verdict_uncertain",
};

function shortReason(result: ScamAnalysisResultPayload): string {
  const reason = result.red_flags[0]?.reason || result.scam_type || result.next_step;
  return reason.length > 160 ? `${reason.slice(0, 157)}…` : reason;
}

export class RiskBannerController {
  constructor(
    private readonly document: Document,
    private readonly shadowMode: ShadowRootMode = "closed",
  ) {}

  show(result: ScamAnalysisResultPayload, openFullExplanation: () => void): void {
    this.dismiss();
    const host = this.document.createElement("div");
    host.id = HOST_ID;
    host.setAttribute("data-scam-triage-owned", "true");
    const uiLanguage = browserUILanguage();
    host.lang = uiLanguage;
    host.dir = directionForLanguage(uiLanguage);
    const shadow = host.attachShadow({ mode: this.shadowMode });

    const style = this.document.createElement("style");
    style.textContent = `
      :host { all: initial; }
      aside {
        position: fixed; z-index: 2147483647; inset: 18px 18px auto auto;
        width: min(390px, calc(100vw - 36px)); box-sizing: border-box;
        padding: 14px 15px 13px; border: 1px solid rgba(255,255,255,.18);
        border-radius: 5px 14px 5px 14px; color: #fffdf6; background: #183f32;
        box-shadow: 0 18px 50px rgba(8,24,18,.28);
        font: 500 13px/1.42 "Avenir Next", Avenir, sans-serif;
      }
      :host([dir="rtl"]) aside { inset: 18px auto auto 18px; direction: rtl; }
      .top { display: flex; align-items: center; gap: 9px; margin-bottom: 5px; }
      .pip { width: 8px; height: 8px; border-radius: 50%; background: #ee9c53; box-shadow: 0 0 0 4px rgba(238,156,83,.18); }
      strong { font: 700 11px/1.2 "Avenir Next", Avenir, sans-serif; letter-spacing: .11em; text-transform: uppercase; }
      p { margin: 0; color: rgba(255,253,246,.82); }
      .actions { display: flex; align-items: center; gap: 8px; margin-top: 11px; }
      button { appearance: none; border: 0; cursor: pointer; font: 700 11px/1 "Avenir Next", Avenir, sans-serif; }
      .open { padding: 9px 11px; border-radius: 7px; color: #183f32; background: #fff6df; }
      .dismiss { padding: 9px; color: rgba(255,253,246,.76); background: transparent; }
      button:focus-visible { outline: 3px solid rgba(238,156,83,.65); outline-offset: 2px; }
      @media (prefers-reduced-motion: no-preference) {
        aside { animation: arrive 180ms ease-out both; }
        @keyframes arrive { from { opacity: 0; transform: translateY(-7px); } }
      }
    `;
    const banner = this.document.createElement("aside");
    banner.setAttribute("role", "status");
    banner.setAttribute("aria-live", "polite");

    const top = this.document.createElement("div");
    top.className = "top";
    const pip = this.document.createElement("span");
    pip.className = "pip";
    pip.setAttribute("aria-hidden", "true");
    const level = this.document.createElement("strong");
    level.textContent = `${message(verdictMessage[result.verdict])} · ${message("extension_name")}`;
    top.append(pip, level);

    const reason = this.document.createElement("p");
    reason.textContent = shortReason(result);
    const actions = this.document.createElement("div");
    actions.className = "actions";
    const open = this.document.createElement("button");
    open.className = "open";
    open.type = "button";
    open.textContent = message("open_full_explanation");
    open.addEventListener("click", openFullExplanation);
    const dismiss = this.document.createElement("button");
    dismiss.className = "dismiss";
    dismiss.type = "button";
    dismiss.textContent = message("dismiss");
    dismiss.addEventListener("click", () => this.dismiss());
    actions.append(open, dismiss);
    banner.append(top, reason, actions);
    shadow.append(style, banner);
    this.document.documentElement.append(host);
  }

  dismiss(): void {
    this.document.getElementById(HOST_ID)?.remove();
  }
}
