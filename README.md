<p align="center">
  <img src="assets/icons/app_icon.png" alt="Mi Despensa" width="112" />
</p>

<div align="center">
  <br/>
  <strong>Promotional Video</strong>
  <br/>
  <iframe width="100%" height="315" 
          src="https://www.youtube.com/embed/P-QKwWMqCjc" 
          title="Mi Despensa Promo v1.1.0" 
          frameborder="0" 
          allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture" 
          allowfullscreen>
  </iframe>
  <br/>
  <sub>Mi Despensa v1.1.0 · 24s · 1920×1080 · Hospitality OS</sub>
</div>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <strong>English</strong> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Mobile operating system for kitchen inventory, equipment, and hospitality operations in restaurants and hotels.</strong><br/>
  Developed by <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Offline-first
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-26%20passing-2D6A4F" alt="Tests" />
</p>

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
| **Sous Chef / Management / Owner** | Guided **Physical Stock-Take** by location, **Executive Dashboard** (value by station/category and real waste cost), valuation/low-stock/expiry/movement reports (PDF, CSV, print), **bulk CSV import**, and multi-venue RBAC management with QR invites. |

---

## Stack & Architecture

- **Frontend:** Flutter (Material 3, custom *"Bistró Gourmet"* Light / Dark / System theme), state management with `Provider`.
- **Backend & Offline-first:** Firebase Auth (mandatory email verification), Cloud Firestore with unlimited local persistence and live streams (`watchInventoryItems`), Firebase Storage for photos.
- **On-device Vision & AI:** Google ML Kit (label OCR, image labeling, barcode scanning) + automatic **Open Food Facts API v2** lookup (name, brand, photo, category, and allergens).
- **Documents & Printing:** PDF generation (purchase orders, reports, HACCP logs, **A4 QR label sheets**), CSV export, and native printing.
- **Security:** Declarative Firestore rules (`firestore.rules`), Storage rules (`storage.rules`), and composite indexes (`firestore.indexes.json`) with per-venue RBAC (`owner`, `restaurantManager`, `employee`, `viewer`).

```text
lib/
├── main.dart                     # Bootstrap, MultiProvider, AuthGate & routes
├── models/data_models.dart       # Domain entities & Firestore serialization
├── providers/                    # AppConfig, Inventory, Catalog, Reporting, Theme
├── services/                     # Interfaces + Firebase, ML Kit, Open Food Facts, PDF/CSV
├── screens/
│   ├── auth/                     # Login, Sign up & Email Verification
│   ├── inventory/                # Live Inventory, Add/Edit (Manual/Barcode/AI), Purchasing, CSV Import
│   ├── operations/               # Operations Hub (86, Stock-Take, HACCP Cold Chain, Cleaning, Equipment)
│   ├── reports/                  # Executive Dashboard, Valuation, Low Stock, Expiries, Movements
│   └── settings/                 # Settings, Locations, Categories, Suppliers, Staff/QR
├── theme/app_theme.dart          # Bistró Gourmet design system (Light & Dark)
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
5. **Run verification and tests:**
   ```bash
   flutter analyze
   flutter test
   ```

---

## Production Build & Deploy

The full release signing guide (`key.properties`), `applicationId` setup, optimized APK builds (`--split-per-abi`, R8, shrinkResources), and Google Play Console (`.aab`) publishing steps are documented in **[DEPLOY.md](DEPLOY.md)**.

```bash
# Optimized 64-bit Android release APK (~53 MB with offline ML Kit)
flutter build apk --release --split-per-abi \
  --target-platform android-arm64 \
  --obfuscate --split-debug-info=build/debug-info
```

---

## Author

[makotech.ch](https://makotech.ch)
