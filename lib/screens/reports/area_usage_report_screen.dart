import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_inventory_table.dart'
    show moneyText;
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/utils/area_usage.dart';
import 'package:mi_despensa_app/utils/date_ranges.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

/// Consumo por área, en Android: una tarjeta por área con sus productos.
class AreaUsageReportScreen extends StatefulWidget {
  final String restaurantId;

  const AreaUsageReportScreen({super.key, required this.restaurantId});

  @override
  State<AreaUsageReportScreen> createState() => _AreaUsageReportScreenState();
}

class _AreaUsageReportScreenState extends State<AreaUsageReportScreen> {
  static const _defaultDays = 30;

  DateTimeRange _range = lastDays(DateTime.now(), _defaultDays);
  late Future<List<AreaUsage>> _usage = _load();

  Future<List<AreaUsage>> _load() {
    final inventory = context.read<InventoryManagementProvider>();
    return loadAreaUsage(
      context.read<FirestoreService>(),
      restaurantId: widget.restaurantId,
      range: _range,
      areas: inventory.areas,
      items: inventory.inventoryItems,
      withCosts: context.read<AppConfigProvider>().canSeeCosts,
    );
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(
        start: DateUtils.dateOnly(_range.start),
        end: DateUtils.dateOnly(_range.end),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _range = fullDays(picked);
      _usage = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final day = DateFormat.yMd(context.langCode);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('area_report_title'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const TintedIcon(icon: Icons.date_range_outlined),
                title: Text(context.tr('date_range'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${day.format(_range.start)}  ·  '
                    '${day.format(_range.end)}'),
                trailing: const Icon(Icons.edit_calendar_outlined, size: 20),
                onTap: _pickRange,
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _usage,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.error case final error?) {
                  return EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: context.tr('report_failed_title'),
                    message: '$error',
                  );
                }
                return _buildAreas(context, snapshot.data ?? const []);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAreas(BuildContext context, List<AreaUsage> rows) {
    if (rows.isEmpty) {
      return EmptyState(
        icon: Icons.move_down_rounded,
        title: context.tr('area_report_empty'),
        message: context.tr('area_report_empty_msg'),
      );
    }
    final canSeeCosts = context.watch<AppConfigProvider>().canSeeCosts;
    final lang = context.langCode;
    const strong = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
    final totals = areaTotals(rows);
    final unpriced = {
      for (final row in rows)
        if (row.value == null) row.product,
    }.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (canSeeCosts)
          ListTile(
            title: Text(context.tr('web_rep_total'), style: strong),
            subtitle: unpriced == 0
                ? null
                : Text(context.trPlural('area_unpriced', unpriced)),
            trailing: Text(
              moneyText(
                  lang, totals.fold(0, (total, area) => total + area.value)),
              style: strong,
            ),
          ),
        for (final area in totals)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              title: Text(area.name, style: strong),
              subtitle: Text('${context.tr('area_withdrawals')}: '
                  '${area.times}'),
              trailing: canSeeCosts
                  ? Text(moneyText(lang, area.value), style: strong)
                  : null,
              children: [
                for (final row in rows)
                  if (row.areaId == area.id)
                    ListTile(
                      dense: true,
                      title: Text(row.product),
                      subtitle: switch (row.value) {
                        final value? => Text(moneyText(lang, value)),
                        null => null,
                      },
                      trailing:
                          Text('${formatQuantity(row.quantity)} ${row.unit}'),
                    ),
              ],
            ),
          ),
      ],
    );
  }
}
