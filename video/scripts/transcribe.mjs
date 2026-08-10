/**
 * Transcribes the submission video into src/captions/submission.json.
 *
 * The cut is transcribed as one file rather than clip by clip, because the
 * subtitles are laid over public/submission-base.mp4 itself — the finished
 * export, not the beats it was assembled from. Timing the captions against the
 * same file they are drawn on is what keeps them in sync with no offsets to
 * maintain anywhere.
 *
 *   node scripts/transcribe.mjs
 */
import { execSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import {
  downloadWhisperModel,
  installWhisperCpp,
  toCaptions,
  transcribe,
} from "@remotion/install-whisper-cpp";
import { applyCorrections } from "./caption-corrections.mjs";

const ROOT = path.join(import.meta.dirname, "..");
const WHISPER = path.join(ROOT, "whisper.cpp");
const OUT = path.join(ROOT, "src", "captions");
const TMP = path.join(ROOT, "node_modules", ".cache", "transcribe");
const VERSION = "1.5.5";
const MODEL = "medium.en";

const CLIP = "submission-base.mp4";
const NAME = "submission";

await installWhisperCpp({ to: WHISPER, version: VERSION });
await downloadWhisperModel({ model: MODEL, folder: WHISPER });

fs.mkdirSync(OUT, { recursive: true });
fs.mkdirSync(TMP, { recursive: true });

const wav = path.join(TMP, `${NAME}.wav`);

// whisper.cpp only reads 16kHz mono wav.
execSync(
  `ffmpeg -y -v error -i ${JSON.stringify(
    path.join(ROOT, "public", CLIP),
  )} -ar 16000 -ac 1 ${JSON.stringify(wav)}`,
);

const whisperCppOutput = await transcribe({
  model: MODEL,
  whisperPath: WHISPER,
  whisperCppVersion: VERSION,
  inputPath: wav,
  tokenLevelTimestamps: true,
});

const { captions } = toCaptions({ whisperCppOutput });
const corrected = applyCorrections(NAME, captions);

fs.writeFileSync(
  path.join(OUT, `${NAME}.json`),
  JSON.stringify(corrected, null, 2),
);
console.log(`${NAME}: ${corrected.length} tokens`);
