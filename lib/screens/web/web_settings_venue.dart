import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/screens/web/web_settings_form.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/currency.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:provider/provider.dart';

/// Datos del local y, aparte, su eliminación.
class WebSettingsVenue extends StatefulWidget {
  static const double maxWidth = 760;

  final WebFormController form;

  const WebSettingsVenue({super.key, required this.form});

  @override
  State<WebSettingsVenue> createState() => _WebSettingsVenueState();
}

class _WebSettingsVenueState extends State<WebSettingsVenue> {
  bool _deleting = false;

  Future<void> _delete() async {
    final config = context.read<AppConfigProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('delete_venue_title')),
        content: Text(dialogContext.tr('delete_venue_msg')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: WebPalette.danger(dialogContext),
              foregroundColor: WebPalette.surface(dialogContext),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.tr('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    String message;
    try {
      await config.deleteSelectedRestaurant();
      message = AppStrings.translate(lang, 'venue_deleted_msg');
    } catch (e) {
      message = AppStrings.translate(lang, 'error_with_detail', {'error': e});
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _deleting = false);
  }

  Map<String, String> _validate(FormValues values) {
    final lang = context.langCodeRead;
    String? required(String id, String field) =>
        FormValidators.validateRequired(
          values[id],
          fieldName: AppStrings.translate(lang, field),
          lang: lang,
        );
    final phone = values['phone'] ?? '';
    final errors = {
      'name': required('name', 'venue_name_field'),
      'address': required('address', 'venue_address_field'),
      'phone': phone.isEmpty
          ? null
          : FormValidators.validatePhoneNumber(phone, lang: lang),
    };
    return {
      for (final MapEntry(:key, :value) in errors.entries)
        if (value != null) key: value,
    };
  }

  Future<String> _save(FormValues values) async {
    final config = context.read<AppConfigProvider>();
    final lang = context.langCodeRead;
    final restaurant = config.selectedRestaurant;
    if (restaurant == null) {
      throw StateError(AppStrings.translate(lang, 'no_venue_selected_title'));
    }
    String? optional(String id) => switch (values[id]) {
          final value? when value.isNotEmpty => value,
          _ => null,
        };
    await config.updateRestaurantDetails(restaurant.copyWith(
      name: values['name'],
      address: values['address'],
      phoneNumber: () => optional('phone'),
      managerNotes: () => optional('notes'),
      currency: () => optional('currency'),
    ));
    return AppStrings.translate(lang, 'venue_saved_msg');
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = context.watch<AppConfigProvider>().selectedRestaurant;
    if (restaurant == null) return const SizedBox.shrink();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: WebSettingsVenue.maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WebCard(
                padding: const EdgeInsets.all(16),
                child: Material(
                  type: MaterialType.transparency,
                  child: WebSettingsForm(
                    controller: widget.form,
                    twoColumns: true,
                    fields: [
                      WebFormField(
                        'name',
                        context.tr('venue_name_required'),
                        initial: restaurant.name,
                      ),
                      WebFormField(
                        'address',
                        context.tr('address_required_label'),
                        initial: restaurant.address,
                      ),
                      WebFormField(
                        'phone',
                        context.tr('contact_phone_label'),
                        initial: restaurant.phoneNumber ?? '',
                      ),
                      WebFormField(
                        'currency',
                        context.tr('currency_label'),
                        initial: ActiveCurrency.code ?? '',
                        hint: context.tr('currency_hint'),
                        options: currencyOptions(context.tr('currency_unset')),
                      ),
                      WebFormField(
                        'notes',
                        context.tr('manager_notes_label'),
                        initial: restaurant.managerNotes ?? '',
                        maxLines: 3,
                      ),
                    ],
                    validate: _validate,
                    onSave: _save,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              WebSectionHeader(title: context.tr('danger_zone_section')),
              WebCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('delete_venue_sub'),
                        style: webSans(context,
                            fontSize: 12, color: WebPalette.ink2(context)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    WebButton(
                      icon: Icons.delete_forever_outlined,
                      label: context.tr('delete_venue_title_btn'),
                      enabled: !_deleting,
                      onPressed: _delete,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
