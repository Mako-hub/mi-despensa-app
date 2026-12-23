<p align="center">
  <img src="assets/icons/app_icon.png" alt="Mi Despensa" width="112" />
</p>

<h1 align="center">Mi Despensa</h1>

<p align="center">
  🌐 <a href="README.md">English</a> · <strong>Español</strong> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.it.md">Italiano</a>
</p>

<p align="center">
  <strong>Inventario, equipamiento y operaciones de cocina para restaurantes y hoteles — app nativa Android + dashboard web de escritorio.</strong><br/>
  Desarrollado por <a href="https://makotech.ch">makotech.ch</a> · Flutter + Firebase · Android offline-first + Consola web
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Web-2D6A4F" alt="Android y Web" />
  <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20Storage-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
  <img src="https://img.shields.io/badge/ML%20Kit-OCR%20%7C%20Labels%20%7C%20Barcode-4285F4?logo=google&logoColor=white" alt="Google ML Kit" />
  <img src="https://img.shields.io/badge/Tests-29%20passing-2D6A4F" alt="Tests" />
</p>

---

## De app solo Android a Android + Consola web

Mi Despensa nació como una **app exclusivamente Android y offline-first** pensada para las brigadas de cocina en pleno servicio. Hoy, desde el mismo código Flutter, ofrece **dos superficies complementarias** que comparten Firebase Auth, los datos de Firestore, los roles y la sincronización en tiempo real:

