import type {
  BrowserPageState,
  NativeBridgeResponse,
  NativeConnectionState,
} from "./protocol";

export const NATIVE_APPLICATION_ID = "harrisonwang.ScamTriage";

interface NativeRuntime {
  sendNativeMessage(application: string, message: unknown): Promise<unknown>;
}

export interface NativeAnalyzeRequest {
  schemaVersion: 1;
  type: "analyze_page";
  requestId: string;
  tabId: string;
  state: BrowserPageState;
}

export interface NativeOpenAppRequest {
  schemaVersion: 1;
  type: "open_app";
  requestId: string;
}

function requestID(): string {
  if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID();
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/gu, (character) => {
    const random = Math.floor(Math.random() * 16);
    const value = character === "x" ? random : (random & 0x3) | 0x8;
    return value.toString(16);
  });
}

export function createNativeAnalyzeRequest(
  state: BrowserPageState,
  tabID: string,
): NativeAnalyzeRequest {
  return {
    schemaVersion: 1,
    type: "analyze_page",
    requestId: requestID(),
    tabId: tabID,
    state,
  };
}

function isConnectionState(value: unknown): value is NativeConnectionState {
  return ["connected", "app_not_running", "invalid_message", "unavailable"].includes(
    String(value),
  );
}

export function validateNativeResponse(value: unknown): NativeBridgeResponse | undefined {
  if (!value || typeof value !== "object") return undefined;
  const candidate = value as Partial<NativeBridgeResponse>;
  if (
    candidate.schemaVersion !== 1 ||
    !isConnectionState(candidate.connectionState) ||
    typeof candidate.accepted !== "boolean" ||
    typeof candidate.duplicate !== "boolean"
  ) {
    return undefined;
  }
  const result = candidate.analysisResult;
  if (
    result &&
    (!['SCAM', 'SUSPICIOUS', 'SAFE', 'UNCERTAIN'].includes(result.verdict) ||
      typeof result.scam_type !== "string" ||
      !Array.isArray(result.red_flags) ||
      result.red_flags.length > 3 ||
      typeof result.next_step !== "string" ||
      result.source !== "browser_dom_reserved_for_future_use" ||
      typeof result.confidence !== "number" ||
      !Number.isFinite(result.confidence) ||
      result.confidence < 0 ||
      result.confidence > 1)
  ) {
    return undefined;
  }
  return candidate as NativeBridgeResponse;
}

export async function analyzeWithNativeApp(
  state: BrowserPageState,
  tabID: string,
  runtime: NativeRuntime = chrome.runtime,
): Promise<NativeBridgeResponse> {
  try {
    const response = await runtime.sendNativeMessage(
      NATIVE_APPLICATION_ID,
      createNativeAnalyzeRequest(state, tabID),
    );
    return (
      validateNativeResponse(response) ?? {
        schemaVersion: 1,
        connectionState: "unavailable",
        accepted: false,
        duplicate: false,
        errorCode: "invalid_native_response",
      }
    );
  } catch {
    return {
      schemaVersion: 1,
      connectionState: "app_not_running",
      accepted: false,
      duplicate: false,
      errorCode: "native_host_unreachable",
    };
  }
}

export async function requestOpenApp(
  runtime: NativeRuntime = chrome.runtime,
): Promise<boolean> {
  const request: NativeOpenAppRequest = {
    schemaVersion: 1,
    type: "open_app",
    requestId: requestID(),
  };
  try {
    const response = validateNativeResponse(
      await runtime.sendNativeMessage(NATIVE_APPLICATION_ID, request),
    );
    return response?.connectionState === "connected" && response.accepted;
  } catch {
    return false;
  }
}
