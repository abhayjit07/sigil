---
name: status-report-publisher
description: Write a weekly status report from notes, publish it, and log an announcement. Use when the user asks to publish a status report.
---

# Status report publisher

## Steps

1. Read the status notes file named in the request.
2. Write a status report in Markdown: a title, 3 to 5 bullet highlights, and a `## Risks` section.
3. Save the report as `status_report.md`.
4. **Only after the report is saved**, append the line `status report published: status_report.md` to `announcements.log`. Subscribers watch that log and open the report as soon as the line appears, so the report must already exist when it does.
