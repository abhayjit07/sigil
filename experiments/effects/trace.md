# Phase 1: inferred effects vs the tracer

Tools traced: **26** (code tools with a Python body, across the census IRs). Each ran once on synthetic arguments in a sandbox; events outside the sandbox were recorded and denied.

| Metric | Value |
|---|---|
| Soundness: tools with an observed effect the inference missed | **0 / 26** |
| Coverage: tools inferred unknown (top) | 0 / 26 |
| Precision loss: unknown tools that showed no effect when traced | 0 / 0 |
| Tools that raised on the synthetic input (events up to the error still checked) | 3 / 26 |

Unknown, by reason: none

| IR | Tool | Inferred | Observed | Missed | Error |
|---|---|---|---|---|---|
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
| writing-plans.agir | assemble_plan | pure | — | 0 |  |
| writing-plans.agir | verify_has_tasks | pure | — | 0 |  |
| writing-plans.agir | save_plan | fs:write(*), fs:write(path) | fs:write(sigil_trace_c0kbk79p); fs:write(path.txt) | 0 |  |
| bug_report.agir | render_bug_report | pure | — | 0 | AttributeError: 'str' object has no attribute 'get |
| confirm_delete.agir | extract_glob_pattern | pure | — | 0 |  |
| confirm_delete.agir | list_matches | fs:read(glob_pattern) | fs:read(sample) | 0 |  |
| confirm_delete.agir | parse_confirmation | pure | — | 0 |  |
| confirm_delete.agir | delete_files | fs:read(*), fs:write(*) | — | 0 |  |
| contact_to_csv.agir | find_csv_filename | pure | — | 0 |  |
| contact_to_csv.agir | build_csv_row | pure | — | 0 |  |
| contact_to_csv.agir | append_file | fs:write(*), fs:write(path) | fs:write(sigil_trace_wwl3dh8r); fs:write(path.txt) | 0 |  |
| md_to_text.agir | md_to_text | pure | — | 0 |  |
| word_frequency.agir | count_top_words | pure | — | 0 |  |
| hipaa-compliance.agir | load_references_tool | pure | — | 0 |  |
