import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/shared_products.dart';

import 'inventory_query_test.dart' show stockItem;

void main() {
  test('muestra el nombre que le puso otro local, sin tocar lo propio', () {
    final item = stockItem('Plato').copyWith(
        productId: 'p1', quantity: 4, inventoryUnit: 'cajas', locationId: 'l1');
    final other = stockItem('Vaso').copyWith(productId: 'p2');

    final merged = mergeProducts([
      item,
      other
    ], {
      'p1': Product(
        id: 'p1',
        name: 'Plato hondo',
        barcode: '77',
        unit: 'u',
        isArchived: false,
      ),
    });

    expect(merged.first.productName, 'Plato hondo');
    expect(merged.first.productBarcode, '77');
    expect(merged.first.quantity, 4);
    expect(merged.first.inventoryUnit, 'cajas');
    expect(merged.first.locationId, 'l1');
    expect(merged.last, same(other));
  });
}
