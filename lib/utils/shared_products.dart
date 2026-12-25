import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/combine_streams.dart';

/// Pone en cada artículo el nombre, la foto, el código y la unidad que tenga
/// hoy su producto en el catálogo de la empresa: pudo cambiarlos otro local.
List<InventoryItem> mergeProducts(
  List<InventoryItem> items,
  Map<String, Product> products,
) =>
    [
      for (final item in items)
        if (products[item.productId] case final product?)
          InventoryItem.fromMap({
            ...item.toMap(),
            'productName': product.name,
            'productImageUrl': product.imageUrl,
            'productBarcode': product.barcode,
            'productUnit': product.unit,
          }, item.id)
        else
          item,
    ];

Stream<List<InventoryItem>> watchWithProducts(
  Stream<List<InventoryItem>> items,
  Stream<Map<String, Product>> products,
) =>
    combineLatest(items, products, mergeProducts);
