import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/inventory_query.dart';

/// Dato de la ficha que agrupa productos y se administra en Ajustes.
enum ItemGroup {
  location('locationId'),
  category('categoryId'),
  supplier('supplierId');

  /// Nombre del campo en la base.
  final String field;

  const ItemGroup(this.field);

  String? idOf(InventoryItem item) => switch (this) {
        ItemGroup.location => item.locationId,
        ItemGroup.category => item.categoryId,
        ItemGroup.supplier => item.supplierId,
      };

  InventoryItem assign(InventoryItem item, String id) => switch (this) {
        ItemGroup.location => item.copyWith(locationId: id),
        ItemGroup.category => item.copyWith(categoryId: id),
        ItemGroup.supplier => item.copyWith(supplierId: id),
      };

  /// Filtro del inventario que muestra solo los productos de [id].
  InventoryQuery query(String id) => switch (this) {
        ItemGroup.location => InventoryQuery(locationId: id),
        ItemGroup.category => InventoryQuery(categoryId: id),
        ItemGroup.supplier => InventoryQuery(supplierId: id),
      };
}
