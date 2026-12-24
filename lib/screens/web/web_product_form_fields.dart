import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/catalog_rules.dart';

/// Alto de los controles de la ventana que no son campos de texto.
const double _controlHeight = 38;

InputDecoration _decoration(BuildContext context, String label,
        {Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      errorMaxLines: 2,
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        borderSide: BorderSide(
            color: WebPalette.border(context).withValues(alpha: 0.5)),
      ),
      suffixIcon: suffix,
      suffixIconConstraints: const BoxConstraints(minHeight: 30),
    );

/// Una columna con título y sus campos.
class FormColumn extends StatelessWidget {
  static const double gap = 12;

  final String title;
  final List<Widget> children;

  const FormColumn({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: webSans(context,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: WebPalette.primaryInk(context)),
          ),
          for (final child in children)
            Padding(padding: const EdgeInsets.only(top: gap), child: child),
        ],
      );
}

/// Campos del mismo ancho, uno al lado del otro.
class FieldRow extends StatelessWidget {
  final List<Widget> children;
  final double gap;

  const FieldRow({super.key, required this.children, this.gap = 8});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) SizedBox(width: gap),
            Expanded(child: child),
          ],
        ],
      );
}

/// Botón chico para dentro o al lado de un campo.
class FieldIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const FieldIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(icon, size: 18),
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
}

class WebProductText extends StatelessWidget {
  final String id;
  final String label;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final bool isNumber;
  final int maxLines;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmitted;

  const WebProductText({
    super.key,
    required this.id,
    required this.label,
    required this.controller,
    this.focusNode,
    this.enabled = true,
    this.isNumber = false,
    this.maxLines = 1,
    this.suffix,
    this.validator,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
        key: ValueKey('field_$id'),
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        maxLines: maxLines,
        keyboardType: isNumber
            ? const TextInputType.numberWithOptions(decimal: true)
            : null,
        style: webSans(context, fontSize: 12.5),
        decoration: _decoration(context, label, suffix: suffix),
        validator: validator,
        onFieldSubmitted: onSubmitted,
      );
}

/// Desplegable. Un [value] que ya no está entre las opciones queda vacío.
class WebProductSelect<T> extends StatelessWidget {
  final String id;
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  final String? Function(T?)? validator;

  /// Botones a la derecha del campo.
  final Widget? trailing;

  const WebProductSelect({
    super.key,
    required this.id,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.validator,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    final field = DropdownButtonFormField<T>(
      key: ValueKey('field_$id'),
      value: options.containsKey(value) ? value : null,
      isExpanded: true,
      isDense: true,
      iconSize: 18,
      style: webSans(context, fontSize: 12.5),
      decoration: _decoration(context, label),
      items: [
        for (final option in options.entries)
          DropdownMenuItem<T>(
            value: option.key,
            child: Text(option.value,
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
      validator: validator,
    );
    if (trailing == null) return field;
    return Row(children: [
      Expanded(child: field),
      const SizedBox(width: 4),
      trailing,
    ]);
  }
}

class WebProductDate extends StatelessWidget {
  final String label;
  final String text;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  const WebProductDate({
    super.key,
    required this.label,
    required this.text,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        key: const ValueKey('field_expiry'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        child: InputDecorator(
          decoration: _decoration(
            context,
            label,
            suffix: onClear == null
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.calendar_today_outlined, size: 16),
                  )
                : FieldIconButton(
                    icon: Icons.close_rounded,
                    tooltip: context.tr('clear_expiry_tooltip'),
                    onPressed: onClear,
                  ),
          ),
          child: Text(text, style: webSans(context, fontSize: 12.5)),
        ),
      );
}

class WebProductCheck extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const WebProductCheck({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return SizedBox(
      height: _controlHeight,
      child: MergeSemantics(
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged(!value),
          borderRadius: BorderRadius.circular(WebColors.radiusSm),
          child: Row(children: [
            SizedBox.square(
              dimension: 28,
              child: Checkbox(
                value: value,
                onChanged:
                    onChanged == null ? null : (on) => onChanged(on ?? false),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(context, fontSize: 12.5, height: 1.2)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Miniatura y botón para subir la imagen.
class WebProductImage extends StatelessWidget {
  final Uint8List? bytes;
  final String? url;
  final VoidCallback? onPick;

  const WebProductImage({
    super.key,
    required this.bytes,
    required this.url,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final bytes = this.bytes;
    final url = this.url ?? '';
    final placeholder =
        Icon(Icons.image_outlined, size: 18, color: WebPalette.muted(context));
    return SizedBox(
      height: _controlHeight,
      child: Row(children: [
        Container(
          width: _controlHeight,
          height: _controlHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: WebPalette.surface2(context),
            borderRadius: BorderRadius.circular(WebColors.radiusSm),
            border: Border.all(color: WebPalette.border(context)),
          ),
          child: bytes != null
              ? Image.memory(bytes, fit: BoxFit.cover)
              : url.isNotEmpty
                  ? Image.network(url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => placeholder)
                  : placeholder,
        ),
        const SizedBox(width: 8),
        WebButton(
          icon: Icons.upload_rounded,
          label: context.tr('upload_image_btn'),
          enabled: onPick != null,
          onPressed: onPick,
        ),
      ]),
    );
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.tr('cancel')),
          ),
          ElevatedButton(
            style: danger
                ? ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(dialogContext).colorScheme.error,
                    foregroundColor:
                        Theme.of(dialogContext).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> confirmDiscardChanges(BuildContext context) => _confirm(
      context,
      title: context.trRead('web_set_unsaved_title'),
      message: context.trRead('web_set_unsaved_msg'),
      action: context.trRead('web_count_discard'),
    );

Future<bool> confirmDeleteProduct(BuildContext context, String name) =>
    _confirm(
      context,
      title: context.trRead('delete_product_title'),
      message: context.trRead('delete_product_msg', {'name': name}),
      action: context.trRead('delete'),
      danger: true,
    );

/// Pide un nombre sin repetir, lo crea y devuelve su id.
class WebCreateNameDialog extends StatefulWidget {
  final String titleKey;
  final String duplicateKey;
  final List<String> taken;
  final Future<String> Function(String name) onCreate;

  const WebCreateNameDialog({
    super.key,
    required this.titleKey,
    required this.duplicateKey,
    required this.taken,
    required this.onCreate,
  });

  @override
  State<WebCreateNameDialog> createState() => _WebCreateNameDialogState();
}

class _WebCreateNameDialogState extends State<WebCreateNameDialog> {
  final _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy) return;
    final name = _controller.text.trim();
    final error = catalogNameError(name, widget.taken,
        duplicateKey: widget.duplicateKey, lang: context.langCodeRead);
    setState(() {
      _error = error;
      _busy = error == null;
    });
    if (error != null) return;
    try {
      final id = await widget.onCreate(name);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = context.trRead('save_error', {'error': e});
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr(widget.titleKey)),
        content: SizedBox(
          width: 320,
          child: TextField(
            key: const ValueKey('field_new_name'),
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: context.tr('name'),
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _create(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: _busy ? null : _create,
            child: Text(context.tr('create')),
          ),
        ],
      );
}
