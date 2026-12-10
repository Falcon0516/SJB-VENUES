# A02 — Venues, Catalogue, Pricing, Media, CMS, Forms, Contact & Seed Return Notes

## 1. Completion Status

- **Complete**:
  - **Assets & Manifest (`assets_src/`, `tools/seed_media.py`)**:
    - Copied all 60 bundled assets untouched from `_packs/A02_catalog_pricing_media_seed/assets/` into `assets_src/venues/` (36 files) and `assets_src/addons/` (24 files).
    - Generated `assets_src/manifest.json` documenting SHA-256 hashes, dimensions, byte sizes, captions, alt text, and target venue/add-on slugs.
    - Implemented `tools/seed_media.py` delegating to `app/modules/media/seeder.py` (`seed_media_from_manifest`) to upload bundled assets through the real media pipeline into MinIO/S3.
  - **Generic Draft/Publish/Version/Restore & Sanitization Engine (`backend/app/core/publishing.py`)**:
    - Implemented strict allow-list `sanitize_html` and `sanitize_svg` (preventing `<script>`, event handlers, `javascript:`/`data:` URIs, `<foreignObject>`, `<!DOCTYPE`/`<!ENTITY>`).
    - Implemented `compute_diff`, snapshot-bound HMAC confirmation tokens (`generate_confirmation_token` / `verify_confirmation_token`), `EntityPublishingService` (idempotent `version=0` drafts, preview, publish with confirmation token & diff summary, immutable `content_versions` history, restore), `ArchiveOrDeleteResult` helpers, Redis cache invalidation (`invalidate_caches`), realtime `DomainEvent` broadcasts (`emit_published_event`), and `audit_service.log` calls.
  - **Pricing Engine (`backend/app/modules/pricing/`)**:
    - Pure-function integer-paise calculator (`calculator.py`) handling DST-free IST bounds, cheapest valid combination of hourly/half-day/full-day blocks, multi-day operating days, weekend & peak surcharges (supporting both `{"type":"percent","value":...}` and `{"surcharge_percent":...}`), ordered non-compounding/compounding discounts, unit-aware add-ons (`piece | hour | event`), exclusive & inclusive GST (intra-state CGST+SGST vs inter-state IGST, `nearest_rupee_on_total` / `nearest_paise`), untaxed refundable deposits (`fixed | percent_of_rental | per_venue`), `quote_hash`, server-generated rule summaries, and cancellation refund preview.
    - Reproduces the file 01 §10 worked example (Main Auditorium, `external_organisation`, Saturday 6h, +15% weekend surcharge, 25 extra chairs, ₹2,000 cleaning, 18% GST = ₹6,682.50, ₹5,000 refundable deposit) to the paisa (`subtotal_paise=3_712_500`, `tax_paise=668_250`, `round_off_paise=50`, `deposit_paise=500_000`, `total_paise=4_880_800`).
    - Added `calculate_booking_quote(...)` compatibility hook in `app/modules/pricing/service.py` matching `app/modules/bookings/pricing_bridge.py`.
    - Exposed public `POST /api/v1/pricing/quote` (rate-limited) and admin `/api/v1/admin/pricing/{simulate,rate-cards,rate-cards/bulk,rules,tax,deposit,cancellation,cancellation/preview}` endpoints.
  - **Catalogue (`backend/app/modules/catalog/`)**:
    - Facilities & add-ons public endpoints (`GET /api/v1/facilities`, `GET /api/v1/addons`, `GET /api/v1/venues/{venue_id}/addons`) and admin CRUD, SVG icon sanitization, drag-reorder, bulk venue assignment, add-on draft/publish/versions/restore, safe archive-vs-delete (`ARCHIVED` with ref count vs `DELETED`), and time-aware stock validation (`check_addon_stock` raising `ADDON_STOCK`).
  - **Media Pipeline (`backend/app/modules/media/`)**:
    - `POST /api/v1/admin/media/presign` (validating allowed MIME types and 15 MB image cap), `POST /api/v1/admin/venues/{venue_id}/media`, `POST /api/v1/admin/media/complete`, `POST /api/v1/admin/addons/{addon_id}/photo`.
    - Pillow pipeline (`processor.py`) with `MAX_IMAGE_PIXELS = 40_000_000` decompression-bomb guard, minimum 1200 px long side check for venue photos, complete EXIF stripping, 4 WebP variants (`thumb` 320, `card` 640, `hero` 1280, `full` 2400) + AVIF (`card`, `hero`), `blurhash` encoding, and dominant hex colour extraction.
    - ARQ job `process_media_job` (`tasks.py`) with retry handling (`processing | ready | failed`) and cache invalidation; media reorder, caption/alt update, cover toggle, and delete endpoints.
  - **Venues (`backend/app/modules/venues/`)**:
    - Public `GET /api/v1/venues` (`pg_trgm` text search, capacity, date `availability_hint`, facilities, category, price range, sorting, cursor pagination, Redis cache), `GET /api/v1/venues/{slug}` (full public serializer + 7-day mini availability), `GET /api/v1/venues/{slug}/reviews`, `POST /api/v1/bookings/{booking_id}/review`, and `/api/v1/me/favourites`. Removed the shadowed `GET /venues/{venue_id}/availability` route from `app/modules/venues/router.py` so `create_app()` cleanly delegates that endpoint exclusively to A03's `app.modules.availability.router.public_router` (keeping `venues.service.get_venue_availability` available as an internal helper).
    - Admin CRUD, draft/preview/publish/versions/restore, `PATCH /api/v1/admin/venues/{venue_id}/booking-mode` (`venues.booking_mode`), override permission gates (`config.cancellation` / `config.deposit`), `venue_coordinator` venue scoping, coordinator assignments, review moderation, and safe archive-vs-delete.
  - **CMS, Forms & Contact (`backend/app/modules/cms/`, `backend/app/modules/forms/`, `backend/app/modules/contact/`)**:
    - Public `GET /api/v1/content/{key}` (rejects internal `_`-prefixed keys; `cancellation_policy` embeds live `cancellation.tiers` table) + admin CMS draft/preview/publish/versions/restore + `/api/v1/admin/branding`.
    - Public `GET /api/v1/forms/{customiser,profile}` + admin draft/preview/publish/versions/restore with strict Pydantic v2 discriminated-union validation across all 11 field types.
    - Public `GET /api/v1/contact`, `POST /api/v1/contact/callback-request`, admin `/api/v1/admin/contact`, `/api/v1/admin/meeting-slots` CRUD, `/api/v1/admin/callback-requests`, and `/api/v1/admin/blackouts` (`holiday` `Block` entries).
  - **Seed Scripts (`backend/scripts/seed_catalog.py`, `backend/scripts/seed_bookings.py`, `backend/scripts/seed.py`)**:
    - Idempotent CLI `scripts/seed.py --profile demo|empty` creating `coordinator@sjbit.local` (assigned to CSC Seminar Hall), 12 facilities, 12 add-ons, 6 venues (Main Auditorium, SJBIT Gallery, CSC Seminar Hall, Department Seminar Hall [instant], Indoor Stadium, Board Room [instant]), rate cards, pricing rules, 7 CMS blocks, customiser & profile forms, meeting slots, 19×4 notification templates, 30 real MinIO-processed images, and 13 demo bookings spanning all 11 lifecycle statuses plus invoices, credit note, reviews, maintenance/priority blocks, and callback request.
  - **Automated Tests (`backend/tests/{unit,integration}/{pricing,venues,media,cms}/`)**:
    - 39 passing unit and integration tests using `create_app()` directly and covering pricing golden cases, sanitizers, publishing tokens/diffs, discriminated form schemas, EXIF stripping/variants/bomb guards, full admin API venue lifecycle, archive vs delete, time-aware add-on stock, RBAC scoping, real MinIO presign/upload/worker pipeline, CMS/forms/contact, holiday blackouts verified via A03's canonical `VenueAvailabilityResponse` (`days[0].status == "blackout"`, `booked_ranges`, `hourly_slots`), and seed idempotency.

