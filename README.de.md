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
  <sub>Mi Despensa v1.1.0 · 24s · 1920×1080 · OS für Hospitalität</sub>
</div>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <strong>Deutsch</strong> · <a href="README.fr.md">Français</a> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Mobiles Betriebssystem für Kücheninventar, Ausstattung und Abläufe in Restaurants und Hotels.</strong><br/>
  Entwickelt von <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Offline-first
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-26%20passing-2D6A4F" alt="Tests" />
</p>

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
| **Sous Chef / Leitung / Owner** | Geführte **Inventur (Stock-Take)** nach Lagerort, **Executive Dashboard** (Bestandswert & echte Schwundkosten), PDF-/CSV-/Druckberichte, **CSV-Massenimport** und Multi-Standort-RBAC mit QR-Einladung. |

---

## Stack & Architektur

- **Frontend:** Flutter (Material 3, eigenes Theme *„Bistró Gourmet“* Hell / Dunkel / System), State-Management via `Provider`.
- **Backend & Offline-first:** Firebase Auth (E-Mail-Verifizierung verpflichtend), Cloud Firestore mit unbegrenzter lokaler Persistenz und Live-Streams, Firebase Storage für Fotos.
- **On-Device Vision & KI:** Google ML Kit (Etiketten-OCR, Bildklassifizierung, Barcode-Scanner) + automatische **Open Food Facts API v2**-Abfrage (Name, Marke, Foto, Kategorie, Allergene).
- **Dokumente & Druck:** PDF-Erstellung (Bestellungen, Berichte, HACCP-Protokolle, **A4-QR-Etikettenbögen**), CSV-Export und nativer Druck.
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
3. **Prüfung & Tests:**
   ```bash
   flutter analyze
   flutter test
   ```
4. **Release-Build (Android 64-bit, siehe [DEPLOY.md](DEPLOY.md)):**
   ```bash
   flutter build apk --release --split-per-abi \
     --target-platform android-arm64 \
     --obfuscate --split-debug-info=build/debug-info
   ```

---

## Autor

[makotech.ch](https://makotech.ch)
