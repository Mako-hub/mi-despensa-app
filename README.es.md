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
  <sub>Mi Despensa v1.1.0 · 24s · 1920×1080 · OS para Hospitalidad</sub>
</div>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <strong>Español</strong> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Sistema operativo móvil de inventario, equipamiento y operaciones de cocina para restaurantes y hoteles.</strong><br/>
  Desarrollado por <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Offline-first
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-26%20passing-2D6A4F" alt="Tests" />
</p>

---

## Qué resuelve

En cocinas de alto volumen y hoteles con múltiples sectores, turnos y alta rotación de personal, el problema no es solo saber *cuánto queda*, sino **dónde está cada insumo u olla sin perder minutos en pleno servicio**, controlar vencimientos, registrar mermas reales, sostener la cadena de frío (HACCP) y coordinar compras con proveedores.

**Mi Despensa** diseña flujos pensados para cada puesto de trabajo:

| Puesto / Rol | Herramientas clave en la app |
|---|---|
| **Limpieza / Bachero (Stewarding)** | Escáner QR *"¿Dónde va esto?"* para devolver ollas/utensilios a su estante exacto, fichas de dilución y seguridad química, checklist de limpieza por turno/diario/semanal y pedido rápido de reposición. |
| **Ayudante / Nuevo ingreso** | Ubicación jerárquica (**Zona → Sub-ubicación/Estante**), foto de referencia y QR imprimibles en heladeras y estanterías (`LOC:<id>`). |
| **Cocinero de partida** | Filtro persistente **"Mi Puesto"**, ajuste rápido con decimales y presets, registro de mermas/desperdicios con motivo y alertas **86** en tiempo real. |
| **Barra / Café** | Selector rápido de fracciones de botella (`1/4`, `1/2`, `3/4`, `Llena`), control de vencimientos cortos y préstamos de cristalería entre sectores. |
| **Salón / Mozos** | **Tablero 86 en vivo** (sincronizado en tiempo real) para ver agotados y últimas unidades sin interrumpir a cocina, más alérgenos importados desde Open Food Facts. |
| **Depósito / Economato** | Catálogo de **Proveedores**, pedidos agrupados por proveedor (envío por **WhatsApp/texto** o **PDF**), recepción parcial con actualización de costo promedio ponderado, vencimiento y **factor de conversión de bulto/caja**. |
| **Mantenimiento / Técnico** | Inventario de **Utensilios y Equipamiento** con estados (*Operativo / En uso / En taller / Baja*), registro de fallas, traslados entre sectores y control de **temperaturas HACCP** con alerta fuera de rango y reporte PDF. |
| **Sous Chef / Gerencia / Owner** | **Conteo físico guiado (Stock-Take)** por ubicación, **Panel Ejecutivo** (valor por sector/categoría y costo real de mermas), reportes de valoración/stock bajo/vencimientos/movimientos (PDF, CSV, impresión), **importación masiva CSV** y gestión multi-establecimiento con roles por local e invitación por QR. |

---

## Stack y Arquitectura

- **Frontend:** Flutter (Material 3, tema propio *"Bistró Gourmet"* Claro / Oscuro / Sistema), gestión de estado con `Provider`.
- **Backend & Offline-first:** Firebase Auth (con verificación obligatoria por correo electrónico), Cloud Firestore con persistencia local ilimitada y streams en tiempo real (`watchInventoryItems`), Firebase Storage para fotos.
- **Visión e Inteligencia en dispositivo:** Google ML Kit (OCR de etiquetas, clasificación de imágenes, escaneo de códigos de barras) + consulta automática a **Open Food Facts API v2** (nombre, marca, foto, categoría y alérgenos).
- **Documentación e Impresión:** Generación de PDFs (órdenes de compra, reportes, registro HACCP, **planchas A4 de etiquetas QR**), exportación CSV e impresión nativa.
- **Seguridad:** Reglas declarativas de Firestore (`firestore.rules`), Storage (`storage.rules`) e índices compuestos (`firestore.indexes.json`) con RBAC por establecimiento (`owner`, `restaurantManager`, `employee`, `viewer`).

```text
lib/
├── main.dart                     # Bootstrap, MultiProvider, AuthGate y rutas
├── models/data_models.dart       # Entidades de dominio y serialización Firestore
├── providers/                    # AppConfig, Inventory, Catalog, Reporting, Theme
├── services/                     # Interfaces + implementaciones Firebase, ML Kit, Open Food Facts, PDF/CSV
├── screens/
│   ├── auth/                     # Login, Registro y Verificación de correo
│   ├── inventory/                # Inventario en vivo, Alta/Edición (Manual/Código/IA), Compras, Import CSV
│   ├── operations/               # Hub Operativo (86, Conteo, Frío HACCP, Limpieza, Equipos)
│   ├── reports/                  # Panel Ejecutivo, Valoración, Stock Bajo, Vencimientos, Movimientos
│   └── settings/                 # Ajustes, Ubicaciones, Categorías, Proveedores, Personal/QR
├── theme/app_theme.dart          # Design system Bistró Gourmet (Light & Dark)
├── utils/                        # Validadores localizados, presets gastronómicos y ubicaciones por defecto
└── widgets/                      # Tarjetas de inventario, escáner QR/barras, UI kit
```

---

## Configuración local

1. **Requisitos:** Flutter SDK `>=3.0.0`, Firebase CLI y FlutterFire CLI.
2. **Instalar dependencias:**
   ```bash
   flutter pub get
   ```
3. **Configurar tu proyecto Firebase** *(los archivos de credenciales reales están excluidos en `.gitignore`)*:
   ```bash
   flutterfire configure
   ```
   *(Para correr solo análisis estático y tests unitarios sin Firebase, podés copiar `lib/firebase_options.example.dart` a `lib/firebase_options.dart`.)*
4. **Desplegar reglas e índices de Firebase:**
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```
5. **Ejecutar verificación y tests:**
   ```bash
   flutter analyze
   flutter test
   ```

---

## Build y Deploy a Producción

La guía completa de firma de release (`key.properties`), cambio de `applicationId`, compilación de APK optimizado (`--split-per-abi`, R8, shrinkResources) y publicación en Google Play Console (`.aab`) está documentada en **[DEPLOY.md](DEPLOY.md)**.

```bash
# APK Release optimizado solo para dispositivos Android 64-bit (~53 MB con ML Kit offline)
flutter build apk --release --split-per-abi \
  --target-platform android-arm64 \
  --obfuscate --split-debug-info=build/debug-info
```

---

## Autor

[makotech.ch](https://makotech.ch)
