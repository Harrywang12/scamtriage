import { normalizeText } from "./protocol";

const SENSITIVE_PARAMETER = /(?:^|[-_.])(?:password|passwd|pwd|passcode|pin|card(?:.?number)?|credit.?card(?:.?number)?|cc(?:.?number)?|cvv|cvc)(?:$|[-_.])/iu;
const CARD_CANDIDATE = /(?:\d[ -]?){13,19}/gu;
const CREDIT_CARD_FIELD = /(?:credit|debit|card.?number|cc.?num|pan)(?:$|[-_\s])/iu;

function passesLuhn(candidate: string): boolean {
  const digits = candidate.replace(/\D/gu, "");
  if (digits.length < 13 || digits.length > 19) {
    return false;
  }
  let sum = 0;
  let doubleDigit = false;
  for (let index = digits.length - 1; index >= 0; index -= 1) {
    let digit = Number(digits[index]);
    if (doubleDigit) {
      digit *= 2;
      if (digit > 9) digit -= 9;
    }
    sum += digit;
    doubleDigit = !doubleDigit;
  }
  return sum % 10 === 0;
}

export function redactSensitiveText(value: string): string {
  return value.replace(CARD_CANDIDATE, (candidate) =>
    passesLuhn(candidate) ? "[credit-card redacted]" : candidate,
  );
}

export function sanitizeURL(value: string, baseURL?: string): string {
  try {
    const url = new URL(value, baseURL);
    if (url.protocol === "javascript:" || url.protocol === "data:") {
      return `${url.protocol}[redacted]`;
    }
    url.username = "";
    url.password = "";
    for (const [name, parameterValue] of Array.from(url.searchParams.entries())) {
      if (SENSITIVE_PARAMETER.test(name)) {
        url.searchParams.set(name, "[redacted]");
      } else {
        url.searchParams.set(name, redactSensitiveText(parameterValue));
      }
    }
    url.hash = redactSensitiveText(
      url.hash.replace(
        /((?:^|[?&#])(?:password|passwd|pwd|passcode|pin|card(?:.?number)?|credit.?card(?:.?number)?|cc(?:.?number)?|cvv|cvc)=)[^&]*/giu,
        "$1[redacted]",
      ),
    );
    return url.toString();
  } catch {
    return redactSensitiveText(value);
  }
}

export function classifyFormField(
  field: HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement,
): string | null {
  const tagName = field.tagName.toLocaleLowerCase("en-US");
  const inputType = tagName === "input" ? field.getAttribute("type")?.toLocaleLowerCase("en-US") || "text" : "";
  if (tagName === "input" && inputType === "hidden") {
    return null;
  }

  const autocomplete = normalizeText(field.getAttribute("autocomplete") ?? "").toLocaleLowerCase(
    "en-US",
  );
  const identity = `${field.getAttribute("name") ?? ""} ${field.id}`;
  if (
    (tagName === "input" && inputType === "password") ||
    autocomplete.includes("password")
  ) {
    return "password";
  }
  if (autocomplete.startsWith("cc-") || CREDIT_CARD_FIELD.test(identity)) {
    return "credit_card";
  }
  if (tagName === "textarea") {
    return "textarea";
  }
  if (tagName === "select") {
    return field.hasAttribute("multiple") ? "select-multiple" : "select-one";
  }
  return inputType || "text";
}
