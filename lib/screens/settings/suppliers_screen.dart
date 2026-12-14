import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final resId = Provider.of<AppConfigProvider>(context, listen: false)
        .selectedRestaurant
        ?.id;
    if (resId != null) {
      await Provider.of<InventoryManagementProvider>(context, listen: false)
          .loadSuppliers(resId);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _openSupplierDialog(String restaurantId,
      {Supplier? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final catCtrl = TextEditingController(text: existing?.category ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Nuevo proveedor' : 'Editar proveedor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: catCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Rubro (ej. Verdulería, Carnes, Limpieza)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono / WhatsApp'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo electrónico'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration:
                    const InputDecoration(labelText: 'Días de entrega / Notas'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      final inv =
          Provider.of<InventoryManagementProvider>(context, listen: false);
      await inv.saveSupplier(Supplier(
        id: existing?.id ?? const Uuid().v4(),
        name: nameCtrl.text.trim(),
        phone: phoneCtrl.text.trim().isNotEmpty ? phoneCtrl.text.trim() : null,
        email: emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null,
        category: catCtrl.text.trim().isNotEmpty ? catCtrl.text.trim() : null,
        notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
        restaurantId: restaurantId,
      ));
    }

    nameCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    catCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    if (restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Proveedores')),
        body: const EmptyState(
          icon: Icons.local_shipping_outlined,
          title: 'Selecciona un establecimiento',
        ),
      );
    }

    final canManage = appConfig.canManageRestaurant(restaurant.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Proveedores'),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Nuevo proveedor',
              onPressed: () => _openSupplierDialog(restaurant.id),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Consumer<InventoryManagementProvider>(
              builder: (context, inv, _) {
                final suppliers = inv.suppliers;
                if (suppliers.isEmpty) {
                  return EmptyState(
                    icon: Icons.local_shipping_outlined,
                    title: 'Sin proveedores cargados',
                    message:
                        'Agrega tus proveedores para agrupar la lista de compras y enviar pedidos por WhatsApp o PDF.',
                    action: canManage
                        ? ElevatedButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Agregar proveedor'),
                            onPressed: () =>
                                _openSupplierDialog(restaurant.id),
                          )
                        : null,
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  itemCount: suppliers.length,
                  itemBuilder: (context, index) {
                    final s = suppliers[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const TintedIcon(
                            icon: Icons.local_shipping_outlined),
                        title: Text(
                          s.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          [
                            if (s.category != null) s.category!,
                            if (s.phone != null) s.phone!,
                            if (s.notes != null) s.notes!,
                          ].join(' · '),
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        onTap: canManage
                            ? () => _openSupplierDialog(restaurant.id,
                                existing: s)
                            : null,
                        trailing: canManage
                            ? IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: AppColors.danger, size: 20),
                                onPressed: () =>
                                    inv.deleteSupplier(s.id, restaurant.id),
                              )
                            : null,
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
