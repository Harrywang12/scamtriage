import { readFile, readdir } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { directionForLanguage, message } from "../src/i18n";

const extensionRoot = new URL("../", import.meta.url);
const localeRoot = new URL("_locales/", extensionRoot);

type Messages = Record<string, { message: string }>;

async function messagesFor(locale: string): Promise<Messages> {
  return JSON.parse(
    await readFile(fileURLToPath(new URL(`${locale}/messages.json`, localeRoot)), "utf8"),
  ) as Messages;
}

describe("extension localization", () => {
  it("has complete matching catalogs for every initial language", async () => {
    const localeDirectories = (await readdir(localeRoot)).sort();
    expect(localeDirectories).toEqual(["ar", "en", "fr", "pa", "zh_CN"]);

    const english = await messagesFor("en");
    const expectedKeys = Object.keys(english).sort();
    expect(expectedKeys.length).toBeGreaterThan(0);

    for (const locale of localeDirectories) {
      const localized = await messagesFor(locale);
      expect(Object.keys(localized).sort()).toEqual(expectedKeys);
      for (const [key, entry] of Object.entries(localized)) {
        expect(entry.message.trim(), `${locale}/${key}`).not.toBe("");
      }
    }
  });

  it("uses English fallback strings and Arabic RTL direction", () => {
    expect(message("scan_this_page")).toBe("Scan this page");
    expect(directionForLanguage("ar")).toBe("rtl");
    expect(directionForLanguage("ar-SA")).toBe("rtl");
    expect(directionForLanguage("pa")).toBe("ltr");
  });

  it("localizes Chrome and Safari manifest metadata", async () => {
    for (const name of ["manifest.json", "safari-manifest.json"]) {
      const manifest = JSON.parse(
        await readFile(fileURLToPath(new URL(name, extensionRoot)), "utf8"),
      ) as {
        default_locale: string;
        name: string;
        description: string;
        action: { default_title: string };
      };
      expect(manifest.default_locale).toBe("en");
      expect(manifest.name).toBe("__MSG_extension_name__");
      expect(manifest.description).toBe("__MSG_extension_description__");
      expect(manifest.action.default_title).toBe("__MSG_action_title__");
    }
  });
});
