import type { BackgroundMessage, ContentCommand, PageStatus } from "./protocol";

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
  const connected = pageStatus?.connected === true;
  statusDot?.classList.toggle("is-connected", connected);
  if (statusText) statusText.textContent = connected ? "Page ready" : "Unavailable on this page";
  if (pageDetail) {
    pageDetail.textContent = connected
      ? pageStatus?.paused
        ? "Scanning is paused for this website."
        : "Local app connection is reserved for a later phase."
      : "Open a regular webpage to scan visible content.";
  }
  if (scanButton) scanButton.disabled = !connected || pageStatus?.paused === true;
  if (pauseButton) {
    pauseButton.disabled = !connected;
    pauseButton.textContent = pageStatus?.paused ? "Resume on this website" : "Pause on this website";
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
