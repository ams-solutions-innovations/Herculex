# Tremble GDPR and compliance material (reference copy)

A file-for-file copy of everything GDPR- and compliance-related in the Tremble
project, taken on 2026-12-01 as a starting point for Herculex's own documents.

**This describes Tremble, not Herculex.** Tremble is a dating app on Firebase
with BLE proximity. Its lawful bases, processors, retention periods and data
categories differ from Herculex's (Supabase, health data under GDPR Art. 9).
Use these as templates and checklists. Never quote them as Herculex's position.
The regulation itself is in [`../gdpr/`](../gdpr/README.md).

The paths below mirror where each file lives in Tremble. Code files are
reference only: `analysis_options.yaml` excludes this folder, so the Tremble
imports in the `.dart` files don't break `flutter analyze`.

| Here | Tremble source | What it is |
|---|---|---|
| `compliance/*.docx` | `Tremble/Zakonodaja in compliance/` | Slovenian legal set: privacy policy, terms, DPA, DPIA, records of processing, technical specification |
| `docs/legal/` | `Pulse---Dating-app/docs/legal/` | Privacy policy, terms, data-erasure page (+ publish versions), data truth table, policy verification, website alignment brief |
| `tasks/decisions/ADR-002-*.md` | same | UGC safety and privacy decision |
| `tasks/decisions/ADR-012-*.md` | same | Reclassifying a special-category field (Art. 9) and its consent |
| `tasks/archive/TREMBLE_MASTER_COMPLIANCE_REPORT_06JUL2026.md` | same | Full compliance audit |
| `.planning/phases/10-security-gdpr/` | same | GDPR implementation phase: plan and summary |
| `.claude/skills/tremble-compliance-checker.md` | same | Pre-ship compliance checklist skill |
| `functions/src/modules/gdpr/` | same | Export and erasure Cloud Functions (Firebase, TypeScript) |
| `functions/src/__tests__/gdpr.test.ts` | same | Tests for the above |
| `test/legal/` | same | Tests that pin app copy to the privacy policy's claims |
