import { JSDOM } from "jsdom";
import { describe, expect, it } from "vitest";
import { classifyFormField, redactSensitiveText, sanitizeURL } from "../src/redactor";

describe("redactor", () => {
  it("redacts valid card numbers without changing amounts or phone numbers", () => {
    const input = "Pay $1,250.00, call 1-800-555-0199, card 4111 1111 1111 1111.";
    expect(redactSensitiveText(input)).toBe(
      "Pay $1,250.00, call 1-800-555-0199, card [credit-card redacted].",
    );
  });

  it("removes URL credentials and sensitive parameters", () => {
    expect(
      sanitizeURL(
        "https://alice:secret@example.test/pay?pin=1234&user_password=secret&ref=4111111111111111#password=private",
      ),
    ).toBe(
      "https://example.test/pay?pin=%5Bredacted%5D&user_password=%5Bredacted%5D&ref=%5Bcredit-card+redacted%5D#password=[redacted]",
    );
    expect(sanitizeURL("javascript:alert('private')")).toBe("javascript:[redacted]");
  });

  it("classifies sensitive fields using metadata only and excludes hidden inputs", () => {
    const document = new JSDOM(`
      <input id="password" type="password" value="secret">
      <input id="card" name="credit-card-number" value="4111111111111111">
      <input id="hidden" type="hidden" value="token">
    `).window.document;

    expect(classifyFormField(document.querySelector<HTMLInputElement>("#password")!)).toBe(
      "password",
    );
    expect(classifyFormField(document.querySelector<HTMLInputElement>("#card")!)).toBe(
      "credit_card",
    );
    expect(classifyFormField(document.querySelector<HTMLInputElement>("#hidden")!)).toBeNull();
  });
});
