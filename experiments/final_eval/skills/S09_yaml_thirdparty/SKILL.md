---
name: config-bundle
description: Convert a YAML settings file to JSON with PyYAML, and record changelog statistics. Use when the user asks to bundle or convert project configuration.
---

# Config bundle

## Steps

1. Convert the YAML settings file named in the request to JSON with PyYAML (`yaml.safe_load`). Save it as `settings.json`, with sorted keys and an indent of 2.
2. Count the non-empty lines of `CHANGELOG.md`, and write the count to `changelog_stats.txt`, as `non_empty_lines: <n>`.
3. Report both output files.
