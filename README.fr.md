<p align="center">
  <img src="assets/icons/app_icon.png" alt="Mi Despensa" width="112" />
</p>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <strong>Français</strong> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Inventaire, équipement et opérations de cuisine pour restaurants et hôtels — application Android native + tableau de bord web pour ordinateur.</strong><br/>
  Développé par <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Android offline-first + Console web
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Web-2D6A4F" alt="Android et Web" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-29%20passing-2D6A4F" alt="Tests" />
</p>

---

## D'une application Android uniquement à Android + Console web

Mi Despensa est née comme **application exclusivement Android, offline-first**, pensée pour les brigades de cuisine en plein service. Aujourd'hui, depuis la même base de code Flutter, elle propose **deux surfaces complémentaires** qui partagent Firebase Auth, les données Firestore, les rôles et la synchronisation en temps réel :

| Surface | Public | Description |
|---|---|---|
| **Application Android** | Cuisine, bar, réserve, maintenance, salle | L'outil de terrain : scan caméra (ML Kit OCR / étiquettes / code-barres), Firestore offline-first, planches d'étiquettes QR, partage WhatsApp/texte et impression native. |
| **Console web (tableau de bord desktop)** | Propriétaires, direction, achats, administration | Console de gestion responsive sur [midespensa.makotech.ch](https://midespensa.makotech.ch/) : barre latérale de travail, tableau de bord exécutif dense, inventaire en direct, achats, opérations, rapports et réglages. |

La console web est en **évolution active** : elle centralise déjà une vue exécutive riche et les principaux flux de gestion, et sera complétée par davantage d'indicateurs, de tableaux de bord et de modules desktop sur les mêmes données partagées. Android reste le compagnon de saisie pour le terrain.

---

## Ce qu'il résout

Dans les cuisines à fort volume et les hôtels multi-postes avec rotation du personnel, l'enjeu n'est pas seulement de savoir *combien il reste*, mais **où se trouve chaque ingrédient ou ustensile sans perdre une minute en plein service**, de maîtriser les DLC, d'enregistrer les pertes réelles, de garantir la chaîne du froid (HACCP) et de coordonner les commandes fournisseurs.

**Mi Despensa** propose des flux adaptés à chaque poste :

| Poste / Rôle | Outils clés dans l'application |
|---|---|
| **Plonge / Stewarding** | Scanner QR *« Où va ceci ? »* pour ranger casseroles et ustensiles au bon rayon, fiches de dilution chimique, checklists de nettoyage (service/jour/semaine) et demande rapide de réassort. |
| **Commis / Nouveau venu** | Emplacements hiérarchiques (**Zone → Sous-emplacement/Étagère**), photo de référence et étiquettes QR imprimables (`LOC:<id>`). |
| **Chef de partie** | Filtre persistant **« Mon Poste »**, ajustements décimaux et préréglages rapides, saisie des pertes/gaspillage avec motif et alertes **86** en temps réel. |
| **Bar / Café** | Sélecteur rapide de niveau de bouteille (`1/4`, `1/2`, `3/4`, `Pleine`), suivi des DLC courtes et prêts de verrerie entre secteurs. |
| **Salle / Serveurs** | **Tableau 86 en direct** (synchronisé en temps réel) pour suivre ruptures et dernières portions sans déranger la cuisine, plus allergènes importés d'Open Food Facts. |
| **Économat / Réserve** | Catalogue **Fournisseurs**, commandes regroupées (envoi **WhatsApp/texte** ou **PDF**), réception partielle avec mise à jour du coût moyen pondéré, DLC et **facteur de conversion colis/carton**. |
| **Maintenance / Technique** | Inventaire **Ustensiles & Équipements** (*Opérationnel / En cours / Atelier / Hors service*), suivi des pannes, transferts et relevés de **températures HACCP** avec alerte et rapport PDF. |
| **Sous-chef / Direction / Owner** | **Inventaire physique guidé (Stock-Take)** par zone, **Tableau de bord exécutif** (valeur par secteur et coût réel des pertes), rapports PDF/CSV/impression, **import CSV en masse**, gestion multi-établissements avec rôles et invitation QR, et la **console web desktop** pour la supervision consolidée. |

---

## Console web (tableau de bord desktop)

Construite avec Flutter Web (`kIsWeb`) et une couche web dédiée dans `lib/screens/web/`. Elle réutilise les écrans mobiles quand c'est pertinent et les adapte progressivement au desktop, toujours sur le même backend Firebase.

- **Coquille applicative responsive** — barre latérale sombre fixe de 232 px (≥1120 px), rail d'icônes replié de 68 px (900–1119 px) et navigation inférieure compacte (<900 px). En-tête et barre supérieure alignés sur une ligne continue de 52 px avec établissement actif, point live, **recherche globale rapide (`Ctrl+K` / `⌘K`)**, sélecteur de langue, bascule clair/sombre, **cloche d'alertes réelles** (86, stock faible, atelier) et menu avatar/déconnexion.
- **Synchronisation temps réel** — la coquille web lance le flux Firestore `watchInventoryItems` dès le démarrage (plus emplacements, fournisseurs et catégories), reflétant instantanément les modifications Android sur le web sans recharger.
- **Tableau de bord exécutif** — cartes KPI compactes pour valeur du stock, coût/événements de pertes (7 / 30 / 90 jours), stock faible, 86 / épuisés et équipements en atelier ; répartitions par emplacement, catégorie et motif avec squelettes de chargement et états vides.
- **Modules de gestion unifiés** — Inventaire (grille responsive 1/2/3 col., recherche et filtres), Achats (grille 2 col., regroupement fournisseur, texte et PDF), **Menus de la semaine** (planificateur déjeuner/dîner avec couverts, vérification de stock et priorité péremption), Opérations (tableau 86, inventaire physique, HACCP, nettoyage, équipements), Rapports (grille 2 col. et export CSV/PDF) et **Réglages sur 3 colonnes** (structure avec compteurs live, équipe/préférences, compte et résumé système). Fournisseurs, Catégories, Emplacements et Équipe utilisent des grilles responsive **3 / 2 / 1 colonnes** avec édition directe.
- **Adaptations compatibles web** — les PDF et CSV sont générés en mémoire (`bytes`) pour téléchargement navigateur ; le scanner caméra, l'OCR/IA d'étiquettes ML Kit et le partage natif restent réservés à Android. Les écrans secondaires ouverts via `Navigator.push` conservent leur AppBar et bouton retour en héritant du même thème web.
- **Design system web unifié** — `WebThemeData` (`lib/theme/web_theme.dart`) appliqué globalement sous `kIsWeb` avec la police **Inter**, thèmes **Clair (papier chaud)** et **Sombre (obsidienne + ambre)**, rayons cohérents (`10 / 8 / 6`), contrôles de 32 px et composants partagés dans `lib/screens/web/web_ui.dart`. Android conserve `AppTheme` (*Bistró Gourmet*) intact.
- **Données partagées & localisation complète** — même projet Firebase Auth et Firestore qu'Android, avec toute l'interface (y compris les Menus) en **espagnol, anglais, allemand, italien et français** via des dictionnaires centralisés (`lib/l10n/strings_*.dart`) avec tests de parité des clés.
- **Actuellement Android uniquement (feuille de route web)** — la capture caméra/ML Kit sur appareil, la photo Open Food Facts depuis la caméra, le partage natif et la persistance locale offline-first restent des fonctions mobiles. La console web continuera de s'enrichir d'analyses, de tableaux de bord et de flux d'administration en masse dans les prochaines itérations.

---

## Stack & Architecture

- **Frontend :** Flutter pour Android et Flutter Web (Material 3, thème *« Bistró Gourmet »* Clair / Sombre / Système, kit web desktop), gestion d'état avec `Provider`.
- **Backend & Offline-first :** Firebase Auth (vérification e-mail obligatoire), Cloud Firestore avec persistance locale et flux temps réel, Firebase Storage pour les photos. Android fonctionne offline-first ; la console web partage les mêmes données en temps réel.
- **Vision & IA embarquée (Android) :** Google ML Kit (OCR d'étiquettes, classification d'images, scan code-barres) + requête automatique **Open Food Facts API v2** (nom, marque, photo, catégorie, allergènes).
- **Documents & Impression :** génération PDF (bons de commande, rapports, registres HACCP, **planches A4 d'étiquettes QR**), export CSV, impression native sur Android et export en mémoire (bytes) sur le web.
- **Localisation :** dictionnaires centralisés ES / EN / DE / IT / FR dans `lib/l10n/` avec tests de parité des clés, formatage localisé (`Intl`) et langue persistée.
- **Sécurité :** règles déclaratives `firestore.rules`, `storage.rules` et `firestore.indexes.json` avec RBAC par établissement (`owner`, `restaurantManager`, `employee`, `viewer`).

---

## Installation locale & Build

1. **Prérequis :** Flutter SDK `>=3.0.0`, Firebase CLI et FlutterFire CLI.
2. **Dépendances & Firebase :**
   ```bash
   flutter pub get
   flutterfire configure
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```
3. **Lancer l'app Android ou la console web en local :**
   ```bash
   flutter run                 # Appareil / émulateur Android
   flutter run -d chrome       # Console web
   ```
4. **Analyse & tests :**
   ```bash
   flutter analyze
   flutter test
   ```
5. **Build Release Android 64-bit (voir [DEPLOY.md](DEPLOY.md)) :**
   ```bash
   flutter build apk --release --split-per-abi \
     --target-platform android-arm64 \
     --obfuscate --split-debug-info=build/debug-info
   ```
6. **Console web (Hostinger) :**
   ```bash
   flutter build web --release --base-href /
   ```
   Le contenu de `build/web/` est déployé directement à la racine du site, y compris `.htaccess` (type MIME WASM, en-têtes `no-cache` pour les points d'entrée Flutter et en-têtes de sécurité). L'archive prête à téléverser, avec tous les fichiers à la racine, est générée dans `build/mi_despensa_web_hostinger.zip` et servie sur **https://midespensa.makotech.ch/**.

---

## Feuille de route de la console web

Le tableau de bord desktop est un produit en croissance volontaire. Les prochaines itérations ajouteront davantage d'indicateurs et de comparaisons exécutives, des vues de rapports plus poussées, de l'administration en masse/multi-établissements et des flux pensés pour le desktop sur les modules existants — toujours sur les mêmes données temps réel Firebase que l'application Android.

---

## Auteur

[makotech.ch](https://makotech.ch)
