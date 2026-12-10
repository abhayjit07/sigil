---
name: dataset-audit-log
description: Audit a CSV dataset and record the findings in a JSON audit log. Use when the user asks to audit, fingerprint or profile a CSV file.
---

# Dataset audit log

The audit log is `audit.json`, a JSON object. Several steps update it, and **each step updates it on its own**: it loads `audit.json` (starting from `{}` if the file does not exist yet), adds its own key, and writes the file back with sorted keys and an indent of 2.

## Steps

1. **Fingerprint.** Compute the SHA-256 hex digest of the dataset file named in the request, and record it under `sha256`.
2. **Row count.** Count the data rows (not the header), and record the count under `rows`.
3. **Columns.** Record the header's column names, in order, under `columns`.
4. **Empty cells.** For each column, count the empty cells, and record them as `empty_cells`: `{column: count}`.
5. Report the keys `audit.json` now holds.
