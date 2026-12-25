import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_operations_board.dart';
import 'package:mi_despensa_app/screens/web/web_operations_cleaning.dart';
import 'package:mi_despensa_app/screens/web/web_operations_cold.dart';
import 'package:mi_despensa_app/screens/web/web_operations_count.dart';
import 'package:mi_despensa_app/screens/web/web_operations_equipment.dart';
import 'package:mi_despensa_app/screens/web/web_operations_transfers.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_table_page.dart';

/// Operaciones de la consola web: 86, conteo, frío, limpieza, equipos y envíos
/// entre locales, cada uno en su tabla. Pensado solo para escritorio.
class WebOperationsScreen extends StatefulWidget {
  final String restaurantId;
  final DateTime Function() now;

  const WebOperationsScreen({
    super.key,
    required this.restaurantId,
    this.now = DateTime.now,
  });

  @override
  State<WebOperationsScreen> createState() => _WebOperationsScreenState();
}

enum _Tab {
  board('tab_86'),
  count('tab_count'),
  cold('tab_haccp'),
  cleaning('tab_cleaning'),
  equipment('tab_equipment'),
  transfers('tab_transfers');

  final String label;

  const _Tab(this.label);
}

class _WebOperationsScreenState extends State<WebOperationsScreen> {
  _Tab _tab = _Tab.board;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final inventory = context.read<InventoryManagementProvider>();
      unawaited(inventory.loadLocationsForRestaurant(widget.restaurantId));
      unawaited(inventory.loadCleaningTasks(widget.restaurantId));
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.restaurantId;
    final incoming = context.select<InventoryManagementProvider, int>(
        (inventory) => inventory.incomingTransfers.length);
    final requests = context.watch<AppConfigProvider>().canManageRestaurant(id)
        ? context.select<InventoryManagementProvider, int>(
            (inventory) => inventory.incomingRequests.length)
        : 0;
    final pending = incoming + requests;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebSheetHeader(
            title: context.tr('operations'),
          ),
          WebTabBar<_Tab>(
            tabs: {
              for (final tab in _Tab.values)
                tab: tab == _Tab.transfers && pending > 0
                    ? '${context.tr(tab.label)} ($pending)'
                    : context.tr(tab.label),
            },
            selected: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          Expanded(
            child: switch (_tab) {
              _Tab.board => WebOperationsBoard(restaurantId: id),
              _Tab.count => WebOperationsCount(restaurantId: id),
              _Tab.cold => WebOperationsCold(restaurantId: id, now: widget.now),
              _Tab.cleaning =>
                WebOperationsCleaning(restaurantId: id, now: widget.now),
              _Tab.equipment => WebOperationsEquipment(restaurantId: id),
              _Tab.transfers => WebOperationsTransfers(restaurantId: id),
            },
          ),
        ],
      ),
    );
  }
}
