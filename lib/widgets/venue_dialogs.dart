import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';

/// Crear la empresa propia. Quien la crea es su primer ADMIN.
void showCreateCompanyDialog(
    BuildContext context, AppConfigProvider appConfig) {
  final venues = appConfig.venuesWithoutCompany;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateDialog(
      title: 'company_create',
      hint: venues.isEmpty ? 'company_create_hint' : 'company_adopt_hint',
      hintArgs: {'venues': venues.map((venue) => venue.name).join(', ')},
      fields: const ['company_name_label'],
      missing: 'company_name_missing',
      onCreate: (values, _) => appConfig.createCompany(values.single),
    ),
  );
}

/// Crear un local de la empresa, que queda seleccionado.
void showCreateVenueDialog(BuildContext context, AppConfigProvider appConfig) {
  final companies = appConfig.companies;
  if (companies.isEmpty) return;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateDialog(
      title: 'declare_restaurant_title',
      fields: const ['name_required_label', 'address_required_label'],
      missing: 'complete_name_address',
      companies: companies,
      company: appConfig.companyById(appConfig.selectedRestaurant?.companyId) ??
          companies.first,
      onCreate: (values, company) => appConfig.createVenue(company!.id,
          name: values[0], address: values[1]),
    ),
  );
}

/// Datos obligatorios y un botón para crear. Si falla, no se pierde lo escrito.
class _CreateDialog extends StatefulWidget {
  static const int maxLength = 120;

  final String title;
  final String? hint;
  final Map<String, Object?> hintArgs;
  final List<String> fields;

  /// Aviso si queda algún campo vacío.
  final String missing;
  final List<Company> companies;
  final Company? company;
  final Future<void> Function(List<String> values, Company? company) onCreate;

  const _CreateDialog({
    required this.title,
    this.hint,
    this.hintArgs = const {},
    required this.fields,
    required this.missing,
    this.companies = const [],
    this.company,
    required this.onCreate,
  });

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  late final _controllers = [
    for (final _ in widget.fields) TextEditingController(),
  ];
  late Company? _company = widget.company;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    final values = [for (final c in _controllers) c.text.trim()];
    if (values.any((value) => value.isEmpty)) {
      setState(() => _error = context.trRead(widget.missing));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onCreate(values, _company);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = context.trRead('create_error', {'error': e});
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr(widget.title)),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.hint case final hint?) ...[
                  Text(context.tr(hint, widget.hintArgs)),
                  const SizedBox(height: 14),
                ],
                if (widget.companies.length > 1) ...[
                  DropdownButtonFormField<Company>(
                    value: _company,
                    isExpanded: true,
                    decoration:
                        InputDecoration(labelText: context.tr('company_label')),
                    items: [
                      for (final company in widget.companies)
                        DropdownMenuItem(
                          value: company,
                          child: Text(company.name,
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (company) => setState(() => _company = company),
                  ),
                  const SizedBox(height: 12),
                ],
                for (final (index, field) in widget.fields.indexed) ...[
                  if (index > 0) const SizedBox(height: 12),
                  TextField(
                    controller: _controllers[index],
                    enabled: !_busy,
                    autofocus: index == 0,
                    maxLength: _CreateDialog.maxLength,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                        labelText: context.tr(field), counterText: ''),
                  ),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: _busy ? null : _create,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(context.tr('create')),
          ),
        ],
      );
}
