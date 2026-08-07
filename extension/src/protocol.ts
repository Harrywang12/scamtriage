export const PAGE_STATE_SCHEMA_VERSION = 1 as const;
export const BROWSER_SOURCE = "browser_dom_reserved_for_future_use" as const;

export type ScanTrigger =
  | "initial_load"
  | "active_tab"
  | "visibility_change"
  | "history_state"
  | "meaningful_dom_change"
  | "manual_scan";

export interface VisibleLink {
  text: string;
  destination: string;
}

export interface FormFieldMetadata {
  type: string;
  present: true;
}

export interface ExtractedPageContent {
  url: string;
  title: string;
  visibleText: string;
  links: VisibleLink[];
  formFields: FormFieldMetadata[];
  submitButtonLabels: string[];
  truncated: boolean;
}

export interface BrowserPageState extends ExtractedPageContent {
  schemaVersion: typeof PAGE_STATE_SCHEMA_VERSION;
  source: typeof BROWSER_SOURCE;
  capturedAt: string;
  trigger: ScanTrigger;
  normalizedContentHash: string;
}

export type NativeConnectionState =
  | "connected"
  | "app_not_running"
  | "invalid_message"
  | "unavailable";

export interface AnalysisRedFlagPayload {
  quote: string;
  reason: string;
  start_seconds?: number;
  end_seconds?: number;
}

export interface ScamAnalysisResultPayload {
  verdict: "SCAM" | "SUSPICIOUS" | "SAFE" | "UNCERTAIN";
  scam_type: string;
  red_flags: AnalysisRedFlagPayload[];
  next_step: string;
  language: string;
  confidence: number;
  source: typeof BROWSER_SOURCE;
  gate_categories: string[];
}

export interface NativeBridgeResponse {
  schemaVersion: 1;
  connectionState: NativeConnectionState;
  accepted: boolean;
  duplicate: boolean;
  route?: string;
  requestId?: string;
  analysisResult?: ScamAnalysisResultPayload;
  errorCode?: string;
}

/**
 * Reasons the app can accept a native-messaging connection but still decline
 * to analyze a page. All four come from the app's own monitoring controls, not
 * from the extension, so the extension can only display them, not resolve them.
 */
export type ScanBlockedReason =
  | "watching_stopped"
  | "watching_paused"
  | "application_paused"
  | "website_paused";

export function isScanBlockedReason(value: string | undefined): value is ScanBlockedReason {
  return (
    value === "watching_stopped" ||
    value === "watching_paused" ||
    value === "application_paused" ||
    value === "website_paused"
  );
}

export interface PageStatus {
  connected: boolean;
  nativeConnection: NativeConnectionState;
  origin: string;
  paused: boolean;
  lastHash?: string;
  lastScanAt?: string;
  blockedReason?: ScanBlockedReason;
}

export type ContentCommand =
  | { type: "SCAN_PAGE"; trigger: ScanTrigger }
  | { type: "GET_PAGE_STATUS" }
  | { type: "PAUSE_CHANGED"; paused: boolean };

export type BackgroundMessage =
  | { type: "PAGE_STATE"; state: BrowserPageState }
  | { type: "GET_SITE_PAUSED"; origin: string }
  | { type: "SET_SITE_PAUSED"; origin: string; paused: boolean; tabId?: number }
  | { type: "OPEN_APP" };

export interface PageStateAcknowledgement {
  accepted: boolean;
  duplicate: boolean;
  nativeConnection: NativeConnectionState;
  requestId?: string;
  route?: string;
  analysisResult?: ScamAnalysisResultPayload;
  errorCode?: string;
}

export function normalizeText(value: string): string {
  return value.normalize("NFC").replace(/\s+/gu, " ").trim();
}

function canonicalContent(content: ExtractedPageContent): string {
  return JSON.stringify({
    url: normalizeText(content.url),
    title: normalizeText(content.title).toLocaleLowerCase("en-US"),
    visibleText: normalizeText(content.visibleText).toLocaleLowerCase("en-US"),
    links: content.links.map((link) => ({
      text: normalizeText(link.text).toLocaleLowerCase("en-US"),
      destination: normalizeText(link.destination),
    })),
    formFields: content.formFields.map((field) => field.type.toLocaleLowerCase("en-US")),
    submitButtonLabels: content.submitButtonLabels.map((label) =>
      normalizeText(label).toLocaleLowerCase("en-US"),
    ),
    truncated: content.truncated,
  });
}

function fallbackHash(value: string): string {
  let hash = 0xcbf29ce484222325n;
  const prime = 0x100000001b3n;
  for (const byte of new TextEncoder().encode(value)) {
    hash ^= BigInt(byte);
    hash = BigInt.asUintN(64, hash * prime);
  }
  return `fnv1a64:${hash.toString(16).padStart(16, "0")}`;
}

export async function hashPageContent(content: ExtractedPageContent): Promise<string> {
  const canonical = canonicalContent(content);
  if (globalThis.crypto?.subtle) {
    const digest = await globalThis.crypto.subtle.digest(
      "SHA-256",
      new TextEncoder().encode(canonical),
    );
    return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join(
      "",
    );
  }
  return fallbackHash(canonical);
}

export class DuplicateStateTracker<Key> {
  private readonly hashes = new Map<Key, string>();

  isDuplicate(key: Key, hash: string): boolean {
    if (this.hashes.get(key) === hash) {
      return true;
    }
    this.hashes.set(key, hash);
    return false;
  }

  clear(key?: Key): void {
    if (key === undefined) {
      this.hashes.clear();
    } else {
      this.hashes.delete(key);
    }
  }
}
