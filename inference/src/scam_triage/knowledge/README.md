# Scam Triage knowledge pack

`knowledge-pack.json` is the versioned, offline guidance pack used to ground local model prompts.
Version 1.0.0 was source-verified on 2026-08-06 against the official Canadian URLs stored in each
record. In this schema, `source_date` is the page's published/modified date when the page exposes a
clear date; otherwise it is the date on which the current page content was verified.

Every release must:

1. validate the pack with the Python tests;
2. open and review each official source URL;
3. update the review date and pack version when content changes;
4. obtain native-speaker review before claiming translated guidance as supported;
5. keep URLs out of model-generated recommendations unless the URL was present in the user input.

The runtime selects at most three relevant records. It sends bounded summaries and safe-action
templates to the local model, never captured content to this directory, and never updates the pack
over the network.
