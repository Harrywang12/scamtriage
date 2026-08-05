const p = "browser_dom_reserved_for_future_use";
class f {
  hashes = /* @__PURE__ */ new Map();
  isDuplicate(n, t) {
    return this.hashes.get(n) === t ? !0 : (this.hashes.set(n, t), !1);
  }
  clear(n) {
    n === void 0 ? this.hashes.clear() : this.hashes.delete(n);
  }
}
const c = "harrisonwang.ScamTriage";
function s() {
  return globalThis.crypto?.randomUUID ? globalThis.crypto.randomUUID() : "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/gu, (e) => {
    const n = Math.floor(Math.random() * 16);
    return (e === "x" ? n : n & 3 | 8).toString(16);
  });
}
function h(e, n) {
  return {
    schemaVersion: 1,
    type: "analyze_page",
    requestId: s(),
    tabId: n,
    state: e
  };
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
    const r = await t.sendNativeMessage(
      c,
      h(e, n)
    );
    return d(r) ?? {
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
async function v(e = chrome.runtime) {
  const n = {
    schemaVersion: 1,
    type: "open_app",
    requestId: s()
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
const i = "pausedOrigins", o = new f();
function x(e) {
  if (e.tab?.id !== void 0)
    return `${e.tab.id}:${e.frameId ?? 0}`;
}
async function u() {
  const n = (await chrome.storage.local.get(i))[i];
  return new Set(Array.isArray(n) ? n.filter((t) => typeof t == "string") : []);
}
async function S(e, n) {
  const t = await u();
  n ? t.add(e) : t.delete(e), await chrome.storage.local.set({ [i]: Array.from(t).sort() });
}
async function l(e, n) {
  try {
    return await chrome.tabs.sendMessage(e, n);
  } catch {
    return;
  }
}
async function A(e, n) {
  if (e.type === "PAGE_STATE") {
    const t = x(n), r = e.state.source === p;
    if (!t || !r || !e.state.normalizedContentHash)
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
    const a = await _(e.state, t);
    return (a.connectionState !== "connected" || !a.accepted) && o.clear(t), {
      accepted: a.accepted,
      duplicate: a.duplicate,
      nativeConnection: a.connectionState,
      requestId: a.requestId,
      route: a.route,
      analysisResult: a.analysisResult
    };
  }
  if (e.type === "GET_SITE_PAUSED")
    return { paused: (await u()).has(e.origin) };
  if (e.type === "SET_SITE_PAUSED")
    return await S(e.origin, e.paused), e.tabId !== void 0 && await l(e.tabId, { type: "PAUSE_CHANGED", paused: e.paused }), { paused: e.paused };
  if (e.type === "OPEN_APP")
    return { opened: await v() };
}
chrome.runtime.onMessage.addListener((e, n, t) => (A(e, n).then(t, () => t(void 0)), !0));
chrome.tabs.onActivated.addListener(({ tabId: e }) => {
  l(e, { type: "SCAN_PAGE", trigger: "active_tab" });
});
chrome.tabs.onRemoved.addListener((e) => {
  o.clear(`${e}:0`);
});
