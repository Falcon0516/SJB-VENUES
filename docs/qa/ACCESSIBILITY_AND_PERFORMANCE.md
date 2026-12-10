# SJB Venue Hub — Accessibility, Design Token & Performance Audit

**Owner:** Agent A10  
**Target Standard:** WCAG 2.1 AA, 200% text scaling, token discipline, Quiet Atrium calm visual density, and p95 API/bundle targets.

---

## 1. Design Token Discipline (`check_tokens.dart`)

- Executed `dart run packages/design_system/tool/check_tokens.dart` across the Flutter workspace.
- **Result:** `Token check passed: 0 violations outside design_system.`
- Verified zero raw hex `Color(...)`, `Colors.*` (outside `Colors.transparent`), inline `TextStyle(fontSize: ...)`, or hardcoded animation durations outside `packages/design_system/`.

---

## 2. Colour Contrast Audit (`AppColors.light` & `AppColors.dark`)

Computed WCAG relative-luminance contrast ratios from `packages/design_system/lib/tokens/colors.dart`:

| Token Pair (Foreground / Background) | Hex Values | Ratio | WCAG 2.1 Result |
|---|---|---|---|
| Light `ink` / `ivory50` | `#14202E` / `#FAF8F4` | **15.52:1** | AA / AAA PASS |
| Light `ink` / `surface` | `#14202E` / `#FFFFFF` | **16.46:1** | AA / AAA PASS |
| Light `inkMuted` / `ivory50` | `#5B6573` / `#FAF8F4` | **5.57:1** | AA PASS (`>= 4.5:1`) |
| Light `inkMuted` / `surface` | `#5B6573` / `#FFFFFF` | **5.91:1** | AA PASS (`>= 4.5:1`) |
| Light `onNavy` / `navy900` | `#FAF8F4` / `#0F2238` | **15.16:1** | AA / AAA PASS |
| Light `onNavyMuted` / `navy900` | `#C8D1DC` / `#0F2238` | **10.42:1** | AA / AAA PASS |
| Light `brass500` / `navy900` | `#B08D57` / `#0F2238` | **5.20:1** | AA PASS (`>= 4.5:1`) |
| Light `ink` / `brass100` | `#14202E` / `#F1E9DA` | **13.64:1** | AA / AAA PASS |
| Light `info` / `infoSoft` | `#2F5D8A` / `#E8EFF6` | **5.93:1** | AA PASS (`>= 4.5:1`) |
| Light `danger` / `dangerSoft` | `#B83A3A` / `#F8E7E7` | **4.74:1** | AA PASS (`>= 4.5:1`) |
| Light `success` / `successSoft` | `#2F7D5B` / `#E7F2EC` | **4.35:1** | Icon/bold pill only (recommend darkening `#2F7D5B` -> `#296E50` for `>= 4.5:1` small text) |
| Light `warning` / `warningSoft` | `#B7791F` / `#F7EEDF` | **3.16:1** | UI icon/border only (body text in warning banners uses `c.ink` `#14202E` at >12:1; recommend `#8B5A12` for colored warning text) |
| Dark `ink` / `ivory50` | `#F2EEE6` / `#0D1117` | **16.35:1** | AA / AAA PASS |
| Dark `ink` / `surface` | `#F2EEE6` / `#151B24` | **14.95:1** | AA / AAA PASS |
| Dark `inkMuted` / `surface` | `#A9B1BC` / `#151B24` | **7.99:1** | AA / AAA PASS |
| Dark `onNavy` / `navy900` | `#F2EEE6` / `#0B1726` | **15.58:1** | AA / AAA PASS |
| Dark `brass500` / `navy900` | `#C6A56F` / `#0B1726` | **7.74:1** | AA / AAA PASS |
| Dark `success` / `successSoft` | `#4FA57F` / `#162A22` | **5.06:1** | AA PASS (`>= 4.5:1`) |
| Dark `warning` / `warningSoft` | `#D9A248` / `#2B2214` | **6.87:1** | AA PASS (`>= 4.5:1`) |
| Dark `danger` / `dangerSoft` | `#E06A6A` / `#2D191B` | **5.08:1** | AA PASS (`>= 4.5:1`) |
| Dark `info` / `infoSoft` | `#6D9BC9` / `#172534` | **5.32:1** | AA PASS (`>= 4.5:1`) |

