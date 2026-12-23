import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/screens/web/web_ui.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';

enum StockStatus { ok, expiringSoon, missing }

class MenuItemPlan {
  final String dayKey;
  final String mealKey;
  final String dishKey;
  final String? dishItem;
  final List<String> ingredients;
  final StockStatus status;
  final String noteKey;
  final Map<String, Object> noteArgs;

  const MenuItemPlan({
    required this.dayKey,
    required this.mealKey,
    required this.dishKey,
    this.dishItem,
    required this.ingredients,
    required this.status,
    required this.noteKey,
    this.noteArgs = const {},
  });
}

class WeeklyMenusScreen extends StatefulWidget {
  const WeeklyMenusScreen({super.key});

  @override
  State<WeeklyMenusScreen> createState() => _WeeklyMenusScreenState();
}

class _WeeklyMenusScreenState extends State<WeeklyMenusScreen> {
  bool _isGenerating = false;
  List<MenuItemPlan>? _currentPlan;
  int _covers = 40;

  static const _dayKeys = [
    'day_mon',
    'day_tue',
    'day_wed',
    'day_thu',
    'day_fri',
    'day_sat',
    'day_sun',
  ];

  Future<void> _generateMenu(List<InventoryItem> items) async {
    setState(() => _isGenerating = true);
    await Future.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;

    final now = DateTime.now();
    final inStock =
        items.where((i) => i.quantity > 0 && !i.isOutOfService86).toList();
    final expiringSoon = inStock.where((i) {
      if (i.expiryDate == null) return false;
      final diff = i.expiryDate!.toDate().difference(now).inDays;
      return diff >= 0 && diff <= 5;
    }).toList();

    final proteinNames = inStock
        .where((i) {
          final n = i.productName.toLowerCase();
          return n.contains('lomo') ||
              n.contains('carne') ||
              n.contains('pollo') ||
              n.contains('salmón') ||
              n.contains('salmon') ||
              n.contains('pescado') ||
              n.contains('beef') ||
              n.contains('chicken') ||
              n.contains('fish');
        })
        .map((i) => i.productName)
        .toList();

    final sideNames = inStock
        .where((i) {
          final n = i.productName.toLowerCase();
          return n.contains('arroz') ||
              n.contains('rice') ||
              n.contains('papa') ||
              n.contains('harina') ||
              n.contains('verdura') ||
              n.contains('aceite');
        })
        .map((i) => i.productName)
        .toList();

    final rng = Random();
    final plan = <MenuItemPlan>[];

    for (var d = 0; d < _dayKeys.length; d++) {
      final dayKey = _dayKeys[d];

      if (expiringSoon.isNotEmpty && d < 3) {
        final expItem = expiringSoon[d % expiringSoon.length];
        plan.add(MenuItemPlan(
          dayKey: dayKey,
          mealKey: 'menus_lunch',
          dishKey: 'menus_dish_chef',
          dishItem: expItem.productName,
          ingredients: [
            expItem.productName,
            if (sideNames.isNotEmpty) sideNames[d % sideNames.length],
          ],
          status: StockStatus.expiringSoon,
          noteKey: 'menus_note_expiring',
          noteArgs: {'item': expItem.productName},
        ));
      } else if (proteinNames.isNotEmpty) {
        final p = proteinNames[d % proteinNames.length];
        plan.add(MenuItemPlan(
          dayKey: dayKey,
          mealKey: 'menus_lunch',
          dishKey: 'menus_dish_braised',
          dishItem: p,
          ingredients: [
            p,
            if (sideNames.isNotEmpty) sideNames[rng.nextInt(sideNames.length)],
          ],
          status: StockStatus.ok,
          noteKey: 'menus_note_verified',
          noteArgs: {'covers': _covers},
        ));
      } else {
        plan.add(MenuItemPlan(
          dayKey: dayKey,
          mealKey: 'menus_lunch',
          dishKey: 'menus_dish_pasta',
          ingredients: const [],
          status: StockStatus.missing,
          noteKey: 'menus_note_missing_main',
        ));
      }

      if (d % 2 == 0 && proteinNames.length > 1) {
        final p = proteinNames[(d + 1) % proteinNames.length];
        plan.add(MenuItemPlan(
          dayKey: dayKey,
          mealKey: 'menus_dinner',
          dishKey: 'menus_dish_herbs',
          dishItem: p,
          ingredients: [p],
          status: StockStatus.ok,
          noteKey: 'menus_note_verified',
          noteArgs: {'covers': _covers},
        ));
      } else {
        final hasRice = items.any((i) {
          final n = i.productName.toLowerCase();
          return n.contains('arroz') || n.contains('rice');
        });
        plan.add(MenuItemPlan(
          dayKey: dayKey,
          mealKey: 'menus_dinner',
          dishKey: 'menus_dish_risotto',
          ingredients: const [],
          status: hasRice ? StockStatus.ok : StockStatus.missing,
          noteKey: hasRice ? 'menus_note_verified' : 'menus_note_missing_rice',
          noteArgs: hasRice ? {'covers': _covers} : const {},
        ));
      }
    }

    setState(() {
      _currentPlan = plan;
      _isGenerating = false;
    });
  }

