# Design notes: offline mode for the field app

- Inspectors lose connectivity in basements, so forms must be fillable offline.
- Proposal: store drafts in IndexedDB and sync when the device is back online.
- Conflicts: last-writer-wins per field, with an audit trail so supervisors can review overwrites.
- Photos are queued separately and uploaded over Wi-Fi only, to save mobile data.
- Risk: storage quotas on older iPads; we cap the offline queue at 200 MB and warn at 150 MB.
- Next step: a two-week spike with three inspectors in the Northside district.
