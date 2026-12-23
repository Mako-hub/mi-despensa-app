<p align="center">
  <img src="assets/icons/app_icon.png" alt="Mi Despensa" width="112" />
</p>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <strong>Deutsch</strong> · <a href="README.fr.md">Français</a> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Kücheninventar, Ausstattung und Abläufe für Restaurants und Hotels — native Android-App + Desktop-Web-Dashboard.</strong><br/>
  Entwickelt von <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Android offline-first + Web-Konsole
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Web-2D6A4F" alt="Android und Web" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-29%20passing-2D6A4F" alt="Tests" />
</p>

---

## Von der Android-App zur Web-Konsole

Mi Despensa begann als **reine Android-App mit Offline-First-Ansatz** für Küchenteams im laufenden Service. Aus derselben Flutter-Codebasis bietet sie heute **zwei ergänzende Oberflächen**, die sich Firebase Auth, Firestore-Daten, Rollen und Echtzeit-Synchronisation teilen:

| Oberfläche | Zielgruppe | Beschreibung |
|---|---|---|
| **Android-App** | Küche, Bar, Lager, Technik, Service | Das Werkzeug für den Service: Kamera-Erfassung (ML Kit OCR / Etiketten / Barcode), Offline-First-Firestore, QR-Etikettenbögen, Versand per WhatsApp/Text und nativer Druck. |
| **Web-Konsole (Desktop-Dashboard)** | Inhaber, Leitung, Einkauf, Verwaltung | Responsive Management-Konsole unter [midespensa.makotech.ch](https://midespensa.makotech.ch/): Sidebar-Arbeitsbereich, dichtes Executive-Dashboard, Live-Inventar, Einkauf, Betrieb, Berichte und Einstellungen. |

Die Web-Konsole befindet sich in **aktiver Erweiterung**: Sie bündelt bereits eine umfangreiche Executive-Ansicht und die wichtigsten Management-Workflows und wird auf Basis derselben Daten um weitere Kennzahlen, Dashboards und Desktop-Module ergänzt. Android bleibt der erfassungsorientierte Begleiter für den Service.

---

## Welches Problem es löst

In großen Küchen und Hotels mit mehreren Posten, Schichten und Personalwechsel geht es nicht nur darum zu wissen, *wie viel übrig ist*, sondern **wo jede Zutat oder jeder Topf mitten im Service steht**, Mindesthaltbarkeitsdaten zu überwachen, echten Schwund zu erfassen, die Kühlkette (HACCP) lückenlos zu dokumentieren und Bestellungen bei Lieferanten zu koordinieren.

**Mi Despensa** bietet maßgeschneiderte Abläufe für jeden Arbeitsplatz:

| Posten / Rolle | Zentrale Funktionen in der App |
|---|---|
| **Stewarding / Spülküche** | QR-Scanner *„Wo gehört das hin?“*, Datenblätter für Chemikalien & Verdünnung, Reinigungs-Checklisten (Schicht/täglich/wöchentlich) und schnelle Nachbestellung. |
| **Commis / Einarbeitung** | Hierarchische Lagerorte (**Zone → Unterbereich/Regal**), Referenzfoto und druckbare QR-Etiketten für Kühlhäuser und Regale (`LOC:<id>`). |
| **Postenkoch** | Persistenter Filter **„Mein Posten“**, schnelle Dezimal-/Preset-Korrekturen, Schwund-/Verlustbuchung mit Grund und Echtzeit-**86**-Warnungen. |
| **Bar / Café** | Schnelle Flaschenfüllstand-Auswahl (`1/4`, `1/2`, `3/4`, `Voll`), Kurzzeit-MHD-Kontrolle und Glas-Ausleihen zwischen Bereichen. |
| **Service / Saal** | **Live-86-Board** (Echtzeit-Sync) für ausverkaufte und knappe Artikel ohne die Küche zu unterbrechen, plus Allergene aus Open Food Facts. |
| **Lager / Einkauf** | **Lieferanten**-Katalog, gebündelte Bestellungen per **WhatsApp/Text** oder **PDF**, Teillieferung mit gewichteter Durchschnittskosten-Aktualisierung, MHD und **Gebinde-/Karton-Umrechnungsfaktor**. |
| **Technik / Wartung** | **Geräte- und Utensilien-Inventar** mit Status (*Aktiv / In Nutzung / Werkstatt / Ausgemustert*), Störungsmeldungen, Bereichs-Transfers und **HACCP-Temperaturkontrolle** mit Alarm und PDF-Bericht. |
| **Sous Chef / Leitung / Owner** | Geführte **Inventur (Stock-Take)** nach Lagerort, **Executive Dashboard** (Bestandswert & echte Schwundkosten), PDF-/CSV-/Druckberichte, **CSV-Massenimport**, Multi-Standort-RBAC mit QR-Einladung und die **Desktop-Web-Konsole** für die konsolidierte Übersicht. |

---

## Web-Konsole (Desktop-Dashboard)

Entwickelt mit Flutter Web (`kIsWeb`) und einer eigenen Web-Schicht unter `lib/screens/web/`. Sie nutzt die mobilen Bildschirme wo sinnvoll und passt sie schrittweise an den Desktop an — stets auf demselben Firebase-Backend.

- **Responsive App-Shell** — feste dunkle 232-px-Sidebar (≥1120 px), einklappbare 68-px-Icon-Leiste (900–1119 px) und kompakte untere Navigation (<900 px). Brand-Header und Topbar bündig auf einer durchgehenden 52-px-Linie mit aktivem Betrieb, Live-Verbindungspunkt, **schneller globaler Suche (`Ctrl+K` / `⌘K`)**, Sprachauswahl, Hell/Dunkel-Umschalter, **echter Warn-Glocke** (86, Mindestbestand, Werkstatt) und Avatar-Logout-Menü.
- **Echtzeit-Synchronisation** — die Web-Shell startet den Firestore-Stream `watchInventoryItems` sofort beim Laden (zudem Lagerorte, Lieferanten und Kategorien), sodass Änderungen per Android in der Küche ohne Neuladen sofort im Web erscheinen.
- **Executive Dashboard** — kompakte KPI-Karten für Bestandswert, Schwundkosten/-ereignisse (7 / 30 / 90 Tage), Mindestbestand, 86 / Ausverkauft und Geräte in der Werkstatt; Wertverteilung nach Lagerort, Kategorie und Schwundgrund mit Lade-Skeletons und Leerzuständen.
- **Vereinheitlichte Management-Module** — Inventar (responsive 1/2/3-Spalten-Ansicht, Suche & Filter), Einkauf (2-Spalten-Raster, Lieferanten-Gruppierung, Text & PDF), **Wochenmenüs** (Mittag-/Abendplanung mit Gedecken, Bestandsprüfung und Ablaufpriorität), Betrieb (86-Board, Inventur, HACCP-Kühlkette, Reinigung, Geräte), Berichte (2-Spalten-Raster & CSV-/PDF-Export) und **3-Spalten-Einstellungen** (Struktur mit Live-Zählern, Team/Präferenzen, Konto & Systemübersicht). Lieferanten, Kategorien, Lagerorte und Teamverwaltung nutzen responsive **3 / 2 / 1-Spalten-Raster** mit direkter Bearbeitung.
- **Web-taugliche Anpassungen** — PDFs und CSV werden im Speicher (`bytes`) für den Browser-Download erzeugt; Kamera-Scanner, ML-Kit-OCR/Etiketten-KI und natives Teilen bleiben Android-exklusiv. Mit `Navigator.push` geöffnete Unterbildschirme behalten AppBar und Zurück-Schaltfläche und erben dasselbe Web-Theme.
- **Einheitliches Web-Designsystem** — `WebThemeData` (`lib/theme/web_theme.dart`) global bei `kIsWeb` mit **Inter**-Typografie, **Hell (warmes Papier)** und **Dunkel (Obsidian + Amber)**, konsistenten Radien (`10 / 8 / 6`), 32-px-Steuerelementen und Komponenten in `lib/screens/web/web_ui.dart`. Android behält `AppTheme` (*Bistró Gourmet*) unverändert.
- **Gemeinsame Daten & vollständige Lokalisierung** — dasselbe Firebase-Auth- und Firestore-Projekt wie Android, mit vollständig lokalisierter Oberfläche (inklusive Menüs) in **Spanisch, Englisch, Deutsch, Italienisch und Französisch** über zentrale Wörterbücher (`lib/l10n/strings_*.dart`) mit Schlüsselparitäts-Tests.
- **Derzeit nur Android (Web-Roadmap)** — Kamera-/ML-Kit-Erfassung auf dem Gerät, Open-Food-Facts-Fotos per Kamera, native Share-Sheets und Offline-First-Persistenz bleiben mobile Funktionen. Die Web-Konsole wird in den nächsten Iterationen um weitere Analysen, Dashboards und Massenverwaltungs-Workflows erweitert.

---

## Stack & Architektur

- **Frontend:** Flutter für Android und Flutter Web (Material 3, eigenes Theme *„Bistró Gourmet“* Hell / Dunkel / System, Desktop-Web-UI-Kit), State-Management via `Provider`.
- **Backend & Offline-first:** Firebase Auth (E-Mail-Verifizierung verpflichtend), Cloud Firestore mit lokaler Persistenz und Live-Streams, Firebase Storage für Fotos. Android arbeitet offline-first; die Web-Konsole nutzt dieselben Echtzeitdaten.
- **On-Device Vision & KI (Android):** Google ML Kit (Etiketten-OCR, Bildklassifizierung, Barcode-Scanner) + automatische **Open Food Facts API v2**-Abfrage (Name, Marke, Foto, Kategorie, Allergene).
- **Dokumente & Druck:** PDF-Erstellung (Bestellungen, Berichte, HACCP-Protokolle, **A4-QR-Etikettenbögen**), CSV-Export, nativer Druck unter Android und In-Memory-Byte-Export im Web.
- **Lokalisierung:** Zentrale ES-/EN-/DE-/IT-/FR-Wörterbücher in `lib/l10n/` mit Schlüsselparitäts-Tests, lokalisierter Formatierung (`Intl`) und persistierter Sprachwahl.
- **Sicherheit:** Deklarative `firestore.rules`, `storage.rules` und `firestore.indexes.json` mit Standort-RBAC (`owner`, `restaurantManager`, `employee`, `viewer`).

---

## Lokale Einrichtung & Build

1. **Voraussetzungen:** Flutter SDK `>=3.0.0`, Firebase CLI und FlutterFire CLI.
2. **Abhängigkeiten & Firebase:**
   ```bash
   flutter pub get
   flutterfire configure
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```
3. **Android-App oder Web-Konsole lokal starten:**
   ```bash
   flutter run                 # Android-Gerät / Emulator
   flutter run -d chrome       # Web-Konsole
   ```
4. **Prüfung & Tests:**
   ```bash
   flutter analyze
   flutter test
   ```
5. **Release-Build Android 64-bit (siehe [DEPLOY.md](DEPLOY.md)):**
   ```bash
   flutter build apk --release --split-per-abi \
     --target-platform android-arm64 \
     --obfuscate --split-debug-info=build/debug-info
   ```
6. **Web-Konsole (Hostinger):**
   ```bash
   flutter build web --release --base-href /
   ```
   Der Inhalt von `build/web/` wird direkt in das Website-Stammverzeichnis hochgeladen — inklusive `.htaccess` (WASM-MIME-Typ, `no-cache`-Header für die Flutter-Entry-Points und Security-Header). Das fertige Upload-Archiv mit allen Dateien auf Root-Ebene liegt unter `build/mi_despensa_web_hostinger.zip` und wird unter **https://midespensa.makotech.ch/** ausgeliefert.

---

## Roadmap der Web-Konsole

Das Desktop-Dashboard wächst bewusst weiter. Kommende Iterationen ergänzen weitere Executive-Kennzahlen und Vergleiche, tiefere Berichtsansichten, Massen- und Multi-Standort-Verwaltung sowie zusätzliche Desktop-Workflows auf den bestehenden Modulen — stets auf denselben Echtzeit-Firebase-Daten wie die Android-App.

---

## Autor

[makotech.ch](https://makotech.ch)
