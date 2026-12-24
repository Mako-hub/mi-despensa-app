import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/web/web_filters.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/hospitality_presets.dart';
import 'package:mi_despensa_app/widgets/account_dialogs.dart';
import 'package:provider/provider.dart';

/// Preferencias de este usuario y su cuenta.
class WebSettingsPreferences extends StatelessWidget {
  static const double _maxWidth = 760;
  static const double _labelWidth = 170;

  const WebSettingsPreferences({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final locale = context.watch<LocaleProvider>();
    final theme = context.watch<ThemeProvider>();
    final lang = context.langCode;
    final user = config.currentUser;
    final restaurant = config.selectedRestaurant;
    final role = restaurant == null
        ? user?.role
        : config.roleForRestaurant(restaurant.id);
    final name = user?.name?.trim() ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: WebCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _row(
                  context,
                  'language',
                  WebSegmentedControl<String>(
                    dense: true,
                    segments: [
                      for (final code in AppStrings.supportedCodes)
                        WebSegment(
                          value: code,
                          label: AppStrings.nativeNames[code] ?? code,
                        ),
                    ],
                    selected: locale.languageCode,
                    onChanged: locale.setLanguage,
                  ),
                ),
                _row(
                  context,
                  'appearance',
                  WebSegmentedControl<ThemeMode>(
                    dense: true,
                    segments: [
                      for (final (mode, label) in const [
                        (ThemeMode.system, 'theme_system'),
                        (ThemeMode.light, 'theme_light'),
                        (ThemeMode.dark, 'theme_dark'),
                      ])
                        WebSegment(value: mode, label: context.tr(label)),
                    ],
                    selected: theme.themeMode,
                    onChanged: theme.setThemeMode,
                  ),
                ),
                _row(
                  context,
                  'preferred_station',
                  WebFilterMenu(
                    label: context.tr('all_stations'),
                    allLabel: context.tr('all_stations'),
                    options: {
                      for (final station in HospitalityPresets.stations)
                        station: HospitalityPresets.stationLabel(station, lang),
                    },
                    selected: HospitalityPresets.stations
                            .contains(config.preferredStation)
                        ? config.preferredStation
                        : null,
                    onSelected: config.setPreferredStation,
                    maxLabelWidth: 260,
                  ),
                ),
                _row(
                  context,
                  'account',
                  Text(
                    [
                      if (name.isNotEmpty) name,
                      if (user?.email case final email?) email,
                      AppStrings.roleLabel(lang, role),
                    ].join(' · '),
                    style: webSans(context,
                        fontSize: 12.5, color: WebPalette.title(context)),
                  ),
                ),
                _row(
                  context,
                  null,
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      WebButton(
                        dense: true,
                        icon: Icons.lock_reset_rounded,
                        label: context.tr('change_password'),
                        onPressed: () => confirmPasswordReset(context),
                      ),
                      WebButton(
                        dense: true,
                        icon: Icons.logout_rounded,
                        label: context.tr('exit'),
                        onPressed: () => confirmLogout(context),
                      ),
                    ],
                  ),
                  last: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String? label,
    Widget child, {
    bool last = false,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(bottom: BorderSide(color: WebPalette.border(context))),
        ),
        child: Row(
          children: [
            SizedBox(
              width: _labelWidth,
              child: label == null
                  ? null
                  : Text(
                      context.tr(label),
                      style: webSans(context,
                          fontSize: 12, color: WebPalette.ink2(context)),
                    ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(fit: BoxFit.scaleDown, child: child),
              ),
            ),
          ],
        ),
      );
}
