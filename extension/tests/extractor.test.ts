import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { JSDOM } from "jsdom";
import { describe, expect, it } from "vitest";
import { extractPage } from "../src/extractor";

async function fixture(name: string, url = "https://mail.example.test/inbox"): Promise<Document> {
  const path = fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url));
  const html = await readFile(path, "utf8");
  return new JSDOM(html, { url }).window.document;
}

describe("extractPage", () => {
  it("extracts the allowed visible page data and sensitive field metadata", async () => {
    const document = await fixture("phishing-page.html");
    const page = extractPage(document);

    expect(page.title).toBe("CRA account alert");
    expect(page.visibleText).toContain("Canada Revenue Agency — urgent notice");
    expect(page.visibleText).toContain("$1,250");
    expect(page.visibleText).toContain("1-800-555-0199");
    expect(page.links).toEqual([
      {
        text: "Verify your account now",
        destination:
          "https://payments.example.test/verify?password=%5Bredacted%5D&card=%5Bredacted%5D",
      },
    ]);
    expect(page.formFields).toEqual([
      { type: "email", present: true },
      { type: "password", present: true },
      { type: "credit_card", present: true },
      { type: "file", present: true },
    ]);
    expect(page.submitButtonLabels).toEqual(["Pay securely"]);
  });

  it("never returns hidden text, field values, scripts, file paths, or full HTML", async () => {
    const page = extractPage(await fixture("phishing-page.html"));
    const serialized = JSON.stringify(page);

    expect(serialized).not.toContain("never-extract-me");
    expect(serialized).not.toContain("hidden-token-never-extract");
    expect(serialized).not.toContain("passport.pdf");
    expect(serialized).not.toContain("script-secret-never-extract");
    expect(serialized).not.toContain("private hidden copy");
    expect(serialized).not.toContain("<main");
    expect(serialized).not.toContain("<form");
  });

  it("proves password and credit-card form values never enter the extracted payload", () => {
    const document = new JSDOM(
      `<!doctype html><main>
        <p>Visible account warning</p>
        <form>
          <input type="password" value="phase11-password-secret">
          <input name="credit-card-number" value="4111111111111111">
          <input autocomplete="cc-csc" value="123">
          <button type="submit">Continue</button>
        </form>
      </main>`,
      { url: "https://checkout.example.test/" },
    ).window.document;

    const payload = JSON.stringify(extractPage(document));

    expect(payload).not.toContain("phase11-password-secret");
    expect(payload).not.toContain("4111111111111111");
    expect(payload).not.toContain('"123"');
    expect(JSON.parse(payload).formFields).toEqual([
      { type: "password", present: true },
      { type: "credit_card", present: true },
      { type: "credit_card", present: true },
    ]);
  });

  it("prioritizes message-like text when the extraction budget is small", async () => {
    const page = extractPage(await fixture("phishing-page.html"), { maxTextLength: 85 });

    expect(page.visibleText.startsWith("Canada Revenue Agency — urgent notice")).toBe(true);
    expect(page.visibleText.length).toBeLessThanOrEqual(85);
    expect(page.visibleText).not.toContain("Community");
    expect(page.truncated).toBe(true);
  });

  it("resolves visible link destinations without reading unrelated page state", async () => {
    const page = extractPage(
      await fixture("ordinary-page.html", "https://community.example.test/events/weekend"),
    );

    expect(page.url).toBe("https://community.example.test/events/weekend");
    expect(page.links).toEqual([
      {
        text: "See the event details",
        destination: "https://community.example.test/details",
      },
    ]);
  });

  it("extracts the local offline Safari fixture", async () => {
    const page = extractPage(
      await fixture("safari-offline.html", "file:///private/tmp/safari-offline.html"),
    );

    expect(page.url).toBe("file:///private/tmp/safari-offline.html");
    expect(page.visibleText).toContain("IRCC final notice");
    expect(page.visibleText).toContain("CA$975 processing fee within 24 hours");
    expect(page.links[0]?.destination).toBe("https://ircc-payment.example.test/verify");
    expect(page.submitButtonLabels).toContain("Submit payment");
  });
});
