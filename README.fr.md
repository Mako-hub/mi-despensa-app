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
  <sub>Mi Despensa v1.1.0 · 24s · 1920×1080 · OS pour l'hôtellerie</sub>
</div>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <strong>Français</strong> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Système d'exploitation mobile d'inventaire, d'équipement et d'opérations de cuisine pour restaurants et hôtels.</strong><br/>
  Développé par <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Offline-first
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-26%20passing-2D6A4F" alt="Tests" />
</p>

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
| **Sous-chef / Direction / Owner** | **Inventaire physique guidé (Stock-Take)** par zone, **Tableau de bord exécutif** (valeur par secteur et coût réel des pertes), rapports PDF/CSV/impression, **import CSV en masse** et gestion multi-établissements avec rôles et invitation QR. |

---

## Stack & Architecture

- **Frontend :** Flutter (Material 3, thème *« Bistró Gourmet »* Clair / Sombre / Système), gestion d'état avec `Provider`.
- **Backend & Offline-first :** Firebase Auth (vérification e-mail obligatoire), Cloud Firestore avec persistance locale illimitée et flux temps réel, Firebase Storage pour les photos.
- **Vision & IA embarquée :** Google ML Kit (OCR d'étiquettes, classification d'images, scan code-barres) + requête automatique **Open Food Facts API v2** (nom, marque, photo, catégorie, allergènes).
- **Documents & Impression :** génération PDF (bons de commande, rapports, registres HACCP, **planches A4 d'étiquettes QR**), export CSV et impression native.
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
3. **Analyse & tests :**
   ```bash
   flutter analyze
   flutter test
   ```
4. **Build Release (Android 64-bit, voir [DEPLOY.md](DEPLOY.md)) :**
   ```bash
   flutter build apk --release --split-per-abi \
     --target-platform android-arm64 \
     --obfuscate --split-debug-info=build/debug-info
   ```

---

## Auteur

[makotech.ch](https://makotech.ch)
