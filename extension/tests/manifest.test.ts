import { readFile } from "node:fs/promises";
import { createHash } from "node:crypto";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const extensionRoot = new URL("../", import.meta.url);

describe("extension privacy boundary", () => {
  it("uses the minimal Manifest V3 permissions needed for the native bridge", async () => {
    const manifestPath = fileURLToPath(new URL("manifest.json", extensionRoot));
    const manifest = JSON.parse(await readFile(manifestPath, "utf8")) as {
      manifest_version: number;
      permissions: string[];
      key: string;
      background: { service_worker: string };
      content_scripts: Array<{ js: string[] }>;
    };

    expect(manifest.manifest_version).toBe(3);
    expect((manifest as { default_locale?: string }).default_locale).toBe("en");
    expect(manifest.permissions).toEqual(["activeTab", "storage", "nativeMessaging"]);
    expect(manifest.permissions).not.toEqual(
      expect.arrayContaining(["cookies", "history"]),
    );
    expect(manifest.background.service_worker).toBe("background.js");
    expect(manifest.content_scripts[0]?.js).toEqual(["content.js"]);

    const digest = createHash("sha256")
      .update(Buffer.from(manifest.key, "base64"))
      .digest()
      .subarray(0, 16);
    const extensionID = Array.from(digest, (byte) =>
      String.fromCharCode(97 + (byte >> 4), 97 + (byte & 15)),
    ).join("");
    expect(extensionID).toBe("odjlembgkkdahelpkifjkjejpnioicna");

    const nativeHostManifest = JSON.parse(
      await readFile(
        fileURLToPath(
          new URL("../chrome-host/manifests/com.scamtriage.nativehost.dev.json", extensionRoot),
        ),
        "utf8",
      ),
    ) as {
      name: string;
      path: string;
      type: string;
      allowed_origins: string[];
    };
    expect(nativeHostManifest.name).toBe("com.scamtriage.nativehost");
    expect(nativeHostManifest.type).toBe("stdio");
    expect(nativeHostManifest.path.startsWith("/")).toBe(true);
    expect(nativeHostManifest.allowed_origins).toEqual([`chrome-extension://${extensionID}/`]);
  });

  it("packages the shared scripts for Safari with native messaging enabled", async () => {
    const manifestPath = fileURLToPath(new URL("safari-manifest.json", extensionRoot));
    const manifest = JSON.parse(await readFile(manifestPath, "utf8")) as {
      permissions: string[];
      background: { scripts: string[] };
      content_scripts: Array<{ js: string[] }>;
    };

    expect(manifest.permissions).toContain("nativeMessaging");
    expect(manifest.background.scripts).toEqual(["background.js"]);
    expect(manifest.content_scripts[0]?.js).toEqual(["content.js"]);
  });

  it("contains no network, browsing-data, HTML serialization, or native-message APIs", async () => {
    const sourceNames = [
      "background.ts",
      "content.ts",
      "extractor.ts",
      "mutation-observer.ts",
      "protocol.ts",
      "redactor.ts",
    ];
    const source = (
      await Promise.all(
        sourceNames.map((name) => readFile(fileURLToPath(new URL(`src/${name}`, extensionRoot)), "utf8")),
      )
    ).join("\n");

    for (const forbidden of [
      "fetch(",
      "XMLHttpRequest",
      "WebSocket",
      "document.cookie",
      "chrome.cookies",
      "chrome.history",
      ".innerHTML",
      ".outerHTML",
      "connectNative",
    ]) {
      expect(source).not.toContain(forbidden);
    }
  });
});
