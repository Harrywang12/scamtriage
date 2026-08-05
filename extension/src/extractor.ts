import { normalizeText, type ExtractedPageContent, type FormFieldMetadata } from "./protocol";
import {
  classifyFormField,
  redactSensitiveText,
  sanitizeURL,
} from "./redactor";

export const DEFAULT_MAX_TEXT_LENGTH = 50_000;
const DEFAULT_MAX_LINKS = 250;
const DEFAULT_MAX_FORM_FIELDS = 100;
const MESSAGE_LIKE_SELECTOR = [
  "main",
  "article",
  "[role='main']",
  "[role='dialog']",
  "[role='alert']",
  "[role='log']",
  "[aria-live]",
  "[class*='message' i]",
  "[class*='email' i]",
  "[class*='content' i]",
].join(",");
const EXCLUDED_TEXT_ANCESTOR =
  "script,style,noscript,template,svg,canvas,input,textarea,select,option";

export interface ExtractorOptions {
  maxTextLength?: number;
  maxLinks?: number;
  maxFormFields?: number;
}

function hiddenByStyle(element: Element): boolean {
  const view = element.ownerDocument.defaultView;
  if (!view) return false;
  const style = view.getComputedStyle(element);
  return (
    style.display === "none" ||
    style.visibility === "hidden" ||
    style.visibility === "collapse" ||
    style.opacity === "0"
  );
}

export function isElementVisible(element: Element): boolean {
  if (element.matches("input[type='hidden'],[hidden],[inert],[aria-hidden='true']")) {
    return false;
  }
  let current: Element | null = element;
  while (current) {
    if (current.matches("[hidden],[inert],[aria-hidden='true']") || hiddenByStyle(current)) {
      return false;
    }
    current = current.parentElement;
  }
  return true;
}

function collectTextNodes(
  root: Element,
  excludedRoots: ReadonlySet<Element>,
  append: (text: string) => boolean,
): boolean {
  const document = root.ownerDocument;
  const nodeFilter = document.defaultView?.NodeFilter;
  if (!nodeFilter) return false;
  const walker = document.createTreeWalker(root, nodeFilter.SHOW_TEXT);
  let node = walker.nextNode();
  while (node) {
    const parent = node.parentElement;
    if (
      parent &&
      isElementVisible(parent) &&
      !parent.closest(EXCLUDED_TEXT_ANCESTOR) &&
      !Array.from(excludedRoots).some((excluded) => excluded.contains(parent))
    ) {
      const text = redactSensitiveText(normalizeText(node.textContent ?? ""));
      if (text && !append(text)) return true;
    }
    node = walker.nextNode();
  }
  return false;
}

function extractVisibleText(document: Document, maximumLength: number): {
  text: string;
  truncated: boolean;
} {
  const chunks: string[] = [];
  const seen = new Set<string>();
  let length = 0;
  let truncated = false;
  const append = (text: string): boolean => {
    if (seen.has(text)) return true;
    seen.add(text);
    const separatorLength = chunks.length === 0 ? 0 : 1;
    const remaining = maximumLength - length - separatorLength;
    if (remaining <= 0) {
      truncated = true;
      return false;
    }
    if (text.length > remaining) {
      chunks.push(text.slice(0, remaining));
      length = maximumLength;
      truncated = true;
      return false;
    }
    chunks.push(text);
    length += separatorLength + text.length;
    return true;
  };

  const priorityRoots: Element[] = [];
  for (const candidate of Array.from(document.querySelectorAll(MESSAGE_LIKE_SELECTOR))) {
    if (
      isElementVisible(candidate) &&
      !priorityRoots.some((existing) => existing.contains(candidate))
    ) {
      priorityRoots.push(candidate);
    }
  }
  for (const root of priorityRoots) {
    if (collectTextNodes(root, new Set(), append)) {
      return { text: chunks.join(" "), truncated };
    }
  }
  if (document.body) {
    collectTextNodes(document.body, new Set(priorityRoots), append);
  }
  return { text: chunks.join(" "), truncated };
}

function extractLinks(document: Document, maximum: number) {
  const links = [];
  for (const anchor of Array.from(document.querySelectorAll<HTMLAnchorElement>("a[href]"))) {
    if (!isElementVisible(anchor)) continue;
    const text = redactSensitiveText(normalizeText(anchor.textContent ?? ""));
    if (!text) continue;
    links.push({
      text,
      destination: sanitizeURL(anchor.getAttribute("href") ?? "", document.location.href),
    });
    if (links.length === maximum) break;
  }
  return links;
}

function extractFormFields(document: Document, maximum: number): FormFieldMetadata[] {
  const fields: FormFieldMetadata[] = [];
  for (const field of Array.from(
    document.querySelectorAll<HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement>(
      "input,textarea,select",
    ),
  )) {
    if (!isElementVisible(field)) continue;
    const type = classifyFormField(field);
    if (!type) continue;
    fields.push({ type, present: true });
    if (fields.length === maximum) break;
  }
  return fields;
}

function extractSubmitLabels(document: Document): string[] {
  const labels = new Set<string>();
  const controls = document.querySelectorAll<HTMLElement>(
    "button[type='submit'],button:not([type]),input[type='submit'],input[type='image']",
  );
  for (const control of Array.from(controls)) {
    if (!isElementVisible(control)) continue;
    const inputLabel = control.tagName.toLocaleLowerCase("en-US") === "input"
      ? control.getAttribute("value") ?? ""
      : "";
    const label = redactSensitiveText(
      normalizeText(inputLabel || control.textContent || control.getAttribute("aria-label") || ""),
    );
    if (label) labels.add(label);
  }
  return Array.from(labels);
}

export function extractPage(
  document: Document,
  options: ExtractorOptions = {},
): ExtractedPageContent {
  const maximumTextLength = options.maxTextLength ?? DEFAULT_MAX_TEXT_LENGTH;
  const visible = extractVisibleText(document, maximumTextLength);
  return {
    url: sanitizeURL(document.location.href),
    title: redactSensitiveText(normalizeText(document.title)),
    visibleText: visible.text,
    links: extractLinks(document, options.maxLinks ?? DEFAULT_MAX_LINKS),
    formFields: extractFormFields(document, options.maxFormFields ?? DEFAULT_MAX_FORM_FIELDS),
    submitButtonLabels: extractSubmitLabels(document),
    truncated: visible.truncated,
  };
}
