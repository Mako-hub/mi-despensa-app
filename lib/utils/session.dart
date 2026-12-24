import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';

/// Cierra la sesión y borra de la memoria los datos de la cuenta, para que no
/// los vea quien entre después en la misma computadora.
Future<void> closeSession(BuildContext context) async {
  // Al salir la pantalla desaparece: todo se toma antes de esperar.
  final config = context.read<AppConfigProvider>();
  final inventory = context.read<InventoryManagementProvider>();
  final catalog = context.read<ProductCatalogProvider>();
  final reporting = context.read<ReportingProvider>();
  final navigator = Navigator.of(context);

  await config.logout();
  // Si no se pudo salir, la cuenta sigue abierta y sus datos también.
  if (config.currentUser != null) return;
  // Se borra recién ahora: antes, la consola volvería a cargar el local.
  inventory.clear();
  catalog.clear();
  reporting.clearReports();
  if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
}
