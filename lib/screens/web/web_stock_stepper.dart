import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/screens/web/web_sheet.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/validators.dart';
import 'package:mi_despensa_app/widgets/inventory_item_actions.dart';

/// Stock de un ítem, ajustable en el lugar.
class WebStockStepper extends StatelessWidget {
  final InventoryItem item;
  final InventoryItemActions actions;
  final bool enabled;

  /// Para las filas de planilla.
  final bool dense;

  const WebStockStepper({
    super.key,
    required this.item,
    required this.actions,
    required this.enabled,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) => WebQuantityStepper(
        quantity: item.quantity,
        unit: item.inventoryUnit,
        enabled: enabled,
        dense: dense,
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

  /// Para las filas de planilla.
  final bool dense;

  final ValueChanged<double> onAdjust;
  final ValueChanged<double> onSet;

  const WebQuantityStepper({
    super.key,
    required this.quantity,
    required this.unit,
    required this.enabled,
    this.dense = false,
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

  TextStyle _numberStyle({FontWeight? fontWeight, Color? color}) => widget.dense
      ? webMono(context, fontSize: 11.5, fontWeight: fontWeight, color: color)
      : webTabular(webSans(
          context,
          fontSize: 13,
          fontWeight: fontWeight,
          color: color,
        ));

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
          style: _numberStyle(),
          decoration: InputDecoration(
            suffixText: widget.unit,
            constraints: BoxConstraints(
              maxHeight: widget.dense
                  ? WebSheet.rowHeight - 2
                  : WebColors.controlHeight,
            ),
            // En escritorio el tema le resta 8px al alto del campo.
            contentPadding: EdgeInsets.symmetric(
              horizontal: 8,
              vertical: widget.dense ? 8 : 0,
            ),
          ),
        ),
      );
    }

    final text = '${InventoryItemActions.formatQuantity(widget.quantity)} '
        '${widget.unit}';
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: _numberStyle(
        fontWeight: FontWeight.w600,
        color: WebPalette.title(context),
      ),
    );
    if (!widget.enabled) return label;

    return Row(
      children: [
        _button(Icons.remove_rounded, 'web_inv_minus_one', -1,
            enabled: widget.quantity > 0),
        Expanded(
          child: Tooltip(
            // En la planilla una unidad larga puede quedar cortada.
            message: [
              if (widget.dense) text,
              context.tr('web_inv_exact_quantity'),
            ].join(' · '),
            waitDuration: const Duration(milliseconds: 600),
            child: InkWell(
              onTap: _startEditing,
              borderRadius: BorderRadius.circular(WebColors.radiusXs),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: widget.dense ? 2 : 6),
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
      {bool enabled = true}) {
    final size = widget.dense ? const Size(22, 20) : const Size(28, 28);
    return IconButton(
      icon: Icon(icon, size: widget.dense ? 13 : 16),
      tooltip: context.tr(tooltip),
      style: IconButton.styleFrom(
        fixedSize: size,
        minimumSize: size,
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: enabled ? () => widget.onAdjust(delta) : null,
    );
  }
}
