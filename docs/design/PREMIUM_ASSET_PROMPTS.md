# SJB Venue Hub — Premium Asset Prompts & Media Spec Guide

> **Purpose:** Use these prompts (Gemini / Veo / Sora / Runway / Midjourney / Imagen) to generate crisp, **watermark-free**, **text-free** visual assets that elevate both **Venue Booking App (App A)** and **Staff Console (App B)** to `ref_1` / `ref_2` / `ref_3` / Airbnb / Zepto visual standards.
>
> **Strict Rule for All Outputs:**
> - **ZERO text, letters, numbers, logos, watermarks, or sparkle icons** in any corner.
> - **Negative Prompt (append everywhere):** `text, typography, letters, signature, watermark, logo, sparkle icon in corner, Gemini star, UI overlay, neon glow, sci-fi cyberpunk, cheap clipart, burlap sack texture, grainy noise, low-resolution blur`

---

## Drop-In Delivery Instructions (Zero Manual Renaming Required)

Once you generate the videos and images, place them into:

```text
sjb-venue-hub/custom_assets_drop/
  videos/   (up to 6 MP4 files, each <= 10 seconds, ideally 24–30 fps)
  images/   (PNG with transparency for objects/diagrams, PNG/WebP/JPG for photos/textures)
```

Using the **exact filenames** listed below ensures our asset pipeline subagent automatically:
1. Extracts WebP keyframe sequences (for zero-buffer 30fps Flutter splash animations — no black decoder flash on Android).
2. Crops/compresses responsive `@1x` + `@card` WebP variants and strips outer corners if needed.
3. Strips solid backgrounds / preserves true alpha transparency for still-life objects so they never look like white sticker boxes.
4. Seeds venue & add-on photography directly into PostgreSQL/MinIO **and** updates bundled fallback assets in both Flutter apps.

---

## Global Aesthetic Bible ("The Quiet Atrium")

- **Palette:** Deep Midnight Navy `#0F2238`, Honed Limestone / Warm Alabaster `#F6F2EA`, Sunlit Travertine `#EAE2D3`, Aged Brushed Brass `#B08D57`, Warm Walnut Wood `#4B3626`.
- **Lighting:** Soft architectural morning or blue-hour side-lighting with quiet shadow gradients (`ref_1` moody evening contrast + `ref_2` crisp daylight gallery clarity + `ref_3` warm sand/dark split).
- **Camera / Medium:** Medium-format architectural photography (`35mm–50mm` rectilinear lens, vertical lines straight, shallow natural depth, calm editorial magazine pacing).

---

## Part 1 — Up to 6 Short Videos (`<= 10 seconds` each)

These 6 clips replace the static wall-texture splash and unpopulated video stubs. **Video 1 & Video 2** will be frame-extracted via `ffmpeg` into high-FPS crisp WebP sequences for instant-boot native-feel splash animation; **Videos 3–6** will power live looping / one-shot architectural motion surfaces.

### Video 1 — Renter App Cold Splash (Frame-Extracted Primary)
- **Target Filename:** `custom_assets_drop/videos/splash_atrium_portrait.mp4`
- **Specs:** Duration **`5.0s`** (`<=10s`) · Aspect **`9:16` (`1080x1920`)** · **`30 fps`**
- **Prompt:**
  > Minimalist architectural film inside a deep midnight navy (`#0F2238`) honed stone foyer facing a tall subtle brass-trimmed archway. Slow, graceful beam of warm golden morning sunlight glides smoothly from bottom-left across the dark stone wall toward the center arch between 0.5s and 3.2s, illuminated dust motes drifting softly. In the final 1.8 seconds (3.2s to 5.0s), the light softens and settles into a calm, evenly dark deep-navy upper-middle negative space ideal for clean typography overlay. Locked subtle tripod push-in (`<3%` motion), f/4 medium-format cinema look, serene luxury hospitality mood, strictly no text, no watermarks, no logos.

### Video 2 — Staff Console & Tablet Splash (Frame-Extracted Wide)
- **Target Filename:** `custom_assets_drop/videos/splash_atrium_landscape.mp4`
- **Specs:** Duration **`5.0s`** (`<=10s`) · Aspect **`16:9` (`1920x1080`)** · **`30 fps`**
- **Prompt:**
  > Wide architectural cinema shot looking down an understated stone colonnade bathed in deep midnight navy (`#0F2238`) blue-hour shadow on the left and warm interior brass sconce glow spilling from tall walnut double doors on the right. Subtle slow horizontal camera glide of 15cm while golden light sweeps gently across fine brass floor inlay lines, coming to a serene still settle in the final 1.5 seconds with rich dark unobstructed negative space on the left half. Crisp architectural verticals, zero people, strictly no text or corner watermarks.

