# 05 — Design System Inventory (current state, Phase 01)

Read-only inventory. No token, widget, color or font was changed in Phase 01.

---

## 1. Theme files and ownership

| File | Lines | Owns |
|---|---|---|
| `lib/core/theme/design_tokens.dart` | 185 | `AppColors`, `AppSpacing`, `AppRadius`, `AppTypography`, `AppShadows`, `AppDurations` |
| `lib/core/theme/app_text_styles.dart` | 138 | Named `TextStyle` registry built on `AppTypography` |
| `lib/core/theme/app_theme.dart` | 192 | `AppTheme.light` `ThemeData` (Material 3), component themes |

Application uses only `theme: theme_module.AppTheme.light` (`lib/main.dart:110`). No `darkTheme`
is registered; dark-mode appearances come from scattered per-widget
`Theme.of(context).brightness == Brightness.dark` checks selecting `NeumorphicLighting.appDark`
(e.g. `timetable_screen.dart:191-195,268-275`, `dashboard_screen.dart:447-449`).

---

## 2. Token definitions

### Colors (`AppColors`, `design_tokens.dart:11-76`)

- Brand: `primaryBlue #2050E4`, `primaryBlueLt #3B82F6`, `brandOrange #F26522`,
  `brandOrangeGlow #FF8C00`, `linkOrange #F5821F`.
- Splash: `splashDark #0D1B2A`, `splashDarkMid #1A2F4A`.
- Backgrounds: `bgLogin #D6DBE6`, `bgLoginTop #EBEEF3`, `bgDashboard #F9F9F9`, `bgWhite #FFFFFF`.
- Text: `textPrimary #0F172A`, `textSecondary #1E293B`, `textTertiary #6B7280`,
  `textInput #1A1A2E`, `textHint #9CA3AF`, `textOnDark #FFFFFF`.
- Semantic: `error #B91C1C`, `errorField #E53935`, `success #10B981`, `warning #FF9500`.
- Surfaces/glass: `cardWhite #FFFFFF`, `cardGlass` white 70 %, `cardGlassBorder` white 50 %.
- Lines: `divider #E5E5E5`, `border #E2E8F0`, `borderSubtle` black 4 %.
- Dashboard: `searchHint #C4C4C4`, `viewedLinksBg #F0F4FF`, `viewedLinksText #2050E4`,
  `heroCardGradA #F0F5FF`, `heroCardGradB #E0EAFF`.
- Avatar: `avatarGradA #E2E8F0`, `avatarGradB #CBD5E1`, `avatarInitials #475569`.
- Dock: `dockBg #000000`, `dockIconActive black`, `dockIconInactive` white 70 %,
  `dockHighlight #FFFFFF`, `dockCenterBg #2050E4`.

Note: `cardGlass`, `cardGlassBorder`, `borderSubtle`, `dockIconInactive` are non-const mutable
statics using deprecated `withOpacity` (`:50-51,56,73`). `AppShadows` getters likewise use
`withOpacity` (`:143-171`).

### Spacing (`AppSpacing`, `:80-96`)

`xs 4, sm 8, md 12, lg 16, xl 20, xxl 24, xxxl 32, huge 40, massive 48`;
`screenH = xxl (24)`; `dockBuffer = 120`.

### Radius (`AppRadius`, `:100-113`)

`sm 8, md 12, lg 16, xl 20, xxl 24, pill 100` + `rSm/rMd/rLg/rXL/rXXL/rPill` helpers.

### Typography (`AppTypography`, `:119-129`)

`fontFamily = 'SF Pro Display'`, `logoFont = 'Virgo'`;
sizes `caption 11, footnote 13, subhead 15, body 17, title3 20, title2 22, title1 28,
largeTitle 34`.

### Text styles (`app_text_styles.dart`)

`largeTitle`, `title1`, `title2`, `title3`, `headline`, `body`, `subhead`, `footnote`, `caption`,
`buttonLabel`, `navBarTitle`, `logoLpu`, `logoTouch` (13 styles; font weights from the bundled
SF Pro faces).

### Shadows & durations

`AppShadows.cardSoft` (2 shadows, blur 28/4), `cardElevated` (blur 24/8), `modal` (blur 40 upward).
`AppDurations.fast 150ms`, `medium 300ms`, `slow 500ms` (`:176-182`). Many places use literal
durations instead (see §5).

---

## 3. Font assets and packaging

Declared in `pubspec.yaml` (`fonts:` block, lines ~57-77):

- `Virgo` → `assets/fonts/virgo.ttf` (17,980 bytes).
- `SF Pro Display` → 4 faces under `assets/fonts/sf_pro/`: Regular 400, Medium 500, Semibold 600,
  Bold 700.
- `SF Pro Text` → 4 faces under `assets/fonts/sf_pro/`: Regular 400, Medium 500, Semibold 600,
  Bold 700.

These 8 SF Pro faces + Virgo are packaged in the release APK (**18,316,976 bytes uncompressed,
23.2 % of APK payload** — see `03_PERFORMANCE_BASELINE.md`).

