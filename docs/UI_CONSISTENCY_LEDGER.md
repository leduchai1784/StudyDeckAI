# Grammar and Flashcards presentation ledger

Baseline: `63fb01d`. Same lexical scope as ui_consistency_inventory.json; numeric counts are not conformance acceptance. Existing modifications were inherited and preserved. Only the affected presentation batch is reviewed here; no broader UI implementation is opened.

| File | Direct colors before / after | TextStyle before / after | Remaining color review |
|---|---|---|---|
| [lib/features/flashcard/screens/create_flashcard_screen.dart](../lib/features/flashcard/screens/create_flashcard_screen.dart) | 5 / 1 | 11 / 0 | 1 lexical occurrences need contextual review |
| [lib/features/flashcard/screens/deck_detail_screen.dart](../lib/features/flashcard/screens/deck_detail_screen.dart) | 7 / 4 | 8 / 0 | 3 lexical occurrences need contextual review |
| [lib/features/flashcard/screens/deck_list_screen.dart](../lib/features/flashcard/screens/deck_list_screen.dart) | 10 / 4 | 46 / 0 | 0 lexical occurrences need contextual review |
| [lib/features/flashcard/screens/deck_quiz_screen.dart](../lib/features/flashcard/screens/deck_quiz_screen.dart) | 4 / 0 | 18 / 0 | 0 lexical occurrences need contextual review |
| [lib/features/flashcard/screens/flashcard_review_screen.dart](../lib/features/flashcard/screens/flashcard_review_screen.dart) | 18 / 13 | 16 / 0 | 12 lexical occurrences need contextual review |
| [lib/features/flashcard/screens/personal_decks_screen.dart](../lib/features/flashcard/screens/personal_decks_screen.dart) | 11 / 4 | 17 / 0 | 4 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_card_blast_view.dart](../lib/features/flashcard/widgets/flashcard_card_blast_view.dart) | 125 / 74 | 24 / 0 | 0 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_cloze_view.dart](../lib/features/flashcard/widgets/flashcard_cloze_view.dart) | 20 / 18 | 15 / 0 | 16 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_listening_view.dart](../lib/features/flashcard/widgets/flashcard_listening_view.dart) | 26 / 23 | 14 / 0 | 21 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart](../lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart) | 8 / 7 | 3 / 0 | 7 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_pronunciation_view.dart](../lib/features/flashcard/widgets/flashcard_pronunciation_view.dart) | 18 / 16 | 16 / 0 | 15 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_quiz_view.dart](../lib/features/flashcard/widgets/flashcard_quiz_view.dart) | 18 / 15 | 13 / 0 | 13 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_settings_bottom_sheet.dart](../lib/features/flashcard/widgets/flashcard_settings_bottom_sheet.dart) | 0 / 0 | 18 / 0 | 0 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_study_card.dart](../lib/features/flashcard/widgets/flashcard_study_card.dart) | 2 / 2 | 13 / 0 | 0 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_study_modes_modal.dart](../lib/features/flashcard/widgets/flashcard_study_modes_modal.dart) | 5 / 1 | 6 / 0 | 0 lexical occurrences need contextual review |
| [lib/features/flashcard/widgets/flashcard_typing_view.dart](../lib/features/flashcard/widgets/flashcard_typing_view.dart) | 27 / 25 | 15 / 0 | 23 lexical occurrences need contextual review |
| [lib/features/grammar/screens/grammar_lesson_detail_screen.dart](../lib/features/grammar/screens/grammar_lesson_detail_screen.dart) | 142 / 3 | 41 / 0 | 2 lexical occurrences need contextual review |
| [lib/features/grammar/widgets/grammar_answer_option.dart](../lib/features/grammar/widgets/grammar_answer_option.dart) | 0 / 0 | 0 / 0 | 0 lexical occurrences need contextual review |

## Remaining occurrence ledger

Classifications are the audit script?s conservative lexical triage. CONTENT_OR_COMPOSITING_OVERRIDE is a candidate retained semantic/compositing use, not accessibility approval; REVIEW_REQUIRED remains unresolved. No blanket exemption is granted to game colors, shadows, answer states or transparent layers. A future reviewer must inspect foreground/background pairing, theme role and runtime state before changing each occurrence.