| Superficie | Público | Qué es |
|---|---|---|
| **App Android** | Cocina, barra, depósito, mantenimiento, salón | La herramienta de campo: escaneo con cámara (ML Kit OCR / etiquetas / código de barras), Firestore offline-first, planchas de QR, envío por WhatsApp/texto e impresión nativa. |
| **Consola web (dashboard de escritorio)** | Dueños, gerencia, compras, administración | Consola de gestión responsive en [midespensa.makotech.ch](https://midespensa.makotech.ch/): sidebar de trabajo, panel ejecutivo con mucha información, inventario en vivo, compras, operaciones, reportes y ajustes. |

La consola web está en **expansión activa**: ya centraliza una vista ejecutiva densa y los principales flujos de gestión, y se irá completando con más métricas, dashboards y módulos de escritorio sobre los mismos datos compartidos. Android sigue siendo el compañero de captura para el piso.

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
| **Sous Chef / Gerencia / Owner** | **Conteo físico guiado (Stock-Take)** por ubicación, **Panel Ejecutivo** (valor por sector/categoría y costo real de mermas), reportes de valoración/stock bajo/vencimientos/movimientos (PDF, CSV, impresión), **importación masiva CSV**, gestión multi-establecimiento con roles por local e invitación por QR, y la **consola web de escritorio** para supervisión consolidada. |

---

## Consola web (dashboard de escritorio)

Construida con Flutter Web (`kIsWeb`) y una capa web dedicada en `lib/screens/web/`. Reutiliza las pantallas móviles donde tiene sentido y las adapta progresivamente al escritorio, siempre sobre el mismo backend Firebase.

- **Shell de aplicación responsive** — barra lateral oscura fija de 232 px (≥1120 px), riel de iconos colapsable de 68 px (900–1119 px) y navegación inferior compacta (<900 px). Cabecera y barra superior alineadas en una línea continua de 52 px con establecimiento activo, indicador de conexión en vivo, **búsqueda global rápida (`Ctrl+K` / `⌘K`)**, selector de idioma, cambio de tema claro/oscuro, **campana de alertas reales** (86, stock bajo, taller) y menú de avatar con cierre de sesión.
- **Sincronización en tiempo real** — el shell web abre el stream `watchInventoryItems` de Firestore desde el arranque (además de ubicaciones, proveedores y categorías), por lo que los cambios hechos desde Android en cocina se reflejan al instante en la web sin recargar.
- **Panel Ejecutivo** — tarjetas KPI compactas de valor en stock, costo/eventos de mermas (7 / 30 / 90 días), stock bajo, 86 / agotados y equipos en taller; desgloses por ubicación, categoría y motivo de merma con skeletons de carga y estados vacíos.
- **Módulos de gestión integrados y unificados** — Inventario (grilla responsive 1/2/3 cols, búsqueda y filtros), Compras (grilla 2 cols, agrupación por proveedor, texto y PDF), **Menús semanales** (planificador almuerzo/cena con selector de cubiertos, verificación de stock y prioridad por vencimiento), Operaciones (tablero 86, conteo, frío HACCP, limpieza y equipos), Reportes (grilla 2 cols y exportación CSV/PDF) y **Ajustes en 3 columnas** (estructura con contadores en vivo, equipo/preferencias, cuenta y resumen del sistema). Proveedores, Categorías, Ubicaciones y Gestión de equipo usan grillas responsive de **3 / 2 / 1 columnas** con edición directa desde cada tarjeta.
- **Adaptaciones seguras para web** — los PDF y CSV se generan en memoria (`bytes`) para descargar desde el navegador; el escáner por cámara, el OCR/IA de etiquetas de ML Kit y el compartir nativo siguen siendo exclusivos de Android. Las pantallas secundarias abiertas con `Navigator.push` conservan su AppBar y botón de volver, heredando el mismo tema web.
- **Sistema de diseño web unificado** — `WebThemeData` (`lib/theme/web_theme.dart`) aplicado globalmente cuando `kIsWeb` con tipografía **Inter**, modo **Claro (papel cálido)** y **Oscuro (obsidiana + ámbar)**, radios consistentes (`10 / 8 / 6`), controles de 32 px y componentes compartidos en `lib/screens/web/web_ui.dart` (`WebPageHeader`, `WebCard`, `WebHoverCard`, `WebButton`, `WebPrimaryButton`, `WebSegmentedControl`, `WebEmptyPanel`, `WebSkeleton`). Android conserva `AppTheme` (*Bistró Gourmet*) intacto.
- **Datos compartidos y localización completa** — mismo proyecto Firebase Auth y Firestore que Android, con toda la interfaz (incluido el módulo de Menús) en **español, inglés, alemán, italiano y francés** mediante diccionarios centralizados (`lib/l10n/strings_*.dart`) con tests de paridad de claves.
- **Actualmente solo Android (hoja de ruta web)** — la captura por cámara/ML Kit en dispositivo, la foto de Open Food Facts desde cámara, el compartir nativo y la persistencia local offline-first siguen siendo funciones móviles. La consola web seguirá creciendo con más analítica, dashboards y flujos de administración masiva en las próximas iteraciones.

---

## Stack y Arquitectura

- **Frontend:** Flutter para Android y Flutter Web (Material 3, tema propio *"Bistró Gourmet"* Claro / Oscuro / Sistema, kit web de escritorio), gestión de estado con `Provider`.
- **Backend & Offline-first:** Firebase Auth (con verificación obligatoria por correo electrónico), Cloud Firestore con persistencia local y streams en tiempo real (`watchInventoryItems`), Firebase Storage para fotos. Android funciona offline-first; la consola web comparte los mismos datos en tiempo real.
- **Visión e Inteligencia en dispositivo (Android):** Google ML Kit (OCR de etiquetas, clasificación de imágenes, escaneo de códigos de barras) + consulta automática a **Open Food Facts API v2** (nombre, marca, foto, categoría y alérgenos).
- **Documentación e Impresión:** Generación de PDFs (órdenes de compra, reportes, registro HACCP, **planchas A4 de etiquetas QR**), exportación CSV, impresión nativa en Android y exportación en memoria (bytes) en la web.
- **Localización:** Diccionarios centralizados ES / EN / DE / IT / FR en `lib/l10n/` con tests de paridad de claves, formato localizado (`Intl`) e idioma persistido.
- **Seguridad:** Reglas declarativas de Firestore (`firestore.rules`), Storage (`storage.rules`) e índices compuestos (`firestore.indexes.json`) con RBAC por establecimiento (`owner`, `restaurantManager`, `employee`, `viewer`).

```text
lib/
├── main.dart                     # Bootstrap, MultiProvider, AuthGate y rutas (kIsWeb → WebDashboardScreen)
├── models/data_models.dart       # Entidades de dominio y serialización Firestore
├── providers/                    # AppConfig, Inventory, Catalog, Reporting, Theme, Locale
├── services/                     # Interfaces + implementaciones Firebase, ML Kit, Open Food Facts, PDF/CSV
├── l10n/                         # Diccionarios centralizados ES/EN/DE/IT/FR + API AppStrings
├── screens/
│   ├── auth/                     # Login, Registro y Verificación de correo
│   ├── inventory/                # Inventario en vivo, Alta/Edición (Manual/Código/IA), Compras, Import CSV
│   ├── menus/                    # Planificador semanal de menús (almuerzo/cena) con control de stock
│   ├── operations/               # Hub Operativo (86, Conteo, Frío HACCP, Limpieza, Equipos)
│   ├── reports/                  # Panel Ejecutivo, Valoración, Stock Bajo, Vencimientos, Movimientos
│   ├── settings/                 # Ajustes (3 cols), Ubicaciones, Categorías, Proveedores, Personal/QR
│   └── web/                      # Shell de escritorio unificado, búsqueda ⌘K y UI kit web (web_ui.dart)
├── theme/
│   ├── app_theme.dart            # Design system Bistró Gourmet para Android/iOS
│   └── web_theme.dart            # Design system unificado (Inter, claro/oscuro) para Web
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
5. **Ejecutar la app Android o la consola web en local:**
   ```bash
   flutter run                 # Dispositivo / emulador Android
   flutter run -d chrome       # Consola web
   ```
6. **Ejecutar verificación y tests:**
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

### Consola web (Hostinger)

```bash
# Build release servido desde la raíz del dominio (base-href /)
flutter build web --release --base-href /
```

Se despliega el **contenido de `build/web/` directamente en la raíz del sitio**, incluido `.htaccess` (tipo MIME para WASM, cabeceras `no-cache` para los entry points de Flutter y cabeceras de seguridad). El ZIP listo para subir, con todo en la raíz, se genera en `build/mi_despensa_web_hostinger.zip` y se sirve en **https://midespensa.makotech.ch/**.

---

## Hoja de ruta de la consola web

El dashboard de escritorio es un producto en crecimiento intencional. Las próximas iteraciones sumarán más métricas y comparativas ejecutivas, vistas de reportes más profundas, administración masiva/multi-establecimiento y más flujos pensados para escritorio sobre los módulos actuales — siempre compartiendo los mismos datos en tiempo real de Firebase con la app Android.

---

## Autor

[makotech.ch](https://makotech.ch)
