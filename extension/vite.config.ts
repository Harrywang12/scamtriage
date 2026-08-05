import { copyFile, cp, mkdir, rm } from "node:fs/promises";
import { resolve } from "node:path";
import { defineConfig, type Plugin, type UserConfig } from "vite";

const root = resolve(import.meta.dirname);
const outputDirectory = resolve(root, "dist");

function copyManifest(): Plugin {
  return {
    name: "copy-extension-manifest",
    async closeBundle() {
      await mkdir(outputDirectory, { recursive: true });
      await copyFile(resolve(root, "manifest.json"), resolve(outputDirectory, "manifest.json"));
      await rm(resolve(outputDirectory, "_locales"), { recursive: true, force: true });
      await cp(resolve(root, "_locales"), resolve(outputDirectory, "_locales"), {
        recursive: true,
      });
    },
  };
}

export default defineConfig(({ mode }): UserConfig => {
  if (mode === "content") {
    return {
      build: {
        emptyOutDir: true,
        lib: {
          entry: resolve(root, "src/content.ts"),
          formats: ["iife"],
          name: "ScamTriageContent",
          fileName: () => "content.js",
        },
      },
    };
  }

  if (mode === "background") {
    return {
      build: {
        emptyOutDir: false,
        lib: {
          entry: resolve(root, "src/background.ts"),
          formats: ["es"],
          fileName: () => "background.js",
        },
      },
    };
  }

  return {
    plugins: [copyManifest()],
    build: {
      emptyOutDir: false,
      modulePreload: { polyfill: false },
      rollupOptions: {
        input: resolve(root, "popup.html"),
      },
    },
  };
});
