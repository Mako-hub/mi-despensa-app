<p align="center">
  <img src="assets/icons/app_icon.png" alt="Mi Despensa" width="112" />
</p>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <strong>Italiano</strong>
</p>

<p align="center">
  <strong>Inventario, attrezzature e operazioni di cucina per ristoranti e hotel — app Android nativa + dashboard web desktop.</strong><br/>
  Sviluppato da <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Android offline-first + Console web
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Web-2D6A4F" alt="Android e Web" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-29%20passing-2D6A4F" alt="Tests" />
</p>

---

## Da app solo Android ad Android + Console web

Mi Despensa è nata come **app esclusivamente Android, offline-first**, pensata per le brigate di cucina in pieno servizio. Oggi, dallo stesso codice Flutter, offre **due superfici complementari** che condividono Firebase Auth, i dati Firestore, i ruoli e la sincronizzazione in tempo reale:

| Superficie | Pubblico | Cos'è |
|---|---|---|
| **App Android** | Cucina, bar, magazzino, manutenzione, sala | Lo strumento sul campo: scansione con fotocamera (ML Kit OCR / etichette / codice a barre), Firestore offline-first, fogli di etichette QR, condivisione WhatsApp/testo e stampa nativa. |
| **Console web (dashboard desktop)** | Proprietari, direzione, acquisti, amministrazione | Console di gestione responsive su [midespensa.makotech.ch](https://midespensa.makotech.ch/): sidebar di lavoro, dashboard esecutiva densa, inventario live, acquisti, operazioni, report e impostazioni. |

La console web è in **espansione attiva**: centralizza già una vista esecutiva ricca e i principali flussi gestionali, e verrà completata con più metriche, dashboard e moduli desktop sugli stessi dati condivisi. Android resta il compagno di acquisizione per il campo.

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
| **Sous Chef / Direzione / Owner** | **Inventario fisico guidato (Stock-Take)** per posizione, **Dashboard esecutiva** (valore per reparto e costo reale degli scarti), report PDF/CSV/stampa, **importazione massiva CSV**, gestione multi-sede con RBAC e inviti QR, e la **console web desktop** per la supervisione consolidata. |

---

## Console web (dashboard desktop)

Costruita con Flutter Web (`kIsWeb`) e un livello web dedicato in `lib/screens/web/`. Riusa le schermate mobile dove ha senso e le adatta progressivamente al desktop, sempre sullo stesso backend Firebase.

- **Shell applicativa responsive** — sidebar scura fissa da 232 px (≥1120 px), rail di icone da 68 px (900–1119 px) e navigazione inferiore compatta (<900 px). Intestazione e topbar allineate su una linea continua di 52 px con esercizio attivo, stato live, **ricerca globale rapida (`Ctrl+K` / `⌘K`)**, selettore lingua, toggle chiaro/scuro, **campana avvisi reali** (86, scorte basse, officina) e menu avatar con logout.
- **Sincronizzazione in tempo reale** — la shell web avvia lo stream Firestore `watchInventoryItems` all'apertura (oltre a posizioni, fornitori e categorie), così le modifiche fatte da Android in cucina appaiono subito sul web senza ricaricare.
- **Dashboard esecutiva** — card KPI compatte per valore di magazzino, costo/eventi scarti (7 / 30 / 90 giorni), scorte basse, 86 / esauriti e attrezzature in officina; ripartizioni per posizione, categoria e motivo di scarto con skeleton e stati vuoti.
- **Moduli gestionali unificati** — Inventario (griglia responsive 1/2/3 colonne, ricerca e filtri), Acquisti (griglia 2 colonne, raggruppamento per fornitore, testo e PDF), **Menu settimanali** (pianificazione pranzo/cena con coperti, verifica scorte e priorità scadenze), Operazioni (lavagna 86, inventario fisico, HACCP, pulizie, attrezzature), Report (griglia 2 colonne ed export CSV/PDF) e **Impostazioni a 3 colonne** (struttura con contatori live, team/preferenze, account e riepilogo sistema). Fornitori, Categorie, Posizioni e Gestione team usano griglie responsive **3 / 2 / 1 colonne** con modifica diretta.
- **Adattamenti sicuri per il web** — PDF e CSV generati in memoria (`bytes`) per il download dal browser; scanner fotocamera, OCR/IA etichette ML Kit e condivisione nativa restano esclusivi di Android. Le schermate secondarie aperte con `Navigator.push` mantengono AppBar e pulsante indietro ereditando lo stesso tema web.
- **Design system web unificato** — `WebThemeData` (`lib/theme/web_theme.dart`) applicato globalmente con `kIsWeb`, tipografia **Inter**, temi **Chiaro (carta calda)** e **Scuro (ossidiana + ambra)**, raggi coerenti (`10 / 8 / 6`), controlli da 32 px e componenti condivisi in `lib/screens/web/web_ui.dart`. Android mantiene `AppTheme` (*Bistró Gourmet*) invariato.
- **Dati condivisi e localizzazione completa** — stesso progetto Firebase Auth e Firestore di Android, con tutta l'interfaccia (inclusi i Menu) in **spagnolo, inglese, tedesco, italiano e francese** tramite dizionari centralizzati (`lib/l10n/strings_*.dart`) con test di parità chiavi.
- **Attualmente solo Android (roadmap web)** — acquisizione fotocamera/ML Kit sul dispositivo, foto Open Food Facts da fotocamera, condivisione nativa e persistenza locale offline-first restano funzioni mobile. La console web continuerà a crescere con più analisi, dashboard e flussi di amministrazione massiva nelle prossime iterazioni.

---

## Stack e Architettura

- **Frontend:** Flutter per Android e Flutter Web (Material 3, tema *«Bistró Gourmet»* Chiaro / Scuro / Sistema, UI kit web desktop), gestione stato con `Provider`.
- **Backend & Offline-first:** Firebase Auth (verifica email obbligatoria), Cloud Firestore con persistenza locale e stream in tempo reale, Firebase Storage per le foto. Android funziona offline-first; la console web condivide gli stessi dati in tempo reale.
- **Visione e IA on-device (Android):** Google ML Kit (OCR etichette, classificazione immagini, scanner codici a barre) + ricerca automatica su **Open Food Facts API v2** (nome, marca, foto, categoria, allergeni).
- **Documenti e Stampa:** generazione PDF (ordini d'acquisto, report, registri HACCP, **fogli A4 di etichette QR**), esportazione CSV, stampa nativa su Android ed export in memoria (bytes) sul web.
- **Localizzazione:** dizionari centralizzati ES / EN / DE / IT / FR in `lib/l10n/` con test di parità delle chiavi, formattazione localizzata (`Intl`) e lingua persistente.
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
3. **Avviare app Android o console web in locale:**
   ```bash
   flutter run                 # Dispositivo / emulatore Android
   flutter run -d chrome       # Console web
   ```
4. **Analisi e test:**
   ```bash
   flutter analyze
   flutter test
   ```
5. **Build Release Android 64-bit (vedi [DEPLOY.md](DEPLOY.md)):**
   ```bash
   flutter build apk --release --split-per-abi \
     --target-platform android-arm64 \
     --obfuscate --split-debug-info=build/debug-info
   ```
6. **Console web (Hostinger):**
   ```bash
   flutter build web --release --base-href /
   ```
   Il contenuto di `build/web/` viene caricato direttamente nella radice del sito, incluso `.htaccess` (tipo MIME WASM, header `no-cache` per gli entry point Flutter e header di sicurezza). L'archivio pronto da caricare, con tutti i file nella radice, viene generato in `build/mi_despensa_web_hostinger.zip` ed è servito su **https://midespensa.makotech.ch/**.

---

## Roadmap della console web

La dashboard desktop è un prodotto in crescita intenzionale. Le prossime iterazioni aggiungeranno più metriche e confronti esecutivi, viste di report più approfondite, amministrazione massiva/multi-sede e ulteriori flussi pensati per il desktop sui moduli esistenti — sempre sugli stessi dati Firebase in tempo reale dell'app Android.

---

## Autore

[makotech.ch](https://makotech.ch)
