import { extractPage } from "./extractor";
import { DebouncedMutationObserver } from "./mutation-observer";
import { RiskBannerController } from "./risk-banner";
import {
  BROWSER_SOURCE,
  DuplicateStateTracker,
  PAGE_STATE_SCHEMA_VERSION,
  hashPageContent,
  isScanBlockedReason,
  type BackgroundMessage,
  type BrowserPageState,
  type ContentCommand,
  type PageStateAcknowledgement,
  type PageStatus,
  type NativeConnectionState,
  type ScanBlockedReason,
  type ScanTrigger,
} from "./protocol";

const HISTORY_POLL_INTERVAL_MS = 750;
const duplicateStates = new DuplicateStateTracker<"page">();

let paused = false;
let lastHash: string | undefined;
let lastScanAt: string | undefined;
let nativeConnection: NativeConnectionState = "unavailable";
// Set only while the app is reachable but declines to analyze (watching is
// off, paused, or this app/site is excluded) — the app-side control the
// popup should point the user at, not a bug in the extension itself.
let blockedReason: ScanBlockedReason | undefined;
let scanInProgress = false;
let queuedTrigger: ScanTrigger | undefined;
let lastObservedURL = location.href;
const riskBanner = new RiskBannerController(document);

function pageOrigin(): string {
  try {
    const url = new URL(location.href);
    return url.origin === "null" ? `${url.protocol}//` : url.origin;
  } catch {
    return "unknown";
  }
}

async function sendToBackground<Response>(message: BackgroundMessage): Promise<Response | undefined> {
  try {
    return (await chrome.runtime.sendMessage(message)) as Response | undefined;
  } catch {
    return undefined;
  }
}

async function performScan(trigger: ScanTrigger): Promise<void> {
  if (paused || (document.hidden && trigger !== "manual_scan")) return;
  if (scanInProgress) {
    queuedTrigger = trigger;
    return;
  }

  scanInProgress = true;
  try {
    const content = extractPage(document);
    const normalizedContentHash = await hashPageContent(content);
    if (duplicateStates.isDuplicate("page", normalizedContentHash)) return;

    lastHash = normalizedContentHash;
    lastScanAt = new Date().toISOString();
    const state: BrowserPageState = {
      ...content,
      schemaVersion: PAGE_STATE_SCHEMA_VERSION,
      source: BROWSER_SOURCE,
      capturedAt: lastScanAt,
      trigger,
      normalizedContentHash,
    };
    const acknowledgement = await sendToBackground<PageStateAcknowledgement>({
      type: "PAGE_STATE",
      state,
    });
    nativeConnection = acknowledgement?.nativeConnection ?? "unavailable";
    blockedReason =
      nativeConnection === "connected" && !acknowledgement?.accepted
        ? (isScanBlockedReason(acknowledgement?.errorCode) ? acknowledgement.errorCode : undefined)
        : undefined;
    if (!acknowledgement || nativeConnection !== "connected") {
      duplicateStates.clear("page");
    }
    if (
      acknowledgement?.analysisResult &&
      acknowledgement.analysisResult.verdict !== "SAFE"
    ) {
      riskBanner.show(acknowledgement.analysisResult, () => {
        void sendToBackground({ type: "OPEN_APP" });
      });
    }
  } finally {
    scanInProgress = false;
    const pendingTrigger = queuedTrigger;
    queuedTrigger = undefined;
    if (pendingTrigger) void performScan(pendingTrigger);
  }
}

function status(): PageStatus {
  return {
    connected: true,
    nativeConnection,
    origin: pageOrigin(),
    paused,
    lastHash,
    lastScanAt,
    blockedReason,
  };
}

const mutationObserver = new DebouncedMutationObserver(() => {
  void performScan("meaningful_dom_change");
});
if (document.documentElement) mutationObserver.start(document.documentElement);

document.addEventListener("visibilitychange", () => {
  if (!document.hidden) void performScan("visibility_change");
});

function historyStateChanged(): void {
  if (location.href === lastObservedURL) return;
  lastObservedURL = location.href;
  void performScan("history_state");
}

window.addEventListener("popstate", historyStateChanged);
window.addEventListener("hashchange", historyStateChanged);
const historyTimer = window.setInterval(historyStateChanged, HISTORY_POLL_INTERVAL_MS);

chrome.runtime.onMessage.addListener(
  (message: ContentCommand, _sender, sendResponse): boolean | undefined => {
    if (message.type === "GET_PAGE_STATUS") {
      sendResponse(status());
      return undefined;
    }
    if (message.type === "PAUSE_CHANGED") {
      paused = message.paused;
      if (!paused) void performScan("manual_scan");
      sendResponse(status());
      return undefined;
    }
    if (message.type === "SCAN_PAGE") {
      void performScan(message.trigger).then(() => sendResponse(status()));
      return true;
    }
    return undefined;
  },
);

window.addEventListener(
  "pagehide",
  () => {
    mutationObserver.stop();
    riskBanner.dismiss();
    window.clearInterval(historyTimer);
  },
  { once: true },
);

void (async () => {
  const response = await sendToBackground<{ paused?: boolean }>({
    type: "GET_SITE_PAUSED",
    origin: pageOrigin(),
  });
  paused = response?.paused === true;
  if (!paused) await performScan("initial_load");
})();
