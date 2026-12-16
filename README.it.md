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
  <sub>Mi Despensa v1.1.0 · 24s · 1920×1080 · OS per l'Hospitalità</sub>
</div>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <strong>Italiano</strong>
</p>

<p align="center">
  <strong>Sistema operativo mobile di inventario, attrezzature e operazioni di cucina per ristoranti e hotel.</strong><br/>
  Sviluppato da <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Offline-first
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-26%20passing-2D6A4F" alt="Tests" />
</p>

---

## Cosa risolve

Nelle cucine ad alto volume e negli hotel con più reparti, turni e ricambio del personale, la sfida non è solo sapere *quanto resta*, ma **dove si trova ogni ingrediente o pentola senza perdere minuti in pieno servizio**, controllare le scadenze, registrare gli scarti reali, mantenere la catena del freddo (HACCP) e coordinare gli ordini ai fornitori.

**Mi Despensa** offre flussi dedicati per ogni ruolo:

| Reparto / Ruolo | Strumenti chiave nell'app |
|---|---|
| **Lavaggio / Stewarding** | Scanner QR *«Dove va questo?»* per riporre pentole e utensili sullo scaffale esatto, schede chimiche e diluizioni, checklist pulizie (turno/giorno/settimana) e richiesta rapida di rifornimento. |
| **Aiuto cuoco / Nuovo ingresso** | Posizioni gerarchiche (**Zona → Sotto-posizione/Scaffale**), foto di riferimento ed etichette QR stampabili per celle e scaffali (`LOC:<id>`). |
| **Cuoco di partita** | Filtro persistente **«La mia partita»**, rettifiche rapide con decimali e preset, registrazione scarti con motivazione e avvisi **86** in tempo reale. |
| **Bar / Caffetteria** | Selettore rapido frazioni di bottiglia (`1/4`, `1/2`, `3/4`, `Piena`), controllo scadenze brevi e prestiti di cristalleria tra reparti. |
| **Sala / Camerieri** | **Lavagna 86 live** (sincronizzata in tempo reale) per vedere esauriti e ultime porzioni senza interrompere la cucina, più allergeni importati da Open Food Facts. |
| **Magazzino / Economato** | Catalogo **Fornitori**, ordini raggruppati per fornitore (invio **WhatsApp/testo** o **PDF**), ricezione parziale con aggiornamento costo medio ponderato, scadenze e **fattore di conversione collo/cartone**. |
| **Manutenzione / Tecnico** | Inventario **Utensili e Attrezzature** (*Operativo / In uso / In officina / Dismesso*), guasti, trasferimenti e registro **temperature HACCP** con avvisi fuori soglia e report PDF. |
| **Sous Chef / Direzione / Owner** | **Inventario fisico guidato (Stock-Take)** per posizione, **Dashboard esecutiva** (valore per reparto e costo reale degli scarti), report PDF/CSV/stampa, **importazione massiva CSV** e gestione multi-sede con RBAC e inviti QR. |

---

## Stack e Architettura

- **Frontend:** Flutter (Material 3, tema *«Bistró Gourmet»* Chiaro / Scuro / Sistema), gestione stato con `Provider`.
- **Backend & Offline-first:** Firebase Auth (verifica email obbligatoria), Cloud Firestore con persistenza locale illimitata e stream in tempo reale, Firebase Storage per le foto.
- **Visione e IA on-device:** Google ML Kit (OCR etichette, classificazione immagini, scanner codici a barre) + ricerca automatica su **Open Food Facts API v2** (nome, marca, foto, categoria, allergeni).
- **Documenti e Stampa:** generazione PDF (ordini d'acquisto, report, registri HACCP, **fogli A4 di etichette QR**), esportazione CSV e stampa nativa.
- **Sicurezza:** regole dichiarative `firestore.rules`, `storage.rules` e `firestore.indexes.json` con RBAC per sede (`owner`, `restaurantManager`, `employee`, `viewer`).

---

## Configurazione locale e Build

1. **Requisiti:** Flutter SDK `>=3.0.0`, Firebase CLI e FlutterFire CLI.
2. **Dipendenze e Firebase:**
   ```bash
   flutter pub get
   flutterfire configure
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```
3. **Analisi e test:**
   ```bash
   flutter analyze
   flutter test
   ```
4. **Build Release (Android 64-bit, vedi [DEPLOY.md](DEPLOY.md)):**
   ```bash
   flutter build apk --release --split-per-abi \
     --target-platform android-arm64 \
     --obfuscate --split-debug-info=build/debug-info
   ```

---

## Autore

[makotech.ch](https://makotech.ch)
