const f = "browser_dom_reserved_for_future_use";
class h {
  hashes = /* @__PURE__ */ new Map();
  isDuplicate(n, t) {
    return this.hashes.get(n) === t ? !0 : (this.hashes.set(n, t), !1);
  }
  clear(n) {
    n === void 0 ? this.hashes.clear() : this.hashes.delete(n);
  }
}
const c = "com.scamtriage.nativehost";
function s() {
  return globalThis.crypto?.randomUUID ? globalThis.crypto.randomUUID() : "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/gu, (e) => {
    const n = Math.floor(Math.random() * 16);
    return (e === "x" ? n : n & 3 | 8).toString(16);
  });
}
function v(e, n, t = u()) {
  return {
    schemaVersion: 1,
    type: "analyze_page",
    requestId: s(),
    browser: t,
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
function y(e) {
  return ["connected", "app_not_running", "invalid_message", "unavailable"].includes(
    String(e)
  );
}
function d(e) {
  if (!e || typeof e != "object") return;
  const n = e;
  if (n.schemaVersion !== 1 || !y(n.connectionState) || typeof n.accepted != "boolean" || typeof n.duplicate != "boolean")
    return;
  const t = n.analysisResult;
  if (!(t && (!["SCAM", "SUSPICIOUS", "SAFE", "UNCERTAIN"].includes(t.verdict) || typeof t.scam_type != "string" || !Array.isArray(t.red_flags) || t.red_flags.length > 3 || typeof t.next_step != "string" || t.source !== "browser_dom_reserved_for_future_use" || typeof t.confidence != "number" || !Number.isFinite(t.confidence) || t.confidence < 0 || t.confidence > 1)))
    return n;
}
async function _(e, n, t = chrome.runtime) {
  try {
    const a = await t.sendNativeMessage(
      c,
      v(e, n)
    );
    return d(a) ?? {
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
async function m(e = chrome.runtime) {
  const n = {
    schemaVersion: 1,
    type: "open_app",
    requestId: s(),
    browser: u()
  };
  try {
    const t = d(
      await e.sendNativeMessage(c, n)
    );
    return t?.connectionState === "connected" && t.accepted;
  } catch {
    return !1;
  }
}
const i = "pausedOrigins", o = new h();
function x(e) {
  if (e.tab?.id !== void 0)
    return `${e.tab.id}:${e.frameId ?? 0}`;
}
async function l() {
  const n = (await chrome.storage.local.get(i))[i];
  return new Set(Array.isArray(n) ? n.filter((t) => typeof t == "string") : []);
}
async function S(e, n) {
  const t = await l();
  n ? t.add(e) : t.delete(e), await chrome.storage.local.set({ [i]: Array.from(t).sort() });
}
async function p(e, n) {
  try {
    return await chrome.tabs.sendMessage(e, n);
  } catch {
    return;
  }
}
async function g(e, n) {
  if (e.type === "PAGE_STATE") {
    const t = x(n), a = e.state.source === f;
    if (!t || !a || !e.state.normalizedContentHash)
      return {
        accepted: !1,
        duplicate: !1,
        nativeConnection: "invalid_message"
      };
    if (o.isDuplicate(t, e.state.normalizedContentHash))
      return {
        accepted: !1,
        duplicate: !0,
        nativeConnection: "connected"
      };
    const r = await _(e.state, t);
    return (r.connectionState !== "connected" || !r.accepted) && o.clear(t), {
      accepted: r.accepted,
      duplicate: r.duplicate,
      nativeConnection: r.connectionState,
      requestId: r.requestId,
      route: r.route,
      analysisResult: r.analysisResult
    };
  }
  if (e.type === "GET_SITE_PAUSED")
    return { paused: (await l()).has(e.origin) };
  if (e.type === "SET_SITE_PAUSED")
    return await S(e.origin, e.paused), e.tabId !== void 0 && await p(e.tabId, { type: "PAUSE_CHANGED", paused: e.paused }), { paused: e.paused };
  if (e.type === "OPEN_APP")
    return { opened: await m() };
}
chrome.runtime.onMessage.addListener((e, n, t) => (g(e, n).then(t, () => t(void 0)), !0));
chrome.tabs.onActivated.addListener(({ tabId: e }) => {
  p(e, { type: "SCAN_PAGE", trigger: "active_tab" });
});
chrome.tabs.onRemoved.addListener((e) => {
  o.clear(`${e}:0`);
});
