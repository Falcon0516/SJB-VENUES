# SJB Venue Hub — Staff & Administration Guide

This guide explains day-to-day operations in **App B (`Staff Console`)** for **College Administration**, the **Principal**, **Finance**, and **Super Admin**.

> **Desktop-First Editing:** Heavy configuration editors (Venue details, Pricing rate cards, Dynamic Forms builder, Invoice Template Designer, Escalation Rules, Roles) require a tablet/desktop viewport (`>= 600px`) to prevent accidental taps on mobile. Compact viewports display all configuration screens in calm read-only mode.

---

## 1. College Administration — Daily Venue & Operations Panel (`AdminHubScreen`)

### 1.1 Venues & Booking Modes (`VenuesAdminScreen`) — Instant vs Request + Approval Flows
1. Open **Admin -> Venues & modes** and select any of the 6 campus halls from the left list (e.g., **Main Auditorium** or **CSC Seminar Hall**).
2. Switch to the **Booking & approval** tab (`VenueBookingModePanel`):
   - **Instant Booking toggle:** When **ON**, renters pick an open slot, hold it for 15 minutes, pay immediately via Razorpay, and receive instant confirmation. Best for smaller seminar rooms.
   - **Request & Approval mode (toggle OFF):** Renters submit a request that enters the approval workflow below. Switching modes always opens a consequence confirmation dialog stating clearly that only new bookings are affected and in-flight reviews continue unchanged.
3. **Who needs to approve?** Pick an attached Approval Policy radio card (e.g., *Standard Administration Review*, *Two-Step Governance Review (Admin -> Principal)*) to inspect the visual flow diagram, review SLA deadlines, and plain-language summary.
4. **Create a new flow:** Click **Create a new flow** to open the 3-step guided wizard (Step 1: flow name & mode; Step 2: Administration / Principal / sequence toggles + SLA & payment window; Step 3: live visual preview & save).
5. **Draft -> Diff -> Publish & Media (`VenueMediaManagerPanel`):** All edits auto-save as pending drafts. Click **Publish** to inspect field-by-field before/after diffs (`DiffEntry`), view past versions, or restore a prior published version. Under **Media**, reorder photos, pick the cover hero image, or add accessibility/3D virtual tour links.

### 1.2 Facilities & Add-ons Catalogue (`CatalogAdminScreen`)
- Toggle between **Facilities** (assignable amenities + icons per hall) and **Add-ons** (Extra banquet chairs, microphones, dining tables, live-streaming kits) with billing unit (`piece`, `hour`, `event`), INR pricing, stock count, and archive controls.

### 1.3 Pricing, Rules, Simulator & Blackouts (`PricingAdminScreen`)
- **Rate cards:** Update hourly, half-day, full-day, and cleaning fees per venue and renter category (*External organisation* vs *External individual*).
- **Pricing rules:** Activate or edit surcharges and discounts (such as *Weekend surcharge (+15%)* and *Multi-day discount (-10%)*) using plain-English condition summaries.
- **Price calculator:** Test live server-equivalent breakdowns (rental subtotal + weekend surcharge + add-ons + cleaning fee -> 18% GST -> refundable security deposit).
- **Booking rules & blackouts:** Configure campus operating hours (`08:00–20:00`), Sunday closure, advance booking window (`30` days), minimum notice (`24` hours), hold expiry (`15` mins), payment window (`24` hrs), and add campus-wide or hall-specific blackout dates (*Republic Day*, *VTU Examinations*).

### 1.4 Forms, Content, Contact, Alerts, Users & Branding
- **Forms (`FormsAdminScreen`):** Customise **Event Customiser Questions** and **Booking Request Details** fields, reorder questions, preview live form controls, and publish schema versions.
- **Content (`ContentAdminScreen`):** Draft and publish public FAQ items, terms & conditions, homepage highlights, and venue page policies.
- **Contact (`ContactAdminScreen`):** Set official college venue office phone, email (`venues@sjbit.edu.in`), address, office hours, and WhatsApp enquiry number.
- **Notifications (`NotificationsAdminScreen`):** Review Email and SMS wording per lifecycle trigger, verify Indian DLT Template IDs, preview sample placeholders, and send test emails to Mailpit (`http://localhost:8025`) in local dev.
- **Users (`UsersAdminScreen`):** Browse verified Renters and Staff accounts, invite new staff members, and revoke active sessions cleanly (`POST /admin/users/{id}/revoke-sessions`).
- **Branding (`BrandingAdminScreen`):** Adjust college subtitle, primary navy/brass accent tokens, typography pairing, and preview changes across desktop and mobile mockups before publishing.

