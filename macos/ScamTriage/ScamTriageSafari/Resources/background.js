const h = "browser_dom_reserved_for_future_use";
class v {
  hashes = /* @__PURE__ */ new Map();
  isDuplicate(n, t) {
    return this.hashes.get(n) === t ? !0 : (this.hashes.set(n, t), !1);
  }
  clear(n) {
    n === void 0 ? this.hashes.clear() : this.hashes.delete(n);
  }
}
const s = "com.scamtriage.nativehost";
function d() {
  return globalThis.crypto?.randomUUID ? globalThis.crypto.randomUUID() : "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/gu, (e) => {
    const n = Math.floor(Math.random() * 16);
    return (e === "x" ? n : n & 3 | 8).toString(16);
  });
}
function y(e, n, t, a = u()) {
  return {
    schemaVersion: 1,
    type: "analyze_page",
    requestId: d(),
    browser: a,
    windowId: t,
    tabId: n,
    state: e
  };
}
function u(e) {
  const n = globalThis.navigator?.userAgentData?.brands?.map(({ brand: a }) => a.toLocaleLowerCase("en-US")) ?? [];
  if (n.some((a) => a.includes("google chrome"))) return "chrome";
  if (n.some((a) => a.includes("chromium"))) return "chromium";
  const t = (globalThis.navigator?.userAgent ?? "").toLocaleLowerCase(
    "en-US"
  );
  return t.includes("chromium") ? "chromium" : t.includes("safari") && !t.includes("chrome") ? "safari" : "chrome";
}
function _(e) {
  return ["connected", "app_not_running", "invalid_message", "unavailable"].includes(
    String(e)
  );
}
function l(e) {
  if (!e || typeof e != "object") return;
  const n = e;
  if (n.schemaVersion !== 1 || !_(n.connectionState) || typeof n.accepted != "boolean" || typeof n.duplicate != "boolean")
    return;
  const t = n.analysisResult;
  if (!(t && (!["SCAM", "SUSPICIOUS", "SAFE", "UNCERTAIN"].includes(t.verdict) || typeof t.scam_type != "string" || !Array.isArray(t.red_flags) || t.red_flags.length > 3 || typeof t.next_step != "string" || t.source !== "browser_dom_reserved_for_future_use" || typeof t.confidence != "number" || !Number.isFinite(t.confidence) || t.confidence < 0 || t.confidence > 1)))
    return n;
}
async function m(e, n, t, a = chrome.runtime) {
  try {
    const c = await a.sendNativeMessage(
      s,
      y(e, n, t)
    );
    return l(c) ?? {
      schemaVersion: 1,
      connectionState: "unavailable",
      accepted: !1,
      duplicate: !1,
      errorCode: "invalid_native_response"
    };
  } catch {
    return {
      schemaVersion: 1,
      connectionState: "app_not_running",
      accepted: !1,
      duplicate: !1,
      errorCode: "native_host_unreachable"
    };
  }
}
async function x(e = chrome.runtime) {
  const n = {
    schemaVersion: 1,
    type: "open_app",
    requestId: d(),
    browser: u()
  };
  try {
    const t = l(
      await e.sendNativeMessage(s, n)
    );
    return t?.connectionState === "connected" && t.accepted;
  } catch {
    return !1;
  }
}
const i = "pausedOrigins", o = new v();
function S(e) {
  if (e.tab?.id === void 0 || e.tab.windowId === void 0) return;
  const n = `${e.tab.id}:${e.frameId ?? 0}`, t = String(e.tab.windowId);
  return { identity: `${t}:${n}`, tabID: n, windowID: t };
}
async function p() {
  const n = (await chrome.storage.local.get(i))[i];
  return new Set(Array.isArray(n) ? n.filter((t) => typeof t == "string") : []);
}
async function b(e, n) {
  const t = await p();
  n ? t.add(e) : t.delete(e), await chrome.storage.local.set({ [i]: Array.from(t).sort() });
}
async function f(e, n) {
  try {
    return await chrome.tabs.sendMessage(e, n);
  } catch {
    return;
  }
}
async function w(e, n) {
  if (e.type === "PAGE_STATE") {
    const t = S(n), a = e.state.source === h;
    if (!t || !a || !e.state.normalizedContentHash)
      return {
        accepted: !1,
        duplicate: !1,
        nativeConnection: "invalid_message"
      };
    if (o.isDuplicate(
      t.identity,
      e.state.normalizedContentHash
    ))
      return {
        accepted: !1,
        duplicate: !0,
        nativeConnection: "connected"
      };
    const r = await m(e.state, t.tabID, t.windowID);
    return (r.connectionState !== "connected" || !r.accepted) && o.clear(t.identity), {
      accepted: r.accepted,
      duplicate: r.duplicate,
      nativeConnection: r.connectionState,
      requestId: r.requestId,
      route: r.route,
      analysisResult: r.analysisResult,
      errorCode: r.errorCode
    };
  }
  if (e.type === "GET_SITE_PAUSED")
    return { paused: (await p()).has(e.origin) };
  if (e.type === "SET_SITE_PAUSED")
    return await b(e.origin, e.paused), e.tabId !== void 0 && await f(e.tabId, { type: "PAUSE_CHANGED", paused: e.paused }), { paused: e.paused };
  if (e.type === "OPEN_APP")
    return { opened: await x() };
}
chrome.runtime.onMessage.addListener((e, n, t) => (w(e, n).then(t, () => t(void 0)), !0));
chrome.tabs.onActivated.addListener(({ tabId: e }) => {
  f(e, { type: "SCAN_PAGE", trigger: "active_tab" });
});
chrome.tabs.onRemoved.addListener((e, { windowId: n }) => {
  o.clear(`${n}:${e}:0`);
});