| File / line | Expression | Triage |
|---|---|---|
| lib/features/flashcard/screens/create_flashcard_screen.dart:189 | `const Color(0xFF10B981)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/deck_detail_screen.dart:148 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/deck_detail_screen.dart:150 | `const Color(0xFFCCFBF1)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/deck_detail_screen.dart:151 | `const Color(0xFF0F766E)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/deck_detail_screen.dart:268 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/screens/deck_list_screen.dart:512 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/screens/deck_list_screen.dart:794 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/screens/deck_list_screen.dart:1102 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/screens/deck_list_screen.dart:1314 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/screens/flashcard_review_screen.dart:399 | `const Color(0xFF10B981)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:401 | `const Color(0xFF0EA5E9)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:403 | `const Color(0xFF6366F1)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:405 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:407 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:409 | `const Color(0xFFEC4899)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:461 | `const Color(0xFF070C1D)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:604 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/screens/flashcard_review_screen.dart:640 | `const Color(0xFF10B981)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:663 | `const Color(0xFFE65100)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:914 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:921 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/flashcard_review_screen.dart:977 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/personal_decks_screen.dart:65 | `Colors.first` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/personal_decks_screen.dart:203 | `Colors.map` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/personal_decks_screen.dart:219 | `Colors.black87` | REVIEW_REQUIRED |
| lib/features/flashcard/screens/personal_decks_screen.dart:318 | `Colors.amber` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:524 | `const Color(0xFF070C1D)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:554 | `Color(0xFF070C1D)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:555 | `Color(0xFF0D142E)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:556 | `Color(0xFF261021)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:594 | `const Color(0xFFE11D48)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:661 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:667 | `Color(0xFFFBBF24)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:682 | `const Color(0xFFFDE68A)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:719 | `const Color(0xFF070C1D)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:776 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:780 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:785 | `const Color(0xFF131D38)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:793 | `Color(0x33000000)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:826 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:830 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:835 | `const Color(0xFF0C142B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:843 | `Color(0x33000000)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:868 | `const Color(0xFF070C1D)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:883 | `const Color(0xFFFBBF24)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:885 | `const Color(0xFF60A5FA)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:906 | `const Color(0xFF131D38)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:916 | `const Color(0xFF93C5FD)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:937 | `const Color(0xFF131D38)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:963 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:987 | `const Color(0xFF131D38)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1097 | `const Color(0xFFE11D48)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1107 | `const Color(0xFF280E1B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1110 | `const Color(0xFFE11D48)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1113 | `const Color(0xFFE11D48)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1157 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1158 | `const Color(0xFFF97316)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1162 | `const Color(0xFFFDE047)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1163 | `const Color(0xFFFB923C)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1169 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1202 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1207 | `const Color(0xFFFDE047)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1214 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1257 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1270 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1275 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1285 | `Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1308 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1318 | `const Color(0xFFFCA5A5)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1332 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1336 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1366 | `Colors.white54` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1378 | `const Color(0xFF3F86E0)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1398 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1411 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1416 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1426 | `Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1451 | `const Color(0xFFFDE68A)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1469 | `Colors.white54` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1482 | `const Color(0xFF10B981)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1502 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1544 | `const Color(0xFF3F86E0)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1553 | `Colors.white54` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1680 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1685 | `const Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1700 | `const Color(0xFFFDE047)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1707 | `Color(0xFFFBBF24)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1707 | `Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1727 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1772 | `Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1772 | `Color(0xFFEF4444)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1772 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1782 | `const Color(0xFFFEF08A)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1792 | `const Color(0xFFE11D48)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1804 | `const Color(0xFF9F1239)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1852 | `const Color(0xFFE11D48)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1856 | `const Color(0xFFFBBF24)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1867 | `Color(0xFF67E8F9)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1867 | `Color(0xFF0284C7)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_card_blast_view.dart:1878 | `const Color(0xFFF59E0B)` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:253 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:270 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:277 | `Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:283 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:427 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:428 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:431 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:433 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:435 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:476 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:513 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:614 | `Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:673 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:683 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:693 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:712 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:750 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_cloze_view.dart:775 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:240 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:257 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:264 | `Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:270 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:309 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:315 | `Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:331 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:349 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:350 | `Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:443 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:444 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:447 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:449 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:451 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:492 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:529 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:630 | `Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:689 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:699 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:709 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:728 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:766 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_listening_view.dart:791 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:106 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:108 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:110 | `const Color(0xFF2563EB)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:112 | `const Color(0xFF8B5CF6)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:114 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:116 | `const Color(0xFF3F86E0)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_mode_bottom_bar.dart:118 | `const Color(0xFFD4549C)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:264 | `Color(0xFFEF4444)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:310 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:328 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:334 | `Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:340 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:393 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:479 | `Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:507 | `const Color(0xFF10B981)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:508 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:508 | `const Color(0xFFEF4444)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:638 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:639 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:642 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:648 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:661 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_pronunciation_view.dart:676 | `const Color(0xFFE11D48)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:213 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:230 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:237 | `Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:243 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:315 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:317 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:318 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:319 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:322 | `Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:408 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:509 | `Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:572 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:583 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:593 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_quiz_view.dart:610 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_study_card.dart:88 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_study_card.dart:272 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_study_modes_modal.dart:26 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:298 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:315 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:322 | `Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:328 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:452 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:454 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:456 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:460 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:463 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:465 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:468 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:475 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:478 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:482 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:487 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:488 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:555 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:596 | `Colors.black` | CONTENT_OR_COMPOSITING_OVERRIDE |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:697 | `Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:756 | `const Color(0xFFFFEBEA)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:766 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:776 | `const Color(0xFFD32F2F)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:794 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:827 | `const Color(0xFFF59E0B)` | REVIEW_REQUIRED |
| lib/features/flashcard/widgets/flashcard_typing_view.dart:848 | `const Color(0xFF0D9488)` | REVIEW_REQUIRED |
| lib/features/grammar/screens/grammar_lesson_detail_screen.dart:501 | `const Color(0xFFBFDBFE)` | REVIEW_REQUIRED |
| lib/features/grammar/screens/grammar_lesson_detail_screen.dart:1000 | `const Color(0xFFBBF7D0)` | REVIEW_REQUIRED |
| lib/features/grammar/screens/grammar_lesson_detail_screen.dart:1132 | `Colors.transparent` | CONTENT_OR_COMPOSITING_OVERRIDE |
