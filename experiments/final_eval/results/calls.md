# Model calls made by this evaluation (counting shim)

| Phase | Calls | Input tokens | Cache write | Cache read | Output tokens | Model time s | Errors | Refused at cap |
|---|---|---|---|---|---|---|---|---|
| live | 64 | 128 | 365,958 | 0 | 78,186 | 568 | 0 | 0 |
| record | 72 | 144 | 309,626 | 0 | 34,235 | 257 | 0 | 3 |
| smoke | 3 | 6 | 10,957 | 0 | 236 | 3 | 0 | 0 |

Record phase, CLI calls per task log: H00_0 5, H00_1 5, H00r_0 3, H00r_1 3, R_contact_0 15, R_grep_0 3, R_wp_0 2, S01_0 3, S01_1 3, S02_0 4, S02_1 4, S03_0 1, S03_1 1, S04_0 1, S04_1 1, S06_0 2, S06_1 2, S07_0 2, S07_1 2, S07_2 2, S10_0 1, S10_1 1, S11_0 3, S11_1 3.