### Video 3 — Staff Console Sign-In Architectural Loop
- **Target Filename:** `custom_assets_drop/videos/staff_login_timeline_loop.mp4`
- **Specs:** Duration **`8.0s`** seamless loop (`<=10s`) · Aspect **`4:3` (`1440x1080`)** · **`30 fps`**
- **Prompt:**
  > Seamless 8-second looping architectural background video of a dark midnight navy slate feature wall with vertical recessed fluted stone channels and slender brushed brass architectural trims. Soft natural sunlight filtered through exterior louvers drifts slowly across a few inches in an unbroken seamless breathing loop, casting calm warm highlights along the brass hairlines. Stationary camera, quiet institutional gravitas, dark rich shadows suitable behind crisp white text, no people, no text, no watermarks.

### Video 4 — Renter Intro Onboarding Walkthrough Showcase
- **Target Filename:** `custom_assets_drop/videos/intro_walkthrough_atrium.mp4`
- **Specs:** Duration **`8.0s`** seamless loop (`<=10s`) · Aspect **`4:5` (`1080x1350`)** · **`30 fps`**
- **Prompt:**
  > Seamless luxury hospitality montage-glide moving through an iconic modern university cultural atrium: starting softly on sunlit pale travertine arches, gliding smoothly past warm walnut acoustic slatted walls of a grand auditorium bathed in dramatic golden light bars, ending smoothly back on calm stone geometry. Shallow depth of field, warm limestone (`#F6F2EA`), deep navy shadows (`#0F2238`), muted brass reflections (`#B08D57`), serene `24fps` film cadence, no text, no watermarks.

### Video 5 — Payment Success & Request Submitted Glow
- **Target Filename:** `custom_assets_drop/videos/confirmation_atrium_glow.mp4`
- **Specs:** Duration **`6.0s`** one-shot settle (`<=10s`) · Aspect **`9:16` (`1080x1920`)** · **`30 fps`**
- **Prompt:**
  > Deep midnight navy (`#0F2238`) plastered alcove framed subtly at the bottom corners with brushed antique brass fillets. Between 0s and 2.5s, a soft warm candlelight-amber radial glow rises from below and softly illuminates subtle concentric recessed plaster curves. From 2.5s to 6.0s the center-top 65% remains dark, calm, and perfectly uncluttered so a floating ivory pass card and dark/white typography sit legibly over it. No fireworks, no confetti, strictly refined architectural light, no text or watermarks.

### Video 6 — Empty States & "All Caught Up" Desk Loop
- **Target Filename:** `custom_assets_drop/videos/empty_atrium_calm_loop.mp4`
- **Specs:** Duration **`6.0s`** seamless loop (`<=10s`) · Aspect **`1:1` (`1080x1080`)** · **`24 fps`**
- **Prompt:**
  > Seamless 6-second overhead studio still-life on smooth pale cream alabaster stone (`#F6F2EA`): a sleek shallow walnut valet tray holding a small minimalist brushed-brass concierge desk bell and a crisp blank cream invitation card, untouched and orderly. Natural morning window shadow of a delicate palm leaf sways imperceptibly across the stone corner in a gentle seamless loop. Clean soft shadow, bright clean `#F6F2EA` background margins, no text, no watermarks.

---

## Part 2 — Custom Image Assets (Clean, Watermark-Free, Surface & UI Replacements)

### Group A — Signature Architectural Heroes & Left-Weighted Banners
*(Specifically composed so overlay search bars & white hero text have crisp contrast without muddy full-frame dark scrims.)*

1. **`custom_assets_drop/images/explore_header_atrium.png`** (`16:9`, e.g. `1920x1080`)
   > Architectural dusk photography of an upscale contemporary university cultural hub colonnade. Top 45% holds quiet, clean dark twilight indigo-navy sky (`#0F2238`) and smooth shaded limestone fascia for unobstructed header readability; lower-right shows warm interior amber light glowing through tall arched glass gallery windows and travertine pillars. Crisp medium-format rectilinear composition, zero text, zero corner sparkles/watermarks.

