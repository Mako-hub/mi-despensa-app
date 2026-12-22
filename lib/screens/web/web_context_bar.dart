import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';

const Map<String, String> _nativeLanguageNames = {
  'es': 'Español',
  'en': 'English',
  'de': 'Deutsch',
  'it': 'Italiano',
  'fr': 'Français',
};

/// Barra superior de contexto de la consola web.
///
/// Muestra el establecimiento activo, el estado de conexión y los controles
/// globales de idioma y tema.
class WebContextBar extends StatelessWidget {
  final AppConfigProvider appConfig;
  final bool compact;

  const WebContextBar({
    super.key,
    required this.appConfig,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localeProvider = Provider.of<LocaleProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = webMuted(context);
    final restaurantName = appConfig.selectedRestaurant?.name ??
        context.tr('no_selected_restaurant');

    return Material(
      color: theme.cardTheme.color ?? theme.colorScheme.surface,
      child: Container(
        height: compact ? 58 : 66,
        padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 24),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: webBorder(context)),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: compact ? 32 : 36,
              height: compact ? 32 : 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary
                    .withValues(alpha: isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(compact ? 10 : 11),
              ),
              child: Icon(
                Icons.storefront_rounded,
                size: compact ? 17 : 18,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    restaurantName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        const WebPulseDot(size: 5),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            context.tr('web_connected'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (!compact) ...[
              PopupMenuButton<String>(
                tooltip: context.tr('language'),
                offset: const Offset(0, 10),
                color: theme.cardTheme.color ?? theme.colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: webBorder(context)),
                ),
                onSelected: (code) =>
                    context.read<LocaleProvider>().setLanguage(code),
                itemBuilder: (ctx) => [
                  for (final code in AppStrings.supportedCodes)
                    PopupMenuItem<String>(
                      value: code,
                      height: 40,
                      child: SizedBox(
                        width: 172,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              child: localeProvider.languageCode == code
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 17,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null,
                            ),
                            Expanded(
                              child: Text(
                                _nativeLanguageNames[code] ??
                                    code.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight:
                                      localeProvider.languageCode == code
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                  color: localeProvider.languageCode == code
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              code.toUpperCase(),
                              style: webTabular(
                                TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: webMuted(context, 0.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                child: _ToolbarChip(
                  icon: Icons.language_rounded,
                  label: localeProvider.languageCode.toUpperCase(),
                  showChevron: true,
                ),
              ),
              const SizedBox(width: 6),
            ],
            WebIconButton(
              icon:
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              tooltip: context.tr(isDark ? 'theme_light' : 'theme_dark'),
              onPressed: () => themeProvider.toggleTheme(!isDark),
            ),
            if (compact) ...[
              const SizedBox(width: 4),
              Tooltip(
                message: appConfig.currentUser?.email ?? '',
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor:
                      theme.colorScheme.primary.withValues(alpha: 0.12),
                  child: Text(
                    (appConfig.currentUser?.email ?? 'U').trim().isNotEmpty
                        ? appConfig.currentUser!.email!.trim()[0].toUpperCase()
                        : 'U',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ToolbarChip extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool showChevron;

  const _ToolbarChip({
    required this.icon,
    required this.label,
    this.showChevron = false,
  });

  @override
  State<_ToolbarChip> createState() => _ToolbarChipState();
}

class _ToolbarChipState extends State<_ToolbarChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _hover
              ? theme.colorScheme.onSurface
                  .withValues(alpha: isDark ? 0.1 : 0.06)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _hover ? webBorder(context) : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icon, size: 17, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Text(
              widget.label,
              style: webTabular(
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            if (widget.showChevron) ...[
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 17,
                color: webMuted(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