- **Partial**:
  - `backend/app/workers/worker.py` and `infra/docker-compose.yml` remain outside A02's owned paths; worker registration (`process_media_job`) and container volume mounts (`../assets_src:/assets_src:ro`, `../tools:/tools:ro`) are logged in `docs/PROGRESS.md` under **Requests to other agents** (`backend/app/main.py` router mounting is now live in `create_app()`).

- **Blocked**: None.

## 2. Contract Changes

No changes were made to `docs/contracts/enums.md`, `docs/contracts/permissions.md`, `docs/contracts/settings_keys.md`, or `docs/contracts/error_codes.md`.

## 3. Requests to Other Agents

Logged in `docs/PROGRESS.md`:
- **Core / Integrator (`backend/app/main.py`, `backend/app/workers/worker.py`, `infra/docker-compose.yml`)**:
  1. Mount A02 routers under `/api/v1` in `backend/app/main.py` (`venues`, `catalog`, `pricing`, `media`, `cms`, `forms`, `contact`), mounting `app.modules.availability.router.public_router` prior to `app.modules.venues.router.public_router` so A03's `granularity`-aware `GET /venues/{venue_id}/availability` route handles that path.
  2. Register `app.modules.media.tasks.process_media_job` in `WorkerSettings.functions` inside `backend/app/workers/worker.py`.
  3. Mount `../assets_src:/assets_src:ro` and `../tools:/tools:ro` on `api` in `infra/docker-compose.yml` so `make seed` executes `tools/seed_media.py` automatically inside the container.

