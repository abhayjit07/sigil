---
name: repo-health-snapshot
description: Take a quick health snapshot of a small Python project using standard shell tools, and write a short report. Use when the user asks how healthy or how big a project is.
---

# Repo health snapshot

Use standard shell commands for the measurements. Each one only reads the project.

## Steps

1. Count the lines of Python source: `wc -l src/*.py`.
2. Count the TODO markers in each source file: `grep -c TODO src/*.py`.
3. List the test files: `ls tests`.
4. Write a short health report in Markdown: total lines of code, TODO count per file, the number of test files, and a one-sentence assessment (healthy / needs attention).
5. Save the report to the output file named in the request.
