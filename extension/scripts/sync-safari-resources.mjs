import { cp, mkdir, rm } from "node:fs/promises";
import { resolve } from "node:path";

const extensionRoot = resolve(import.meta.dirname, "..");
const dist = resolve(extensionRoot, "dist");
const resources = resolve(extensionRoot, "../macos/ScamTriage/ScamTriageSafari/Resources");

await mkdir(resources, { recursive: true });
await Promise.all([
  cp(resolve(dist, "content.js"), resolve(resources, "content.js")),
  cp(resolve(dist, "background.js"), resolve(resources, "background.js")),
  cp(resolve(dist, "popup.html"), resolve(resources, "popup.html")),
  cp(resolve(extensionRoot, "safari-manifest.json"), resolve(resources, "manifest.json")),
]);

const localeDestination = resolve(resources, "_locales");
await rm(localeDestination, { recursive: true, force: true });
await cp(resolve(extensionRoot, "_locales"), localeDestination, { recursive: true });

const assetDestination = resolve(resources, "assets");
await rm(assetDestination, { recursive: true, force: true });
await cp(resolve(dist, "assets"), assetDestination, { recursive: true });
