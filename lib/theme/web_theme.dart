import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design system unificado de la consola web Mi Despensa (basado en TicketsFix).
///
/// Fuente única de verdad para colores, tipografía, espaciado y radios en TODAS
/// las pantallas web (shell + rutas empujadas + diálogos). Android/iOS conservan
/// [AppTheme] intacto.
class WebColors {
  WebColors._();

  // ---------- Light (Papel cálido) ----------
  static const lightBg = Color(0xFFE9E7E0);
  static const lightSurface = Color(0xFFF6F4EF);
  static const lightSurface2 = Color(0xFFEFEDE6);
  static const lightSurface3 = Color(0xFFE5E2D9);
  static const lightTitle = Color(0xFF181713);
  static const lightInk = Color(0xFF24231E);
  static const lightInk2 = Color(0xFF413E35);
  static const lightMuted = Color(0xFF5F594C);
  static const lightBorder = Color(0xFFD4CFC2);
  static const lightBorderStrong = Color(0xFFB8B09F);

  static const lightPrimary = Color(0xFF9A4C08);
  static const lightPrimaryStrong = Color(0xFF7C3D06);
  static const lightPrimarySoft = Color(0xFFF0DFBD);
  static const lightOnPrimary = Color(0xFFFFFDF7);
  static const lightPrimaryInk = Color(0xFF713008);

  static const lightSuccess = Color(0xFF0E7C56);
  static const lightSuccessSoft = Color(0xFFE2F5EE);
  static const lightWarning = Color(0xFFB45E06);
  static const lightWarningSoft = Color(0xFFFDF0DA);
  static const lightDanger = Color(0xFFC22534);
  static const lightDangerSoft = Color(0xFFFDE8EA);
  static const lightInfo = Color(0xFF0A6FB8);
  static const lightInfoSoft = Color(0xFFE5F2FC);

  static const lightSidebarBg = Color(0xFF0C0B07);
  static const lightSidebarBorder = Color(0x1AFFB000);
  static const lightSidebarInk = Color(0xFFF6E7C6);
  static const lightSidebarMuted = Color(0xFFA89C80);
  static const lightSidebarAccent = Color(0xFFFBBF24);

  static const lightTopbarBg = Color(0xFFE9E7E0);

  // ---------- Dark (Obsidiana + Ámbar) ----------
  static const darkBg = Color(0xFF080704);
  static const darkSurface = Color(0xFF11100B);
  static const darkSurface2 = Color(0xFF18160F);
  static const darkSurface3 = Color(0xFF211E14);
  // Títulos principales: blanco puro, igual que "Mi Despensa" en el sidebar.
  static const darkTitle = Color(0xFFFFFFFF);
  static const darkInk = Color(0xFFF6E7C6);
  static const darkInk2 = Color(0xFFD9C9A4);
  static const darkMuted = Color(0xFFB0A386);
  static const darkBorder = Color(0xFF2E2819);
  static const darkBorderStrong = Color(0xFF4A4026);

  static const darkPrimary = Color(0xFFFFB000);
  static const darkPrimaryStrong = Color(0xFFFFC94D);
  static const darkPrimarySoft = Color(0x21FFB000);
  static const darkOnPrimary = Color(0xFF070603);
  static const darkPrimaryInk = Color(0xFFFFD166);

  static const darkSuccess = Color(0xFF5EE08C);
  static const darkSuccessSoft = Color(0x1A5EE08C);
  static const darkWarning = Color(0xFFFFC84A);
  static const darkWarningSoft = Color(0x1FFFC84A);
  static const darkDanger = Color(0xFFFF7265);
  static const darkDangerSoft = Color(0x1FFF7265);
  static const darkInfo = Color(0xFF7DD3FC);
  static const darkInfoSoft = Color(0x1A7DD3FC);

  static const darkSidebarBg = Color(0xFF050603);
  static const darkSidebarBorder = Color(0x1FFFB000);
  static const darkSidebarInk = Color(0xFFF6E7C6);
  static const darkSidebarMuted = Color(0xFFA89C80);
  static const darkSidebarAccent = Color(0xFFFFD166);

  static const darkTopbarBg = Color(0xFF0C0B07);

  // ---------- Geometría unificada ----------
  static const double radius = 10.0;
  static const double radiusSm = 8.0;
  static const double radiusXs = 6.0;
  static const double sidebarWidth = 232.0;
  static const double sidebarCollapsedWidth = 68.0;
  static const double topbarHeight = 52.0;
  static const double brandHeight = 52.0;
  static const double navItemHeight = 34.0;
  static const double controlHeight = 32.0;
  static const double pagePadH = 16.0;
  static const double pagePadB = 16.0;
  static const double gap = 8.0;
  static const double sectionGap = 12.0;
  static const EdgeInsets headerPadding = EdgeInsets.fromLTRB(16, 12, 16, 10);
  static const EdgeInsets pagePadding = EdgeInsets.fromLTRB(16, 0, 16, 16);
  static const EdgeInsets cardPadding = EdgeInsets.all(12);

