import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/ui_kit.dart';

class RestaurantSettingsScreen extends StatefulWidget {
  const RestaurantSettingsScreen({super.key});

  @override
  State<RestaurantSettingsScreen> createState() =>
      _RestaurantSettingsScreenState();
}

class _RestaurantSettingsScreenState extends State<RestaurantSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final res = Provider.of<AppConfigProvider>(context, listen: false)
        .selectedRestaurant;
    if (res != null) {
      _nameController.text = res.name;
      _addressController.text = res.address;
      _phoneController.text = res.phoneNumber ?? '';
      _notesController.text = res.managerNotes ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final appConfig = Provider.of<AppConfigProvider>(context, listen: false);
    final res = appConfig.selectedRestaurant;
    if (res == null) return;

    setState(() => _isSaving = true);
    try {
      final updated = res.copyWith(
        name: _nameController.text.trim(),
        address: _addressController.text.trim(),
        phoneNumber: _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        managerNotes: _notesController.text.trim().isNotEmpty
            ? _notesController.text.trim()
            : null,
      );
      await appConfig.updateRestaurantDetails(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Datos del establecimiento guardados.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appConfig = Provider.of<AppConfigProvider>(context);
    final restaurant = appConfig.selectedRestaurant;

    if (restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Establecimiento')),
        body: const EmptyState(
          icon: Icons.storefront_outlined,
          title: 'Sin establecimiento seleccionado',
        ),
      );
    }

    final canEdit = appConfig.canManageStaff(restaurant.id);

    return Scaffold(
      appBar: AppBar(title: const Text('Datos del establecimiento')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            const SectionHeader(
              title: 'Información general',
              subtitle: 'Visible para los miembros de este establecimiento.',
            ),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    TextFormField(
                      controller: _nameController,
                      enabled: canEdit,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del establecimiento *',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      validator: (v) => FormValidators.validateRequired(v,
                          fieldName: 'El nombre'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _addressController,
                      enabled: canEdit,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Dirección *',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      validator: (v) => FormValidators.validateRequired(v,
                          fieldName: 'La dirección'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneController,
                      enabled: canEdit,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Teléfono de contacto',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        return FormValidators.validatePhoneNumber(v.trim());
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _notesController,
                      enabled: canEdit,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Notas del encargado',
                        prefixIcon: Icon(Icons.notes_outlined),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            ElevatedButton.icon(
              onPressed: (!canEdit || _isSaving) ? null : _save,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined, size: 20),
              label: const Text('Guardar cambios'),
            ),
          ],
        ),
      ),
    );
  }
}
