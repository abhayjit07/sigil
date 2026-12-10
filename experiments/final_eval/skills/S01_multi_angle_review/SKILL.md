---
name: multi-angle-review
description: Review a code change (a unified diff file) from three independent angles (security, readability, test coverage) and save one merged review with a verdict. Use when the user asks for a review of a diff or patch file.
---

# Multi-angle code review

## Steps

1. Read the diff file named in the request (for example `change.diff`).
2. **Security pass.** List the concrete security risks the change introduces (injection, hard-coded secrets, unsafe deserialization, missing authorization checks). One bullet per risk, quoting the changed line. If there are none, write "No security issues found."
3. **Readability pass.** List naming, structure and comment problems in the changed lines, one bullet each.
4. **Test-coverage pass.** List the behaviours the change adds or alters that no test in the diff covers.

   Each pass looks only at the diff. A pass never reads another pass's findings, so the three opinions stay independent.
5. **Merge.** Combine the three lists into one review with the sections `## Security`, `## Readability` and `## Tests`. End it with `Verdict: APPROVE` or `Verdict: REQUEST CHANGES`. Request changes if the security pass found any risk.
6. Save the merged review to the output file named in the request (for example `review.md`).
