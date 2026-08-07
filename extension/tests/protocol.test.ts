import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { JSDOM } from "jsdom";
import { describe, expect, it } from "vitest";
import { extractPage } from "../src/extractor";
import {
  BROWSER_SOURCE,
  DuplicateStateTracker,
  PAGE_STATE_SCHEMA_VERSION,
  hashPageContent,
  isScanBlockedReason,
  normalizeText,
  type BrowserPageState,
} from "../src/protocol";

async function ordinaryPage(): Promise<Document> {
  const path = fileURLToPath(new URL("./fixtures/ordinary-page.html", import.meta.url));
  const html = await readFile(path, "utf8");
  return new JSDOM(html, { url: "https://community.example.test/events" }).window.document;
}

describe("page-state protocol", () => {
  it("normalizes Unicode and whitespace before deterministic hashing", async () => {
    expect(normalizeText("  Cafe\u0301\n\t notice  ")).toBe("Café notice");

    const content = extractPage(await ordinaryPage());
    const variant = {
      ...content,
      title: `  ${content.title.toLocaleUpperCase("en-US")}  `,
      visibleText: content.visibleText.replaceAll(" ", "\n  ").toLocaleUpperCase("en-US"),
    };
    expect(await hashPageContent(variant)).toBe(await hashPageContent(content));
  });

  it("forms a typed state and suppresses unchanged resends", async () => {
    const content = extractPage(await ordinaryPage());
    const hash = await hashPageContent(content);
    const state: BrowserPageState = {
      ...content,
      schemaVersion: PAGE_STATE_SCHEMA_VERSION,
      source: BROWSER_SOURCE,
      capturedAt: "2026-08-04T12:00:00.000Z",
      trigger: "initial_load",
      normalizedContentHash: hash,
    };
    const tracker = new DuplicateStateTracker<string>();

    expect(state.source).toBe("browser_dom_reserved_for_future_use");
    expect(tracker.isDuplicate("tab:7", state.normalizedContentHash)).toBe(false);
    expect(tracker.isDuplicate("tab:7", state.normalizedContentHash)).toBe(true);
    expect(tracker.isDuplicate("tab:8", state.normalizedContentHash)).toBe(false);
  });

  it("recognizes only the app's own scan-blocked error codes", () => {
    // These four strings are the app's own errorCode values (AppModel.swift);
    // any other errorCode is treated as unrecognized rather than displayed.
    for (const reason of [
      "watching_stopped",
      "watching_paused",
      "application_paused",
      "website_paused",
    ]) {
      expect(isScanBlockedReason(reason)).toBe(true);
    }
    expect(isScanBlockedReason("invalid_message")).toBe(false);
    expect(isScanBlockedReason(undefined)).toBe(false);
  });
});
