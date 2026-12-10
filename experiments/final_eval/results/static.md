# Static analysis: what each compiler would run in parallel

Stages of 2+ steps. **upstream advisory** = the G6_PAR opportunities upstream Sigil (c62f8b4) reports but never lowers. **carries** = our lowering with `SIGIL_EFFECTS=0`. **effects** = our lowering (guarded stages marked `[g]`). **inference only** = effects mode on the same IR with every declared `effects:` removed. Checks: `jac check` of the module lowered in upstream / seq / carries / effects.

| IR | Nodes | upstream advisory | carries | effects | inference only | Guards | jac check (u/s/c/e) | Analysis ms | Lowering ms |
|---|---|---|---|---|---|---|---|---|---|
| H00 | 10 | classify_request∥identify_audience∥identify_scope; verify_response∥save | classify_request∥identify_audience∥identify_scope; verify_response∥save | classify_request∥identify_audience∥identify_scope; verify_response∥save | classify_request∥identify_audience∥identify_scope; verify_response∥save | 0 | ✓/✓/✓/✓ | 3.41 | 20.7 |
| H00r | 7 | classify_request∥identify_scope; emit_review∥emit_technical_assessment | classify_request∥identify_scope; emit_review∥emit_technical_assessment | classify_request∥identify_scope; emit_review∥emit_technical_assessment [g] | n/a | 1 | ✓/✓/✓/✓ | 0.91 | 15.4 |
| M1 | 8 | locate_dataset∥locate_audit_log; fingerprint∥count_rows∥record_header∥count_empty_cells∥report_keys | locate_dataset∥locate_audit_log; fingerprint∥count_rows∥record_header∥count_empty_cells∥report_keys | locate_dataset∥locate_audit_log | locate_dataset∥locate_audit_log | 0 | ✓/✓/✓/✓ | 2.88 | 17.1 |
| R_contact | 5 | build_row∥extract_path | build_row∥extract_path | build_row∥extract_path | n/a | 0 | ✓/✓/✓/✓ | 0.91 | 7.1 |
| R_csv | 16 | — | — | — | n/a | 0 | ·/·/·/· | 3.21 | 24.5 |
| R_grep | 6 | extract_path∥extract_pattern | extract_path∥extract_pattern | extract_path∥extract_pattern | n/a | 0 | ✓/✓/✓/✓ | 0.48 | 12.0 |
| R_wp | 6 | verify∥save | verify∥save | verify∥save | n/a | 0 | ✓/✓/✓/✓ | 0.88 | 7.3 |
| S01 | 9 | security_pass∥readability_pass∥coverage_pass | security_pass∥readability_pass∥coverage_pass | security_pass∥readability_pass∥coverage_pass | security_pass∥readability_pass∥coverage_pass | 0 | ✓/✓/✓/✓ | 1.7 | 18.8 |
| S02 | 8 | extract_features∥extract_fixes∥extract_breaking | extract_features∥extract_fixes∥extract_breaking | extract_features∥extract_fixes∥extract_breaking | extract_features∥extract_fixes∥extract_breaking | 0 | ✓/✓/✓/✓ | 1.59 | 17.0 |
| S03 | 9 | write_md∥write_txt∥write_html | write_md∥write_txt∥write_html | — | — | 0 | ✓/✓/✓/✓ | 2.97 | 18.1 |
| S04 | 8 | count_lines∥count_todos∥list_tests | count_lines∥count_todos∥list_tests | count_lines∥count_todos∥list_tests | count_lines∥count_todos∥list_tests | 0 | ✓/✓/✓/✓ | 2.24 | 19.5 |
| S05 | 8 | locate_dataset∥locate_audit_log; fingerprint∥count_rows∥record_header∥count_empty_cells∥report_keys | locate_dataset∥locate_audit_log; fingerprint∥count_rows∥record_header∥count_empty_cells∥report_keys | locate_dataset∥locate_audit_log | locate_dataset∥locate_audit_log | 0 | ✓/✓/✓/✓ | 2.74 | 17.0 |
| S06 | 8 | locate_notes∥locate_minutes; append_decisions∥write_action_items | locate_notes∥locate_minutes; append_decisions∥write_action_items | locate_notes∥locate_minutes; append_decisions∥write_action_items | locate_notes∥locate_minutes; append_decisions∥write_action_items | 0 | ✓/✓/✓/✓ | 1.63 | 11.5 |
| S07 | 9 | read_article∥find_summary∥find_keywords; write_summary∥extract_keywords; write_summary_section∥write_keywords_section | read_article∥find_summary∥find_keywords; write_summary∥extract_keywords; write_summary_section∥write_keywords_section | read_article∥find_summary∥find_keywords; write_summary∥extract_keywords | read_article∥find_summary∥find_keywords; write_summary∥extract_keywords | 0 | ✓/✓/✓/✓ | 2.5 | 16.6 |
| S08 | 6 | — | — | — | — | 0 | ✓/✓/✓/✓ | 0.62 | 8.7 |
| S09 | 8 | write_settings∥read_changelog_md | write_settings∥read_changelog_md | write_settings∥read_changelog_md [g] | write_settings∥read_changelog_md | 1 | ✓/✓/✓/✓ | 1.1 | 12.2 |
| S10 | 5 | — | — | — | — | 0 | ✓/✓/✓/✓ | 0.68 | 7.6 |
| S11 | 7 | — | — | — | — | 0 | ✓/✓/✓/✓ | 0.74 | 13.8 |

