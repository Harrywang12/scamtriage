import {
  BROWSER_SOURCE,
  DuplicateStateTracker,
  type BackgroundMessage,
  type ContentCommand,
  type PageStateAcknowledgement,
} from "./protocol";
import { analyzeWithNativeApp, requestOpenApp } from "./native-messaging";

const PAUSED_ORIGINS_KEY = "pausedOrigins";
const duplicateStates = new DuplicateStateTracker<string>();

interface BrowserFrameContext {
  identity: string;
  tabID: string;
  windowID: string;
}

function frameContext(sender: chrome.runtime.MessageSender): BrowserFrameContext | undefined {
  if (sender.tab?.id === undefined || sender.tab.windowId === undefined) return undefined;
  const tabID = `${sender.tab.id}:${sender.frameId ?? 0}`;
  const windowID = String(sender.tab.windowId);
  return { identity: `${windowID}:${tabID}`, tabID, windowID };
}

async function pausedOrigins(): Promise<Set<string>> {
  const stored = await chrome.storage.local.get(PAUSED_ORIGINS_KEY);
  const values = stored[PAUSED_ORIGINS_KEY];
  return new Set(Array.isArray(values) ? values.filter((value): value is string => typeof value === "string") : []);
}

async function setOriginPaused(origin: string, paused: boolean): Promise<void> {
  const origins = await pausedOrigins();
  if (paused) origins.add(origin);
  else origins.delete(origin);
  await chrome.storage.local.set({ [PAUSED_ORIGINS_KEY]: Array.from(origins).sort() });
}

async function sendToTab(tabId: number, command: ContentCommand): Promise<unknown> {
  try {
    return await chrome.tabs.sendMessage(tabId, command);
  } catch {
    return undefined;
  }
}

async function handleMessage(
  message: BackgroundMessage,
  sender: chrome.runtime.MessageSender,
): Promise<unknown> {
  if (message.type === "PAGE_STATE") {
    const context = frameContext(sender);
    const validSource = message.state.source === BROWSER_SOURCE;
    if (!context || !validSource || !message.state.normalizedContentHash) {
      return {
        accepted: false,
        duplicate: false,
        nativeConnection: "invalid_message",
      } satisfies PageStateAcknowledgement;
    }

    // Only the hash is retained in memory. Captured page content is neither persisted nor logged.
    const duplicate = duplicateStates.isDuplicate(
      context.identity,
      message.state.normalizedContentHash,
    );
    if (duplicate) {
      return {
        accepted: false,
        duplicate: true,
        nativeConnection: "connected",
      } satisfies PageStateAcknowledgement;
    }

    const native = await analyzeWithNativeApp(message.state, context.tabID, context.windowID);
    if (native.connectionState !== "connected" || !native.accepted) {
      duplicateStates.clear(context.identity);
    }
    return {
      accepted: native.accepted,
      duplicate: native.duplicate,
      nativeConnection: native.connectionState,
      requestId: native.requestId,
      route: native.route,
      analysisResult: native.analysisResult,
      errorCode: native.errorCode,
    } satisfies PageStateAcknowledgement;
  }

  if (message.type === "GET_SITE_PAUSED") {
    return { paused: (await pausedOrigins()).has(message.origin) };
  }

  if (message.type === "SET_SITE_PAUSED") {
    await setOriginPaused(message.origin, message.paused);
    if (message.tabId !== undefined) {
      await sendToTab(message.tabId, { type: "PAUSE_CHANGED", paused: message.paused });
    }
    return { paused: message.paused };
  }

  if (message.type === "OPEN_APP") {
    return { opened: await requestOpenApp() };
  }

  return undefined;
}

chrome.runtime.onMessage.addListener((message: BackgroundMessage, sender, sendResponse) => {
  void handleMessage(message, sender).then(sendResponse, () => sendResponse(undefined));
  return true;
});

chrome.tabs.onActivated.addListener(({ tabId }) => {
  void sendToTab(tabId, { type: "SCAN_PAGE", trigger: "active_tab" });
});

chrome.tabs.onRemoved.addListener((tabId, { windowId }) => {
  duplicateStates.clear(`${windowId}:${tabId}:0`);
});
