const englishMessages = {
  extension_name: "Scam Triage",
  private_page_scanner: "Private page scanner",
  checking_this_page: "Checking this page…",
  no_page_content_leaves: "No page content leaves your device.",
  scan_this_page: "Scan this page",
  pause_on_website: "Pause on this website",
  resume_on_website: "Resume on this website",
  open_scam_triage: "Open Scam Triage",
  visible_content_only: "Visible content only · processed locally",
  unavailable_on_page: "Unavailable on this page",
  scam_triage_connected: "Scam Triage connected",
  scam_triage_not_running: "Scam Triage is not running",
  local_connection_unavailable: "Local connection unavailable",
  scanning_paused_detail: "Scanning is paused for this website.",
  connected_detail: "Connected to Scam Triage for private local analysis.",
  open_app_then_scan_detail: "Open Scam Triage, then scan this page again.",
  connection_unavailable_detail: "The local app connection is currently unavailable.",
  regular_webpage_detail: "Open a regular webpage to scan visible content.",
  watching_stopped_detail: "Start Watching in Scam Triage, then scan this page again.",
  watching_paused_detail: "Watching is paused in Scam Triage. Resume it, then scan this page again.",
  application_paused_detail: "Scam Triage is not watching this browser right now.",
  website_paused_detail: "Scam Triage has scanning paused for this website.",
  automatic_alert_notice:
    "Scam Triage also checks pages automatically. A banner appears on the page itself if something looks suspicious — you do not need to click Scan.",
  open_full_explanation: "Open Full Explanation",
  dismiss: "Dismiss",
  verdict_scam: "Scam",
  verdict_suspicious: "Suspicious",
  verdict_safe: "Safe",
  verdict_uncertain: "Uncertain",
} as const;

export type MessageKey = keyof typeof englishMessages;

function browserMessage(key: MessageKey): string {
  if (typeof chrome === "undefined" || !chrome.i18n?.getMessage) return "";
  return chrome.i18n.getMessage(key);
}

export function message(key: MessageKey): string {
  return browserMessage(key) || englishMessages[key];
}

export function browserUILanguage(): string {
  if (typeof chrome === "undefined" || !chrome.i18n?.getUILanguage) return "en";
  return chrome.i18n.getUILanguage() || "en";
}

export function directionForLanguage(language: string): "ltr" | "rtl" {
  return /^ar(?:-|$)/iu.test(language) ? "rtl" : "ltr";
}

export function localizeDocument(document: Document): void {
  const language = browserUILanguage();
  document.documentElement.lang = language;
  document.documentElement.dir = directionForLanguage(language);
  for (const element of document.querySelectorAll<HTMLElement>("[data-i18n]")) {
    const key = element.dataset.i18n as MessageKey | undefined;
    if (key && key in englishMessages) element.textContent = message(key);
  }
}
