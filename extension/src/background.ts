import {
  BROWSER_SOURCE,
  DuplicateStateTracker,
  type BackgroundMessage,
  type ContentCommand,
  type PageStateAcknowledgement,
} from "./protocol";

const PAUSED_ORIGINS_KEY = "pausedOrigins";
const duplicateStates = new DuplicateStateTracker<string>();

function frameIdentity(sender: chrome.runtime.MessageSender): string | undefined {
  if (sender.tab?.id === undefined) return undefined;
  return `${sender.tab.id}:${sender.frameId ?? 0}`;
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
    const identity = frameIdentity(sender);
    const validSource = message.state.source === BROWSER_SOURCE;
    if (!identity || !validSource || !message.state.normalizedContentHash) {
      return {
        accepted: false,
        duplicate: false,
        nativeConnection: "not_configured",
      } satisfies PageStateAcknowledgement;
    }

    // Only the hash is retained in memory. Captured page content is neither persisted nor logged.
    const duplicate = duplicateStates.isDuplicate(identity, message.state.normalizedContentHash);
    return {
      accepted: !duplicate,
      duplicate,
      nativeConnection: "not_configured",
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
    try {
      await chrome.tabs.create({ url: "scamtriage://open" });
      return { opened: true };
    } catch {
      return { opened: false };
    }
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

chrome.tabs.onRemoved.addListener((tabId) => {
  duplicateStates.clear(`${tabId}:0`);
});
