# Ordering audit: authored `require_before` constraints vs. lowered stages

A constraint is broken when its `before` and `after` steps land in one parallel stage. `upstream` lowers no stages (its advisory G6_PAR opportunities equal the carries-only stages); `seq` lowers none by construction.

| IR | Constraints | Broken in carries | Broken in effects |
|---|---|---|---|
| H00 | 3 | — | — |
| H00r | 0 | — | — |
| M1 | 1 | report_after_updates | — |
| R_contact | 0 | — | — |
| R_wp | 0 | — | — |
| S01 | 2 | — | — |
| S02 | 1 | — | — |
| S03 | 0 | — | — |
| S04 | 2 | — | — |
| S05 | 1 | report_after_updates | — |
| S05s | 1 | report_after_updates | — |
| S06 | 1 | — | — |
| S07 | 1 | summary_first | — |
| S08 | 3 | — | — |
| S09 | 0 | — | — |
| S10 | 1 | — | — |
| S11 | 1 | — | — |
| **total** | 18 | 4 | 0 |