2. **`custom_assets_drop/images/intro_hero_auditorium.png`** (`4:5`, e.g. `1200x1500`)
   > Sunlit contemporary auditorium foyer photographed straight-on through a tall honed limestone archway: warm teak timber acoustic panels, recessed brass handrails, and soft golden morning light streaming across travertine floors. Subtle darker shadow pocket along the bottom 25% edge for sheet transition. Luxury editorial hospitality magazine look, no people, no text, no watermarks.

3. **`custom_assets_drop/images/login_split_colonnade.png`** (`3:4`, e.g. `1200x1600`)
   > Atmospheric evening view of a serene architectural campus atrium walkway lined with fluted stone piers and warm muted brass wall lanterns illuminating cream plaster arches against deep navy evening tones (`#0F2238`). Balanced tranquil composition, no text, no watermarks.

4. **`custom_assets_drop/images/principal_overview_banner.png`** (`21:9` ultra-wide, e.g. `2100x900`)
   > Ultra-wide editorial architectural photograph of a grand sunlit university auditorium gallery **explicitly weighted dark on the left 45%** (deep clean midnight navy architectural shadow wall `#0F2238` with zero clutter) smoothly opening on the **right 55%** into warm sunlit travertine arches and honey walnut seating tiers. Built so crisp white dashboard headlines read effortlessly over the left side without dimming the sunlit architecture on the right. No text, no watermarks.

5. **`custom_assets_drop/images/staff_home_desk_banner.png`** (`21:9` ultra-wide, e.g. `2100x900`)
   > Ultra-wide overhead/three-quarter studio shot of an executive architectural desk: **deep smooth midnight navy leather desk pad covering the left 50%** for high-contrast UI typography, transitioning on the **right 50%** to a crisp pale cream stone surface holding a brass fountain pen, heavy brass scale ruler, and rolled linen architectural tube under soft warm sunlight. No text, no logos, no watermarks.

6. **`custom_assets_drop/images/customiser_blueprint_thumb.png`** (`1:1`, `800x800`)
   > Minimalist crisp architectural floorplan blueprint illustration drawn in fine brushed-brass lines (`#B08D57`) and warm ivory dots on a solid deep midnight navy matte ground (`#0F2238`), depicting a circular auditorium stage surrounded by acoustic arcs. Flat crisp vector-like architectural drafting aesthetic, no words, no numbers, no watermarks.

---

### Group B — Clean Subtle Surface Textures (Replaces Coarse Burlap & Chalky Plaster)

7. **`custom_assets_drop/images/warm_limestone_matte.png`** (`1:1`, `1024x1024`, seamlessly tileable)
   > Ultra-subtle flat top-down photograph of archival warm cotton rag museum paper / micro-honed limestone in pure pale warm alabaster (`#F6F2EA`), maximum tonal variation within 2%–3% luminance so black `#14202E` body text remains razor sharp. Completely free of coarse burlap weave, dark brown specks, wrinkles, or corner watermarks.

8. **`custom_assets_drop/images/navy_anodised_matte.png`** (`1:1`, `1024x1024`, seamlessly tileable)
   > Smooth architectural matte midnight navy (`#0F2238`) limewash velvet wall surface with subtle deep tonal warmth and faint radial ambient shading, zero chalky pale grey streaks, zero glare, dark enough for crisp `#FAF8F4` off-white text at >10:1 contrast. No watermarks.

9. **`custom_assets_drop/images/champagne_brass_satin.png`** (`16:9`, `1200x675`)
   > Close-up horizontal macro texture of finely brushed satin architectural champagne brass (`#B08D57`) with soft delicate linear grain and even champagne luster. Clean borderless metallic foil/hairline strip material, no text, no watermarks.

---

### Group C — Isolated Still-Life Objects (**Transparent PNGs** — Zero White Box Stickers!)
*(Generate with isolated plain neutral background or explicit transparent background; our asset script also auto-mattes transparent alpha edges.)*

10. **`custom_assets_drop/images/object_pass_card.png`** (`1:1`, `1024x1024`, PNG transparent background)
    > Studio 3D still life render of an architectural luxury venue pass card crafted from warm cream thick cotton stock framed with a thin recessed brushed brass foil border, angled slightly at 12 degrees with soft contact shadow underneath, **isolated on a pure transparent PNG background** (zero solid white rectangle card backdrop). Strictly no printed text or logos on the card.

