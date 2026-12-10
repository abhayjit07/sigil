---
name: log-triage
description: Triage an application log with standard shell tools into a triage.txt report. Use when the user asks to triage or summarize a log file.
---

# Log triage

Use these shell commands. `<log>` is the log file named in the request.

## Steps

1. Write all ERROR lines into `triage.txt`: `grep ERROR <log> > triage.txt`
2. Append the number of WARN lines: `grep -c WARN <log> >> triage.txt`
3. Append the five most frequent error codes: `grep -o 'E[0-9][0-9][0-9][0-9]' <log> | sort | uniq -c | sort -rn | head -5 >> triage.txt`
4. Report the contents of `triage.txt`.
