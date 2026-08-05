import { JSDOM } from "jsdom";
import { describe, expect, it, vi } from "vitest";
import { RiskBannerController } from "../src/risk-banner";
import { BROWSER_SOURCE, type ScamAnalysisResultPayload } from "../src/protocol";

const result: ScamAnalysisResultPayload = {
  verdict: "SUSPICIOUS",
  scam_type: "Authority impersonation",
  red_flags: [{ quote: "CRA", reason: "It pressures you to act as an authority." }],
  next_step: "Contact the agency independently.",
  language: "en",
  confidence: 0.79,
  source: BROWSER_SOURCE,
  gate_categories: ["authority", "urgency"],
};

describe("RiskBannerController", () => {
  it("adds an isolated non-blocking banner without rewriting page content", () => {
    const document = new JSDOM(`
      <main id="message">Original message <a href="https://example.test/pay">Pay</a></main>
      <form id="account"><button type="submit">Submit host form</button></form>
    `).window.document;
    const originalMessage = document.querySelector("#message");
    const originalLink = document.querySelector<HTMLAnchorElement>("a");
    const submit = vi.fn((event: Event) => event.preventDefault());
    document.querySelector("form")!.addEventListener("submit", submit);
    const open = vi.fn();
    const controller = new RiskBannerController(document, "open");

    controller.show(result, open);

    expect(document.querySelector("#message")).toBe(originalMessage);
    expect(originalLink?.href).toBe("https://example.test/pay");
    const host = document.querySelector<HTMLElement>("[data-scam-triage-owned='true']")!;
    expect(host.shadowRoot?.textContent).toContain("Suspicious · Scam Triage");
    expect(host.shadowRoot?.textContent).toContain("Open Full Explanation");
    const buttons = host.shadowRoot?.querySelectorAll("button");
    (buttons?.[0] as HTMLButtonElement).click();
    expect(open).toHaveBeenCalledOnce();
    expect(submit).not.toHaveBeenCalled();

    (buttons?.[1] as HTMLButtonElement).click();
    expect(document.querySelector("[data-scam-triage-owned='true']")).toBeNull();
    expect(document.querySelector("#message")).toBe(originalMessage);
  });

  it("replaces only its own previous banner", () => {
    const document = new JSDOM("<main>Untouched host page</main>").window.document;
    const controller = new RiskBannerController(document, "open");

    controller.show(result, vi.fn());
    controller.show({ ...result, verdict: "UNCERTAIN" }, vi.fn());

    expect(document.querySelectorAll("[data-scam-triage-owned='true']")).toHaveLength(1);
    expect(document.querySelector("main")?.textContent).toBe("Untouched host page");
  });

  it("marks the injected Arabic interface as right-to-left", () => {
    vi.stubGlobal("chrome", {
      i18n: {
        getUILanguage: () => "ar",
        getMessage: () => "",
      },
    });
    const document = new JSDOM("<main>Original page</main>").window.document;
    const controller = new RiskBannerController(document, "open");

    controller.show(result, vi.fn());

    const host = document.querySelector<HTMLElement>("[data-scam-triage-owned='true']")!;
    expect(host.dir).toBe("rtl");
    expect(host.lang).toBe("ar");
    vi.unstubAllGlobals();
  });
});
