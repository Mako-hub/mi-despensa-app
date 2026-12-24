import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:provider/provider.dart';

/// Idioma actual y lista para cambiarlo.
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final locale = context.watch<LocaleProvider>();
    final current = locale.languageCode;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        for (final MapEntry(key: code, value: name)
            in AppStrings.nativeNames.entries)
          MenuItemButton(
            leadingIcon: Icon(
              Icons.check_rounded,
              size: 16,
              color: code == current ? colors.primary : Colors.transparent,
            ),
            onPressed: () => locale.setLanguage(code),
            child: Text(name),
          ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: context.tr('language'),
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: colors.onSurface,
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: Icon(Icons.language_rounded, size: 17, color: colors.primary),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AppStrings.nativeNames[current] ?? current.toUpperCase()),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
            ],
          ),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }
}