## 4. Verification Commands Run

Executed inside `sjb-venue-hub/` against the isolated A02 test DB (`sjb_venue_hub_a02_test`), Redis DB 3, and live MinIO container after the final code edit:

```sh
docker compose -f infra/docker-compose.yml exec -T api ruff check \
  app/core/publishing.py app/modules/venues app/modules/catalog app/modules/pricing \
  app/modules/media app/modules/cms app/modules/forms app/modules/contact \
  scripts/seed_catalog.py scripts/seed_bookings.py scripts/seed.py \
  tests/unit/pricing tests/unit/venues tests/unit/media \
  tests/integration/venues tests/integration/media tests/integration/cms

docker compose -f infra/docker-compose.yml exec -T api mypy \
  app/core/publishing.py app/modules/venues app/modules/catalog app/modules/pricing \
  app/modules/media app/modules/cms app/modules/forms app/modules/contact

docker compose -f infra/docker-compose.yml exec -T \
  -e TEST_DATABASE_URL=postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_a02_test \
  -e REDIS_URL=redis://redis:6379/3 \
  api pytest -v \
  tests/unit/pricing tests/unit/venues tests/unit/media \
  tests/integration/venues tests/integration/media tests/integration/cms

# End-to-end seed + real media pipeline run + idempotent re-run against MinIO:
docker compose -f infra/docker-compose.yml run --rm -T --no-deps \
  -v "$(pwd)/assets_src:/assets_src:ro" -v "$(pwd)/tools:/tools:ro" \
  -e DATABASE_URL=postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_a02_test \
  -e REDIS_URL=redis://redis:6379/3 \
  api python scripts/seed.py --profile demo
```

Observed results:
- `ruff check`: `All checks passed!`
- `mypy` (`strict = true`): `Success: no issues found in 36 source files`
- `pytest -v` (against `create_app()`, `sjb_venue_hub_a02_test`, Redis `/3`): `39 passed in 14.59s`
- `scripts/seed.py --profile demo`: `venue_count=6`, `venues_uploaded=18`, `addons_uploaded=12`, `created_bookings=13`; idempotent second run reported `venues_uploaded=0`, `addons_uploaded=0`, `created_bookings=0`.

## 5. Decisions Differing from Prompts

1. **Pure-Python allow-list HTML/SVG sanitizers instead of adding `nh3`/`bleach` to `pyproject.toml`**: Because `pyproject.toml` is outside A02 ownership and neither `nh3` nor `bleach` is installed in the foundation image, `app/core/publishing.py` implements strict stdlib `html.parser` and `xml.etree.ElementTree` allow-list sanitizers (`sanitize_html`, `sanitize_svg`) with full XSS/DOCTYPE unit test coverage.
2. **Entity draft/version storage via existing `cms_blocks` & `content_versions` tables**: Because `0001_v1_initial_schema.py` (outside A02 ownership) does not include dedicated `venue_versions`/`addon_versions` tables or `venues.seating_layouts`, `EntityPublishingService` persists draft (`version = 0`) and published (`version >= 1`) entity snapshots in `cms_blocks`/`content_versions` under `_entity:{type}:{id}` keys (blocked from public `GET /content/{key}`), keeping all 46 v1 tables untouched while delivering full draft/preview/publish/diff/restore parity.
3. **Add-on sort order stored in `_catalog:addon_order` CMS record**: `addons` in `0001_v1_initial_schema.py` has no `sort_order` column, so `POST /admin/addons/reorder` persists the ordered UUID list under `_catalog:addon_order` and sorts public/admin/venue add-on queries consistently without altering schema migrations.
4. **Media worker job module placement**: Placed `process_media_job` in `backend/app/modules/media/tasks.py` (within A02's owned `backend/app/modules/media` path) rather than creating an unowned file under `backend/app/workers/jobs/`, and logged a wiring request for `backend/app/workers/worker.py`.
