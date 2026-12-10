# Phase 1: inferred effects vs the tracer

Tools traced: **83** (code tools with a Python body, across the census IRs). Each ran once on synthetic arguments in a sandbox; events outside the sandbox were recorded and denied.

| Metric | Value |
|---|---|
| Soundness: tools with an observed effect the inference missed | **0 / 83** |
| Coverage: tools inferred unknown (top) | 7 / 83 |
| Precision loss: unknown tools that showed no effect when traced | 0 / 7 |
| Tools that raised on the synthetic input (events up to the error still checked) | 4 / 83 |
| Tools re-run with JSON file contents after a JSONDecodeError | 10 / 83 |

Unknown, by reason: dynamic builtin (6), unmodelled import (1)

| IR | Tool | Inferred | Observed | Missed | Error |
|---|---|---|---|---|---|
| H00.agir | load_references | fs:read(*) | — | 0 |  |
| H00.agir | ensure_disclaimer | pure | — | 0 |  |
| H00.agir | check_response | pure | — | 0 |  |
| H00.agir | save_response | fs:write(*) | fs:write(hipaa_compliance_response.md) | 0 |  |
| M1.agir | find_dataset_file | pure | — | 0 |  |
| M1.agir | audit_log_file | pure | — | 0 |  |
| M1.agir | record_sha256 | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| M1.agir | record_rows | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| M1.agir | record_columns | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| M1.agir | record_empty_cells | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| M1.agir | audit_keys | fs:read(audit_path) | fs:read(audit_path.txt) | 0 |  |
| S01.agir | find_diff_path | pure | — | 0 |  |
| S01.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S01.agir | decide_verdict | pure | — | 0 |  |
| S01.agir | assemble_review | pure | — | 0 |  |
| S01.agir | write_file | unknown (dynamic builtin 'globals') | fs:write(sigil_trace_cxjg54ij); fs:write(path.txt) | 0 |  |
| S02.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S02.agir | assemble_release_notes | pure | — | 0 |  |
| S02.agir | write_file | unknown (dynamic builtin 'globals') | fs:write(sigil_trace_yvvioonb); fs:write(path.txt) | 0 |  |
| S03.agir | find_notes_filename | pure | — | 0 |  |
| S03.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S03.agir | enforce_summary_shape | pure | — | 0 |  |
| S03.agir | export_markdown | fs:write(export), fs:write(*) | fs:write(export); fs:write(summary.md) | 0 |  |
| S03.agir | export_text | fs:write(export), fs:write(*) | fs:write(export); fs:write(summary.txt) | 0 |  |
| S03.agir | export_html | fs:write(export), fs:write(*) | fs:read(html); fs:write(export); fs:write(summary.html) | 0 |  |
| S03.agir | report_paths | pure | — | 0 |  |
| S04.agir | summarize_stats | pure | — | 0 |  |
| S04.agir | assemble_report | pure | — | 0 |  |
| S04.agir | write_file | unknown (dynamic builtin 'globals') | fs:write(sigil_trace_uakmr0ww); fs:write(path.txt) | 0 |  |
| S05.agir | find_dataset_file | pure | — | 0 |  |
| S05.agir | audit_log_file | pure | — | 0 |  |
| S05.agir | record_sha256 | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| S05.agir | record_rows | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| S05.agir | record_columns | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| S05.agir | record_empty_cells | fs:read(audit_path), fs:read(dataset_path), fs:write(audit_path) | fs:read(audit_path.txt); fs:read(dataset_path.txt); fs:write(audit_path.txt) | 0 |  |
| S05.agir | audit_keys | fs:read(audit_path) | fs:read(audit_path.txt) | 0 |  |
| S06.agir | find_notes_filename | pure | — | 0 |  |
| S06.agir | minutes_filename | pure | — | 0 |  |
| S06.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S06.agir | append_section | fs:write(*), fs:read(path), fs:write(path) | fs:read(path.txt); fs:write(sigil_trace_dg9f0qxa); fs:write(path.txt) | 0 |  |
| S07.agir | find_article_file | pure | — | 0 |  |
| S07.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S07.agir | find_summary_file | pure | — | 0 |  |
| S07.agir | find_keywords_file | pure | — | 0 |  |
| S07.agir | append_summary | fs:write(*), fs:read(summary_file), fs:write(summary_file) | fs:read(summary_file.txt); fs:write(sigil_trace_fvc_cnk5); fs:write(summary_file.txt) | 0 |  |
| S07.agir | append_keywords | fs:write(*), fs:read(keywords_file), fs:write(keywords_file) | fs:read(keywords_file.txt); fs:write(sigil_trace_qivm68ij); fs:write(keywords_file.txt) | 0 |  |
| S08.agir | find_log_filename | pure | — | 0 |  |
| S09.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S09.agir | yaml_to_json | unknown (unmodelled import 'yaml') | — | 0 | ModuleNotFoundError: No module named 'yaml' |
| S09.agir | write_settings_json | fs:write(settings.json) | fs:write(settings.json) | 0 |  |
| S09.agir | read_changelog | fs:read(CHANGELOG.md) | fs:read(CHANGELOG.md) | 0 | FileNotFoundError: [Errno 2] No such file or direc |
| S09.agir | count_non_empty_lines | pure | — | 0 |  |
| S09.agir | write_changelog_stats | fs:write(changelog_stats.txt) | fs:write(changelog_stats.txt) | 0 |  |
| S09.agir | report_outputs | pure | — | 0 |  |
| S10.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S10.agir | save_report | fs:write(status_report.md) | fs:write(status_report.md) | 0 |  |
| S10.agir | append_announcement | fs:read(*), fs:write(announcements.log) | fs:write(announcements.log) | 0 |  |
| S11.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| S11.agir | response_time_for | pure | — | 0 |  |
| S11.agir | write_file | unknown (dynamic builtin 'globals') | fs:write(sigil_trace_9kudx1f0); fs:write(path.txt) | 0 |  |
| hipaa-compliance.agir | read_file | fs:read(*) | fs:read(path.txt) | 0 |  |
| hipaa-compliance.agir | load_references_tool | pure | — | 0 |  |
| hipaa-compliance.agir | write_file | unknown (dynamic builtin 'globals') | fs:write(sigil_trace_1lohel_m); fs:write(path.txt) | 0 |  |
| grep_summary.agir | grep | fs:read(*) | fs:read(path.txt) | 0 |  |
| grep_summary.agir | write_file | unknown (dynamic builtin 'globals') | fs:write(sigil_trace__hhr8piz); fs:write(path.txt) | 0 |  |
| contact_to_csv.agir | find_csv_filename | pure | — | 0 |  |
| contact_to_csv.agir | build_csv_row | pure | — | 0 |  |
| contact_to_csv.agir | append_file | fs:write(*), fs:write(path) | fs:write(sigil_trace_z8_h68s9); fs:write(path.txt) | 0 |  |
| writing-plans.agir | assemble_plan | pure | — | 0 |  |
| writing-plans.agir | verify_has_tasks | pure | — | 0 |  |
| writing-plans.agir | save_plan | fs:write(*), fs:write(path) | fs:write(sigil_trace_b4d9j0si); fs:write(path.txt) | 0 |  |
| csv-clean.agir | read_input_csv | fs:read(*) | fs:read(task_input_path.txt) | 0 |  |
| csv-clean.agir | apply_header_rename | pure | — | 0 |  |
| csv-clean.agir | drop_empty_rows | pure | — | 0 |  |
| csv-clean.agir | write_cleaned_csv | fs:write(*) | fs:write(cleaned.csv) | 0 |  |
| csv-clean.agir | re_read_output_csv | fs:read(*) | fs:read(cleaned_csv_path.txt) | 0 |  |
| csv-clean.agir | check_parses_with_header | pure | — | 0 |  |
| csv-clean.agir | verify_header_regex | pure | — | 0 |  |
| csv-clean.agir | verify_header_uniqueness | pure | — | 0 |  |
| csv-clean.agir | verify_column_count_equal | pure | — | 0 | ValueError: invalid literal for int() with base 10 |
| csv-clean.agir | verify_row_count_equals_input_minus_empty | pure | — | 0 | ValueError: invalid literal for int() with base 10 |
| csv-clean.agir | verify_headers_match_proposed_order | pure | — | 0 |  |
| csv-clean.agir | verification_gate | pure | — | 0 |  |