11. **`custom_assets_drop/images/object_wax_brass_seal.png`** (`1:1`, `1024x1024`, PNG transparent background)
    > Studio product photograph of a machined heavy solid brushed-brass desk seal stamp resting slightly angled next to a blank circular champagne-brass wax seal medallion with geometric concentric rings (no letters), **isolated on a pure transparent background**. Clean luxury tactile detail.

12. **`custom_assets_drop/images/object_brass_bell.png`** (`1:1`, `1024x1024`, PNG transparent background)
    > Studio product render of a refined minimalist dome hotel concierge desk bell crafted in satin brushed brass on a dark walnut base ring, three-quarter studio lighting, **isolated on a pure transparent background**. No text, no watermarks.

13. **`custom_assets_drop/images/object_hourglass.png`** (`1:1`, `1024x1024`, PNG transparent background)
    > Minimalist architectural hourglass with warm walnut discs, slender brushed brass rods, and fine pale limestone sand half-fallen inside clear glass, **isolated on a pure transparent background**. Soft editorial studio reflections, no text.

14. **`custom_assets_drop/images/object_folio_ribbon.png`** (`1:1`, `1024x1024`, PNG transparent background)
    > Thick archival cream cotton-linen presentation folio closed neatly with a thin muted gold-brass grosgrain ribbon tied flat at center, three-quarter angle, **isolated on a pure transparent background**. No lettering, no watermarks.

15. **`custom_assets_drop/images/object_brass_key.png`** (`1:1`, `1024x1024`, PNG transparent background)
    > Sculptural minimalist heavyweight solid brass architectural master key attached to a tiny navy calfskin oval key fob (blank leather, no letters), **isolated on a pure transparent background**. Clean studio shadow.

---

### Group D — Architectural Category & Venue Photography (Watermark-Free Airbnb/Ref-2 Grade)

16. **6 Category Hero Tiles (`custom_assets_drop/images/cat_*.png`, `4:3`, `1200x900`)**
    - `cat_auditorium.png`: Grand architectural timber-and-brass university auditorium tiered seating glow, warm sunlit atmosphere, no people, no text, no watermark.
    - `cat_conference.png`: Luxury executive walnut boardroom with sculptural travertine table, ergonomic leather chairs, warm indirect cove light, floor-to-ceiling greenery window view, no watermark.
    - `cat_seminar_hall.png`: Contemporary bright acoustic seminar hall with crisp tiered rows, subtle brass strip accents, pale oak desks, daylight skylights, no watermark.
    - `cat_gallery.png`: Museum-grade alabaster limestone exhibition atrium gallery with high vaulted arches, travertine plinths, warm track spotlights, no watermark.
    - `cat_outdoor.png`: Twilight-lit sculpted stone courtyard amphitheatre framed by architectural brick arches, ornamental palms, and warm brass bollard uplights, no watermark.
    - `cat_sports.png`: Clean architectural indoor multipurpose sports court pavilion with high pale timber trusses, polished hardwood floor, sunlit clerestory glass, no watermark.

17. *(Optional clean hero upgrades replacing watermarked `assets_src/venues/*` — `16:10`, `1600x1000`, zero Gemini stars):*
    - `venue_main_auditorium.png`, `venue_csc_seminar.png`, `venue_boardroom.png`, `venue_dept_seminar.png`, `venue_art_gallery.png`, `venue_outdoor_amphitheatre.png` — architectural sunlit interiors matching the category descriptions above, ultra-clean warm highlights matching `ref_2` (`StayNest`) clarity and `ref_1` atmosphere.

18. **12 Clean Add-on Studio Equipment Cards (`custom_assets_drop/images/addon_*.png`, `1:1`, `1024x1024`)** *(for tap-to-enlarge add-on detail cards — crisp soft light `#F3EFE6` stone surface backdrop, architectural studio lighting, no text/labels)*:
    - `addon_chairs.png`: Stack of champagne-brass frame banquet chairs upholstered in ivory boucle linen on warm stone floor.
    - `addon_tables.png`: Sleek crisp ivory draped banquet conference table on warm limestone floor.
    - `addon_wireless_mic.png`: Matte black and brushed gold handheld condenser microphone + beltpack receiver arranged cleanly on travertine tray.
    - `addon_podium.png`: Sculptural walnut and brushed brass architectural lectern podium in studio sidelight.
    - `addon_projector.png`: Sleek matte obsidian-and-brass laser ceiling/tabletop 4K cinema projector on clean stone pedestal.
    - `addon_speakers.png`: Twin minimalist slim matte-navy architectural column line-array acoustic speaker towers.
    - `addon_stage_extension.png`: Modular walnut hardwood & brushed steel architectural riser stage platform section.
    - `addon_lighting.png`: Sleek matte black and brass architectural LED stage Par/Fresnel theatrical lighting fixture pair.
    - `addon_live_stream.png`: Minimalist cinema camera on fluid tripod head with subtle brass accents in clean architectural studio.
    - `addon_registration_desk.png`: Curved fluted white oak and brass hospitality check-in concierge counter.
    - `addon_ac_boost.png`: Clean architectural brass-accented brushed aluminum chiller louver grille / climate diffuser sculptural unit.
    - `addon_power_backup.png`: Minimalist brushed slate & brass silent architectural acoustic enclosure box (clean hospitality hardware feel).

