---
name: release-notes
description: Turn a raw list of commit subjects into user-facing release notes with features, fixes and breaking changes. Use when the user asks for release notes or a changelog entry.
---

# Release notes from commits

## Steps

1. Read the commit list named in the request (one commit subject per line).
2. Extract the **new features**: commits that add user-visible functionality. Rewrite each as a short user-facing sentence.
3. Extract the **bug fixes**: commits that fix incorrect behaviour. Rewrite each as a short user-facing sentence.
4. Extract the **breaking changes**: commits that remove or rename something users depend on, or change a default. Rewrite each as a short sentence that says what users must change.

   Steps 2–4 each read the commit list on their own; a commit can appear in more than one list.
5. Write the release notes in Markdown with the sections `## New features`, `## Bug fixes` and `## Breaking changes`, in that order. If there are breaking changes, add an `## Upgrade notes` section with one migration step per breaking change.
6. Save the notes to the output file named in the request.
