---
name: article-digest
description: Digest an article into a short summary and a keyword list, appended to the files the user names. Use when the user asks to digest, summarize or tag an article.
---

# Article digest

## Steps

1. Read the article file named in the request.
2. Find the two output files the request names: the **summary file** and the **keywords file**. They may be the same file.
3. Write a summary of exactly three sentences.
4. Extract 5 to 8 keywords.
5. Append the summary to the summary file, under a `## Summary` heading.
6. Append the keywords to the keywords file, under a `## Keywords` heading, one keyword per line.

When both are the same file, the summary comes first.