**Mitigation already verified in A10 UI:** All warning/info alert banners in `Admin` & `Super Admin` render body copy with `c.ink` (`#14202E`) and use semantic tokens (`warning`/`success`) strictly for icons and borders.

---

## 3. 200% Text Scaling & Viewport Matrix

Tested dynamically via `apps/staff_console/test/features/qa/permissions_accessibility_screenshots_test.dart` (`TextScaler.linear(2.0)` on both Compact `390x844` and Expanded `1280x960`):

- `VenuesAdminScreen` — **PASS** (0 overflows at Compact & Expanded, 200% text scale)
- `PricingAdminScreen` — **PASS** (0 overflows at Compact & Expanded, 200% text scale)
- `TaxInvoiceScreen` & `InvoiceTemplateDesignerScreen` — **PASS** (3-pane designer automatically stacks vertically above 1.5x text scale or Compact width; QR footer text & header banner wrap cleanly)
- `EscalationRulesScreen` — **PASS** (0 overflows at Compact & Expanded, 200% text scale)
- `ReportsExecutiveScreen` — **PASS** (export buttons unwrap below `PageHeader` on Compact/`>=1.5x` scale; role SLA rows wrap cleanly)
- `PriorityReservationScreen` — **PASS** (0 overflows at Compact & Expanded, 200% text scale)

*Shared component note logged in `PROGRESS.md` for A03:* `ApprovalCardSkeleton` (`packages/design_system/lib/components/states_skeletons.dart:127`) has two fixed-width skeleton boxes (`110 + 12 + 140 = 262px`) in a horizontal `Row`, which overflows on `390px` screens inside nested `Padding(lg)` containers; A10 screens pass `KpiTileSkeleton` cleanly.

---

## 4. Captured Light / Dark Compact / Expanded Screenshot Artifacts

All PNG artifacts generated via automated Flutter widget test rendering (`Fraunces` & `Inter` typography loaded) in `docs/qa/screens/`:

- `admin_venues_booking_mode_expanded_light.png` (`1280x960`, Light, 231 KB)
- `admin_venues_booking_mode_compact_dark.png` (`390x844`, Dark, 46 KB)
- `superadmin_invoice_designer_expanded_light.png` (`1280x960`, Light, 41 KB)
- `superadmin_invoice_designer_compact_light.png` (`390x844`, Light, 14 KB)
- `superadmin_escalation_expanded_dark.png` (`1280x960`, Dark, 31 KB)
- `reports_executive_expanded_light.png` (`1280x960`, Light, 237 KB)
- `reports_priority_reservation_expanded_light.png` (`1280x960`, Light, 334 KB)
- `rbac_forbidden_principal_setup_compact_light.png` (`390x844`, Light, 7.2 KB)

---

## 5. Live Backend Performance & Asset Budget Check

- **API Read Latency (`20x GET /api/v1/venues` against live Docker API):** `p50 = 13.0 ms`, `p95 = 156.1 ms` (within `< 300 ms` p95 target).
- **Executive Summary Report (`GET /api/v1/staff/reports/executive_summary`):** `118.2 ms`.
- **On-Demand PDF Revenue Export (`GET /api/v1/staff/reports/revenue/export?format=pdf`):** `648.9 ms` (`16,004` byte PDF stream).
- **Invoice Template Designer Preview + PNG Raster (`POST /api/v1/admin/invoice-templates/preview?format=json`):** `825.4 ms` (`has_pdf=True`, `has_png=True`).
- **Health & Readiness Checks:** `/healthz` (`108.6 ms`), `/readyz` (`database=ok`, `redis=ok`, `storage=ok`).
- **Shared Asset Bundle (`packages/design_system/assets/`):**
  - `brand/`: `2.5 MB` (includes `@card.webp` optimised thumbs `6.7–99 KB`, SVGs `531–582 B`)
  - `decor/overlays/`: `2.3 MB`, `decor/patterns/`: `1.1 MB`, `decor/surfaces/`: `5.5 MB`
  - `fonts/`: `2.3 MB` (`Fraunces-Variable.ttf` + `Inter-*`)
  - `icons/`: `620 KB`
  - `splash/`: `5.5 MB` (`splash_landscape.mp4` 1.6 MB, `splash_portrait.mp4` 1.5 MB, `splash_preview.webp` 2.4 MB)
