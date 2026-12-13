# Phase 5 UI and navigation flows

Task UI-01. Authentication/session/draft rules remain canonical in [AUTHENTICATION_FLOW.md](AUTHENTICATION_FLOW.md), ownership in [DATA_ISOLATION.md](DATA_ISOLATION.md). This document covers navigation and presentation, not new learning business logic.

## Entry and authentication

- New learner: Welcome -> existing four-question guest survey -> real answer summary -> save CTA -> contextual Google/consent sheet -> existing profile synchronization guard -> Home. No fake placement score or AI plan.
- Returning learner: secondary Welcome login -> same LoginScreen with returning title -> existing Google/session/profile guard -> Home or required onboarding.
- Valid session: existing restore/profile guard. Loading and profile errors remain explicit; no Welcome flash or interpreting an error as incomplete onboarding.
- OAuth cancellation/restart keeps draft. Checkbox consent is never preselected. No age/policy version changed. UI titles changed as approved; persistence methods are retained.
- A blocked/expired ready scope permits only public login/reauth routes until the auth state settles; private routes stay denied. Regression found and fixed an earlier reauth-sheet redirect loop during logout.

## Main destinations

```mermaid
flowchart LR
  H[Trang chu /] <--> L[Hoc tap /learning]
  L <--> A[AI /ai]
  A <--> P[Ca nhan /profile]
  L --> F[Flashcards /flashcards]
  L --> G[Grammar /learning?tab=grammar]
  L --> S[Existing skill hubs]
  A --> C[Chat history /ai-tutor]
  P --> E[Edit profile /edit-profile]
  P --> T[Settings /settings]
```

Four StatefulShell branches retain same-account state. Module search filters **skill/tool entry points**, not all learning content. IELTS/CEFR/grammar chips open the existing LearningRoadmap/catalog views, not a new engine. `/grammar` aliases the grammar query. `/flashcards` remains a real route accessed from Learning/Profile/Home. Both existing chat routes remain supported; neither enables AI.

Switching tabs preserves the Learning search/controller state. Reselecting a tab uses the existing goBranch root behavior. Android back from a non-Home root returns Home; a pushed detail route pops to its previous screen. Back at Home falls through to platform behavior. Existing routes were retained; malformed deep links to reading/writing/speaking detail routes return to the relevant hub instead of force-casting missing payload.

## Account boundaries

```mermaid
flowchart TD
  S[SDK identity change or logout] --> I[Invalidate old user leases]
  I --> R[New router and MaterialApp subtree]
  R --> G[Auth profile onboarding guard]
  G --> B[New owner's fresh four-tab state]
```

A -> B -> A test verifies private route extras disappear while B profile loads, Learning search state resets after account change, correct account profile returns, and logout removes the private navigation bar. Same-account tab preservation never crosses a UserScope generation. Late storage/AI results still use Phase 4 checks.

## Data and availability

Home counters and due/continue sections read existing owner-scoped repositories; zero remains zero. Goals derived from study time are labelled as suggestions, not an AI daily plan. Profile shows actual local favorite/activity/deck/quiz values and a clearly labelled local target band. Removed fixed 280-word fallback, percent-derived IELTS band and hardcoded skill scores. No new Analytics/Recommendation/Daily Learning implementation.

AI Center presents unavailable Recommendation/RAG/Agent states and routes to existing practice/history. No provider call or fake history. The retained starting-point view explicitly says verified placement is unavailable; it opens the survey, not a pretend three-minute test. Settings no longer pretends notification scheduling or unverified 24/7 support contacts are active. Terms/privacy content and age declaration remain unchanged.

## Verification limits

See [report](PHASE5_REPORT.md) and [screenshots](screenshots/phase5/README.md). Unit/widget fixtures, emulator mocked integration and actual production APK builds are separate evidence. Physical-device OAuth/JWT/native storage/plugin/accessibility acceptance remains unverified. No remote migration, production write, commit, push or deploy. Stop before Phase 6.