---

## 2. Principal — Executive Overview, Reports & Priority Reservations

### 2.1 Executive Overview & Operational Reports (`ReportsExecutiveScreen`)
- **Executive overview tab** (requires `reports.executive`): Displays the Principal editorial summary, 6 live KPI tiles (*Gross revenue (MTD)*, *Hall utilisation*, *Confirmed bookings*, *Median approval time*, *Awaiting Principal*, *Deposits held*), hall utilisation and monthly revenue/GST calm bar charts, and role turnaround SLAs.
- **Operational reports tab:** Switch across 8 operational reports (*Venue utilisation*, *Revenue & GST*, *Peak hours*, *Approval turnaround*, *Internal vs external*, *Top external renters*, *Cancellations & refunds*, *Security deposits*), filter by date preset or specific venue, and export as **PDF** or **Excel (XLSX)**.

### 2.2 Institute Priority Reservation (`PriorityReservationScreen`)
- Select venue, date, start/end times (IST), and reason (*Principal priority override*, *VTU Exam*, *Campus Convocation*), run **Check impact preview** to inspect any overlapping external bookings beforehand, then confirm to reserve the hall immediately and automatically notify impacted external bookings with free reschedule/100% refund options. Includes an immediate **Undo** action bar if needed.

---

## 3. Super Admin — System Governance Setup (`SetupHubScreen`)

Access is strictly restricted per permission code (`config.*`, `roles.manage`):

1. **Tax & Invoice Template Designer (`TaxInvoiceScreen` & `InvoiceTemplateDesignerScreen`):**
   - Visual 3-pane WYSIWYG designer: left pane reorders/toggles invoice blocks (`Header`, `Tax Invoice Items Table`, `GST Tax Breakdown`, `Bank & UPI Payment Details`, `Terms`, `Notes`, `Authorised Signatory`, `QR Verification`); middle pane renders live zoomed A4/Letter preview with optional diagonal watermark (`DRAFT` / `SJBIT COPY`) or backend PDF/PNG verification; right pane configures margins, table style (`striped` / `bordered` / `minimal`), accent palette, and invoice/credit-note numbering patterns (`SJB/{FY}/{SEQ:5}`).
   - **GST & Numbering Rules tab:** Configure college GSTIN (`29...`), legal name, Karnataka state code (`29`), tax-exclusive/inclusive price entry mode, CGST/SGST vs IGST split, SAC codes (`997212` venue rental, `997319` equipment, `998533` cleaning), and deposit non-taxable handling. Reminder banner notes **GSTIN placeholder is ready for Accounts Office confirmation**.
2. **Escalation Rules (`EscalationRulesScreen`):** Drag priority order, build guided `IF <field> <op> <value>` conditions (guests, booking value, duration, advance days, weekend), test outcomes live with **Rule Tester**, and enforce changes for new requests only.
3. **Approval Flows (`ApprovalPoliciesScreen`):** Manage reusable multi-step approval policies across venues.
4. **Cancellation (`CancellationPolicyScreen`) & Deposit (`DepositPolicyScreen`):** Edit tiered refund rules (requiring a `0` hours floor) with live refund preview, plus fixed/percentage/per-venue security deposits with automated post-event release window (`72` hours default).
5. **Roles & Permissions (`RolesPermissionsScreen`):** Inspect plain-language permission checkboxes across roles and preview exact visible navigation items per role.
6. **Integrations (`IntegrationsStatusScreen`), AI & Flags (`AiFlagsScreen`), Audit Log (`AuditLogScreen`), System (`SystemStatusScreen`):** Verify Razorpay/Firebase/Mailpit/Storage health (`GET /readyz`), tune AI Customiser scoring weights (normalised automatically to 100%) and monthly LLM spend cap, inspect immutable before/after audit diffs, and monitor background worker jobs & cron schedules (`GET /admin/jobs`).
