# AI tab audit · #12

Base `49dea8b`, Flutter 3.47.0. Local widget fixtures only. No production login, provider calls, deployment or access changes.

```text
Học tập -> AI (/ai)
|-- Tutor -> Gemini or gated Hỏi theo học liệu -> answer -> source if present
|   `-- Back -> AI
|-- History -> Continue -> same chat -> expand saved source
|   `-- Back -> History -> Back -> AI
|-- Agent / Recommendation -> details -> Học tập or Tutor
|   `-- Back -> details -> Back -> AI
`-- Writing / Speaking -> details -> practice
    `-- Back -> details -> Back -> AI
```

Home has a separate deterministic suggestion via RecommendationService (AAA scope). The AI tab’s Agent does not generate it. Practice and learning handoffs above describe the push routes in code.

| Entry from AI (third of four tabs) | Behavior on this base |
| --- | --- |
| Mở AI Tutor | Opens /ai-tutor/chat. Suggestions prefill editable text. Ordinary Gemini chat uses ai-gateway. A configured transport does not confirm network availability. |
| Gợi ý câu hỏi → Hỏi theo học liệu StudyDeck | Hidden unless enabled on the canonical host with a matching authenticated session and server approval. Uses the isolated pilot. A saved citation expands inline to its stored excerpt. Material exchanges stay out of ordinary chat context. |
| Lịch sử hội thoại | /ai/history lists local messages newest first, 50 at a time. Tiếp tục hội thoại reopens the same account’s single chat. Expand a source there, then Back to History and Back to AI. In-chat History is a separate sheet. There is no thread picker. |
| AI Learning Agent / AI Recommendation | Detail screens explain unavailable features. Both link to /learning and Tutor. No generated plan, adaptive scheduling or ranked results from these cards. |
| Luyện viết / Luyện nói | Details link to /writing and /speaking for practice. AI grading and IELTS scores are unavailable here. |

## Evidence

- Before the fix, two stored-account fixtures failed to display the second learner’s answer. Renewing the lease on identity changes clears previous rows and pagination. Each pending read checks its own generation. A corrupt storage envelope exercises the error and retry path.
- The 320×568 route test at 1.5× text exposed a 23 px reply-heading overflow with Flutter’s wide test font. The bundled font already fit. Flexible allows the brand to wrap. The route test also covers 390×844, a 260 px keyboard inset, a multiline draft, an 870-character source and system Back.
- Run `flutter test --no-pub -r expanded test/features/ai*test.dart test/features/tutor_production_pilot_routing_test.dart test/unit/ai_security_test.dart`. The new route fixtures start at Học tập and tap AI using userRoutes. All 65 targeted tests passed. Analysis of the three changed Dart files found no issues. Existing navigation tests use destination stubs for practice links. Stored replies and simulated access decisions do not validate live generation.

## Remaining QA

The repository’s isolated production adapter (qa_handler.ts) accepts one tester UUID. Its tests reject multiple IDs. This does not establish deployed configuration or group coverage. Authenticated QA remains blocked pending AAA’s existing approved session. Verify ordinary replies, access decisions, citation accuracy and provider errors there. Draft #62 changes grounding and modal behavior separately. Pilot #21, #39 and #49 work is not assumed deployed.
