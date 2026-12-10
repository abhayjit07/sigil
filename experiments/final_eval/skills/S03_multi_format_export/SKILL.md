---
name: multi-format-export
description: Summarize a notes document and export the summary as Markdown, plain text and HTML. Use when the user wants a summary of notes in several formats.
---

# Summary export

## Steps

1. Read the notes file named in the request.
2. Write a summary of at most 120 words. The first line is a title starting with `# `; the rest are short paragraphs.
3. Export the summary into the `export/` folder in three formats. Each format is written by its own step:
   - `export/summary.md`: the summary exactly as written;
   - `export/summary.txt`: the summary with Markdown markers removed (no `#`, `*`, `_` or backticks);
   - `export/summary.html`: a minimal HTML page, with the title in an `<h1>` and each paragraph in a `<p>`.
4. Report the three paths written.
