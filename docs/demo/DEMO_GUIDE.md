# SJB Venue Hub — End-to-End Demo Walkthrough Guide

**Purpose:** Step-by-step live walkthrough demonstrating all 5 acts of **SJB Venue Hub** (App A Public/Renter + App B Staff Console + FastAPI/Worker/Mailpit/MinIO).  
**Sample Artifact:** Pre-generated GST Tax Invoice PDF included at [sample_invoice.pdf](file:///Users/falcon/Downloads/sjb-venue/sjb-venue-hub/docs/demo/sample_invoice.pdf).

---

## Pre-Flight Startup & Device Setup

1. Ensure the 6-service Docker stack is running and seeded:
   ```bash
   make up
   make seed
   curl -s http://localhost:8000/readyz
   # Expected: {"status":"ready","checks":{"database":"ok","redis":"ok","storage":"ok"}}
   ```
2. **Running Live-Backend Release APKs on Physical Android Devices (via USB):**
   Both production-mode APKs (`USE_FAKE_API=false`) are prebuilt with:
   `--dart-define=USE_FAKE_API=false --dart-define=API_BASE_URL=http://localhost:8000/api/v1 --dart-define=ENV=local --dart-define=AUTH_MODE=dev`
   - Forward the API and MinIO ports over USB and install both APKs:
     ```bash
     adb reverse tcp:8000 tcp:8000
     adb reverse tcp:9000 tcp:9000
     adb install -r apps/venue_booking_app/build/app/outputs/flutter-apk/app-release.apk
     adb install -r apps/staff_console/build/app/outputs/flutter-apk/app-release.apk
     ```
   - Live HTTP wiring active in both APKs: App A uses `Http*Repository` adapters (`HttpAuthRepository`, `HttpVenuesRepository`, `HttpBookingsRepository`, etc.) and App B additionally activates `HttpStaffConsoleRepository` with live SSE event streaming (`/staff/stream`).
3. Open supporting local UIs in browser tabs:
   - **Swagger / OpenAPI Docs:** `http://localhost:8000/docs`
   - **Mailpit Email Inbox:** `http://localhost:8025`
   - **MinIO Storage Console:** `http://localhost:9001`

### Seeded Local Login Credentials
| Role | Email / Identifier | Password | 2FA Code (Local Dev) |
|---|---|---|---|
| **Renter (External Org)** | `renter.org@example.com` | `SjbRenter@2026!` | N/A |
| **College Administration** | `admin@sjbit.local` | `SjbAdmin@2026!` | `000000` |
| **Principal** | `principal@sjbit.local` | `SjbPrincipal@2026!` | `000000` |
| **Finance Office** | `finance@sjbit.local` | `SjbFinance@2026!` | `000000` |
| **Super Admin** | `super@sjbit.local` | `SjbSuper@2026!` | `000000` |

---

## Act 1 — Public Discovery, Smart Customiser & Slot Availability (App A)

1. Launch **Venue Booking App (App A)** on Web/Desktop or Mobile.
2. Browse the 6 seeded SJBIT venues (*Main Auditorium*, *SJBIT Gallery*, *CSC Seminar Hall*, *Dept. Seminar Hall*, *Indoor Stadium*, *Board Room*).
3. Open **Event Customiser** ("Describe your event"), choose **400–600 guests**, **Stage & Microphone**, and a weekend date.
4. Observe ranked recommendations explaining why **Main Auditorium** fits (`capacity`, `facilities`, `budget`, `availability`), then open the venue page and inspect the live availability timeline in **IST** (`Asia/Kolkata`).

---

## Act 2 — Booking Submission, Worked GST Pricing & Two-Step Governance (App A -> App B)

1. As **Renter (`renter.org@example.com`)**, configure a **6-hour** weekend booking of **Main Auditorium** with **25 extra banquet chairs** (`₹25` each) + cleaning fee:
   - Base rental (`₹30,000`) + Weekend surcharge 15% (`₹4,500`) + 25 chairs (`₹625`) + Cleaning (`₹2,000`) = **Taxable Subtotal `₹37,125`**
   - 18% GST (`9% CGST ₹3,341.25` + `9% SGST ₹3,341.25` = `₹6,682.50` -> rounded `+₹0.50` = **`₹43,808`** invoice total) + Refundable Security Deposit **`₹5,000`** = **`₹48,808` total payable**.
2. Submit request -> status enters **`pending_admin`** (and shows Escalation warning because weekend external auditorium > threshold requires two steps: Administration -> Principal).
3. Sign in to **App B (`Staff Console`)** as **Administration (`admin@sjbit.local`, 2FA `000000`)**:
   - Inspect request in Queue -> review pricing breakup & dynamic form answers -> click **Approve** -> booking transitions to **`pending_principal`**.
4. Switch to **Principal (`principal@sjbit.local`, 2FA `000000`)**:
   - Inspect home **"Needs your decision"** queue -> click **Approve** -> booking moves to **`approved_awaiting_payment`** with 24h payment deadline!
   - Check Mailpit (`http://localhost:8025`) to see the live notification email sent to the renter.

---

## Act 3 — Mock Razorpay Payment, Frozen Tax Invoice PDF & QR Entry Pass (App A & Mailpit)

1. Return to **App A** (`renter.org@example.com`) -> open **Pay Now** -> complete simulated Razorpay payment (`₹48,808`).
2. Booking confirms immediately (`confirmed`):
   - **Tax Invoice PDF** (`SJB/2026-27/00001`) is generated via WeasyPrint and stored immutably in MinIO (`sample_invoice.pdf` demonstrates output format).
   - **QR Entry Pass** renders for security verification at campus gate.
3. Optional staff check: Verify QR code via `/api/v1/staff/pass/verify`.

---

## Act 4 — Principal Executive Overview, Exports & Priority Reservation (App B)

1. As **Principal (`principal@sjbit.local`)**, open **Reports**:
   - Inspect **Executive overview** tab: 6 KPI tiles, hall utilisation & revenue/GST calm bar charts, and role SLA turnaround metrics.
   - Switch to **Operational reports**, view **Revenue & GST**, and export **PDF** or **Excel (XLSX)**.
2. Open **Priority Reservation**:
   - Select **Main Auditorium** for a rehearsal slot, click **Check impact preview** to check overlapping bookings, confirm priority reservation, and observe the immediate **30-second Undo** bar cleanly cancelling the override if clicked.

---

## Act 5 — Live Venue Instant-Booking Mode & Invoice Template Designer (App B Admin & Super Admin)

1. **Instant Booking Toggle (Administration `admin@sjbit.local`):**
   - Open **Admin -> Venues & modes** -> select **CSC Seminar Hall** (or toggle **Main Auditorium**).
   - Toggle **Instant booking** -> inspect consequence modal (*"This affects new bookings only; requests already in review continue as before"*) -> confirm.
   - Switch back to **Request & approval** -> pick an approval policy or click **Create a new flow** (3-step visual workflow wizard).
2. **Invoice Template Designer (Super Admin `super@sjbit.local`):**
   - Open **Setup -> Tax & invoices -> Invoice template designer**.
   - Reorder/toggle optional blocks (*Bank & UPI Payment Details*, *Watermark*), zoom the live preview, switch table style (*striped* / *bordered* / *minimal*), click **Download sample PDF** or **Publish template** (confirming new invoices immediately adopt the updated design while past issued PDFs stay frozen).
