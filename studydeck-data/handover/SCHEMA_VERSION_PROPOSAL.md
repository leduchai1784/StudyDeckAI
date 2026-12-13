# Phase 4 compatibility decisions, pending Codex review

| Contract | Version | Status |
|---|---|---|
| Approved baseline for offline shapes only | Schema/dataset/curriculum/registry 1.0.0 | Unchanged; no production approval |
| RAG semantic validation only | Validator patch 1.0.1 | Implemented for offline authoring; proposed for Codex review |
| Agent read contracts | Extension 1.1.0 | Proposal only; kept outside `schemas/` |
| Pilot handback | Phase 4 offline draft revision 0.4.0 | Content pack identifier, not a wire version |

No existing required field, enum, schema ID, Draft 2020-12 resolver, app source or database mapping has been changed. Prior acceptance of contradictory or unauthorized RAG is intentionally tightened. Existing draft fixture rights UNVERIFIED remain technically admissible when inactive; active requires eligible parent, approved/reviewed non-synthetic document and chunk, allowed RAG surface, approved source, and release evidence in production mode.

New proposed Agent input/output symbols and stable typed error IDs are documented alongside the original schemas in `agent/proposals/1.1.0/source/`. Do not ingest those files into a v1 resolver, persist or execute them, or infer runtime approval from fixture outcomes.
