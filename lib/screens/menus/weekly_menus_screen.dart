import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/models/menu_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/menu_provider.dart';
import 'package:mi_despensa_app/screens/menus/recipe_dialogs.dart';
import 'package:mi_despensa_app/screens/menus/service_card.dart';
import 'package:mi_despensa_app/screens/menus/service_dialog.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/services/menu_service.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/utils/menu_calculator.dart';

const _dayKeys = [
  'day_mon',
  'day_tue',
  'day_wed',
  'day_thu',
  'day_fri',
  'day_sat',
  'day_sun',
];

/// Plan semanal del local seleccionado, guardado y sincronizado en vivo.
class WeeklyMenusScreen extends StatelessWidget {
  /// Reloj inyectable para tests.
  final DateTime Function() now;

  const WeeklyMenusScreen({super.key, this.now = DateTime.now});

  @override
  Widget build(BuildContext context) {
    final restaurantId = context.select<AppConfigProvider, String?>(
        (config) => config.selectedRestaurant?.id);
    if (restaurantId == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(restaurantId),
      create: (context) =>
          MenuProvider(context.read<MenuService>(), restaurantId, now: now),
      child: const _WeeklyMenusView(),
    );
  }
}

class _WeeklyMenusView extends StatefulWidget {
  const _WeeklyMenusView();

  @override
  State<_WeeklyMenusView> createState() => _WeeklyMenusViewState();
}

class _WeeklyMenusViewState extends State<_WeeklyMenusView> {
  static const _coverOptions = [20, 40, 60, 80, 100, 150];

  int _covers = 40;
  bool _busy = false;

  Future<void> _run(Future<String> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      message = await action();
    } catch (e) {
      if (!mounted) return;
      message = context.trRead('error_with_detail', {'error': e});
    }
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _suggest(MenuProvider menu, List<InventoryItem> items) =>
      _run(() async {
        final count = await menu.suggestWeek(items, _covers);
        if (!mounted) return '';
        return context.trPluralRead('menus_suggested', count);
      });

  Future<void> _sendMissing(
          MenuProvider menu, List<IngredientShortage> shortages) =>
      _run(() async {
        final count = await context
            .read<InventoryManagementProvider>()
            .addShortagesToShoppingList(menu.restaurantId, shortages);
        if (!mounted) return '';
        final unlinked = [
          for (final s in shortages)
            if (s.item == null) s.name,
        ];
        return [
          context.trPluralRead('menus_missing_sent', count),
          if (unlinked.isNotEmpty)
            context
                .trRead('menus_unlinked_items', {'items': unlinked.join(', ')}),
        ].join(' ');
      });

  void _openRecipes(MenuProvider menu, List<InventoryItem> items) =>
      showDialog<void>(
        context: context,
        builder: (_) => RecipesDialog(menu: menu, items: items),
      );

  void _openService(MenuProvider menu, MenuSlot slot) => showDialog<void>(
        context: context,
        builder: (_) => ServiceDialog(
          menu: menu,
          slot: slot,
          defaultCovers: _covers,
          title: '${context.trRead(_dayKeys[slot.day])} · '
              '${context.trRead('menus_${slot.meal.name}')}',
        ),
      );

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    final items = context.watch<InventoryManagementProvider>().inventoryItems;
    final config = context.watch<AppConfigProvider>();
    final canManage = config.canManageRestaurant(menu.restaurantId);
    final canBuy = config.canAdjustStock(menu.restaurantId);
    final plan = menu.planFor(items);
    final hasRecipes = menu.recipes.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebPageHeader(
            title: context.tr('menus_title'),
            subtitle: context.tr('menus_subtitle'),
            actions: [
              if (canManage && hasRecipes) _buildCoversSelector(context),
              if (canManage)
                WebButton(
                  label: context.tr('menus_recipes'),
                  icon: Icons.menu_book_rounded,
                  onPressed: () => _openRecipes(menu, items),
                ),
              if (canManage && hasRecipes)
                WebButton(
                  label: context.tr('menus_generate'),
                  icon: Icons.event_repeat_rounded,
                  enabled: !_busy && !menu.isLoading,
                  onPressed: () => _suggest(menu, items),
                ),
              if (canBuy && plan.shortages.isNotEmpty)
                WebPrimaryButton(
                  label: context.tr('menus_send_missing'),
                  icon: Icons.add_shopping_cart_rounded,
                  enabled: !_busy,
                  onPressed: () => _sendMissing(menu, plan.shortages),
                ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: WebColors.pagePadding,
              child: _buildBody(context, menu, items, plan, canManage),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, MenuProvider menu,
      List<InventoryItem> items, WeekPlan plan, bool canManage) {
    if (menu.error != null) {
      return Center(
        child: Text(
          context.tr('error_with_detail', {'error': menu.error}),
          style: TextStyle(color: WebPalette.danger(context)),
        ),
      );
    }
    if (!menu.isLoading && menu.recipes.isEmpty && menu.entries.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: WebEmptyPanel(
            icon: Icons.restaurant_menu_rounded,
            title: context.tr('menus_empty_title'),
            message: context
                .tr(canManage ? 'menus_empty_msg' : 'menus_empty_readonly'),
            minHeight: 200,
            action: canManage
                ? WebPrimaryButton(
                    label: context.tr('menus_new_recipe'),
                    icon: Icons.add_rounded,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) =>
                          RecipeEditorDialog(menu: menu, items: items),
                    ),
                  )
                : null,
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _buildWeekBar(context, menu),
        const SizedBox(height: WebColors.gap),
        if (menu.isLoading)
          const WebSkeleton(height: 220, radius: WebColors.radius)
        else
          for (var day = 0; day < MenuSlot.daysPerWeek; day++) ...[
            _buildDay(context, menu, plan, day, canManage),
            const SizedBox(height: WebColors.gap),
          ],
      ],
    );
  }

