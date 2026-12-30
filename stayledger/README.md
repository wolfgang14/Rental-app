# StayLedger

**100% Free, Open Source (MIT), Offline-First PG, Hostel & Rental Management App for Android.**

StayLedger is a clean-room, open-source reimplementation of the common operational workflows found in modern PG/hostel management apps—built strictly **without** subscriptions, paywalls, ads, cloud servers, analytics, telemetry, or internet access.

---

## Privacy & Offline Guarantees

- **Zero Network Permissions**: `android/app/src/main/AndroidManifest.xml` explicitly removes `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_NETWORK_STATE`, and `CHANGE_WIFI_STATE` with `tools:node="remove"`.
- **Zero Cloud Backup**: `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `android:dataExtractionRules` exclude all app files from Google Drive cloud sync and device transfers.
- **Zero Third-Party Plugins / Trackers**: Only the Flutter SDK + `material_ui` are used—no Firebase, no analytics, no billing SDK, no ad networks, no HTTP clients.
- **Atomic On-Device Storage**: All records persist in app-private `stayledger_db.json` (atomic `.tmp` swap + rolling `.bak` backup).
- **Live Permission Audit**: Open **More → Settings & Privacy Audit** inside the app to inspect `PackageManager` requested permissions at runtime.

---

## Features

- **Multi-Property Dashboard**: Switch between All Properties or any individual PG/Hostel/Flat. View live occupancy bar, billed vs collected, pending/overdue dues, expenses, net profit, alerts, and cash-flow comparison.
- **Smart Floor Plan & Occupancy Calendar**: Floor-wise color-coded bed grid (Vacant, Occupied, Notice, Booked, Blocked), one-tap bed actions, token reservations, and upcoming move-out/move-in timeline.
- **People Management**: Active, Under Notice, Bookings, Old Tenants, and Blacklist tabs with search and filters (Has Dues, KYC Pending, Police Pending, Veg/Jain).
- **Offline Onboarding & KYC Vault**: Store tenant, guardian, and stay details, police verification status, and attach local ID photos/PDFs copied strictly into app-private storage.
- **Rent Cycle, Late Fees & Receipts**: One-tap monthly rent generation (idempotent), configurable late fee policy (None / Flat / Per-Day / Per-Day Capped after grace days), partial/full payment recording, UTR tracking, sequential offline receipts, native PDF printing, and copyable offline reminder messages.
- **Electricity Sub-Meter Billing**: Room-wise opening/closing meter readings, unit calculation, and automatic equal-split due generation across current room occupants. Also supports flat per-bed electricity.
- **Expenses & Security Deposits**: Track vendor bills with optional local bill photo attachments, held deposits, and move-out deposit settlement calculator (deducting unpaid rent, utilities, damages, and notice shortfall).
- **Move-Out & Key Handover**: Notice period tracking, stay extension, bed transfer (including cross-property), local key handover PIN, blacklist toggle, and printable Leave & License summary.
- **Daily Operations**: Weekly food menu with Veg/Non-Veg/Jain headcount, Entry/Exit Gate Log (tenants, visitors, deliveries, curfew late flags & approvals), daily roll-call attendance, notice board, and vehicle register.
- **Leads / Enquiries CRM**: Pipeline stages (New → Visited → Follow-Up → Booked → Converted/Lost) with one-tap conversion to active tenant.
- **Complaints & Issue Analytics**: Maintenance ticket lifecycle, activity log, staff assignment, optional auto-expense logging, and category analytics.
- **Staff, Salaries & Checklists**: Team roster with property permissions, daily attendance, monthly salary sheet (advances/deductions + auto-expense), and routine task checklists.
- **22 CSV Exports & Full JSON Backup/Restore**: Uses Android Storage Access Framework (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`) so no broad storage permissions are needed.
- **Offline Tenant Self-View Mode**: Switch into any tenant's simplified view to check room, dues, receipts, today's menu, notices, gate logs, and raise complaints—all on-device.

---

## Build & Audit

```bash
flutter test
flutter build apk --release
# Verify zero network permissions in the compiled release APK:
/opt/android-sdk/build-tools/35.0.0/aapt2 dump permissions build/app/outputs/flutter-apk/app-release.apk
```

## License

Licensed under the [MIT License](LICENSE).
