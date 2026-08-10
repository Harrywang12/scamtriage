/**
 * Hand corrections applied on top of every whisper transcript.
 *
 * They live here rather than in the generated JSON so that re-running
 * scripts/transcribe.mjs does not quietly undo them. Whisper's mistakes on
 * these clips are stable, so each entry is expected to keep matching.
 *
 * A `find` is matched against the transcript's tokens joined end to end, and
 * the matched run of tokens is replaced by a single token covering the same
 * span of time. Keep the finds short — one phrase, not a sentence — so a token
 * never ends up long enough to hold a subtitle line on its own.
 */
export const CORRECTIONS = {
  submission: [
    // Whisper hears the product name as one word, and drops the tense here.
    { find: " we build ScamTriage", to: " we built Scam Triage" },
    { find: " ScamTriage app", to: " Scam Triage app" },
    // "scan" and "scam" are near-homophones and this section is about both, so
    // whisper picks the wrong one where the app is doing the scanning.
    { find: " live scan detection", to: " live scam detection" },
    // The name of a tab in the app, so it is capitalised on screen.
    { find: " the protect tab", to: " the Protect tab" },
  ],
};

export const applyCorrections = (name, captions) => {
  let out = captions;

  for (const { find, to } of CORRECTIONS[name] ?? []) {
    const start = out.findIndex((_, i) =>
      out
        .slice(i)
        .reduce(
          (acc, c) => (acc.length >= find.length ? acc : acc + c.text),
          "",
        )
        .startsWith(find),
    );

    if (start === -1) {
      throw new Error(
        `${name}: correction ${JSON.stringify(find)} no longer matches`,
      );
    }

    let end = start;
    let seen = "";
    while (seen.length < find.length) {
      seen += out[end].text;
      end++;
    }

    const span = out.slice(start, end);
    out = [
      ...out.slice(0, start),
      {
        text: to + seen.slice(find.length),
        startMs: span[0].startMs,
        endMs: span[span.length - 1].endMs,
        timestampMs: span[0].timestampMs,
        confidence: Math.min(...span.map((c) => c.confidence ?? 1)),
      },
      ...out.slice(end),
    ];
  }

  return out;
};
