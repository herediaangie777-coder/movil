import 'package:flutter_test/flutter_test.dart';
import 'package:fresas_del_oriente/models/app_models.dart';
import 'package:fresas_del_oriente/state/pos_controller.dart';

void main() {
  late PosController controller;

  setUp(() {
    controller = PosController();
  });

  tearDown(() {
    controller.dispose();
  });

  test('autentica los perfiles demo y rechaza credenciales inválidas', () {
    expect(controller.login('admin@fresas.co', 'incorrecta'), isFalse);
    expect(controller.login('ADMIN@FRESAS.CO', 'Admin123'), isTrue);
    expect(controller.currentUser?.role, UserRole.admin);
  });

  test('registra producción y finaliza el detalle descontando stock', () {
    final lot = controller.availableLots().first;
    final originalLotStock = lot.remainingKg;
    final output = controller.frozenProducts.first;
    final originalFrozenStock = output.stock;

    controller.registerProduction(
      lot: lot,
      inputKg: 8,
      wasteKg: 0.5,
      productionDate: DateTime.now(),
      observations: 'Orden de prueba',
    );

    expect(lot.remainingKg, originalLotStock - 8);
    final order = controller.productionOrders.first;
    expect(order.status, 'En proceso');
    expect(order.observations, 'Orden de prueba');

    controller.finalizeProductionOffline(
      order: order,
      outputProduct: output,
      packageCount: 15,
    );

    expect(output.stock, originalFrozenStock + 15);
    expect(controller.productionOrders.first.status, 'Finalizada');
    expect(controller.productionOrders.first.wasteKg, 0.5);
  });

  test('editar y eliminar una orden en proceso repone correctamente el lote',
      () async {
    final lot = controller.availableLots().first;
    final originalStock = lot.remainingKg;
    controller.login('admin@fresas.co', 'Admin123');

    controller.registerProduction(
      lot: lot,
      inputKg: 8,
      wasteKg: 0.5,
      productionDate: DateTime.now(),
      observations: 'Inicial',
    );
    final order = controller.productionOrders.first;
    expect(lot.remainingKg, originalStock - 8);

    await controller.updateProduction(
      order: order,
      lot: lot,
      inputKg: 5,
      wasteKg: 0.25,
      productionDate: DateTime.now().subtract(const Duration(days: 1)),
      observations: 'Ajustada',
    );
    expect(lot.remainingKg, originalStock - 5);
    expect(controller.productionOrders.first.inputKg, 5);
    expect(controller.productionOrders.first.observations, 'Ajustada');

    await controller.cancelProduction(
      order: controller.productionOrders.first,
      reason: 'Prueba',
    );
    expect(lot.remainingKg, originalStock);
    expect(controller.productionOrders.first.status, 'Anulada');
    expect(controller.productionOrders.first.observations, 'Prueba');
  });

  test('venta de fresa fresca consume primero el lote que vence antes', () {
    final product = controller.freshProducts.first;
    final firstLot = controller.availableLots().firstWhere(
          (lot) => lot.productId == product.id,
        );
    final originalStock = firstLot.remainingKg;

    controller.addToCart(product, 2);
    final sale = controller.completeSale(
      customerName: 'Cliente General / Final',
      customerType: 'Detal',
      discount: 0,
      taxRate: 0.19,
      paymentMethod: 'Efectivo',
      paymentReference: '',
    );

    expect(firstLot.remainingKg, originalStock - 2);
    expect(sale.lines, hasLength(1));
    expect(controller.cart, isEmpty);
    expect(controller.sales.first, same(sale));
  });

  test('bloquea cantidades superiores al stock disponible', () {
    final product = controller.freshProducts.first;

    expect(
      () => controller.addToCart(product, controller.stockFor(product) + 1),
      throwsA(isA<StateError>()),
    );
    expect(controller.cart, isEmpty);
  });
}
