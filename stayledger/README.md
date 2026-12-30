# StayLedger

**100% Free, Open Source (MIT), Local-First Building, Hostel & Rental Management App for Android — with optional Google Drive Backup.**

StayLedger is a clean-room, open-source rental operations app for multi-floor buildings, hostels, co-living spaces, flats, and studios—built strictly **without** subscriptions, paywalls, ads, analytics, or telemetry.

---

## Privacy & Data Guarantees

- **Local-First Architecture**: All core property and room operations run offline from app-private `stayledger_db.json` (atomic `.tmp` swap + rolling `.bak` backup).
- **Optional Google Drive Backup**: `android:allowBackup="true"` with `data_extraction_rules.xml` and `backup_rules.xml` enables Android OS Auto Backup for `stayledger_db.json` and `attachments/` (excluding `.tmp` files). You can also enable in-app **Automatic Google Drive Backup** or manually backup/restore via Android Storage Access Framework (`INTERNET` and `ACCESS_NETWORK_STATE` permissions are enabled solely for cloud backup).
- **Phone Contact Picker (No `READ_CONTACTS` Permission)**: Load a tenant's or prospect's name and phone number straight from Google Contacts / Phone Contacts using Android's system `ACTION_PICK` picker.
- **Zero Third-Party Trackers**: No Firebase, no analytics, no billing SDK, and no ad networks.
- **Live Permission Audit**: Open **More → Settings & Privacy Audit** inside the app to inspect `PackageManager` requested permissions at runtime.

---

## Features

- **Multi-Property Dashboard**: Switch between All Properties or any individual Building/Hostel/Co-Living/Flat/Studio. View live room occupancy bar, billed vs collected, pending/overdue dues, upcoming move-in due alerts, expenses, net profit, and cash-flow comparison.
- **Multi-Floor Plan & Room Tenancy**: Floor-wise color-coded room cards (Ground Floor through upper floors) showing room number, Vacant/Occupied status, tenant name(s), phone number, move-in date, monthly rent, next due date, and payment status—with one-tap `+ Add Tenant` on vacant rooms and `Manage` / `Record Rent` on occupied rooms. Each room supports 1 primary tenant or multiple co-tenants without forcing bed-sharing setup. Legacy backup `beds` records remain backward-compatible under the hood.
- **Move-In Anniversary Billing**: Every tenant has an independent Move-In Date, Monthly Rent, Security Deposit, and Monthly Due Day (defaulting to their move-in day so moving in on 10 Dec creates the first due on 10 Jan, clamping month-end dates like 31st safely for Feb/30-day months).
- **Load from Contacts**: One-tap button in Add Tenant, Reserve Room, and Add Lead forms to auto-fill name and phone from the phone's Google Contacts list.
- **People Management**: Active, Under Notice, Bookings, Old Tenants, and Blacklist tabs with search and filters (Has Dues, KYC Pending, Police Pending, Veg/Jain).
- **Offline Onboarding & KYC Vault**: Store tenant, guardian, and stay details, police verification status, and attach local ID photos/PDFs copied strictly into app-private storage.
- **Rent Cycle, Late Fees & Receipts**: One-tap monthly rent generation (idempotent, honoring each tenant's move-in date and due day), configurable late fee policy (None / Flat / Per-Day / Per-Day Capped after grace days), partial/full payment recording, UTR tracking, sequential offline receipts, native PDF printing, and copyable offline reminder messages.
- **Electricity Sub-Meter Billing**: Room-wise opening/closing meter readings, unit calculation, and automatic equal-split due generation across current room occupants. Also supports flat monthly electricity per room.
- **Expenses & Security Deposits**: Track vendor bills with optional local bill photo attachments, held deposits, and move-out deposit settlement calculator (deducting unpaid rent, utilities, damages, and notice shortfall).
- **Move-Out & Key Handover**: Notice period tracking, stay extension, room transfer (including cross-property), local key handover PIN, blacklist toggle, and printable Leave & License summary.
- **Daily Operations**: Weekly food menu with Veg/Non-Veg/Jain headcount, Entry/Exit Gate Log (tenants, visitors, deliveries, curfew late flags & approvals), daily roll-call attendance, notice board, and vehicle register.
- **Leads / Enquiries CRM**: Pipeline stages (New → Visited → Follow-Up → Booked → Converted/Lost) with one-tap conversion to active tenant.
- **Complaints & Issue Analytics**: Maintenance ticket lifecycle, activity log, staff assignment, optional auto-expense logging, and category analytics.
- **Staff, Salaries & Checklists**: Team roster with property permissions, daily attendance, monthly salary sheet (advances/deductions + auto-expense), and routine task checklists.
- **22 CSV Exports & Full JSON Backup/Restore**: Uses Android Storage Access Framework (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`) so no broad storage permissions are needed.
- **Offline Tenant Self-View Mode**: Switch into any tenant's simplified view to check room, dues, receipts, today's menu, notices, gate logs, and raise complaints—all on-device.

---

## Build & Audit

```bash
flutter analyze
flutter test
flutter build apk --release
# Inspect permissions in the compiled release APK:
/opt/android-sdk/build-tools/35.0.0/aapt2 dump permissions build/app/outputs/flutter-apk/app-release.apk
```

## License

Licensed under the [MIT License](LICENSE).
