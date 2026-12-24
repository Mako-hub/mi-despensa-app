import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/date_ranges.dart';

/// Búsqueda de una tabla web (26px de alto).
class WebSearchField extends StatelessWidget {
  final TextEditingController? controller;
  final ValueChanged<String> onChanged;
  final double width;

  /// Clave del texto de ayuda.
  final String hint;

  const WebSearchField({
    super.key,
    this.controller,
    required this.onChanged,
    this.width = 280,
    this.hint = 'search_hint',
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          style: webSans(context, fontSize: 11.5),
          decoration: InputDecoration(
            hintText: context.tr(hint),
            hintStyle: webSans(
              context,
              fontSize: 11.5,
              color: WebPalette.muted(context),
            ),
            prefixIcon: const Icon(Icons.search_rounded, size: 14),
            prefixIconConstraints: const BoxConstraints(minWidth: 28),
            constraints:
                const BoxConstraints(maxHeight: WebSheet.controlHeight),
            // En escritorio el tema le resta 8px al alto del campo.
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      );
}

/// Elige un rango de fechas; en escritorio, sin ocupar toda la pantalla.
Future<DateTimeRange?> pickDateRange(
  BuildContext context, {
  required DateTimeRange initial,
  required DateTime now,
}) async {
  final picked = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2020),
    lastDate: DateTime(now.year, now.month, now.day),
    currentDate: now,
    initialDateRange: DateUtils.datesOnly(initial),
    builder: (context, child) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 600),
        child: child,
      ),
    ),
  );
  return picked == null ? null : fullDays(picked);
}

/// Botón que muestra el período elegido y permite cambiarlo.
class WebDateRangeButton extends StatelessWidget {
  final DateTimeRange range;
  final DateTime now;
  final ValueChanged<DateTimeRange> onChanged;

  const WebDateRangeButton({
    super.key,
    required this.range,
    required this.now,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final format = DateFormat.yMd(context.langCode);
    return WebButton(
      dense: true,
      icon: Icons.date_range_outlined,
      label: '${format.format(range.start)} – ${format.format(range.end)}',
      onPressed: () async {
        final picked = await pickDateRange(context, initial: range, now: now);
        if (picked != null && context.mounted) onChanged(picked);
      },
    );
  }
}

/// Filtro desplegable; `null` significa "todos".
class WebFilterMenu extends StatelessWidget {
  static const double defaultLabelWidth = 150;

  final String label;
  final String allLabel;
  final Map<String, String> options;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final double maxLabelWidth;

  const WebFilterMenu({
    super.key,
    required this.label,
    required this.allLabel,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.maxLabelWidth = defaultLabelWidth,
  });

  @override
  Widget build(BuildContext context) {
    final active = selected != null;
    final color =
        active ? WebPalette.primaryInk(context) : WebPalette.ink2(context);
    final sorted = options.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));

    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          onPressed: () => onSelected(null),
          child: Text(allLabel),
        ),
        for (final option in sorted)
          MenuItemButton(
            trailingIcon: option.key == selected
                ? const Icon(Icons.check_rounded, size: 16)
                : null,
            onPressed: () => onSelected(option.key),
            child: Text(option.value),
          ),
      ],
      builder: (context, menu, _) => Material(
        color: active
            ? WebPalette.primarySoft(context)
            : WebPalette.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            WebSheet.controlRadius,
          ),
          side: BorderSide(
            color: active
                ? WebPalette.primary(context)
                : WebPalette.border(context),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: SizedBox(
            height: WebSheet.controlHeight,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, right: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxLabelWidth),
                    child: Text(
                      options[selected] ?? label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: webSans(
                        context,
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 16,
                    color: color,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
