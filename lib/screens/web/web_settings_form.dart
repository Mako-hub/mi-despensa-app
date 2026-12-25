import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';

/// Valores de un [WebSettingsForm] por campo. Un interruptor prendido vale
/// [formOn] y apagado, vacío.
typedef FormValues = Map<String, String>;

const formOn = 'on';

class WebFormField {
  final String id;
  final String label;
  final String initial;
  final String? hint;
  final int maxLines;
  final bool isSwitch;

  /// Se muestra solo mientras el interruptor con este id esté prendido.
  final String? onlyWith;

  /// Lista para elegir: valor y texto. Null = se escribe.
  final Map<String, String>? options;

  const WebFormField(
    this.id,
    this.label, {
    this.initial = '',
    this.hint,
    this.maxLines = 1,
    this.isSwitch = false,
    this.onlyWith,
    this.options,
  });
}

/// Avisa si el formulario abierto tiene cambios sin guardar.
class WebFormController {
  WebSettingsFormState? _form;

  /// Si se puede dejar el formulario: sin cambios, o descartándolos.
  /// [otherChanges] indica que hay algo más sin guardar fuera de él.
  Future<bool> canLeave(
    BuildContext context, {
    bool otherChanges = false,
  }) async {
    if (!otherChanges && !(_form?.hasChanges ?? false)) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('web_set_unsaved_title')),
        content: Text(dialogContext.tr('web_set_unsaved_msg')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.tr('web_count_discard')),
          ),
        ],
      ),
    );
    return discard ?? false;
  }
}

/// Formulario de Ajustes: valida al guardar, muestra cada error en su campo y
/// sabe si quedaron cambios sin guardar.
class WebSettingsForm extends StatefulWidget {
  final WebFormController controller;
  final List<WebFormField> fields;

  /// Errores por id de campo; vacío si se puede guardar.
  final Map<String, String> Function(FormValues values) validate;

  /// Guarda y devuelve el aviso para mostrar.
  final Future<String> Function(FormValues values) onSave;
  final VoidCallback? onSaved;

  /// Botones a la izquierda de "Guardar".
  final List<Widget> actions;

  /// Dos campos por renglón.
  final bool twoColumns;
  final bool autofocus;

  /// Apagado no deja guardar.
  final bool enabled;

  const WebSettingsForm({
    super.key,
    required this.controller,
    required this.fields,
    required this.validate,
    required this.onSave,
    this.onSaved,
    this.actions = const [],
    this.twoColumns = false,
    this.autofocus = false,
    this.enabled = true,
  });

  @override
  State<WebSettingsForm> createState() => WebSettingsFormState();
}

class WebSettingsFormState extends State<WebSettingsForm> {
  static const double _gap = 12;

  late final Map<String, TextEditingController> _controllers = {
    for (final field in widget.fields)
      field.id: TextEditingController(text: field.initial),
  };
  late FormValues _saved;
  Map<String, String> _errors = const {};
  bool _busy = false;

  FormValues get _values => {
        for (final entry in _controllers.entries)
          entry.key: entry.value.text.trim(),
      };

  bool get hasChanges {
    final values = _values;
    return _saved.entries.any((entry) => values[entry.key] != entry.value);
  }

  @override
  void initState() {
    super.initState();
    _saved = _values;
    widget.controller._form = this;
  }

  @override
  void dispose() {
    if (widget.controller._form == this) widget.controller._form = null;
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !widget.enabled) return;
    final values = _values;
    final errors = widget.validate(values);
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final lang = context.langCodeRead;
    void notify(String message) =>
        messenger.showSnackBar(SnackBar(content: Text(message)));
    setState(() => _busy = true);
    try {
      notify(await widget.onSave(values));
      if (!mounted) return;
      _saved = values;
      widget.onSaved?.call();
    } catch (e) {
      notify(AppStrings.translate(lang, 'save_error', {'error': e}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _isVisible(WebFormField field) =>
      field.onlyWith == null || _controllers[field.onlyWith]?.text == formOn;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = widget.twoColumns
              ? (constraints.maxWidth - _gap) / 2
              : constraints.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (final (index, field) in widget.fields.indexed)
                    if (_isVisible(field))
                      SizedBox(
                        width: width,
                        child: field.isSwitch
                            ? _buildSwitch(field)
                            : field.options != null
                                ? _buildOptions(field)
                                : _buildText(field, first: index == 0),
                      ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  IgnorePointer(
                    ignoring: _busy,
                    child: Row(children: widget.actions),
                  ),
                  const Spacer(),
                  WebPrimaryButton(
                    icon: Icons.check_rounded,
                    label: context.tr('save'),
                    enabled: !_busy && widget.enabled,
                    onPressed: _save,
                  ),
                ],
              ),
            ],
          );
        },
      );

  Widget _buildText(WebFormField field, {required bool first}) => TextField(
        key: ValueKey('field_${field.id}'),
        controller: _controllers[field.id],
        autofocus: widget.autofocus && first,
        maxLines: field.maxLines,
        style: webSans(context, fontSize: 12.5),
        decoration: InputDecoration(
          labelText: field.label,
          hintText: field.hint,
          errorText: _errors[field.id],
          errorMaxLines: 3,
          alignLabelWithHint: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        ),
        onSubmitted: field.maxLines == 1 ? (_) => _save() : null,
      );

  Widget _buildOptions(WebFormField field) {
    final controller = _controllers[field.id];
    return DropdownButtonFormField<String>(
      key: ValueKey('field_${field.id}'),
      value: controller?.text,
      isExpanded: true,
      style: webSans(context, fontSize: 12.5, color: WebPalette.ink(context)),
      decoration: InputDecoration(
        labelText: field.label,
        helperText: field.hint,
        helperMaxLines: 2,
        errorText: _errors[field.id],
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      ),
      items: [
        for (final MapEntry(key: value, value: label) in field.options!.entries)
          DropdownMenuItem(value: value, child: Text(label)),
      ],
      onChanged: (value) => setState(() => controller?.text = value ?? ''),
    );
  }

  Widget _buildSwitch(WebFormField field) {
    final controller = _controllers[field.id];
    return SwitchListTile(
      key: ValueKey('field_${field.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(field.label, style: webSans(context, fontSize: 12.5)),
      value: controller?.text == formOn,
      onChanged: (on) => setState(() => controller?.text = on ? formOn : ''),
    );
  }
}