  static Color bg({bool dark = false}) => dark ? darkBg : lightBg;
  static Color surface({bool dark = false}) =>
      dark ? darkSurface : lightSurface;
  static Color surface2({bool dark = false}) =>
      dark ? darkSurface2 : lightSurface2;
  static Color surface3({bool dark = false}) =>
      dark ? darkSurface3 : lightSurface3;
  static Color title({bool dark = false}) => dark ? darkTitle : lightTitle;
  static Color ink({bool dark = false}) => dark ? darkInk : lightInk;
  static Color ink2({bool dark = false}) => dark ? darkInk2 : lightInk2;
  static Color muted({bool dark = false}) => dark ? darkMuted : lightMuted;
  static Color border({bool dark = false}) => dark ? darkBorder : lightBorder;
  static Color borderStrong({bool dark = false}) =>
      dark ? darkBorderStrong : lightBorderStrong;

  static Color primary({bool dark = false}) =>
      dark ? darkPrimary : lightPrimary;
  static Color primaryStrong({bool dark = false}) =>
      dark ? darkPrimaryStrong : lightPrimaryStrong;
  static Color primarySoft({bool dark = false}) =>
      dark ? darkPrimarySoft : lightPrimarySoft;
  static Color onPrimary({bool dark = false}) =>
      dark ? darkOnPrimary : lightOnPrimary;
  static Color primaryInk({bool dark = false}) =>
      dark ? darkPrimaryInk : lightPrimaryInk;

  static Color success({bool dark = false}) =>
      dark ? darkSuccess : lightSuccess;
  static Color successSoft({bool dark = false}) =>
      dark ? darkSuccessSoft : lightSuccessSoft;
  static Color warning({bool dark = false}) =>
      dark ? darkWarning : lightWarning;
  static Color warningSoft({bool dark = false}) =>
      dark ? darkWarningSoft : lightWarningSoft;
  static Color danger({bool dark = false}) => dark ? darkDanger : lightDanger;
  static Color dangerSoft({bool dark = false}) =>
      dark ? darkDangerSoft : lightDangerSoft;
  static Color info({bool dark = false}) => dark ? darkInfo : lightInfo;
  static Color infoSoft({bool dark = false}) =>
      dark ? darkInfoSoft : lightInfoSoft;

  static Color sidebarBg({bool dark = false}) =>
      dark ? darkSidebarBg : lightSidebarBg;
  static Color sidebarBorder({bool dark = false}) =>
      dark ? darkSidebarBorder : lightSidebarBorder;
  static Color sidebarInk({bool dark = false}) =>
      dark ? darkSidebarInk : lightSidebarInk;
  static Color sidebarMuted({bool dark = false}) =>
      dark ? darkSidebarMuted : lightSidebarMuted;
  static Color sidebarAccent({bool dark = false}) =>
      dark ? darkSidebarAccent : lightSidebarAccent;

  static Color topbarBg({bool dark = false}) =>
      dark ? darkTopbarBg : lightTopbarBg;
}

/// Tema global de la consola web aplicado a [MaterialApp] cuando `kIsWeb`.
/// Garantiza que TODAS las pantallas (embebidas, empujadas y diálogos)
/// compartan exactamente la misma paleta, tipografía, radios y contraste.
class WebThemeData {
  WebThemeData._();

  static ThemeData light() => _build(false);
  static ThemeData dark() => _build(true);

  static ThemeData _build(bool isDark) {
    final bg = WebColors.bg(dark: isDark);
    final surface = WebColors.surface(dark: isDark);
    final surface2 = WebColors.surface2(dark: isDark);
    final border = WebColors.border(dark: isDark);
    final borderStrong = WebColors.borderStrong(dark: isDark);
    final titleColor = WebColors.title(dark: isDark);
    final onSurface = WebColors.ink(dark: isDark);
    final ink2 = WebColors.ink2(dark: isDark);
    final muted = WebColors.muted(dark: isDark);
    final primary = WebColors.primary(dark: isDark);
    final onPrimary = WebColors.onPrimary(dark: isDark);
    final primarySoft = WebColors.primarySoft(dark: isDark);
    final primaryInk = WebColors.primaryInk(dark: isDark);
    final danger = WebColors.danger(dark: isDark);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: primary,
      onPrimary: onPrimary,
      secondary: WebColors.primaryStrong(dark: isDark),
      onSecondary: onPrimary,
      surface: surface,
      onSurface: onSurface,
      error: danger,
      onError: isDark ? const Color(0xFF170504) : const Color(0xFFFFFFFF),
      outline: border,
      outlineVariant: borderStrong,
    );