  void _addMissingToShoppingList() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr('menus_missing_sent')),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = Provider.of<InventoryManagementProvider>(context);
    final items = inv.inventoryItems;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebPageHeader(
            title: context.tr('menus_title'),
            subtitle: context.tr('menus_subtitle'),
            actions: [
              Container(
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
                      style: webSans(
                        context,
                        fontSize: 11.5,
                        color: WebPalette.muted(context),
                      ),
                    ),
                    DropdownButton<int>(
                      value: _covers,
                      isDense: true,
                      underline: const SizedBox(),
                      dropdownColor: WebPalette.surface(context),
                      style: webSans(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: WebPalette.title(context),
                      ),
                      items: const [20, 40, 60, 80, 100, 150]
                          .map((n) =>
                              DropdownMenuItem<int>(value: n, child: Text('$n')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _covers = v);
                      },
                    ),
                  ],
                ),
              ),
              if (_currentPlan != null)
                WebButton(
                  label: context.tr('menus_send_missing'),
                  icon: Icons.add_shopping_cart_rounded,
                  onPressed: _addMissingToShoppingList,
                ),
              WebPrimaryButton(
                label: context.tr(
                    _isGenerating ? 'menus_generating' : 'menus_generate'),
                icon: Icons.auto_awesome_rounded,
                enabled: !_isGenerating,
                onPressed: () => _generateMenu(items),
              ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: WebColors.pagePadding,
              child: _currentPlan == null
                  ? _buildEmptyState(items)
                  : _buildWeekGrid(_currentPlan!),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(List<InventoryItem> items) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: WebEmptyPanel(
          icon: Icons.restaurant_menu_rounded,
          title: context.tr('menus_empty_title'),
          message: context.tr('menus_empty_msg', {'count': items.length}),
          minHeight: 200,
          action: WebPrimaryButton(
            label: context.tr('menus_generate'),
            icon: Icons.auto_awesome_rounded,
            onPressed: () => _generateMenu(items),
          ),
        ),
      ),
    );
  }

  Widget _buildWeekGrid(List<MenuItemPlan> plan) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: WebColors.gap),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: WebPalette.surface(context),
            borderRadius: BorderRadius.circular(WebColors.radius),
            border: Border.all(color: WebPalette.border(context)),
          ),
          child: Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _buildLegendDot(
                      WebPalette.success(context), context.tr('menus_legend_ok')),
                  _buildLegendDot(WebPalette.warning(context),
                      context.tr('menus_legend_expiring')),
                  _buildLegendDot(WebPalette.danger(context),
                      context.tr('menus_legend_missing')),
                ],
              ),
              Text(
                context.tr('menus_summary_bar'),
                style: webSans(
                  context,
                  fontSize: 11,
                  color: WebPalette.muted(context),
                ),
              ),
            ],
          ),
        ),
        for (final dayKey in _dayKeys) ...[
          _buildDaySection(
              dayKey, plan.where((p) => p.dayKey == dayKey).toList()),
          const SizedBox(height: WebColors.gap),
        ],
      ],
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: webSans(
            context,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: WebPalette.ink(context),
          ),
        ),
      ],
    );
  }

  Widget _buildDaySection(String dayKey, List<MenuItemPlan> meals) {
    return Container(
      decoration: BoxDecoration(
        color: WebPalette.surface(context),
        borderRadius: BorderRadius.circular(WebColors.radius),
        border: Border.all(color: WebPalette.border(context)),
      ),
      padding: WebColors.cardPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 640;
          final dayLabel = SizedBox(
            width: stacked ? null : 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(dayKey).toUpperCase(),
                  style: webSans(
                    context,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.primary(context),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr('menus_two_shifts'),
                  style: webSans(
                    context,
                    fontSize: 10.5,
                    color: WebPalette.muted(context),
                  ),
                ),
              ],
            ),
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                dayLabel,
                const SizedBox(height: 8),
                for (var i = 0; i < meals.length; i++) ...[
                  _buildMealCard(meals[i]),
                  if (i < meals.length - 1)
                    const SizedBox(height: WebColors.gap),
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              dayLabel,
              Expanded(
                child: Row(
                  children: [
                    for (var i = 0; i < meals.length; i++) ...[
                      Expanded(child: _buildMealCard(meals[i])),
                      if (i < meals.length - 1)
                        const SizedBox(width: WebColors.gap),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMealCard(MenuItemPlan meal) {
    final statusColor = meal.status == StockStatus.ok
        ? WebPalette.success(context)
        : meal.status == StockStatus.expiringSoon
            ? WebPalette.warning(context)
            : WebPalette.danger(context);

    final statusSoft = meal.status == StockStatus.ok
        ? WebPalette.successSoft(context)
        : meal.status == StockStatus.expiringSoon
            ? WebPalette.warningSoft(context)
            : WebPalette.dangerSoft(context);

    final statusKey = meal.status == StockStatus.ok
        ? 'menus_status_ok'
        : meal.status == StockStatus.expiringSoon
            ? 'menus_status_expiring'
            : 'menus_status_missing';

    final dishText = meal.dishItem != null
        ? context.tr(meal.dishKey, {'item': meal.dishItem!})
        : context.tr(meal.dishKey);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: WebPalette.surface2(context),
        borderRadius: BorderRadius.circular(WebColors.radiusSm),
        border: Border.all(
          color: meal.status == StockStatus.ok
              ? WebPalette.border(context)
              : statusColor.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                context.tr(meal.mealKey).toUpperCase(),
                style: webSans(
                  context,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.muted(context),
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              WebBadge(
                text: context.tr(statusKey),
                fill: statusSoft,
                textColor: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            dishText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: WebPalette.title(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.tr(meal.noteKey, meal.noteArgs),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: webSans(
              context,
              fontSize: 10.5,
              color: meal.status == StockStatus.ok
                  ? WebPalette.muted(context)
                  : statusColor,
            ),
          ),
        ],
      ),
    );
  }
}