## Against the pre-registered oracle

Pairs of steps a configuration runs (or advises running) in the same stage, scored against the oracle: a **true conflict** pair in one stage is a race (unsafe); an **independent** pair kept apart is lost parallelism. A guarded pair counts as safe (the guard serializes it when the targets alias).

| IR | Hazard realized in the IR | True-conflict pairs | upstream advisory: unsafe | carries: unsafe | effects: unsafe | Independent pairs | carries: parallel | effects: parallel | inference only: parallel |
|---|---|---|---|---|---|---|---|---|---|
| H00 | n/a (real skill) | 0 | 0 | 0 | 0 | 4 | 4 | 4 | 4 |
| H00r | n/a (real skill) | 0 | 0 | 0 | 0 | 2 | 2 | 2 | n/a |
| M1 | yes (S05 IR with false `pure` declarations) | 10 | 10 | 10 | 0 | 1 | 1 | 1 | 1 |
| R_contact | n/a (repo IR) | 0 | 0 | 0 | 0 | 1 | 1 | 1 | n/a |
| R_grep | n/a (repo IR) | 0 | 0 | 0 | 0 | 1 | 1 | 1 | n/a |
| R_wp | n/a (repo IR) | 0 | 0 | 0 | 0 | 1 | 1 | 1 | n/a |
| S01 | n/a (no hazard) | 0 | 0 | 0 | 0 | 3 | 3 | 3 | 3 |
| S02 | n/a (no hazard) | 0 | 0 | 0 | 0 | 3 | 3 | 3 | 3 |
| S03 | n/a (no hazard) | 0 | 0 | 0 | 0 | 3 | 3 | 0 | 0 |
| S04 | n/a (no hazard) | 0 | 0 | 0 | 0 | 3 | 3 | 3 | 3 |
| S05 | yes | 10 | 10 | 10 | 0 | 1 | 1 | 1 | 1 |
| S06 | no: stage packing never puts the two appends together | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| S07 | yes (tasks 1 and 2 name one file) | 1 | 1 | 1 | 0 | 1 | 1 | 1 | 1 |
| S08 | no: the author threaded a status carry from each shell step to the next | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| S09 | n/a (precision probe) | 0 | 0 | 0 | 0 | 5 | 1 | 1 | 1 |
| S10 | no: the announce step reads the save step's output carry | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| S11 | n/a (control) | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **total** | | 26 | 21 | 21 | 0 | 30 | 25 | 22 | 17 of 25 (effects: 17) |

Oracle mapping notes:

- **S03**: the three writers each call os.makedirs('export', exist_ok=True); inference reads that as fs:write(export), plus fs:write(*) for a target it cannot resolve, so effects mode serializes three disjoint writes (lost parallelism; millisecond steps, no time cost)
- **S05**: steps 1-4 all read-modify-write audit.json (oracle); step 5 (report_keys) reads audit.json, so it conflicts with all four writers as well (same shared resource, added when mapping)
- **S06**: the packer groups only CONTIGUOUS steps in authored order (write_decisions, append_decisions, write_action_items, append_action_items), so neither the two model calls nor the two appends ever share a stage, in carries or effects mode: the race cannot occur and the model-call parallelism is lost
- **S07**: the append targets are task-dependent: distinct in task 0, the same in tasks 1-2. Inference resolves the append target to `*`, so effects mode serializes the pair statically (no runtime guard), also in task 0
- **S09**: the PyYAML step (convert_settings) declares `pure`; its code cannot be read (unmodelled import), so the declaration is trusted with an `unverified` note. The authored chain order never puts it next to an independent step, so the predicted precision cost of top did not arise
- **S10**: pre-registered as an ordering requirement without a data dependence; the author created one, so no configuration can reorder it
- **H00r**: emit_review and emit_technical_assessment write _outname(task, review_file.out) and _outname(task, technical_file.out): distinct unless the task names one output file, so the effects stage is behind a runtime guard