    final baseText = isDark
        ? Typography.material2021().white
        : Typography.material2021().black;
    final textTheme = GoogleFonts.interTextTheme(baseText)
        .apply(bodyColor: onSurface, displayColor: titleColor)
        .copyWith(
          headlineSmall: GoogleFonts.inter(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            height: 1.2,
            color: titleColor,
          ),
          titleLarge: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.35,
            height: 1.2,
            color: titleColor,
          ),
          titleMedium: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            color: titleColor,
          ),
          titleSmall: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: ink2,
          ),
          bodyLarge: GoogleFonts.inter(
            fontSize: 13.5,
            height: 1.4,
            color: onSurface,
          ),
          bodyMedium: GoogleFonts.inter(
            fontSize: 13,
            height: 1.4,
            color: onSurface,
          ),
          bodySmall: GoogleFonts.inter(
            fontSize: 11.5,
            height: 1.35,
            color: muted,
          ),
        );

    OutlineInputBorder inputBorder(Color color, {double width = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bg,
      colorScheme: colorScheme,
      textTheme: textTheme,
      primaryColor: primary,
      splashFactory: InkSparkle.splashFactory,
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radius),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: WebColors.topbarHeight,
        backgroundColor: WebColors.topbarBg(dark: isDark),
        surfaceTintColor: Colors.transparent,
        foregroundColor: titleColor,
        iconTheme: IconThemeData(color: titleColor, size: 20),
        shape: Border(bottom: BorderSide(color: border, width: 1)),
        titleTextStyle: GoogleFonts.inter(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
          color: titleColor,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        hintStyle: GoogleFonts.inter(fontSize: 12.5, color: muted),
        labelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: ink2,
        ),
        floatingLabelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: primary,
        ),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: inputBorder(border),
        enabledBorder: inputBorder(border),
        focusedBorder: inputBorder(primary, width: 1.4),
        errorBorder: inputBorder(danger),
        focusedErrorBorder: inputBorder(danger, width: 1.4),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor: border,
          disabledForegroundColor: muted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          minimumSize: const Size(0, WebColors.controlHeight),
          textStyle: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(WebColors.radiusSm),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor: border,
          disabledForegroundColor: muted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          minimumSize: const Size(0, WebColors.controlHeight),
          textStyle: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(WebColors.radiusSm),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onSurface,
          backgroundColor: surface2,
          side: BorderSide(color: border),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          minimumSize: const Size(0, WebColors.controlHeight),
          textStyle: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(WebColors.radiusSm),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryInk,
          textStyle: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(WebColors.radiusSm),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: WidgetStatePropertyAll(
            GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? primary
                : surface2,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? onPrimary
                : ink2,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(WebColors.radiusSm),
            ),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface2,
        selectedColor: primarySoft,
        side: BorderSide(color: border),
        checkmarkColor: primaryInk,
        labelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
        secondaryLabelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: primaryInk,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radiusSm),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: primary,
        textColor: onSurface,
        subtitleTextStyle: GoogleFonts.inter(fontSize: 12, color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radiusSm),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radius),
          side: BorderSide(color: border),
        ),
        titleTextStyle: GoogleFonts.inter(
          color: titleColor,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
        ),
        contentTextStyle: GoogleFonts.inter(
          color: ink2,
          fontSize: 13,
          height: 1.4,
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(WebColors.radiusSm),
              side: BorderSide(color: border),
            ),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radiusSm),
          side: BorderSide(color: border),
        ),
        textStyle: GoogleFonts.inter(color: onSurface, fontSize: 13),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? WebColors.darkSurface3 : WebColors.lightInk,
        contentTextStyle: GoogleFonts.inter(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radiusSm),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink2,
          minimumSize: const Size(34, 34),
          padding: EdgeInsets.zero,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? WebColors.darkSurface3 : WebColors.lightInk,
          borderRadius: BorderRadius.circular(WebColors.radiusXs),
          border: Border.all(color: border),
        ),
        textStyle: GoogleFonts.inter(color: Colors.white, fontSize: 11.5),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: muted,
        indicatorColor: primary,
        labelStyle: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
        unselectedLabelStyle:
            GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: border,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: primary.withValues(alpha: 0.25),
        selectionHandleColor: primary,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WebColors.radius),
        ),
      ),
    );
  }
}

/// Envuelve un subárbol con [WebThemeData]. Usado también por el shell web.
class WebShellTheme extends StatelessWidget {
  final Widget child;

  const WebShellTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Theme(
      data: isDark ? WebThemeData.dark() : WebThemeData.light(),
      child: child,
    );
  }
}

TextStyle webSans(
  BuildContext context, {
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  double? letterSpacing,
  double? height,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return GoogleFonts.inter(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color ?? WebColors.ink(dark: isDark),
    letterSpacing: letterSpacing,
    height: height,
  );
}

/// Letra de consola para títulos de planilla, números y fechas.
TextStyle webMono(
  BuildContext context, {
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  double? letterSpacing,
  double? height,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return GoogleFonts.jetBrainsMono(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color ?? WebColors.ink(dark: isDark),
    letterSpacing: letterSpacing,
    height: height,
  );
}