Repository contains unused/dead font material (not packaged, not referenced by `pubspec.yaml`):

- `assets/fonts/SF-Pro/` — 3 files, 6,848,924 bytes, byte-identical duplicates of
  `sf_pro/SF-Pro-Display-{Regular,Medium,Bold}.otf`.
- `assets/fonts/sf_pro/SF-Pro-Rounded-{Regular,Medium,Semibold,Bold}.otf` — 4 files,
  ≈9.2 MB total, never declared/used in `lib/` (`SF Pro Rounded` not referenced).
- `assets/fonts/Virgo.ttf` — 0-byte case-duplicate of `virgo.ttf`.
- `assets/logo.png` (310,786 bytes) declared and used (splash, login).

`AppTypography.logoFont` is `'Virgo'`; `app_text_styles.dart` uses it for `logoLpu`/`logoTouch`.
`SF Pro Text` is declared but no code string references its family name (only `'SF Pro Display'`
in `AppTypography.fontFamily`/ThemeData); worth confirming whether Text faces are intentionally
bundled for platform fallback in a later phase.

Icons: `uses-material-design: true`; `cupertino_icons` is declared but not imported — its
257,628-byte `CupertinoIcons.ttf` is nevertheless packaged.

---

## 4. Theme component configuration (`app_theme.dart`)

`ThemeData(useMaterial3: true, brightness: brightness, fontFamily: 'SF Pro Display', ...)` with:
`colorScheme: ColorScheme.light(...)` fixed to light even if a dark brightness were passed;
`scaffoldBackgroundColor: bgDashboard`; `dividerColor`; `appBarTheme` (bg dashboard, elevation 0,
centered, primary-blue icon theme, SF Pro title 17/600); `cardTheme` (white, elevation 0, zero
margin); `elevatedButtonTheme` (min size 88×48 — fixed after the infinite-width starvation bug,
README §8/§18); `inputDecorationTheme` (padding symmetric 12 — fixed after zero-padding bug);
`bottomSheetTheme`; `snackBarTheme`; `textTheme`.

`isLight` local is unused (`app_theme.dart:15`, analyzer warning).

---

## 5. Design-system adherence — current inconsistencies

Measured across `lib/screens`, `lib/widgets`, `lib/core`:

- **582** `Colors.*` references and **51** `Color(0x…)` literals outside or duplicating tokens.
  Representative examples:
  - `dashboard_screen.dart:172` `backgroundColor: const Color(0xFFF2F2F2)` — hardcoded surface
    duplicating `NeumorphicLighting.appLight.surface`; the dashboard is explicitly `#F2F2F2` while
    `AppColors.bgDashboard` is `#F9F9F9`.
  - `timetable_screen.dart:204,213` `const Color(0xFF111111)` for text/dot.
  - `main.dart:458,472-474` literal black alpha dock fill/border/shadow.
  - `app_theme.dart` uses bare `Colors.white` for `onPrimary/onSecondary/onError` (`:29-32`).
  - `design_tokens.dart` itself has deprecated `withOpacity` in static fields/getters
    (`:50,51,56,73,143,148,157,162,171`).
- **Motion tokens not applied consistently**: `AppDurations` has 3 constants, but literal
  durations appear throughout: `main.dart:435-437` (220/380 ms), `:714-716` (200 ms),
  `:763` (450 ms), `:372` (50 ms), `dashboard_screen.dart:98` (uses `AppDurations.medium` for a
  load delay), `login_screen.dart:90,153,167` (80/2500/400 ms), `success_checkmark.dart:84`
  (100 ms), `shimmer_loading.dart` and `_PremiumSplash` repeating 1500 ms, `animated_list_item`.
- **Shadow inconsistency**: `AppShadows` defines blur 28/24/40, but widgets also hardcode
  `BoxShadow` with blur 10–30 (`main.dart:456-461`, `:634-639`, `dashboard_screen.dart:256-269`,
  `timetable_screen.dart:235-243`).
- **Dark mode**: token set has only light `ColorScheme`; dark check exists in a few widgets only.
- **Neumorphic palette** is a separate implicit token set inside `NeumorphicLighting`
  (`surface #F2F2F2` vs `AppColors.bgDashboard #F9F9F9` vs dashboard hardcoded `#F2F2F2` — three
  near-identical surface values).
- **Naming**: README/UI strings still mix "LPU Touch", "LPU ReTouch", `lpu_touch`, "LPU TOUCH"
  splash wordmark.

These are recorded for the later design-token consolidation phase; no token edits were made.

---

## 6. Neumorphic rendering architecture

File: `lib/widgets/neumorphic_surface.dart` (327 lines).

- `NeumorphicLighting` (`:11-131`): `surface`, `radius`, `grain`, and five configurable layer
  pairs — ambient color/offset/sigma, cast color/offset/sigma, outerLight color/offset/sigma,
  innerLight color/offset/sigma, innerDark color/offset/sigma. Presets `appLight` (surface
  `#F2F2F2`) and `appDark` (surface `#1C1C1E`). `copyWith` for every field.
