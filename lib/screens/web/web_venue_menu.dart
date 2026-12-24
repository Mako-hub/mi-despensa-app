import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/widgets/venue_dialogs.dart';
import 'package:provider/provider.dart';

/// Local activo en la barra superior. Al tocarlo se cambia a otro, se crea uno
/// o se entra con un código.
class WebVenueMenu extends StatefulWidget {
  final bool compact;

  /// Pregunta si hay cambios sin guardar; false = quedarse en este local.
  final Future<bool> Function() canLeave;

  const WebVenueMenu({
    super.key,
    this.compact = false,
    required this.canLeave,
  });

  @override
  State<WebVenueMenu> createState() => _WebVenueMenuState();
}

class _WebVenueMenuState extends State<WebVenueMenu> {
  static const double _menuMaxHeight = 420;
  static const double _nameMaxWidth = 280;

  final _menu = MenuController();

  /// null = todavía no se cargaron.
  List<Restaurant>? _venues;
  Object? _error;
  bool _switching = false;

  Future<void> _load() async {
    final uid = context.read<AppConfigProvider>().currentUser?.uid;
    if (uid == null) return;
    try {
      final venues =
          await context.read<FirestoreService>().getRestaurantsByUser(uid);
      if (!mounted) return;
      setState(() {
        _venues = [
          ...venues
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _toggle() {
    if (_menu.isOpen) return _menu.close();
    _menu.open();
    _load();
  }

  Future<void> _select(Restaurant venue) async {
    final config = context.read<AppConfigProvider>();
    if (_switching || venue.id == config.selectedRestaurant?.id) return;
    if (!await widget.canLeave() || !mounted) return;
    setState(() => _switching = true);
    try {
      await config.setSelectedRestaurant(venue);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _open(
    void Function(BuildContext context, AppConfigProvider config) dialog,
  ) async {
    if (!await widget.canLeave() || !mounted) return;
    dialog(context, context.read<AppConfigProvider>());
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfigProvider>();
    final selected = config.selectedRestaurant;
    // Un conteo a medio guardar se cortaría al cambiar de local.
    final enabled = !_switching &&
        !context.select<InventoryManagementProvider, bool>(
            (inventory) => inventory.isSavingStockCount);
    final venues = _venues;

    return MenuAnchor(
      controller: _menu,
      style: const MenuStyle(
        maximumSize:
            WidgetStatePropertyAll(Size(double.infinity, _menuMaxHeight)),
      ),
      menuChildren: [
        if (_error != null)
          MenuItemButton(
            closeOnActivate: false,
            leadingIcon: const Icon(Icons.refresh_rounded, size: 17),
            onPressed: _load,
            child: Text(context.tr('retry')),
          )
        else if (venues == null)
          MenuItemButton(child: Text(context.tr('loading'))),
        for (final venue in venues ?? const <Restaurant>[])
          MenuItemButton(
            leadingIcon: Icon(
              venue.id == selected?.id
                  ? Icons.check_rounded
                  : Icons.storefront_outlined,
              size: 17,
              color: venue.id == selected?.id
                  ? WebPalette.primaryInk(context)
                  : null,
            ),
            onPressed: () => _select(venue),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _nameMaxWidth),
              child: Text(venue.name, overflow: TextOverflow.ellipsis),
            ),
          ),
        const Divider(height: 8),
        if (config.canCreateRestaurant)
          MenuItemButton(
            leadingIcon: const Icon(Icons.add_business_outlined, size: 17),
            onPressed: () => _open(showCreateVenueDialog),
            child: Text(context.tr('declare_new_restaurant')),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.key_rounded, size: 17),
          onPressed: () => _open(showJoinVenueDialog),
          child: Text(context.tr('join_with_code')),
        ),
      ],
      child: Tooltip(
        message: context.tr('switch_restaurant_tooltip'),
        child: WebFocusable(
          onPressed: enabled ? _toggle : null,
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(WebColors.radiusSm),
            onTap: enabled ? _toggle : null,
            child: _buildLabel(context,
                selected?.name ?? context.tr('no_selected_restaurant')),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(BuildContext context, String name) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: WebPalette.primarySoft(context),
              borderRadius: BorderRadius.circular(WebColors.radiusSm),
            ),
            child: Icon(
              Icons.storefront_rounded,
              size: 16,
              color: WebPalette.primary(context),
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: webSans(
                    context,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.title(context),
                    height: 1.15,
                  ),
                ),
                if (!widget.compact)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WebPulseDot(color: WebPalette.success(context), size: 5),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          context.tr('web_connected'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: webSans(
                            context,
                            fontSize: 10.5,
                            color: WebPalette.muted(context),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.keyboard_arrow_down_rounded,
              size: 17, color: WebPalette.muted(context)),
          const SizedBox(width: 4),
        ],
      );
}
