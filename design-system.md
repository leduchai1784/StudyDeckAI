# StudyDeck AI - Design system (Phase 5 canonical specification)

Updated 13/12/2026 under UI-01 approval. This is the canonical design specification; [THEME_STANDARDS.md](THEME_STANDARDS.md) remains a historical companion. The original v1 below is retained for traceability, not applied where it conflicts with this approved section. No duplicate docs/DESIGN_SYSTEM.md is created.

## Identity and decisions

Keep the existing StudyDeck logo assets and exact primary **#4F46E5**. Background #F9FAFB, white surfaces, navy #1E1B4B text and semantic pastel category icons create the learning workspace. One indigo hero introduces the current goal or the unavailable Agent; other cards stay quiet, bordered and shadow-free. Bento statistics use two mobile columns when labels fit, one with enlarged text; module directory cards expand naturally and use more columns on tablets.

The reference [The IELTS Dictionary](https://theieltsdictionary.com/) was viewed only for organizing skill entry points and visual hierarchy. No site source, CSS, logo, images or learning content was copied. No learning content imported/approved in Phase 5.

Current approval supersedes v1's five tabs, 7-11dp body/label typography and mandatory 8dp button/12dp card radius. Existing Material icons remain; no Tabler package is added. Root PROJECT_CONTEXT remains unchanged as the target brief; docs/ROADMAP is the current phase sequence.

## Button shape

Interactive buttons use a rounded rectangle with `AppRadius.button` (14 dp) across screens. Use the same radius for the visible border and tap feedback. Do not apply this rule to cards, status badges, avatars, progress indicators or selection markers.

## Theme, colors and contrast

Implementation: [AppTheme](lib/app/theme.dart), ColorScheme, TextTheme and Material 3 component themes. No separate ThemeExtension is needed while only one actual light palette ships. PrimaryContainer is now a light tint, with dark primary text; white-on-primary controls use primary. The two legacy flashcard uses that expected primaryContainer to be a solid CTA were adjusted to primary.

| Token | Value / role |
|---|---|
| primary / brandPrimary | #4F46E5; CTA and selected navigation |
| primaryContainer | #EEEDFE; icon/selection tint |
| background / brandBackground | #F9FAFB |
| surface / brandSurface | #FFFFFF |
| onSurface / brandTextPrimary | #1E1B4B |
| onSurfaceVariant / brandTextSecondary / muted | #6B7280; readable secondary copy |
| outlineVariant / brandBorder | #E2E2EA |
| error / brandError | #B91C1C; readable error text |
| brandAccent | #F59E0B; fill/accent, never small white text |

`LearningArea` owns vocabulary/grammar/listening/reading/writing/speaking/AI foreground/background pairs. Use the pair, not bright example colors as body text on white. Green text was darkened to #166534 and amber to #92400E; the old amber pair measured 4.496:1 and failed the regression threshold. Numeric sRGB token checks:

| Context | Foreground | Background | Contrast |
|---|---|---|---|
| Primary | #FFFFFF | #4F46E5 | 6.29:1 |
| Body | #1E1B4B | #FFFFFF | 15.99:1 |
| Secondary | #6B7280 | #F9FAFB | 4.63:1 |
| Vocabulary | #166534 | #E9F7EF | 6.46:1 |
| Grammar | #92400E | #FDF1DD | 6.35:1 |
| Listening | #2563EB | #EAF2FE | 4.59:1 |
| Reading | #7C3AED | #F3EAFB | 4.88:1 |
| Writing | #9A3412 | #FFF7ED | 6.88:1 |
| Speaking | #9D174D | #FCE7F3 | 6.71:1 |
| AI | #4F46E5 | #EEEDFE | 5.44:1 |
| Error | #B91C1C | #FFFFFF | 6.47:1 |

These are token measurements and scoped widget checks, not certification of every legacy hardcoded style or disabled control. Small text pairs target >=4.5:1; disabled control colors follow Material behavior. No full dark theme previously existed (darkTheme aliased light). App explicitly uses light mode; a complete dark system is not claimed or introduced.

## Typography and licensing

Retain **Be Vietnam Pro**, bundled locally at weights 400/500/600/700, with Vietnamese glyphs visible in actual emulator screenshots. Display and body share the same family but use distinct weight, size and line-height roles. No new font dependency or remote font requirement for the foundation UI.

| Role | Size dp | Weight | Line height |
|---|---|---|---|
| Display | 28 / 32 / 36 | 700 | 1.2-1.25 |
| Headline | 22 / 24 / 28 | 700 | 1.5 |
| Title | 14 / 16 / 20 | 600 | 1.5 |
| Body | 14 / 16 | 400 | 1.5 |
| Label | 12 / 14 | 500-600 | 1.5 |
| Caption | 12 | 400 | 1.5 |

Source/license: [bundled OFL](assets/fonts/be_vietnam_pro/OFL.txt), [upstream OFL](https://github.com/google/fonts/blob/main/ofl/bevietnampro/OFL.txt), [file sources/hashes](assets/fonts/be_vietnam_pro/sources.json). Unmodified original fonts, SIL OFL 1.1, copyright notice retained. `tool/fetch_design_fonts.py` retrieves only font/license files; it is not a content crawler or a normal build step. IPA uses the existing helper with system fallback; this is not an audit of every possible IPA glyph on every OS.

## Spacing, shape, layout

`AppSpace`: 4, 8, 12, 16, 20, 24, 32, 40dp. Page padding 20dp on phone, 24dp from 600dp width. Grid gap 16dp, module minimum width 280dp. Compact stat tiles use 140dp minimum and at most two columns, scaled with text. Page width bounded at 960dp, survey/reading at 640dp. Never clamp user text scale to fit a fixed card height.

`AppRadius`: small 8, input 12, button 14, card 20, hero/modal 24dp. Normal cards have a subtle 1px border and no elevation. Theme buttons use 52dp minimum height, padded touch targets >=48dp and flexible content height. Primary, outlined, text, icon, destructive, disabled and loading states derive from Material themes / CustomButton. Avoid two equally prominent competing actions.

## Shared library and usage

### Component dimensions (logical pixels)

The existing AppTheme now also owns `AppDimensions`; AppSpace, AppRadius,
LearningArea, palette, typography and Material 3 remain unchanged. These values
are never multiplied by viewport size or devicePixelRatio.

| Role | Dimension |
|---|---|
| Icons, extra small / small / medium / large / extra large | 16 / 20 / 24 / 28 / 32dp |
| Icon containers, small / medium / large / extra large | 32 / 40 / 48 / 56dp |
| Avatars, small / medium / large / profile | 32 / 40 / 48 / 80dp (diameter) |
| Header logo / Welcome logo | 32 / 48dp |
| Button / input minimum height | 52dp; content can grow |
| Interactive / icon-button minimum target | 48dp |
| Shared card padding / grid gap | 16 / 16dp |
| Navigation minimum height | 80dp; label space grows for user text scaling |

Breakpoints stay in the existing shared responsive utility: compact below 360,
mobile 360–599, tablet 600–1023, expanded from 1024dp. `ResponsiveContent` is a
constraint fragment for retained Scaffolds, using the same 960dp page and 640dp
reading bounds as LearningPage; it is not another page/theme framework. Welcome
fills the available safe viewport and scrolls when content is taller, with a
flexible gap before its CTA. Feature cards use the existing StitchBentoCard and
grow naturally with text. Text sizing comes from the inherited TextTheme.

Content-height LearningGrid replaces text-card aspect ratios; question-number
tiles retain a bounded grid with accessible minimum geometry. Canvas animation,
recording pulses, waveform/media proportions and explicit reading font controls
remain content-specific geometry. [Sizing audit](docs/UI_SIZING_AUDIT.md).

| Component | Implementation / responsibilities |
|---|---|
| CustomButton (existing, extended) | nullable callback, loading lock, optional icon, secondary/destructive variants, wrapped labels, semantics |
| StitchBentoCard (existing, extended) | semantic module/feature card, theme typography, optional status, optional actual action |
| LearningPage | Scaffold/AppBar/SafeArea, responsive bounded scroll, keyboard dismiss, optional real refresh; back button for retained detail entry |
| LearningSection | heading semantics and optional supporting copy/action |
| LearningGrid | adaptive columns with equal content-driven sibling heights per row; 16dp horizontal/vertical gaps; compact stats variant. Bento cards inside grids use zero margin so gaps are owned by the grid. |
| LearningHero | single solid brand feature/goal card with text contrast |
| LearningStat | actual value plus explicit label, no generated statistics |
| LearningStatePanel | initial/loading/refreshing/empty/offline/error/unauthorized/expired/unavailable/permission denied; retry only with real callback |
| SurveyStepLayout / SurveyProgressHeader | same selection treatment for four existing survey screens; question position, accessible selected state, loading save lock |
| LoginScreen / LoginSheetPage | one existing auth component, contextual copy, real consent actions, SDK loading/error/cancel retained |
| AppBackButton / StudyDeckHeaderBadge | existing navigation icon and actual logo preserved |

No duplicate AppButton/AppCard/AuthBottomSheet hierarchy is added. No heavyweight skeleton animation; loading panels contain neutral progress, never another user's data. No fake AI success/online state. Example:

```dart
LearningGrid(compact: true, children: [
  LearningStat(label: 'Saved favorites', value: '$favoriteCount', icon: Icons.bookmark_outline),
]);
LearningStatePanel(kind: LearningStateKind.error, onRetry: reloadCurrentUser);
StitchBentoCard(icon: Icons.menu_book_outlined, title: title, description: summary,
  iconBackgroundColor: LearningArea.reading.background,
  iconColor: LearningArea.reading.foreground, onTap: openExistingRoute);
```

## Accessibility, states and performance

Widget matrix: 320x568, 360x800, 390x844, 412x915, 800x1280 at text scales 1 and 2; foundation panels and retained starting-point view. Four-tab navigation also checked at phone widths with 2x text, detail pop and Android back to Home. Tests check labelled Android 48dp targets and keyboard focus in the module directory, plus contrast pairs and disabled/loading/retry behavior. These scoped automated checks do not certify TalkBack/VoiceOver, large desktop/web, full legacy content screens, physical-device text input or native plugins.

Use Expanded/Wrapping text, SafeArea and scrolling; no fixed card height for long Vietnamese/English text. Keep native focus/semantics, never hide validation with fixtures. Lazy shell branches and lazy catalog initialization prevent loading the full word catalog on entry. Home requests goal counts without unused grammar next-lesson lookup and without preloading all vocabulary. Controllers/subscriptions retain disposal and owner-generation checks. No FPS, GPU, memory or image-cache benchmark is claimed.

See [screen specifications](docs/SCREEN_SPECIFICATIONS.md), [user flows](docs/USER_FLOWS.md), [Phase 5 report](docs/PHASE5_REPORT.md) and [actual screenshots](docs/screenshots/phase5/README.md).

---

## Historical v1 - superseded where noted above

# StudyDeck AI — Design System

Tài liệu chuẩn giao diện (UI Design System) dùng làm nguồn tham chiếu duy nhất cho toàn bộ màn hình Mobile + Web. Mọi màn hình mới hoặc chỉnh sửa đều phải tuân theo các quy tắc dưới đây — không tự ý thêm màu/bo góc/font ngoài danh sách này.

---

## 1. Bảng màu (Color Palette)

### 1.1 Màu gốc thương hiệu

| Token | Hex | Vai trò |
|---|---|---|
| `primary` | `#4F46E5` | Indigo — nút CTA chính, thẻ nổi bật, icon active, thanh điều hướng active |
| `primary-light` | `#C7D2FE` | Nền avatar, hover state, tint nhạt của primary |
| `accent` | `#F59E0B` | Amber — streak, nhắc nhở/urgency, huy hiệu AI |
| `accent-light` | `#FAEEDA` | Nền pill/badge amber, nền icon-chip nhắc nhở |
| `success` | `#10B981` | Đáp án đúng, hoàn thành, trạng thái tích cực |
| `error` | `#EF4444` | Đáp án sai, cảnh báo, nút "Again" |
| `text-primary` | `#1E1B4B` | Văn bản chính, tiêu đề |
| `text-secondary` | `#6B7280` | Mô tả phụ, placeholder |
| `text-muted` | `#9AA0AE` | Caption, timestamp, icon inactive |
| `background` | `#F9FAFB` | Nền màn hình mặc định (bên trong khung app) |
| `surface` | `#FFFFFF` | Nền card, nút outline |
| `border` | `#E2E2EA` | Viền card 1px mặc định |

### 1.2 Bộ màu pastel cho nhóm nội dung (Skill / Category tint)

Dùng khi cần phân biệt nhiều mục cùng cấp (vd 4 kỹ năng, nhóm tính năng AI) **mà không được lệch khỏi họ màu thương hiệu**. Mỗi tint gồm: nền nhạt + icon/chữ đậm cùng tông.

| Nhóm | Nền nhạt | Icon/chữ đậm | Dùng cho |
|---|---|---|---|
| Indigo | `#EAF2FE` | `#2563EB` | Listening, AI Tutor, thông tin trung tính |
| Green | `#E9F7EF` | `#0F9D58` | Reading, trạng thái tích cực nhẹ |
| Amber | `#FDF1DD` / `#FAEEDA` | `#B45309` | Speaking, Flashcard/nhắc nhở, RAG |
| Purple | `#F3EAFB` | `#7C3AED` | Writing |
| Indigo đậm (chip) | `#EEEDFE` | `#4F46E5` | Icon-chip Flashcard, mục lộ trình AI |

**Nguyên tắc:** tối đa **4 tint** xuất hiện cùng lúc trên 1 màn hình. Không dùng màu bão hòa 100% (hồng đậm, cam cháy, xanh dương gắt...) làm nền mảng lớn — chỉ dùng làm icon/chữ nhấn trên nền nhạt.

### 1.3 Cấm dùng

❌ Không dùng màu nâu, đỏ gạch, hoặc bất kỳ hex nào ngoài bảng trên cho nút bấm/CTA.
❌ Không dùng 2 sắc thái khác nhau của cùng "primary" trong cùng 1 màn (vd vừa `#4F46E5` vừa `#4C2FBF`) — chỉ 1 giá trị hex chính xác cho mỗi token.

---

## 2. Typography

**Font:** Be Vietnam Pro (Google Fonts) — font duy nhất toàn app, hỗ trợ đầy đủ dấu tiếng Việt.

| Cấp | Weight | Size (mobile) | Dùng cho |
|---|---|---|---|
| H1 | Bold (700) | 16–18px | Tiêu đề màn hình, tên module |
| H2 | Bold (700) | 13–14px | Tiêu đề section trong màn hình |
| Body semibold | SemiBold (600) | 10–11px | Tên item (deck, bài học...), label nút |
| Body regular | Regular (400) | 9–10px | Mô tả, nội dung phụ |
| Caption | Regular (400) | 7–8px | Timestamp, badge nhỏ, chú thích |

Không dùng quá 4 cấp cỡ chữ trong cùng 1 màn hình.

---

## 3. Bo góc (Border Radius) — chuẩn "vuông"

Hệ số bo góc cố định theo cấp, **không tự do chọn số** ngoài bảng:

| Token | Giá trị | Dùng cho |
|---|---|---|
| `radius-xs` | 6px | Badge nhỏ, tag |
| `radius-sm` | 8–9px | Nút bấm, icon-chip nhỏ |
| `radius-md` | 10–12px | Card nội dung, icon-chip lớn |
| `radius-lg` | 14px | Card nổi bật (CTA card, thẻ pastel) |
| `radius-xl` | 18–22px | Khung ngoài cùng (phone mockup/modal lớn) |
| `radius-full` | 999px | Pill/badge tròn hoàn toàn (streak, status) |

---

## 4. Khoảng cách (Spacing) — lưới 4px

Mọi padding/margin/gap phải là bội số của **4px**: `4, 8, 12, 16, 20, 24, 32`.

- Padding trong card: `10–14px`
- Khoảng cách giữa 2 section: `16–20px`
- Gap giữa các item trong lưới (grid 2 cột): `6–8px`
- Padding màn hình ngoài cùng: `12–16px`

---

## 5. Đổ bóng (Elevation)

**Nguyên tắc: Flat design — hạn chế tối đa shadow.**

- Card mặc định: viền `1px solid border` (`#E2E2EA`), **không** đổ bóng (box-shadow).
- Chỉ dùng shadow rất nhẹ (`0 1px 3px rgba(0,0,0,.04)`) cho phần tử nổi trên cùng (vd nút FAB, bottom sheet) — không dùng cho card thường.
- Không dùng shadow đậm/lan rộng (tránh cảm giác "nặng", lỗi thời).

---

## 6. Icon

- Bộ icon: **Tabler Icons** (outline, nét đều, bo tròn nhẹ) — không trộn nhiều bộ icon khác nhau.
- Kích thước chuẩn: `14px` (icon trong hàng danh sách), `16–18px` (icon trong card/nav), `24–26px` (icon-chip lớn).
- Màu icon luôn khớp token màu của ngữ cảnh (icon trong card pastel Indigo → màu `#2563EB`, không dùng đen/xám mặc định).

---

## 7. Thành phần chuẩn (Components)

### 7.1 Nút bấm (Button)

| Loại | Nền | Chữ | Dùng khi |
|---|---|---|---|
| Primary | `primary` (#4F46E5) | Trắng, SemiBold | Hành động chính duy nhất trên màn hình |
| Secondary/Outline | Trắng, viền `primary` | `primary`, SemiBold | Hành động phụ |
| Text link | Trong suốt | `primary`, SemiBold | Hành động ít quan trọng nhất (vd "Đăng nhập" khi CTA chính là "Đăng ký") |
| Danger outline | Trắng, viền đỏ nhạt | `error`, SemiBold | Đăng xuất, xóa |

**Quy tắc:** mỗi màn hình chỉ có **1 nút Primary** — nếu có nhiều hành động, các nút còn lại phải là Secondary/Text link.

### 7.2 Thẻ (Card)

- **Card trắng mặc định:** nền `surface`, viền `border` 1px, `radius-md`/`radius-lg`, không shadow.
- **Card nổi bật (CTA/Hero):** nền `primary` full màu, chữ trắng — chỉ dùng **1 card loại này mỗi màn hình** (vd "Mục tiêu hôm nay").
- **Card pastel (phân loại):** nền tint nhạt (mục 1.2), icon trắng đặt trong ô nhỏ nổi trên nền tint.

### 7.3 Badge / Pill

- Badge trạng thái: nền tint nhạt tương ứng, chữ đậm cùng tông, `radius-full` hoặc `radius-xs`.
- Không dùng nền đặc (solid) bão hòa cho badge đặt chồng lên card đã có màu — badge nên đặt trên nền trắng/tint nhạt hơn card nền để không cạnh tranh thị giác.

### 7.4 Progress bar

- Track: trắng 20–25% opacity (nếu nền màu) hoặc `#EDEDF2` (nếu nền trắng).
- Fill: trắng (nếu nền `primary`) hoặc `primary` (nếu nền trắng).
- Bo góc `radius-xs`, chiều cao 4–6px.

### 7.5 Thanh điều hướng dưới (Bottom Navigation)

- 5 tab cố định: `Trang chủ · Bài học · AI Tutor · Bộ thẻ · Hồ sơ`.
- Icon inactive: `text-muted` (#9AA0AE), icon active: `primary`, có filled-icon variant cho tab active.
- Label 7–8px, hiển thị dưới mọi icon (không ẩn label).

---

## 8. Nguyên tắc tổng quát (Do's & Don'ts)

✅ Tối đa 4 màu tint xuất hiện đồng thời trên 1 màn hình.
✅ Mỗi màn hình chỉ có 1 CTA Primary — các hành động khác giảm cấp bậc thị giác.
✅ Card đồng nhất bo góc theo đúng 1 cấp trong bảng mục 3, không tự chọn số lẻ.
✅ Badge/thông tin phụ luôn nhỏ và nhạt hơn nội dung chính của card.

❌ Không phối màu ngẫu nhiên ngoài bảng token (đặc biệt tránh nâu, đỏ gạch, cam cháy).
❌ Không dùng nhiều shadow/viền chồng lớp gây rối mắt.
❌ Không tạo 2 "loại điểm số/trình độ" cùng ý nghĩa trên 1 màn hình (vd vừa "Level" game vừa "Band điểm" thật) — chỉ giữ 1 thước đo năng lực thống nhất.

---

*Phiên bản 1.0 — tổng hợp từ các quyết định thiết kế đã thống nhất trong quá trình làm SRS và mockup StudyDeck AI.*