- `NeumorphicSurface` (`:134-163`): `lite` defaults `true`; always wraps `CustomPaint` in
  `RepaintBoundary`; takes `lighting`, `padding`, `child`.
- **Lite painter** (`_paintLite`, `:289-325`): 1 blurred cast shadow (sigma clamped 1.5–4.0),
  1 blurred outer-light spill, flat surface fill, then two 1.5 px **unblurred** inset strokes
  (shifted ±1.5 px) clipped to the RRect. No grain, no path-difference.
- **Full painter** (`paint`, `:208-248`): 3 blurred outer shadows, surface fill, optional grain
  via a 32×32 cached `ui.Image` `ImageShader` per physical pixel, 2 blurred inner bands built with
  `Path.combine(PathOperation.difference, outer, cutout)` (`:257-287`), clipped.
- Usage: 34 `NeumorphicSurface(` construction sites across 21 files (`timetable_screen.dart`,
  `dashboard_screen.dart`, quick access, day selectors, empty/error cards, profile, login, etc.).
  No `lite: false` call sites exist in `lib/`.
- Per-surface cost: 2 mask-filter blurs (lite) or 3 outer + 2 inner + grain shader (full);
  `RepaintBoundary` isolates each.

---

## 7. Motion / animation inventory

| Mechanism | Location | Behaviour |
|---|---|---|
| Global scroll behaviour | `main.dart:91-96,105` | `BouncingScrollPhysics` over `AlwaysScrollableScrollPhysics` for all scrollables |
| Dock pill spring | `main.dart:562-645` | `SpringDescription(mass 1, stiffness 500, damping 48)`, `AnimationController.unbounded`, squash-stretch via `Transform.scale` from velocity |
| Dock visibility | `main.dart:431-440` | `AnimatedSlide` down 220 ms easeIn / up 380 ms elasticOut, driven by `_dockObserver.modalDepth` |
| Route transition | `main.dart:378-404` | `PageRouteBuilder` 300 ms, slide from ±1.0 with `easeOutCubic` + opacity 0.4→1 |
| Tab swipe | `main.dart:692-783` | Follow-finger translate clamped ±180 px; fling velocity threshold ±300 px/s; snap-back 200 ms controller; 450 ms fallback timer |
| Root tab switch delay | `main.dart:372` | Fixed 50 ms `Future.delayed` before pushReplacement |
| Dashboard load defer | `dashboard_screen.dart:96-100` | Post-frame + fixed 300 ms delay before `_load()` |
| List entry stagger | `lib/widgets/animated_list_item.dart` | Per-index `Future.delayed`, fade/slide entry; unwraps to plain child after completion |
| Shimmer skeleton | `lib/widgets/shimmer_loading.dart` | Repeating controller per instance (loading only) |
| Success checkmark | `lib/widgets/success_checkmark.dart` | Dedicated controller/painter |
| Search overlay | `lib/widgets/liquid_search_overlay.dart` | Reveal controller + `BackdropFilter`/glass |
| Premium splash | `main.dart:152-258` | 1500 ms repeating controller (logo glow/scale) |
| Login screen animations | `lib/screens/login_screen.dart` | 12 controller references; staggered entrance; success checkmark dialog; `Future.delayed` 80/400/2500 ms |
| Profile screen animations | `lib/screens/profile_screen.dart` | 5 controller references |
| Day selector | `timetable_screen.dart:227-246` | `AnimatedContainer` 150 ms on selected chip |
| Coming soon | `lib/screens/coming_soon_screen.dart` | 2 controller references |
| Buttons/cards | various | `AnimatedContainer`, `AnimatedSwitcher`, implicit widgets, `Hero` (avatar tag) |

Count: 33 `AnimationController` references across 9 files; 2 `Timer.periodic` countdowns
(`quiz_screen.dart:354`, `back_to_basics_screen.dart:633`); 8 `Future.delayed` sites. No
`WidgetsBindingObserver` pauses animations/timers on background.

---

## 8. Accessibility & interaction notes observed

- Semantics present in dock items (`main.dart:525-534`), search, some dashboard buttons; not
  systematic.
- Reduced-motion (`MediaQuery.disableAnimations`) is not consulted anywhere.
- Touch targets: dock icons are 48×48 SizedBox inside 72-high bar; day chips 55×70; theme
  minimum button 88×48 — generally acceptable.
- Text scaling: fixed `TextStyle` sizes are used without `textScaler` clamping; layouts could
  overflow at large font scales (requires runtime verification).

---

## 9. Summary

The token layer is coherent and documented (colors/spacing/radius/typography/shadows/durations),
and the neumorphic surface now defaults to a documented performance-lite painter. Adherence is the
weak point: hundreds of raw `Colors.*`/`Color(0x…)` literals, literal durations/shadows, a
light-only theme, a second implicit neumorphic surface palette, and unused/duplicate font assets.
These are baseline observations for phases 17–20; nothing was modified here.
