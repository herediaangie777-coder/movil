enum UserRole { admin, seller, warehouse }

extension UserRoleLabel on UserRole {
  String get label {
    switch (this) {
      case UserRole.admin:
        return 'Administrador';
      case UserRole.seller:
        return 'Vendedor de Mostrador';
      case UserRole.warehouse:
        return 'Personal de Bodega';
    }
  }
}

UserRole userRoleFromApi(String value) {
  final normalized = value.toLowerCase();
  if (normalized.contains('bodega') || normalized.contains('producci')) {
    return UserRole.warehouse;
  }
  if (normalized.contains('venta') ||
      normalized.contains('vendedor') ||
      normalized.contains('mostrador')) {
    return UserRole.seller;
  }
  if (normalized.contains('admin')) return UserRole.admin;
  throw FormatException('Rol de usuario no reconocido: $value');
}

enum StrawberryType { fresh, frozen }

extension StrawberryTypeLabel on StrawberryType {
  String get label =>
      this == StrawberryType.fresh ? 'Fresa Fresca' : 'Fresa Congelada';
}

class DemoUser {
  const DemoUser({
    required this.name,
    required this.email,
    required this.password,
    required this.role,
    this.id,
    this.firstName,
    this.surname = '',
    this.phone = '',
    this.roleName,
  });

  final String name;
  final String email;
  final String password;
  final UserRole role;
  final int? id;
  final String? firstName;
  final String surname;
  final String phone;
  final String? roleName;

  String get apiRoleName => roleName ?? role.label;
}

class Product {
  Product({
    required this.id,
    required this.name,
    required this.type,
    required this.presentation,
    required this.priceDetal,
    required this.priceWholesale,
    this.stock = 0,
    this.weightPerUnitKg,
    this.category = '',
  });

  final String id;
  final String name;
  final StrawberryType type;
  final String presentation;
  final double priceDetal;
  final double priceWholesale;
  final double? weightPerUnitKg;
  final String category;
  double stock;

  String get unit => type == StrawberryType.fresh ? 'kg' : 'bolsa';

  double priceFor(String customerType) =>
      customerType == 'Mayorista' ? priceWholesale : priceDetal;
}

class FreshLot {
  FreshLot({
    this.id,
    required this.code,
    required this.productId,
    required this.grade,
    required this.expiresAt,
    required this.remainingKg,
    this.active = true,
    this.transformable = true,
    this.locationId,
  });

  final int? id;
  final String code;
  final String productId;
  final String grade;
  final DateTime expiresAt;
  double remainingKg;
  bool active;
  bool transformable;
  final int? locationId;
}

class SaleLot {
  SaleLot({
    required this.id,
    required this.code,
    required this.productId,
    required this.expiresAt,
    required this.remainingQuantity,
    this.active = true,
  });

  final int? id;
  final String code;
  final String productId;
  final DateTime expiresAt;
  double remainingQuantity;
  bool active;
}

class Customer {
  const Customer({
    required this.name,
    required this.document,
    required this.phone,
    this.type = 'Detal',
    this.documentType = 'CC',
  });

  final String name;
  final String document;
  final String type;
  final String phone;
  final String documentType;
}

class ProductionOutputDetail {
  const ProductionOutputDetail({
    this.id,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unit,
    this.weightPerUnitKg,
    this.lotId,
    this.lotCode = '',
    this.expiresAt,
    this.locationId,
  });

  final int? id;
  final String productId;
  final String productName;
  final double quantity;
  final String unit;
  final double? weightPerUnitKg;
  final int? lotId;
  final String lotCode;
  final DateTime? expiresAt;
  final int? locationId;
}

class ProductionOrder {
  const ProductionOrder({
    this.id,
    this.originLotId,
    this.outputProductId,
    required this.code,
    required this.lotCode,
    required this.presentation,
    required this.createdAt,
    required this.inputKg,
    required this.wasteKg,
    required this.outputKg,
    required this.status,
    required this.responsible,
    this.outputs = const [],
    this.observations = '',
    this.finalizedAt,
  });

  final int? id;
  final int? originLotId;
  final int? outputProductId;
  final String code;
  final String lotCode;
  final String presentation;
  final DateTime createdAt;
  final double inputKg;
  final double wasteKg;
  final double outputKg;
  final String status;
  final String responsible;
  final List<ProductionOutputDetail> outputs;
  final String observations;
  final DateTime? finalizedAt;

  ProductionOrder copyWith({
    int? id,
    int? originLotId,
    int? outputProductId,
    String? code,
    String? lotCode,
    String? presentation,
    DateTime? createdAt,
    double? inputKg,
    double? wasteKg,
    double? outputKg,
    String? status,
    String? responsible,
    List<ProductionOutputDetail>? outputs,
    String? observations,
    DateTime? finalizedAt,
  }) =>
      ProductionOrder(
        id: id ?? this.id,
        originLotId: originLotId ?? this.originLotId,
        outputProductId: outputProductId ?? this.outputProductId,
        code: code ?? this.code,
        lotCode: lotCode ?? this.lotCode,
        presentation: presentation ?? this.presentation,
        createdAt: createdAt ?? this.createdAt,
        inputKg: inputKg ?? this.inputKg,
        wasteKg: wasteKg ?? this.wasteKg,
        outputKg: outputKg ?? this.outputKg,
        status: status ?? this.status,
        responsible: responsible ?? this.responsible,
        outputs: outputs ?? this.outputs,
        observations: observations ?? this.observations,
        finalizedAt: finalizedAt ?? this.finalizedAt,
      );
}

class CartLine {
  CartLine({
    required this.product,
    required this.quantity,
    this.lotId,
    this.lotCode = '',
  });

  final Product product;
  double quantity;
  final int? lotId;
  final String lotCode;
}

class SaleLine {
  const SaleLine({
    required this.name,
    required this.presentation,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.subtotal,
    this.lotId,
    this.lotCode = '',
  });

  final String name;
  final String presentation;
  final double quantity;
  final String unit;
  final double unitPrice;
  final double subtotal;
  final int? lotId;
  final String lotCode;
}

class Sale {
  const Sale({
    this.id,
    required this.number,
    required this.createdAt,
    required this.customerName,
    required this.customerType,
    required this.lines,
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.total,
    required this.paymentMethod,
    required this.paymentReference,
    this.status = 'Registrada',
    this.cancellationReason = '',
  });

  final int? id;
  final String number;
  final DateTime createdAt;
  final String customerName;
  final String customerType;
  final List<SaleLine> lines;
  final double subtotal;
  final double discount;
  final double tax;
  final double total;
  final String paymentMethod;
  final String paymentReference;
  final String status;
  final String cancellationReason;

  Sale copyWith({
    String? status,
    String? cancellationReason,
  }) =>
      Sale(
        id: id,
        number: number,
        createdAt: createdAt,
        customerName: customerName,
        customerType: customerType,
        lines: lines,
        subtotal: subtotal,
        discount: discount,
        tax: tax,
        total: total,
        paymentMethod: paymentMethod,
        paymentReference: paymentReference,
        status: status ?? this.status,
        cancellationReason: cancellationReason ?? this.cancellationReason,
      );
}
