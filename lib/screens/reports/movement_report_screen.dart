import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class MovementReportScreen extends StatefulWidget {
  final String restaurantId;

  const MovementReportScreen({super.key, required this.restaurantId});

  @override
  State<MovementReportScreen> createState() => _MovementReportScreenState();
}

class _MovementReportScreenState extends State<MovementReportScreen> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 7));
  DateTime _endDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _generateReport());
  }

  Future<void> _generateReport() async {
    final provider = Provider.of<ReportingProvider>(context, listen: false);
    final queryEnd = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
      23,
      59,
      59,
    );
    await provider.generateInventoryMovementReport(
        widget.restaurantId, _startDate, queryEnd);
  }

  Future<void> _shareReport() async {
    final reportingProvider =
        Provider.of<ReportingProvider>(context, listen: false);
    final sharingService = Provider.of<SharingService>(context, listen: false);
    final restaurantName =
        Provider.of<AppConfigProvider>(context, listen: false)
                .selectedRestaurant
                ?.name ??
            'Restaurante';

    final reportData = reportingProvider.inventoryMovementReport;
    if (reportData == null || (reportData['movementData'] as Map).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay movimientos para compartir')),
      );
      return;
    }

    final title =
        'Movimientos - $restaurantName - ${DateFormat('dd/MM/yyyy').format(_startDate)} al ${DateFormat('dd/MM/yyyy').format(_endDate)}';

    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 4, 8, 10),
                child: Text(
                  'Compartir reporte',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.picture_as_pdf_outlined),
                title: const Text('Compartir PDF'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.sharePdf(
                    reportType: ReportType.movements,
                    title: title,
                    restaurantName: restaurantName,
                    movementData: reportData,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.table_chart_outlined),
                title: const Text('Compartir CSV'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.shareCsv(
                    reportType: ReportType.movements,
                    title: title,
                    movementData: reportData,
                  );
                },
              ),
              ListTile(
                leading: const TintedIcon(icon: Icons.print_outlined),
                title: const Text('Imprimir'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await sharingService.printDocument(
                    reportType: ReportType.movements,
                    title: title,
                    restaurantName: restaurantName,
                    movementData: reportData,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getEventDescription(String eventType, Map<String, dynamic> details) {
    switch (eventType) {
      case 'ITEM_CREATED':
        return 'Producto creado con stock inicial de ${details['initialQuantity']}';
      case 'ITEM_EDITED':
        return 'Se actualizaron los datos base del producto';
      case 'ITEM_DELETED':
        return 'Producto eliminado del inventario';
      case 'STOCK_CHANGE':
        final diff = (details['diff'] as num?) ?? 0;
        final sign = diff > 0 ? '+' : '';
        return 'Movimiento de stock: $sign$diff (Final: ${details['final']})';
      case 'STOCK_TAKE':
        final diff = (details['diff'] as num?) ?? 0;
        final sign = diff > 0 ? '+' : '';
        return 'Conteo físico: $sign$diff (Real: ${details['final']})';
      case 'WASTE_OR_BREAKAGE':
        return 'Merma/Rotura: -${details['quantity']} (${details['reason'] ?? 'Sin motivo'})';
      case 'EQUIPMENT_TRANSFER':
        return 'Traslado a ${details['toLocation'] ?? details['toStation'] ?? 'otro sector'}';
      case 'MAINTENANCE_REPORTED':
        return 'Estado técnico: ${details['status'] ?? 'Mantenimiento'} ${details['notes'] ?? ''}';
      case 'INVENTORY_UPDATED':
        return 'Inventario actualizado';
      default:
        return 'Acción: $eventType';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Movimientos'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Compartir reporte',
            onPressed: _shareReport,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Card(
              margin: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    initialDateRange:
                        DateTimeRange(start: _startDate, end: _endDate),
                  );
                  if (picked != null) {
                    setState(() {
                      _startDate = picked.start;
                      _endDate = picked.end;
                    });
                    _generateReport();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const TintedIcon(
                        icon: Icons.date_range_outlined,
                        size: 44,
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Rango de fechas',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${DateFormat('dd/MM/yyyy').format(_startDate)}  ·  ${DateFormat('dd/MM/yyyy').format(_endDate)}',
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.edit_calendar_outlined,
                          size: 20, color: muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Consumer<ReportingProvider>(
              builder: (context, provider, _) {
                if (provider.isGeneratingReport) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (provider.currentError != null) {
                  return EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: 'No se pudo generar el reporte',
                    message: provider.currentError,
                  );
                }

                final data = provider.inventoryMovementReport;
                if (data == null || (data['movementData'] as Map).isEmpty) {
                  return const EmptyState(
                    icon: Icons.history_toggle_off_rounded,
                    title: 'Sin movimientos registrados',
                    message:
                        'Prueba con un rango de fechas diferente o realiza cambios en el inventario.',
                  );
                }

                final movements = data['movementData']
                    as Map<String, List<Map<String, dynamic>>>;

                return RefreshIndicator(
                  onRefresh: () async {
                    setState(() {
                      _endDate = DateTime.now();
                    });
                    await _generateReport();
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: movements.length,
                    itemBuilder: (context, index) {
                      final productName = movements.keys.elementAt(index);
                      final productMovements = movements[productName]!;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        clipBehavior: Clip.antiAlias,
                        child: Theme(
                          data: theme.copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            shape: const Border(),
                            collapsedShape: const Border(),
                            leading: const TintedIcon(
                              icon: Icons.inventory_2_outlined,
                              size: 42,
                              iconSize: 20,
                            ),
                            title: Text(
                              productName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                            subtitle: Text(
                              '${productMovements.length} ${productMovements.length == 1 ? 'acción registrada' : 'acciones registradas'}',
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                            childrenPadding:
                                const EdgeInsets.fromLTRB(8, 0, 8, 10),
                            children: productMovements.map((m) {
                              final type = m['eventType'] as String;
                              final diff = (m['details']['diff'] as num?) ?? 0;
                              final bool isPositive =
                                  diff > 0 || type == 'ITEM_CREATED';
                              final bool isNeutral = type == 'ITEM_EDITED';
                              final accent = isNeutral
                                  ? AppColors.info
                                  : isPositive
                                      ? AppColors.forestMid
                                      : AppColors.danger;
                              final icon = isNeutral
                                  ? Icons.edit_outlined
                                  : isPositive
                                      ? Icons.add_rounded
                                      : Icons.remove_rounded;

                              return Container(
                                margin: const EdgeInsets.only(
                                    left: 8, right: 8, bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 9),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.07),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        icon,
                                        size: 17,
                                        color: accent,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _getEventDescription(
                                                type, m['details']),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              height: 1.3,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${m['user']}  ·  ${DateFormat('dd/MM HH:mm').format((m['timestamp'] as dynamic).toDate())}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
