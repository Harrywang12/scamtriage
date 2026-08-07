import type { BackgroundMessage, ContentCommand, PageStatus, ScanBlockedReason } from "./protocol";
import { localizeDocument, message, type MessageKey } from "./i18n";

const BLOCKED_REASON_DETAIL: Record<ScanBlockedReason, MessageKey> = {
  watching_stopped: "watching_stopped_detail",
  watching_paused: "watching_paused_detail",
  application_paused: "application_paused_detail",
  website_paused: "website_paused_detail",
};

localizeDocument(document);

const scanButton = document.querySelector<HTMLButtonElement>("#scan-page");
const pauseButton = document.querySelector<HTMLButtonElement>("#pause-site");
const openButton = document.querySelector<HTMLButtonElement>("#open-app");
const statusDot = document.querySelector<HTMLElement>("#status-dot");
const statusText = document.querySelector<HTMLElement>("#connection-status");
const pageDetail = document.querySelector<HTMLElement>("#page-detail");

let activeTabId: number | undefined;
let pageStatus: PageStatus | undefined;

async function activeTab(): Promise<chrome.tabs.Tab | undefined> {
  const tabs = await chrome.tabs.query({ active: true, currentWindow: true });
  return tabs[0];
}

async function sendToTab<Response>(command: ContentCommand): Promise<Response | undefined> {
  if (activeTabId === undefined) return undefined;
  try {
    return (await chrome.tabs.sendMessage(activeTabId, command)) as Response | undefined;
  } catch {
    return undefined;
  }
}

async function sendToBackground<Response>(message: BackgroundMessage): Promise<Response | undefined> {
  try {
    return (await chrome.runtime.sendMessage(message)) as Response | undefined;
  } catch {
    return undefined;
  }
}

function render(): void {
  const pageConnected = pageStatus?.connected === true;
  const nativeConnected = pageConnected && pageStatus?.nativeConnection === "connected";
  // The native app can be fully reachable and still decline to scan (watching
  // is off, paused, or this app/site is excluded in Scam Triage). That is not
  // the same as being disconnected, so it gets its own dot color and its own
  // explanation instead of silently doing nothing.
  const blockedReason = nativeConnected ? pageStatus?.blockedReason : undefined;
  statusDot?.classList.toggle("is-connected", nativeConnected && !blockedReason);
  statusDot?.classList.toggle("is-blocked", Boolean(blockedReason));
  if (statusText) {
    statusText.textContent = !pageConnected
      ? message("unavailable_on_page")
      : nativeConnected
        ? message("scam_triage_connected")
        : pageStatus?.nativeConnection === "app_not_running"
          ? message("scam_triage_not_running")
          : message("local_connection_unavailable");
  }
  if (pageDetail) {
    pageDetail.textContent = pageConnected
      ? pageStatus?.paused
        ? message("scanning_paused_detail")
        : blockedReason
          ? message(BLOCKED_REASON_DETAIL[blockedReason])
          : pageStatus?.nativeConnection === "connected"
            ? message("connected_detail")
            : pageStatus?.nativeConnection === "app_not_running"
              ? message("open_app_then_scan_detail")
              : message("connection_unavailable_detail")
      : message("regular_webpage_detail");
  }
  if (scanButton) scanButton.disabled = !pageConnected || pageStatus?.paused === true;
  if (pauseButton) {
    pauseButton.disabled = !pageConnected;
    pauseButton.textContent = pageStatus?.paused
      ? message("resume_on_website")
      : message("pause_on_website");
  }
}

async function refresh(): Promise<void> {
  const tab = await activeTab();
  activeTabId = tab?.id;
  pageStatus = await sendToTab<PageStatus>({ type: "GET_PAGE_STATUS" });
  render();
}

scanButton?.addEventListener("click", async () => {
  scanButton.disabled = true;
  pageStatus = await sendToTab<PageStatus>({ type: "SCAN_PAGE", trigger: "manual_scan" });
  render();
});

pauseButton?.addEventListener("click", async () => {
  if (!pageStatus || activeTabId === undefined) return;
  const paused = !pageStatus.paused;
  await sendToBackground({
    type: "SET_SITE_PAUSED",
    origin: pageStatus.origin,
    paused,
    tabId: activeTabId,
  });
  pageStatus = { ...pageStatus, paused };
  render();
});

openButton?.addEventListener("click", async () => {
  await sendToBackground({ type: "OPEN_APP" });
  window.close();
});

void refresh();
