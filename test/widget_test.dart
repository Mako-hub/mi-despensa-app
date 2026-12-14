import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/utils/validators.dart';

void main() {
  group('FormValidators', () {
    test('valida emails correctos e incorrectos', () {
      expect(FormValidators.validateEmail('usuario@ejemplo.com'), isNull);
      expect(FormValidators.validateEmail('user+tag@ejemplo.com'), isNull);
      expect(FormValidators.validateEmail('no-es-un-email'), isNotNull);
      expect(FormValidators.validateEmail(''), isNotNull);
    });

    test('exige una contraseña de al menos 6 caracteres', () {
      expect(FormValidators.validatePassword('123'), isNotNull);
      expect(FormValidators.validatePassword('123456'), isNull);
    });

    test('valida números positivos y decimales con coma o punto', () {
      expect(FormValidators.validatePositiveNumber('0'), isNotNull);
      expect(FormValidators.validatePositiveNumber('2.5'), isNull);
      expect(FormValidators.validatePositiveNumber('2,5'), isNull);
      expect(FormValidators.validatePositiveNumber('abc'), isNotNull);
      expect(FormValidators.parseLocalizedDouble('12,75'), 12.75);
    });

    test('valida números opcionales no negativos y máximo > mínimo', () {
      expect(FormValidators.validateOptionalNonNegativeNumber(''), isNull);
      expect(FormValidators.validateOptionalNonNegativeNumber('0'), isNull);
      expect(FormValidators.validateOptionalNonNegativeNumber('-1'), isNotNull);
      expect(FormValidators.validateMaxGreaterThanMin('10', '5'), isNull);
      expect(FormValidators.validateMaxGreaterThanMin('5', '5'), isNotNull);
      expect(FormValidators.validateMaxGreaterThanMin('2,5', '3,5'), isNotNull);
    });
  });

  group('DataModels', () {
    test('Product conserva sus datos al serializar y deserializar', () {
      final product = Product(
        id: 'prod-1',
        name: 'Harina',
        unit: 'kg',
        isArchived: false,
        barcode: '123456',
        brand: 'Marca',
      );

      final restored = Product.fromMap(product.toMap(), product.id);

      expect(restored.id, 'prod-1');
      expect(restored.name, 'Harina');
      expect(restored.unit, 'kg');
      expect(restored.barcode, '123456');
      expect(restored.brand, 'Marca');
      expect(restored.isArchived, isFalse);
    });

    test('Restaurant.roleForUser resuelve propietario y roles por usuario', () {
      final restaurant = Restaurant(
        id: 'res-1',
        name: 'Bistró',
        address: 'Av. Principal 123',
        ownerId: 'uid-owner',
        assignedUsers: ['uid-owner', 'uid-mgr', 'uid-emp'],
        userRoles: {
          'uid-mgr': UserRole.restaurantManager.toString(),
          'uid-emp': UserRole.employee.toString(),
        },
        joinCode: 'ABC123',
      );

      expect(restaurant.roleForUser('uid-owner'), UserRole.owner);
      expect(restaurant.roleForUser('uid-mgr'), UserRole.restaurantManager);
      expect(restaurant.roleForUser('uid-emp'), UserRole.employee);
      expect(restaurant.roleForUser('uid-unknown'), isNull);
    });

    test('InventoryItem.fromMap maneja valores faltantes de forma defensiva',
        () {
      final item = InventoryItem.fromMap({
        'productId': 'p1',
        'productName': 'Aceite',
        'productUnit': 'L',
        'inventoryUnit': 'L',
        'lastUpdated': Timestamp.now(),
      }, 'item-1');

      expect(item.id, 'item-1');
      expect(item.quantity, 0.0);
      expect(item.minimumStockLevel, 0.0);
      expect(item.onShoppingList, isFalse);
    });
  });
}