---

### Group E — Isometric Seating Layout Diagrams (For Venue Detail & Booking Layout Picker)

*(Minimalist editorial architectural drafting diagrams in `#0F2238` midnight navy + `#B08D57` brass ink on `#FAF8F4` pure cream ground or transparent PNG, NO text labels inside image.)*

19. **`custom_assets_drop/images/layout_theatre.png`** (`4:3`, `1200x900`)
    > Minimalist clean isometric architectural floorplan diagram on pure smooth `#FAF8F4` cream paper: a subtle curved walnut/brass stage podium arc at top facing straight tidy rows of tiny navy blue (`#0F2238`) theatre seats with clear center aisles and delicate thin brass spacing guide hairlines. Crisp technical vector elegance, zero text, zero numbers, no watermark.

20. **`custom_assets_drop/images/layout_classroom.png`** (`4:3`, `1200x900`)
    > Minimalist clean isometric architectural floorplan diagram on pure smooth `#FAF8F4` cream paper: front presenter lectern in brass outline facing orderly rows of sleek horizontal wooden classroom tables paired with tiny navy chairs (`#0F2238`) and crisp geometric aisles. Flat clean editorial drafting aesthetic, zero text, no watermark.

21. **`custom_assets_drop/images/layout_banquet.png`** (`4:3`, `1200x900`)
    > Minimalist clean isometric architectural floorplan diagram on pure smooth `#FAF8F4` cream paper: balanced grid of round ivory & brass-rimmed banquet tables, each neatly ringed by 8 tiny navy (`#0F2238`) chairs around an open central stage apron. Crisp architectural illustration, zero text, no watermark.

22. **`custom_assets_drop/images/layout_cabaret.png`** (`4:3`, `1200x900`)
    > Minimalist clean isometric architectural floorplan diagram on pure smooth `#FAF8F4` cream paper: angled round cabaret tables arranged in a half-moon Crescent pattern where 5 navy (`#0F2238`) chairs sit along the rear arc facing a warm brass front presentation platform. Crisp technical elegance, zero text, no watermark.

---

## Asset Slot Summary (Quick Checklist)

| Bucket | Count | Mandatory? | Notes |
|---|---|---|---|
| **Videos (`<=10s` `.mp4`)** | **6** | Recommended (User offered 6) | Videos 1–2 become 30fps splash frame sequences; 3–6 power login, onboarding, confirmation, empty states. |
| **Hero / Banner Plates** | **6** | Strongly recommended | Eliminates Gemini corner sparkles & fixes Staff Dashboard left-side contrast. |
| **Surface Textures** | **3** | Optional (can also fix via clean Flutter/Python filter) | Replaces coarse burlap `linen_ivory` with crisp alabaster museum stone. |
| **Transparent Still-Life Objects** | **6** | Strongly recommended | Eliminates white rectangular sticker look over `#FAF8F4` & `#0F2238`. |
| **Categories / Venues / Add-ons** | **6–24** | Optional (or we strip watermarks from existing `A02`/`A07`) | Existing `assets_src/` venue/addon photos are usable once cropped 3% to strip bottom-right Gemini corner watermark! |
| **Seating Layout Diagrams** | **4** | Nice-to-have polish | Makes layout selection in Venue Detail & Booking Flow look truly bespoke. |

> **Important Note on Existing Assets:** You do **not** have to regenerate all 60 venue/add-on photos unless you want custom styles — our upgrade pipeline can immediately crop/clean the corner watermark on existing `A02`/`A07` WebPs AND bundle the add-on/venue photos directly so everything looks sharp offline and over Tailscale, while any new files you drop into `custom_assets_drop/` override cleanly!
