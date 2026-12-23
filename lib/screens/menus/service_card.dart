import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/menu_calculator.dart';

/// Tarjeta de un servicio: receta, cubiertos y estado de stock.
class ServiceCard extends StatelessWidget {
  final Meal meal;

  /// Null si el servicio no está planificado.
  final ServicePlan? service;
  final VoidCallback? onTap;

  const ServiceCard({
    super.key,
    required this.meal,
    required this.service,
    required this.onTap,
  });

  (Color, Color, String) _statusStyle(
          BuildContext context, ServiceStatus status) =>
      switch (status) {
        ServiceStatus.ok => (
            WebPalette.success(context),
            WebPalette.successSoft(context),
            'menus_status_ok'
          ),
        ServiceStatus.expiring => (
            WebPalette.warning(context),
            WebPalette.warningSoft(context),
            'menus_status_expiring'
          ),
        ServiceStatus.missing => (
            WebPalette.danger(context),
            WebPalette.dangerSoft(context),
            'menus_status_missing'
          ),
        ServiceStatus.past => (
            WebPalette.muted(context),
            WebPalette.surface(context),
            'menus_status_past'
          ),
      };

  String? _detail(BuildContext context, ServicePlan service) {
    if (service.shortages.isNotEmpty) {
      final number = NumberFormat('#,##0.##', context.langCode);
      return context.tr('menus_note_missing', {
        'items': [
          for (final s in service.shortages)
            '${s.name} ${number.format(s.quantity)} '
                    '${s.item?.inventoryUnit ?? ''}'
                .trim(),
        ].join(', '),
      });
    }
    final expiring = service.expiringItem;
    return expiring == null
        ? null
        : context.tr('menus_note_expiring', {'item': expiring});
  }

  @override
  Widget build(BuildContext context) {
    final service = this.service;
    final muted = WebPalette.muted(context);
    final style =
        service == null ? null : _statusStyle(context, service.status);
    final detail = service == null ? null : _detail(context, service);

    return WebHoverCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      radius: WebColors.radiusSm,
      color: WebPalette.surface2(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('menus_${meal.name}').toUpperCase(),
                  style: webSans(context,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: muted,
                      letterSpacing: 0.5),
                ),
              ),
              if (style != null)
                WebBadge(
                  text: context.tr(style.$3),
                  fill: style.$2,
                  textColor: style.$1,
                )
              else if (onTap != null)
                Icon(Icons.add_rounded, size: 16, color: muted),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            service == null
                ? context.tr('menus_slot_empty')
                : service.recipe?.name ?? context.tr('menus_deleted_recipe'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(context,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: service == null ? muted : WebPalette.title(context)),
          ),
          if (service != null) ...[
            const SizedBox(height: 2),
            Text(
              context.tr('menus_note_covers', {'covers': service.entry.covers}),
              style: webSans(context, fontSize: 10.5, color: muted),
            ),
          ],
          if (detail != null) ...[
            const SizedBox(height: 2),
            Text(
              detail,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: webSans(context, fontSize: 10.5, color: style!.$1),
            ),
          ],
        ],
      ),
    );
  }
}
