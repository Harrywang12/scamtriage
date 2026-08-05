import { describe, expect, it, vi } from "vitest";
import {
  analyzeWithNativeApp,
  createNativeAnalyzeRequest,
  detectNativeBrowser,
  NATIVE_APPLICATION_ID,
  requestOpenApp,
  validateNativeResponse,
} from "../src/native-messaging";
import {
  BROWSER_SOURCE,
  PAGE_STATE_SCHEMA_VERSION,
  type BrowserPageState,
} from "../src/protocol";

const pageState: BrowserPageState = {
  schemaVersion: PAGE_STATE_SCHEMA_VERSION,
  source: BROWSER_SOURCE,
  capturedAt: "2026-08-04T12:00:00.000Z",
  trigger: "initial_load",
  normalizedContentHash: "a".repeat(64),
  url: "https://fixture.example.test/message",
  title: "Offline fixture",
  visibleText: "CRA final notice: pay $500 immediately.",
  links: [],
  formFields: [{ type: "password", present: true }],
  submitButtonLabels: ["Continue"],
  truncated: false,
};

describe("shared browser native messaging", () => {
  it("creates a versioned page request with tab identity", () => {
    const request = createNativeAnalyzeRequest(pageState, "14:0", "3", "chromium");

    expect(request.type).toBe("analyze_page");
    expect(request.browser).toBe("chromium");
    expect(request.windowId).toBe("3");
    expect(request.tabId).toBe("14:0");
    expect(request.state).toBe(pageState);
    expect(request.requestId).toMatch(/^[0-9a-f-]{36}$/iu);
  });

  it("returns a validated ScamAnalysisResult from the native app", async () => {
    const sendNativeMessage = vi.fn().mockResolvedValue({
      schemaVersion: 1,
      connectionState: "connected",
      accepted: true,
      duplicate: false,
      route: "analyzed",
      requestId: "00000000-0000-0000-0000-000000000006",
      analysisResult: {
        verdict: "SUSPICIOUS",
        scam_type: "Authority impersonation",
        red_flags: [{ quote: "CRA", reason: "It invokes an authority." }],
        next_step: "Verify independently.",
        language: "en",
        confidence: 0.79,
        source: BROWSER_SOURCE,
        gate_categories: ["authority", "urgency"],
      },
    });

    const response = await analyzeWithNativeApp(pageState, "14:0", "3", {
      sendNativeMessage,
    });

    expect(response.connectionState).toBe("connected");
    expect(response.analysisResult?.verdict).toBe("SUSPICIOUS");
    expect(sendNativeMessage).toHaveBeenCalledOnce();
    expect(sendNativeMessage.mock.calls[0]?.[0]).toBe(NATIVE_APPLICATION_ID);
  });

  it("reports the containing app as not running when native messaging fails", async () => {
    const response = await analyzeWithNativeApp(pageState, "14:0", "3", {
      sendNativeMessage: vi.fn().mockRejectedValue(new Error("No native handler")),
    });

    expect(response.connectionState).toBe("app_not_running");
    expect(response.accepted).toBe(false);
  });

  it("treats extension disconnection as non-acceptance and permits a clean retry", async () => {
    const sendNativeMessage = vi
      .fn()
      .mockRejectedValueOnce(new Error("Native port disconnected"))
      .mockResolvedValueOnce({
        schemaVersion: 1,
        connectionState: "connected",
        accepted: false,
        duplicate: false,
      });

    const disconnected = await analyzeWithNativeApp(pageState, "14:0", "3", {
      sendNativeMessage,
    });
    const retried = await analyzeWithNativeApp(pageState, "14:0", "3", {
      sendNativeMessage,
    });

    expect(disconnected).toMatchObject({
      connectionState: "app_not_running",
      accepted: false,
    });
    expect(retried.connectionState).toBe("connected");
    expect(sendNativeMessage).toHaveBeenCalledTimes(2);
  });

  it("rejects malformed native result envelopes", () => {
    expect(
      validateNativeResponse({
        schemaVersion: 1,
        connectionState: "connected",
        accepted: true,
        duplicate: false,
        analysisResult: { verdict: "DANGEROUS" },
      }),
    ).toBeUndefined();
  });

  it("routes Open Scam Triage through native messaging", async () => {
    const sendNativeMessage = vi.fn().mockResolvedValue({
      schemaVersion: 1,
      connectionState: "connected",
      accepted: true,
      duplicate: false,
    });

    expect(await requestOpenApp({ sendNativeMessage })).toBe(true);
    expect(sendNativeMessage.mock.calls[0]?.[1]).toMatchObject({ type: "open_app" });
  });

  it("identifies Safari, Chrome, and Chromium without page data", () => {
    expect(detectNativeBrowser("Mozilla/5.0 Version/18.0 Safari/605.1.15")).toBe("safari");
    expect(detectNativeBrowser("Mozilla/5.0 Chrome/126.0.0.0 Safari/537.36")).toBe("chrome");
    expect(detectNativeBrowser("Mozilla/5.0 Chromium/126.0.0.0 Safari/537.36")).toBe(
      "chromium",
    );
  });
});
