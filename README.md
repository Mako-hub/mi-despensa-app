<p align="center">
  <img src="assets/icons/app_icon.png" alt="Mi Despensa" width="112" />
</p>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <strong>English</strong> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Kitchen inventory, equipment, and hospitality operations for restaurants and hotels — native Android app + desktop web dashboard.</strong><br/>
  Developed by <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Android offline-first + Web console
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Web-2D6A4F" alt="Android and Web" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-29%20passing-2D6A4F" alt="Tests" />
</p>

---

## From Android-only app to Android + Web console

Mi Despensa started as an **Android-only, offline-first app** designed for kitchen brigades working on the floor. From the same Flutter codebase it now ships **two complementary surfaces** that share the same Firebase Authentication, Firestore data, roles and real-time updates:

| Surface | Audience | What it is |
|---|---|---|
| **Android app** | Kitchen, bar, storeroom, maintenance, floor | The field tool: camera scanning (ML Kit OCR / labels / barcode), offline-first Firestore, QR label sheets, WhatsApp/text sharing and native printing. |
| **Web console (desktop dashboard)** | Owners, managers, purchasing, administration | A responsive desktop management console served at [midespensa.makotech.ch](https://midespensa.makotech.ch/): sidebar workspace, dense executive dashboard, live inventory, purchases, operations, reports and settings. |

The web console is in **active expansion**: it already centralises a rich executive view and the main management workflows, and it is being completed with more metrics, dashboards and desktop modules on top of the same shared data. Android remains the capture-first companion for the floor.

---

## What it solves

In high-volume kitchens and hotels with multiple stations, shifts, and staff turnover, the challenge isn't just knowing *how much is left* — it's knowing **where every ingredient or pan belongs without losing minutes mid-service**, tracking expiry dates, logging real waste, maintaining the cold chain (HACCP), and coordinating supplier orders.

**Mi Despensa** designs dedicated workflows for every role:

| Station / Role | Key tools in the app |
|---|---|
| **Stewarding / Dishwashing** | *"Where does this go?"* QR scanner to return pots and utensils to their exact shelf, chemical dilution & safety sheets, shift/daily/weekly cleaning checklists, and quick restock requests. |
| **Commis / New hire** | Hierarchical storage (**Zone → Sub-location/Shelf**), reference photo, and printable QR labels on fridges and racks (`LOC:<id>`). |
| **Line Cook** | Persistent **"My Station"** filter, rapid decimal/preset adjustments, waste/spoilage logging with reasons, and live **86** alerts. |
| **Bar / Café** | Quick bottle-fraction picker (`1/4`, `1/2`, `3/4`, `Full`), short shelf-life tracking, and glassware loans across stations. |
| **Floor / Servers** | **Live 86 Board** (synced in real time) to see out-of-stock and low-count items without interrupting the kitchen, plus allergens imported from Open Food Facts. |
| **Storeroom / Purchasing** | **Supplier** catalog, orders grouped by supplier (sent via **WhatsApp/text** or **PDF**), partial receiving with weighted-average cost updates, expiry dates, and **case/pack conversion factors**. |
| **Maintenance / Technician** | **Utensils & Equipment** inventory with statuses (*Operational / In use / In repair / Retired*), fault logs, cross-station transfers, and **HACCP temperature** checks with out-of-range alerts and PDF logs. |
| **Sous Chef / Management / Owner** | Guided **Physical Stock-Take** by location, **Executive Dashboard** (value by station/category and real waste cost), valuation/low-stock/expiry/movement reports (PDF, CSV, print), **bulk CSV import**, multi-venue RBAC management with QR invites, and the desktop **Web console** for consolidated oversight. |

---

## Web console (desktop dashboard)

Built with Flutter Web (`kIsWeb`) and a dedicated web layer under `lib/screens/web/`. It reuses the mobile screens where it makes sense and progressively adapts them to desktop, always on the shared Firebase backend.

- **Responsive application shell** — fixed 232 px dark sidebar (≥1120 px), collapsible 68 px icon rail (900–1119 px), and compact bottom navigation (<900 px). Brand header and topbar aligned on a continuous 52 px line featuring the active venue, live connection dot, **quick global search (`Ctrl+K` / `⌘K`)**, language switcher, light/dark toggle, **real-time alerts bell** (86, low stock, maintenance), and avatar logout menu.
- **Real-time sync** — the web shell starts Firestore's `watchInventoryItems` stream on launch (plus locations, suppliers and categories), so updates made on Android in the kitchen appear immediately on the web without refreshing.
- **Executive dashboard** — compact KPI cards for stock value, waste cost/events (7 / 30 / 90 days), low stock, 86 / out-of-service items and equipment in maintenance; breakdowns by location, category and waste reason with skeleton loaders and empty states.
- **Unified management modules** — Inventory (responsive 1/2/3-col grid, search & filters), Purchases (2-col grid, supplier grouping, text & PDF), **Weekly Menus** (lunch/dinner planner with covers selector, stock check and expiry priority), Operations (86 board, stock-take, HACCP cold chain, cleaning and equipment), Reports (2-col grid & quick CSV/PDF export) and **3-column Settings** (structure with live counts, team/preferences, account & live workspace summary). Suppliers, Categories, Locations and Staff management use responsive **3 / 2 / 1-column grids** with direct inline editing.
- **Web-safe adaptations** — PDFs and CSV files are generated in memory (`bytes`) for browser download; camera scanners, ML Kit OCR/label AI and native sharing remain Android-only. Secondary screens pushed with `Navigator.push` keep their AppBar and back button while inheriting the same web theme.
- **Unified web design system** — `WebThemeData` (`lib/theme/web_theme.dart`) applied globally on `kIsWeb` with **Inter** typography, **Light (warm paper)** and **Dark (obsidian + amber)** themes, consistent radii (`10 / 8 / 6`), 32 px controls and shared components in `lib/screens/web/web_ui.dart` (`WebPageHeader`, `WebCard`, `WebHoverCard`, `WebButton`, `WebPrimaryButton`, `WebSegmentedControl`, `WebEmptyPanel`, `WebSkeleton`). Android keeps `AppTheme` (*Bistró Gourmet*) untouched.
- **Shared data & full localization** — same Firebase Auth and Firestore project as Android, with the entire interface (including Menus) localized in **Spanish, English, German, Italian and French** through centralized dictionaries (`lib/l10n/strings_*.dart`) with key-parity tests.
- **Currently Android-only (web roadmap)** — on-device camera/ML Kit capture, Open Food Facts photo capture from camera, native share sheets and offline-first local persistence remain mobile features. The web console will keep growing with more analytics, dashboards and bulk administration workflows in the coming iterations.

---

## Stack & Architecture

- **Frontend:** Flutter for Android and Flutter Web (Material 3, custom *"Bistró Gourmet"* Light / Dark / System theme, desktop web UI kit), state management with `Provider`.
- **Backend & Offline-first:** Firebase Auth (mandatory email verification), Cloud Firestore with local persistence and live streams (`watchInventoryItems`), Firebase Storage for photos. Android works offline-first; the web console shares the same real-time data.
- **On-device Vision & AI (Android):** Google ML Kit (label OCR, image labeling, barcode scanning) + automatic **Open Food Facts API v2** lookup (name, brand, photo, category, and allergens).
- **Documents & Printing:** PDF generation (purchase orders, reports, HACCP logs, **A4 QR label sheets**), CSV export, native printing on Android and in-memory byte export on the web.
- **Localization:** Centralized ES / EN / DE / IT / FR dictionaries in `lib/l10n/` with key-parity tests, localized formatting (`Intl`) and persisted language selection.
- **Security:** Declarative Firestore rules (`firestore.rules`), Storage rules (`storage.rules`), and composite indexes (`firestore.indexes.json`) with per-venue RBAC (`owner`, `restaurantManager`, `employee`, `viewer`).

```text
lib/
├── main.dart                     # Bootstrap, MultiProvider, AuthGate & routes (kIsWeb → WebDashboardScreen)
├── models/data_models.dart       # Domain entities & Firestore serialization
├── providers/                    # AppConfig, Inventory, Catalog, Reporting, Theme, Locale
├── services/                     # Interfaces + Firebase, ML Kit, Open Food Facts, PDF/CSV
├── l10n/                         # Centralized ES/EN/DE/IT/FR strings + AppStrings API
├── screens/
│   ├── auth/                     # Login, Sign up & Email Verification
│   ├── inventory/                # Live Inventory, Add/Edit (Manual/Barcode/AI), Purchasing, CSV Import
│   ├── menus/                    # Weekly menu planner (lunch/dinner) with stock check
│   ├── operations/               # Operations Hub (86, Stock-Take, HACCP Cold Chain, Cleaning, Equipment)
│   ├── reports/                  # Executive Dashboard, Valuation, Low Stock, Expiries, Movements
│   ├── settings/                 # Settings (3-col), Locations, Categories, Suppliers, Staff/QR
│   └── web/                      # Unified desktop shell, ⌘K search & web UI kit (web_ui.dart)
├── theme/
│   ├── app_theme.dart            # Bistró Gourmet design system (Android/iOS)
│   └── web_theme.dart            # Unified web design system (Inter, Light & Dark)
├── utils/                        # Localized validators, culinary presets & default locations
└── widgets/                      # Inventory cards, QR/barcode scanner, UI kit
```

---

## Local setup

1. **Requirements:** Flutter SDK `>=3.0.0`, Firebase CLI, and FlutterFire CLI.
2. **Install dependencies:**
   ```bash
   flutter pub get
   ```
3. **Configure your Firebase project** *(real credential files are excluded in `.gitignore`)*:
   ```bash
   flutterfire configure
   ```
   *(To run static analysis and unit tests without Firebase, copy `lib/firebase_options.example.dart` to `lib/firebase_options.dart`.)*
4. **Deploy Firebase rules and indexes:**
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```
5. **Run the Android app or the web console locally:**
   ```bash
   flutter run                 # Android device / emulator
   flutter run -d chrome       # Web console
   ```
6. **Run verification and tests:**
   ```bash
   flutter analyze
   flutter test
   ```

---

## Production Build & Deploy

The Android release signing guide (`key.properties`), `applicationId` setup, optimized APK builds (`--split-per-abi`, R8, shrinkResources), and Google Play Console (`.aab`) publishing steps are documented in **[DEPLOY.md](DEPLOY.md)**.

```bash
# Optimized 64-bit Android release APK (~53 MB with offline ML Kit)
flutter build apk --release --split-per-abi \
  --target-platform android-arm64 \
  --obfuscate --split-debug-info=build/debug-info
```

### Web console (Hostinger)

```bash
# Release build served from the domain root (base-href /)
flutter build web --release --base-href /
```

Deploy the **contents of `build/web/` directly at the website root**, including `.htaccess` (WASM MIME type, `no-cache` headers for the Flutter entry points, and security headers). A ready-to-upload archive with everything at the root is generated at `build/mi_despensa_web_hostinger.zip` and served at **https://midespensa.makotech.ch/**.

---

## Web console roadmap

The desktop dashboard is an intentionally growing product. Upcoming iterations will add more executive metrics and comparisons, deeper report views, batch/multi-venue administration and additional desktop-first workflows on top of the existing modules — all sharing the same real-time Firebase data with the Android app.

---

## Author

[makotech.ch](https://makotech.ch)
