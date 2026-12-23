import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Stock de un ítem, ajustable en el lugar.
class WebStockStepper extends StatelessWidget {
  final InventoryItem item;
  final InventoryItemActions actions;
  final bool enabled;

  const WebStockStepper({
    super.key,
    required this.item,
    required this.actions,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) => WebQuantityStepper(
        quantity: item.quantity,
        unit: item.inventoryUnit,
        enabled: enabled,
        onAdjust: (delta) => actions.adjustQuantity(context, delta),
        onSet: (quantity) => actions.setQuantity(context, quantity),
      );
}

/// Cantidad con botones de más y menos. Tocar el número permite escribir el
/// valor exacto: Enter confirma, salir del campo cancela.
class WebQuantityStepper extends StatefulWidget {
  final double quantity;
  final String unit;
  final bool enabled;
  final ValueChanged<double> onAdjust;
  final ValueChanged<double> onSet;

  const WebQuantityStepper({
    super.key,
    required this.quantity,
    required this.unit,
    required this.enabled,
    required this.onAdjust,
    required this.onSet,
  });

  @override
  State<WebQuantityStepper> createState() => _WebQuantityStepperState();
}

class _WebQuantityStepperState extends State<WebQuantityStepper> {
  final _controller = TextEditingController();
  bool _editing = false;
  String _initialText = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _startEditing() {
    // El valor completo: el texto en pantalla está redondeado a dos decimales.
    final text = widget.quantity.toString().replaceFirst(RegExp(r'\.0$'), '');
    _initialText = text;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editing = true);
  }

  void _submit(String text) {
    setState(() => _editing = false);
    // Sin cambios no se guarda: el stock pudo moverse mientras tanto.
    if (text == _initialText) return;
    final quantity = FormValidators.parseLocalizedDouble(text);
    if (quantity == null || quantity < 0) return;
    widget.onSet(quantity);
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return Focus(
        onFocusChange: (focused) {
          if (!focused && _editing) setState(() => _editing = false);
        },
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: _submit,
          style: webTabular(webSans(context, fontSize: 13)),
          decoration: InputDecoration(
            suffixText: widget.unit,
            constraints:
                const BoxConstraints(maxHeight: WebColors.controlHeight),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        ),
      );
    }

    final label = Text(
      '${InventoryItemActions.formatQuantity(widget.quantity)} '
      '${widget.unit}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: webTabular(webSans(
        context,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: WebPalette.title(context),
      )),
    );
    if (!widget.enabled) return label;

    return Row(
      children: [
        _button(Icons.remove_rounded, 'web_inv_minus_one', -1,
            enabled: widget.quantity > 0),
        Expanded(
          child: Tooltip(
            message: context.tr('web_inv_exact_quantity'),
            waitDuration: const Duration(milliseconds: 600),
            child: InkWell(
              onTap: _startEditing,
              borderRadius: BorderRadius.circular(WebColors.radiusXs),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: label,
              ),
            ),
          ),
        ),
        _button(Icons.add_rounded, 'web_inv_plus_one', 1),
      ],
    );
  }

  Widget _button(IconData icon, String tooltip, double delta,
          {bool enabled = true}) =>
      IconButton(
        icon: Icon(icon, size: 16),
        tooltip: context.tr(tooltip),
        style: IconButton.styleFrom(
          fixedSize: const Size(28, 28),
          minimumSize: const Size(28, 28),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: enabled ? () => widget.onAdjust(delta) : null,
      );
}