  Widget _buildCoversSelector(BuildContext context) {
    return Container(
      height: WebColors.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: WebPalette.surface(context),
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        border: Border.all(color: WebPalette.border(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${context.tr('menus_covers')}: ',
            style: webSans(context,
                fontSize: 11.5, color: WebPalette.muted(context)),
          ),
          DropdownButton<int>(
            value: _covers,
            isDense: true,
            underline: const SizedBox(),
            dropdownColor: WebPalette.surface(context),
            style: webSans(context,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: WebPalette.title(context)),
            items: [
              for (final n in _coverOptions)
                DropdownMenuItem(value: n, child: Text('$n')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _covers = v);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWeekBar(BuildContext context, MenuProvider menu) {
    final format = DateFormat.MMMd(context.langCode);
    final end = MenuWeek.addDays(menu.weekStart, MenuSlot.daysPerWeek - 1);
    Widget legend(Color color, String key) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(context.tr(key), style: webSans(context, fontSize: 11)),
          ],
        );

    return WebCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              WebIconButton(
                icon: Icons.chevron_left_rounded,
                tooltip: context.tr('menus_prev_week'),
                onPressed: () => menu.moveWeek(-1),
              ),
              const SizedBox(width: 8),
              Text(
                '${format.format(menu.weekStart)} – ${format.format(end)}',
                style: webSans(context,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.title(context)),
              ),
              const SizedBox(width: 8),
              WebIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: context.tr('menus_next_week'),
                onPressed: () => menu.moveWeek(1),
              ),
            ],
          ),
          if (!menu.isCurrentWeek)
            WebButton(
              label: context.tr('menus_this_week'),
              onPressed: menu.showCurrentWeek,
            ),
          Text(
            context.tr('menus_summary_bar', {
              'count': menu.entries.length,
              'total': MenuSlot.week.length,
            }),
            style: webSans(context,
                fontSize: 11, color: WebPalette.muted(context)),
          ),
          legend(WebPalette.success(context), 'menus_legend_ok'),
          legend(WebPalette.warning(context), 'menus_legend_expiring'),
          legend(WebPalette.danger(context), 'menus_legend_missing'),
        ],
      ),
    );
  }

  Widget _buildDay(BuildContext context, MenuProvider menu, WeekPlan plan,
      int day, bool canManage) {
    final date = MenuWeek.addDays(menu.weekStart, day);
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(_dayKeys[day]).toUpperCase(),
          style: webSans(context,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: WebPalette.primary(context),
              letterSpacing: 0.5),
        ),
        const SizedBox(height: 2),
        Text(
          DateFormat.MMMd(context.langCode).format(date),
          style: webSans(context,
              fontSize: 10.5, color: WebPalette.muted(context)),
        ),
      ],
    );
    final cards = [
      for (final meal in Meal.values)
        _buildCard(menu, plan, MenuSlot(day, meal), canManage),
    ];

    return WebCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                label,
                for (final card in cards) ...[const SizedBox(height: 8), card],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 112, child: label),
              for (final card in cards) ...[
                const SizedBox(width: WebColors.gap),
                Expanded(child: card),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildCard(
      MenuProvider menu, WeekPlan plan, MenuSlot slot, bool canManage) {
    final service = plan.services[slot];
    // Un servicio vacío necesita alguna receta para poder asignarse.
    final editable = canManage &&
        !menu.isPast(slot) &&
        (service != null || menu.recipes.isNotEmpty);
    return ServiceCard(
      key: ValueKey(slot.key),
      meal: slot.meal,
      service: service,
      onTap: editable ? () => _openService(menu, slot) : null,
    );
  }
}
