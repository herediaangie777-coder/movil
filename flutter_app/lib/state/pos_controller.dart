import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import '../api/api_client.dart';
import '../models/app_models.dart';
import 'session_store.dart';

class PosController extends ChangeNotifier {
  PosController({ApiClient? apiClient, SessionStore? sessionStore})
      : api = apiClient ?? ApiClient(),
        sessionStore = sessionStore ?? SecureSessionStore() {
    api.onUnauthorized = _handleUnauthorized;
    _seedData();
  }

  final ApiClient api;
  final SessionStore sessionStore;
  static const demoUsers = <DemoUser>[
    DemoUser(
      name: 'Laura Restrepo',
      email: 'admin@fresas.co',
      password: 'Admin123',
      role: UserRole.admin,
    ),
    DemoUser(
      name: 'Andrés Gómez',
      email: 'ventas@fresas.co',
      password: 'Venta123',
      role: UserRole.seller,
    ),
    DemoUser(
      name: 'Camila Marín',
      email: 'bodega@fresas.co',
      password: 'Bodega123',
      role: UserRole.warehouse,
    ),
  ];

  final List<Product> products = [];
  final List<FreshLot> freshLots = [];
  final List<SaleLot> saleLots = [];
  final List<Customer> customers = [];
  final List<ProductionOrder> productionOrders = [];
  final List<Sale> sales = [];
  final List<CartLine> cart = [];
  DemoUser? currentUser;
  String customerType = 'Detal';
  double saleDraftDiscount = 0;
  double saleDraftTaxRate = 0.19;
  bool isOfflineMode = false;
  bool _saleSubmitting = false;
  String? lastError;
  double freshStockKg = 0;
  double frozenStockBags = 0;
  bool freshStockCritical = false;
  bool freshStockStatusAvailable = false;
  int activeLotCount = 0;
  DateTime? dashboardUpdatedAt;
  bool productionLoading = false;
  String? productionError;
  bool salesLoading = false;
  String? salesError;
  List<Map<String, dynamic>> expiryAlerts = [];

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  List<Product> get freshProducts =>
      products.where((p) => p.type == StrawberryType.fresh).toList();
  List<Product> get frozenProducts =>
      products.where((p) => p.type == StrawberryType.frozen).toList();

  double stockFor(Product product) {
    if (product.type == StrawberryType.frozen) return product.stock;
    final productLots = freshLots
        .where((lot) =>
            lot.active &&
            lot.productId == product.id &&
            _isNotExpired(lot.expiresAt))
        .toList();
    if (productLots.isEmpty) return product.stock;
    return productLots.fold(0.0, (total, lot) => total + lot.remainingKg);
  }

  List<SaleLot> availableSaleLots(Product product) => saleLots
      .where(
        (lot) =>
            lot.active &&
            lot.productId == product.id &&
            lot.remainingQuantity > 0 &&
            _isNotExpired(lot.expiresAt),
      )
      .toList()
    ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));

  double get subtotal => cart.fold(
        0,
        (total, line) =>
            total + line.quantity * line.product.priceFor(customerType),
      );

  void _seedData() {
    products.addAll([
      Product(
        id: 'fresh-extra',
        name: 'Fresa Extra',
        type: StrawberryType.fresh,
        presentation: 'Calibre extra · caja',
        priceDetal: 12500,
        priceWholesale: 10800,
      ),
      Product(
        id: 'fresh-selecta',
        name: 'Fresa Selecta',
        type: StrawberryType.fresh,
        presentation: 'Calibre selecta · caja',
        priceDetal: 9800,
        priceWholesale: 8500,
      ),
      Product(
        id: 'fresh-industrial',
        name: 'Fresa Industrial',
        type: StrawberryType.fresh,
        presentation: 'Calibre industrial · canastilla',
        priceDetal: 6500,
        priceWholesale: 5600,
      ),
      Product(
        id: 'frozen-500',
        name: 'Fresa congelada',
        type: StrawberryType.frozen,
        presentation: 'Bolsa de 500 g',
        priceDetal: 9000,
        priceWholesale: 7800,
        weightPerUnitKg: 0.5,
      ),
      Product(
        id: 'frozen-1000',
        name: 'Fresa congelada',
        type: StrawberryType.frozen,
        presentation: 'Bolsa de 1 kg',
        priceDetal: 16500,
        priceWholesale: 14500,
        weightPerUnitKg: 1,
      ),
    ]);

    final now = DateTime.now();
    freshLots.addAll([
      FreshLot(
        id: 1,
        code: 'LOT-2401',
        productId: 'fresh-extra',
        grade: 'Extra',
        expiresAt: now.add(const Duration(days: 2)),
        remainingKg: 42.5,
      ),
      FreshLot(
        id: 2,
        code: 'LOT-2402',
        productId: 'fresh-selecta',
        grade: 'Selecta',
        expiresAt: now.add(const Duration(days: 3)),
        remainingKg: 68,
      ),
      FreshLot(
        id: 3,
        code: 'LOT-2403',
        productId: 'fresh-industrial',
        grade: 'Industrial',
        expiresAt: now.add(const Duration(days: 1)),
        remainingKg: 35.5,
      ),
      FreshLot(
        id: 4,
        code: 'LOT-2398',
        productId: 'fresh-selecta',
        grade: 'Selecta',
        expiresAt: now.add(const Duration(days: 1)),
        remainingKg: 12,
      ),
    ]);
    saleLots.addAll(
      freshLots.map(
        (lot) => SaleLot(
          id: lot.id,
          code: lot.code,
          productId: lot.productId,
          expiresAt: lot.expiresAt,
          remainingQuantity: lot.remainingKg,
          active: lot.active,
        ),
      ),
    );
    activeLotCount = freshLots.where((lot) => lot.active).length;
    products.where((p) => p.type == StrawberryType.frozen).first.stock = 26;
    products.where((p) => p.id == 'frozen-1000').first.stock = 14;
    freshStockKg = freshLots.fold(0, (total, lot) => total + lot.remainingKg);
    frozenStockBags =
        frozenProducts.fold(0, (total, product) => total + product.stock);
    customers.addAll(const [
      Customer(
        name: 'Cliente General / Final',
        document: '222222222222',
        type: 'Detal',
        phone: '',
      ),
      Customer(
        name: 'Frutería La 33',
        document: '900123456',
        type: 'Mayorista',
        phone: '3005551000',
      ),
      Customer(
        name: 'Dulces La Abuela',
        document: '43123456',
        type: 'Detal',
        phone: '3105552040',
      ),
    ]);

    productionOrders.addAll([
      ProductionOrder(
        code: 'OP-0084',
        lotCode: 'LOT-2397',
        presentation: 'Bolsa de 500 g',
        createdAt: now.subtract(const Duration(hours: 2)),
        inputKg: 24,
        wasteKg: 1.2,
        outputKg: 22.8,
        status: 'En proceso',
        responsible: 'Camila Marín',
      ),
      ProductionOrder(
        code: 'OP-0083',
        lotCode: 'LOT-2396',
        presentation: 'Bolsa de 1 kg',
        createdAt: now.subtract(const Duration(days: 1)),
        inputKg: 40,
        wasteKg: 2.4,
        outputKg: 37.6,
        status: 'Finalizada',
        responsible: 'Camila Marín',
      ),
    ]);
    sales.addAll([
      Sale(
        number: 'V-1058',
        createdAt: now.subtract(const Duration(hours: 1)),
        customerName: 'Cliente General / Final',
        customerType: 'Detal',
        lines: const [],
        subtotal: 25000,
        discount: 0,
        tax: 0,
        total: 25000,
        paymentMethod: 'Efectivo',
        paymentReference: '',
      ),
      Sale(
        number: 'V-1057',
        createdAt: now.subtract(const Duration(days: 1)),
        customerName: 'Frutería La 33',
        customerType: 'Mayorista',
        lines: const [],
        subtotal: 82000,
        discount: 2000,
        tax: 0,
        total: 80000,
        paymentMethod: 'Transferencia / Nequi',
        paymentReference: 'NEQ-4821',
      ),
    ]);
  }

  bool login(String email, String password) {
    final normalizedEmail = email.trim().toLowerCase();
    for (final user in demoUsers) {
      if (user.email == normalizedEmail && user.password == password) {
        currentUser = user;
        api.accessToken = null;
        isOfflineMode = true;
        lastError = null;
        cart.clear();
        customerType = 'Detal';
        notifyListeners();
        return true;
      }
    }
    return false;
  }

  Future<bool> loginRemote(String email, String password) async {
    try {
      final response = await api.postPublic('/auth/login', {
        'correo': email.trim(),
        'contrasenia': password,
      });
      final token = response['token'];
      final user = response['usuario'];
      if (token is! String || token.isEmpty || user is! Map<String, dynamic>) {
        throw const FormatException('Respuesta de autenticación incompleta.');
      }

      final firstName = _requiredString(user['nombre'], 'nombre');
      final lastName = _string(user['apellido']);
      final roleName = _requiredString(user['rol'], 'rol');
      final authenticatedUser = DemoUser(
        id: _nullableInt(user['id_usuario']),
        firstName: firstName,
        name: '$firstName $lastName'.trim(),
        surname: lastName,
        email: _requiredString(user['correo'], 'correo'),
        phone: _string(user['telefono']),
        password: '',
        role: userRoleFromApi(roleName),
        roleName: roleName,
      );
      currentUser = authenticatedUser;
      api.accessToken = token;
      await sessionStore.save(token, authenticatedUser);
      isOfflineMode = false;
      lastError = null;
      _clearOperationalData();
      cart.clear();
      customerType = 'Detal';

      try {
        await refreshOperationalData();
      } on ApiException catch (error) {
        lastError = error.message;
      } on FormatException catch (error) {
        lastError = 'Respuesta inválida del servidor: ${error.message}';
      }
      if (currentUser == null) return false;
      notifyListeners();
      return true;
    } on ApiUnavailableException catch (error) {
      api.accessToken = null;
      await sessionStore.clear();
      _resetToDemoData();
      isOfflineMode = true;
      final authenticatedOffline = login(email, password);
      lastError = error.message;
      if (authenticatedOffline) notifyListeners();
      return authenticatedOffline;
    }
  }

  Future<void> restoreSession() async {
    final String? token;
    final DemoUser? savedUser;
    try {
      token = await sessionStore.readToken();
      savedUser = await sessionStore.readUser();
    } on FormatException {
      await sessionStore.clear();
      return;
    }
    if (token == null || token.isEmpty || savedUser == null) {
      if (token != null && token.isNotEmpty) await sessionStore.clear();
      return;
    }

    api.accessToken = token;
    currentUser = savedUser;
    try {
      final response = await api.get('/auth/me');
      final profile = response['usuario'];
      if (profile is! Map<String, dynamic>) {
        throw const FormatException('Respuesta de perfil incompleta.');
      }
      currentUser = _userFromApi(profile);
      await sessionStore.save(token, currentUser!);
      isOfflineMode = false;
      await refreshOperationalData();
    } on ApiUnavailableException catch (error) {
      isOfflineMode = true;
      lastError = error.message;
      _resetToDemoData();
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        currentUser = null;
        api.accessToken = null;
        await sessionStore.clear();
      } else {
        isOfflineMode = true;
        lastError = error.message;
        _resetToDemoData();
      }
    } on FormatException catch (error) {
      lastError = 'Respuesta inválida del servidor: ${error.message}';
      currentUser = null;
      api.accessToken = null;
      await sessionStore.clear();
    }
    notifyListeners();
  }

  Future<void> register({
    required String name,
    required String surname,
    required String email,
    required String phone,
    required String password,
  }) async {
    await api.postPublic('/auth/register', {
      'nombre': name.trim(),
      'apellido': surname.trim(),
      'correo': email.trim(),
      'telefono': phone.trim(),
      'contrasenia': password,
    });
  }

  Future<void> requestPasswordReset(String email) async {
    await api.postPublic(
      '/auth/password/forgot',
      {'correo': email.trim()},
    );
  }

  Future<String> verifyPasswordResetCode({
    required String email,
    required String code,
  }) async {
    final response = await api.postPublic('/auth/password/verify', {
      'correo': email.trim(),
      'codigo': code,
    });
    final token = response['reset_token'];
    if (token is! String || token.isEmpty) {
      throw const FormatException(
          'El servidor no devolvió un token de recuperación.');
    }
    return token;
  }

  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String password,
  }) async {
    await api.postPublic('/auth/password/reset', {
      'correo': email.trim(),
      'reset_token': resetToken,
      'nueva_contrasenia': password,
    });
  }

  Future<void> updateProfile({
    required String name,
    required String surname,
    required String email,
    required String phone,
  }) async {
    final response = await api.put('/auth/me', {
      'nombre': name.trim(),
      'apellido': surname.trim(),
      'correo': email.trim(),
      'telefono': phone.trim(),
    });
    final profile = response['usuario'];
    if (profile is! Map<String, dynamic>) {
      throw const FormatException('Respuesta de perfil incompleta.');
    }
    currentUser = _userFromApi(profile);
    final token = api.accessToken;
    if (token != null) await sessionStore.save(token, currentUser!);
    notifyListeners();
  }

  DemoUser _userFromApi(Map<String, dynamic> user) {
    final firstName = _requiredString(user['nombre'], 'nombre');
    final lastName = _string(user['apellido']);
    final roleName = _requiredString(user['rol'], 'rol');
    return DemoUser(
      id: _nullableInt(user['id_usuario']),
      firstName: firstName,
      name: '$firstName $lastName'.trim(),
      surname: lastName,
      email: _requiredString(user['correo'], 'correo'),
      phone: _string(user['telefono']),
      password: '',
      role: userRoleFromApi(roleName),
      roleName: roleName,
    );
  }

  Future<void> refreshOperationalData() async {
    if (isOfflineMode || api.accessToken == null) return;
    productionLoading = true;
    productionError = null;
    notifyListeners();
    try {
      final responses = await Future.wait([
        api.get('/dashboard'),
        api.get('/productos'),
        api.get('/lotes'),
        api.get('/clientes', queryParameters: const {'estado': 'true'}),
        api.get('/ventas'),
        api.get('/produccion'),
      ]);

      products
        ..clear()
        ..addAll(_objects(responses[1]['productos']).map(_productFromApi));
      final productsById = {
        for (final product in products) product.id: product
      };

      final allLots = _objects(responses[2]['lotes']);
      saleLots
        ..clear()
        ..addAll(allLots.map(_saleLotFromApi));
      freshLots
        ..clear()
        ..addAll(
          allLots
              .where((lot) => _string(lot['tipo_producto']) == 'Fresca')
              .map((lot) => _freshLotFromApi(lot)),
        );
      activeLotCount = allLots
          .where(
            (lot) =>
                _boolean(lot['estado']) &&
                _number(lot['cantidad_disponible']) > 0,
          )
          .length;
      customers
        ..clear()
        ..addAll(
          _objects(responses[3]['clientes']).map(
            (client) => Customer(
              name: _requiredString(client['nombre_cliente'], 'nombre_cliente'),
              document: _requiredString(
                  client['numero_documento'], 'numero_documento'),
              phone: _string(client['telefono']),
            ),
          ),
        );
      productionOrders
        ..clear()
        ..addAll(
          _objects(responses[5]['producciones'])
              .map((item) => _productionFromApi(item, productsById)),
        );
      sales
        ..clear()
        ..addAll(
          _objects(responses[4]['ventas']).map(
            (item) => _saleFromApi(item, productsById),
          ),
        );
      salesError = null;

      final dashboardStock = _objects(responses[0]['stock']);
      freshStockKg = _stockForType(dashboardStock, 'Fresca');
      frozenStockBags = _stockForType(dashboardStock, 'Congelada');
      final freshStockRows = dashboardStock
          .where((row) => _string(row['tipo_producto']) == 'Fresca');
      freshStockStatusAvailable = freshStockRows.isNotEmpty;
      freshStockCritical = freshStockRows.isNotEmpty &&
          _boolean(freshStockRows.first['stock_bajo']);
      expiryAlerts = _objects(responses[0]['alertas_vencimiento']);
      dashboardUpdatedAt =
          DateTime.tryParse(_string(responses[0]['fecha']))?.toLocal() ??
              DateTime.now();
      isOfflineMode = false;
      lastError = null;
    } on ApiUnavailableException catch (error) {
      api.accessToken = null;
      _resetToDemoData();
      isOfflineMode = true;
      lastError = error.message;
    } on ApiException catch (error) {
      productionError = error.message;
      rethrow;
    } on FormatException catch (error) {
      productionError = 'Respuesta inválida de producción: ${error.message}';
      rethrow;
    } finally {
      productionLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshProductionOrders() async {
    if (isOfflineMode || api.accessToken == null) return;
    productionLoading = true;
    productionError = null;
    notifyListeners();
    try {
      final response = await api.get('/produccion');
      final productsById = {
        for (final product in products) product.id: product
      };
      final orders = _objects(response['producciones'])
          .map((row) => _productionFromApi(row, productsById))
          .toList();
      productionOrders
        ..clear()
        ..addAll(orders);
    } on ApiUnavailableException catch (error) {
      productionError = error.message;
    } on ApiException catch (error) {
      productionError = error.message;
    } on FormatException catch (error) {
      productionError = 'Respuesta inválida de producción: ${error.message}';
    } finally {
      productionLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshSales() async {
    if (isOfflineMode || api.accessToken == null) return;
    salesLoading = true;
    salesError = null;
    notifyListeners();
    try {
      final response = await api.get('/ventas');
      final productsById = {
        for (final product in products) product.id: product
      };
      final records = _objects(response['ventas'])
          .map((row) => _saleFromApi(row, productsById))
          .toList();
      sales
        ..clear()
        ..addAll(records);
    } on ApiUnavailableException catch (error) {
      salesError = error.message;
    } on ApiException catch (error) {
      salesError = error.message;
    } on FormatException catch (error) {
      salesError = 'Respuesta inválida de ventas: ${error.message}';
    } finally {
      salesLoading = false;
      notifyListeners();
    }
  }

  Future<void> cancelSale({
    required Sale sale,
    required String reason,
  }) async {
    if (isOfflineMode || api.accessToken == null) {
      throw StateError('Se requiere conexión para anular una venta.');
    }
    if (sale.status == 'Anulada') {
      throw StateError('La venta ya fue anulada.');
    }
    final id = sale.id;
    if (id == null) {
      throw StateError('La venta no tiene identificador de API.');
    }
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty || trimmedReason.length > 200) {
      throw StateError(
          'El motivo es obligatorio y admite hasta 200 caracteres.');
    }
    final response = await api.post('/ventas/$id/anular', {
      'motivo_anulacion': trimmedReason,
    });
    final body = response['venta'];
    if (body is! Map<String, dynamic> ||
        _requiredInt(body['id_venta'], 'id_venta') != id) {
      throw const FormatException('Respuesta inválida al anular la venta.');
    }
    final index = sales.indexWhere((item) => item.id == id);
    if (index >= 0) {
      sales[index] = sale.copyWith(
        status: 'Anulada',
        cancellationReason: trimmedReason,
      );
    }
    notifyListeners();
    await refreshSales();
  }

  Future<void> logout() async {
    currentUser = null;
    api.accessToken = null;
    await sessionStore.clear();
    cart.clear();
    customerType = 'Detal';
    saleDraftDiscount = 0;
    saleDraftTaxRate = 0.19;
    lastError = null;
    notifyListeners();
  }

  void _clearOperationalData() {
    products.clear();
    freshLots.clear();
    saleLots.clear();
    customers.clear();
    productionOrders.clear();
    sales.clear();
    expiryAlerts.clear();
    freshStockKg = 0;
    frozenStockBags = 0;
    freshStockCritical = false;
    freshStockStatusAvailable = false;
    activeLotCount = 0;
    dashboardUpdatedAt = null;
    productionLoading = false;
    productionError = null;
    salesLoading = false;
    salesError = null;
  }

  void _resetToDemoData() {
    _clearOperationalData();
    _seedData();
  }

  void _handleUnauthorized() {
    if (currentUser == null) return;
    currentUser = null;
    unawaited(sessionStore.clear());
    cart.clear();
    customerType = 'Detal';
    lastError = 'La sesión expiró. Inicia sesión nuevamente.';
    notifyListeners();
  }

  void setCustomerType(String type) {
    if (customerType == type) return;
    customerType = type;
    notifyListeners();
  }

  void configureSaleDraft({
    required String type,
    required double discount,
    required double taxRate,
  }) {
    customerType = type;
    saleDraftDiscount = discount;
    saleDraftTaxRate = taxRate;
    notifyListeners();
  }

  void setSaleDraftDiscount(double discount) {
    if (saleDraftDiscount == discount) return;
    saleDraftDiscount = discount;
    notifyListeners();
  }

  void addCustomer(Customer customer) {
    customers.add(customer);
    customerType = customer.type;
    notifyListeners();
  }

  Future<Customer> saveCustomer(Customer customer) async {
    if (isOfflineMode) {
      addCustomer(customer);
      return customer;
    }
    final response = await api.post('/clientes', {
      'numero_documento': customer.document,
      'tipo_documento': customer.documentType,
      'nombre_cliente': customer.name,
      'telefono': customer.phone.isEmpty ? null : customer.phone,
      'correo': null,
      'direccion': null,
      'id_municipio': null,
    });
    final body = response['cliente'];
    if (body is! Map<String, dynamic>) {
      throw const FormatException('Respuesta inválida al crear el cliente.');
    }
    final saved = Customer(
      name: _requiredString(body['nombre_cliente'], 'nombre_cliente'),
      document: _requiredString(body['numero_documento'], 'numero_documento'),
      phone: _string(body['telefono']),
      documentType: _string(body['tipo_documento']).isEmpty
          ? customer.documentType
          : _string(body['tipo_documento']),
      type: customer.type,
    );
    customers.add(saved);
    customerType = saved.type;
    notifyListeners();
    return saved;
  }

  void addToCart(
    Product product,
    double quantity, {
    SaleLot? lot,
  }) {
    if (quantity <= 0) throw StateError('La cantidad debe ser mayor que cero.');
    final productQuantity = cart
        .where((line) => line.product.id == product.id)
        .fold(0.0, (total, line) => total + line.quantity);
    if (quantity + productQuantity > stockFor(product)) {
      throw StateError('La cantidad supera el stock disponible.');
    }
    if (lot != null) {
      if (lot.id == null || lot.productId != product.id) {
        throw StateError('Selecciona un lote válido para este producto.');
      }
      final availableLots = availableSaleLots(product)
          .where((item) => item.id == lot.id)
          .toList();
      if (availableLots.isEmpty) {
        throw StateError('El lote seleccionado ya no está disponible.');
      }
      final currentLotQuantity = cart
          .where(
              (line) => line.product.id == product.id && line.lotId == lot.id)
          .fold(0.0, (total, line) => total + line.quantity);
      if (quantity + currentLotQuantity >
          availableLots.first.remainingQuantity) {
        throw StateError('La cantidad supera el saldo del lote seleccionado.');
      }
    }
    final existing = cart.where(
      (line) => line.product.id == product.id && line.lotId == lot?.id,
    );
    if (existing.isEmpty) {
      cart.add(
        CartLine(
          product: product,
          quantity: quantity,
          lotId: lot?.id,
          lotCode: lot?.code ?? '',
        ),
      );
    } else {
      existing.first.quantity += quantity;
    }
    notifyListeners();
  }

  void setCartLineQuantity(CartLine line, double quantity) {
    if (quantity <= 0) {
      throw StateError('La cantidad debe ser mayor que cero.');
    }
    final otherProductQuantity = cart
        .where(
          (item) =>
              item.product.id == line.product.id && !identical(item, line),
        )
        .fold(0.0, (total, item) => total + item.quantity);
    if (otherProductQuantity + quantity > stockFor(line.product)) {
      throw StateError('La cantidad supera el stock disponible.');
    }
    if (line.lotId != null) {
      final selectedLot = saleLots.where(
          (lot) => lot.id == line.lotId && lot.productId == line.product.id);
      final otherLotQuantity = cart
          .where(
            (item) =>
                item.lotId == line.lotId &&
                item.product.id == line.product.id &&
                !identical(item, line),
          )
          .fold(0.0, (total, item) => total + item.quantity);
      if (selectedLot.isEmpty ||
          quantity + otherLotQuantity > selectedLot.first.remainingQuantity) {
        throw StateError('La cantidad supera el saldo del lote seleccionado.');
      }
    }
    line.quantity = quantity;
    notifyListeners();
  }

  void removeFromCart(CartLine line) {
    cart.remove(line);
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  Future<Sale> submitSale({
    required String customerDocument,
    required String customerName,
    required String customerType,
    required double discount,
    required double taxRate,
    required String paymentMethod,
    required String paymentReference,
  }) async {
    if (isOfflineMode) {
      return completeSale(
        customerName: customerName,
        customerType: customerType,
        discount: discount,
        taxRate: taxRate,
        paymentMethod: paymentMethod,
        paymentReference: paymentReference,
      );
    }
    if (_saleSubmitting) {
      throw StateError('La venta ya se está enviando.');
    }
    if (cart.isEmpty) throw StateError('Agrega productos antes de cobrar.');
    if (discount < 0 || discount > subtotal) {
      throw StateError('El descuento no puede superar el subtotal.');
    }
    _saleSubmitting = true;
    try {
      final saleSubtotal = subtotal;
      final tax = (saleSubtotal - discount) * taxRate;
      final saleLines = cart
          .map(
            (line) => SaleLine(
              name: line.product.name,
              presentation: line.product.presentation,
              quantity: line.quantity,
              unit: line.product.unit,
              unitPrice: line.product.priceFor(customerType),
              subtotal: line.quantity * line.product.priceFor(customerType),
              lotId: line.lotId,
              lotCode: line.lotCode,
            ),
          )
          .toList();
      final submissionLines = [
        ...cart.where((line) => line.lotId != null),
        ...cart.where((line) => line.lotId == null),
      ];
      final response = await api.post('/ventas', {
        'numero_documento': customerDocument,
        'tipo_venta': customerType,
        'iva': tax,
        'descuento_total': discount,
        'items': submissionLines.map((line) {
          final productId = int.tryParse(line.product.id);
          if (productId == null) {
            throw StateError('El producto no tiene un identificador de API.');
          }
          return {
            'id_producto': productId,
            'cantidad': line.quantity,
            if (line.lotId != null) 'id_lote': line.lotId,
          };
        }).toList(),
      });
      final body = response['venta'];
      if (body is! Map<String, dynamic>) {
        throw const FormatException(
            'Respuesta inválida al registrar la venta.');
      }

      final id = _requiredInt(body['id_venta'], 'id_venta');
      final serverTotal = _number(body['total_pagar']);
      final sale = Sale(
        id: id,
        number: 'V-${id.toString().padLeft(4, '0')}',
        createdAt:
            DateTime.tryParse(_string(body['fecha_venta'])) ?? DateTime.now(),
        customerName: customerName,
        customerType: customerType,
        lines: saleLines,
        subtotal: saleSubtotal,
        discount: discount,
        tax: _number(body['iva']),
        total: serverTotal > 0 ? serverTotal : saleSubtotal - discount + tax,
        paymentMethod: paymentMethod,
        paymentReference: paymentReference,
      );
      sales.insert(0, sale);
      cart.clear();
      this.customerType = customerType;
      notifyListeners();

      try {
        await refreshOperationalData();
      } on ApiException catch (error) {
        lastError = 'Venta confirmada; no se pudo actualizar el resumen: '
            '${error.message}';
        notifyListeners();
      } on FormatException catch (error) {
        lastError = 'Venta confirmada; respuesta de actualización inválida: '
            '${error.message}';
        notifyListeners();
      }
      if (!sales.any((item) => item.id == sale.id)) {
        sales.insert(0, sale);
        notifyListeners();
      }
      return sale;
    } finally {
      _saleSubmitting = false;
    }
  }

  List<FreshLot> availableLots() => freshLots
      .where((lot) =>
          lot.active &&
          lot.transformable &&
          lot.remainingKg > 0 &&
          _isNotExpired(lot.expiresAt))
      .toList()
    ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));

  void registerProduction({
    required FreshLot lot,
    required double inputKg,
    required double wasteKg,
    required DateTime productionDate,
    required String observations,
  }) {
    if (!lot.active ||
        !lot.transformable ||
        !_isNotExpired(lot.expiresAt) ||
        inputKg <= 0 ||
        inputKg > lot.remainingKg) {
      throw StateError('El lote ya no tiene saldo suficiente.');
    }
    if (wasteKg < 0 || wasteKg >= inputKg) {
      throw StateError('La merma debe ser menor que los kilos procesados.');
    }
    lot.remainingKg -= inputKg;
    freshStockKg = math.max(0, freshStockKg - inputKg).toDouble();
    final number = 1 +
        productionOrders.fold<int>(
          0,
          (highest, order) => math.max(
            highest,
            int.tryParse(order.code.replaceFirst('OP-', '')) ?? 0,
          ),
        );
    final order = ProductionOrder(
      originLotId: lot.id,
      code: 'OP-${number.toString().padLeft(4, '0')}',
      lotCode: lot.code,
      presentation: 'Pendiente de detalle',
      createdAt: productionDate,
      inputKg: inputKg,
      wasteKg: wasteKg,
      outputKg: 0,
      status: 'En proceso',
      responsible: currentUser?.name ?? 'Personal de Bodega',
      observations: observations,
    );
    productionOrders.insert(0, order);
    dashboardUpdatedAt = DateTime.now();
    notifyListeners();
  }

  Future<ProductionOrder> registerProductionOnline({
    required FreshLot lot,
    required double inputKg,
    required double wasteKg,
    required DateTime productionDate,
    required String observations,
  }) async {
    if (!lot.active ||
        !lot.transformable ||
        !_isNotExpired(lot.expiresAt) ||
        inputKg <= 0 ||
        inputKg > lot.remainingKg) {
      throw StateError('El lote ya no tiene saldo suficiente.');
    }
    if (wasteKg < 0 || wasteKg >= inputKg) {
      throw StateError('La merma debe ser menor que los kilos procesados.');
    }
    if (lot.id == null) {
      throw StateError('El lote seleccionado no tiene identificador de API.');
    }
    final formattedDate = _dateOnly(productionDate);
    final started = await api.post('/produccion', {
      'id_lote_origen': lot.id,
      'cantidad_a_procesar': inputKg,
      'merma': wasteKg,
      'fecha_produccion': formattedDate,
      'observaciones': observations,
    });
    final startedBody = started['produccion'];
    if (startedBody is! Map<String, dynamic>) {
      throw const FormatException('Respuesta inválida al iniciar producción.');
    }
    final startedOrder = _productionFromApi(
      startedBody,
      {for (final product in products) product.id: product},
    );
    final index = productionOrders.indexWhere(
      (order) => order.id == startedOrder.id,
    );
    lot.remainingKg -= inputKg;
    freshStockKg = math.max(0, freshStockKg - inputKg).toDouble();
    if (index >= 0) {
      productionOrders[index] = startedOrder;
    } else {
      productionOrders.insert(0, startedOrder);
    }
    dashboardUpdatedAt = DateTime.now();
    notifyListeners();
    await refreshProductionOrders();
    return startedOrder;
  }

  Future<void> updateProduction({
    required ProductionOrder order,
    required FreshLot lot,
    required double inputKg,
    required double wasteKg,
    required DateTime productionDate,
    required String observations,
  }) async {
    if (order.status != 'En proceso') {
      throw StateError('Solo se puede editar una producción en proceso.');
    }
    if (inputKg <= 0 || wasteKg < 0 || wasteKg >= inputKg) {
      throw StateError('Verifica los kilos procesados y la merma.');
    }
    final index = productionOrders.indexWhere(
      (item) => item.id == order.id && item.code == order.code,
    );
    if (index < 0) throw StateError('La orden ya no está disponible.');

    if (isOfflineMode) {
      final previousLot = _originLotFor(order);
      if (previousLot == null) {
        throw StateError('No se encontró el lote de origen.');
      }
      if (!lot.active || !lot.transformable || !_isNotExpired(lot.expiresAt)) {
        throw StateError('El lote debe estar activo y vigente.');
      }
      final available =
          lot.remainingKg + (identical(previousLot, lot) ? order.inputKg : 0);
      if (inputKg > available) {
        throw StateError('El lote no tiene saldo suficiente.');
      }
      if (!identical(previousLot, lot)) {
        previousLot.remainingKg += order.inputKg;
      }
      lot.remainingKg = available - inputKg;
      freshStockKg =
          math.max(0, freshStockKg + order.inputKg - inputKg).toDouble();
      dashboardUpdatedAt = DateTime.now();
      productionOrders[index] = order.copyWith(
        originLotId: lot.id,
        lotCode: lot.code,
        createdAt: productionDate,
        inputKg: inputKg,
        wasteKg: wasteKg,
        observations: observations,
      );
      notifyListeners();
      return;
    }

    final id = order.id;
    if (id == null || lot.id == null) {
      throw StateError('Faltan identificadores para editar la producción.');
    }
    final previousLot = _originLotFor(order);
    final response = await api.put('/produccion/$id', {
      'id_lote_origen': lot.id,
      'fecha_produccion': _dateOnly(productionDate),
      'cantidad_a_procesar': inputKg,
      'merma': wasteKg,
      'observaciones': observations,
    });
    final production = response['produccion'];
    if (production is! Map<String, dynamic>) {
      throw const FormatException('Respuesta inválida al editar producción.');
    }
    if (previousLot != null && previousLot.id == lot.id) {
      lot.remainingKg += order.inputKg - inputKg;
    } else {
      if (previousLot != null) previousLot.remainingKg += order.inputKg;
      lot.remainingKg -= inputKg;
    }
    freshStockKg =
        math.max(0, freshStockKg + order.inputKg - inputKg).toDouble();
    dashboardUpdatedAt = DateTime.now();
    productionOrders[index] = _productionFromApi(
      production,
      {for (final product in products) product.id: product},
    );
    notifyListeners();
    await refreshProductionOrders();
  }

  Future<void> cancelProduction({
    required ProductionOrder order,
    required String reason,
  }) async {
    if (order.status != 'En proceso') {
      throw StateError('Solo se puede eliminar una producción en proceso.');
    }
    final index = productionOrders.indexWhere(
      (item) => item.id == order.id && item.code == order.code,
    );
    if (index < 0) throw StateError('La orden ya no está disponible.');

    if (isOfflineMode) {
      final lot = _originLotFor(order);
      if (lot == null) throw StateError('No se encontró el lote de origen.');
      lot.remainingKg += order.inputKg;
      freshStockKg += order.inputKg;
      dashboardUpdatedAt = DateTime.now();
      productionOrders[index] = order.copyWith(
        status: 'Anulada',
        observations: reason.isEmpty ? order.observations : reason,
      );
      notifyListeners();
      return;
    }
    final id = order.id;
    if (id == null) {
      throw StateError('La orden no tiene identificador de API.');
    }
    final lot = _originLotFor(order);
    await api.post('/produccion/$id/anular', {'observaciones': reason});
    if (lot != null) lot.remainingKg += order.inputKg;
    freshStockKg += order.inputKg;
    dashboardUpdatedAt = DateTime.now();
    productionOrders[index] = order.copyWith(
      status: 'Anulada',
      observations: reason.isEmpty ? order.observations : reason,
    );
    notifyListeners();
    await refreshProductionOrders();
  }

  void addProductionDetailOffline({
    required ProductionOrder order,
    required Product outputProduct,
    required int packageCount,
  }) {
    final weight = outputProduct.weightPerUnitKg;
    if (order.status != 'En proceso' || packageCount < 1 || weight == null) {
      throw StateError('Verifica el estado y la presentación de salida.');
    }
    final nextOutputKg = order.outputKg + packageCount * weight;
    if (nextOutputKg > order.inputKg) {
      throw StateError('La producción supera los kilos procesados.');
    }
    final index = productionOrders.indexWhere(
      (item) => item.id == order.id && item.code == order.code,
    );
    if (index < 0) throw StateError('La orden ya no está disponible.');
    final outputs = [
      ...order.outputs,
      ProductionOutputDetail(
        productId: outputProduct.id,
        productName: outputProduct.presentation,
        quantity: packageCount.toDouble(),
        unit: 'bolsa',
        weightPerUnitKg: weight,
        lotCode: 'P${order.id ?? order.code}-${order.outputs.length + 1}',
      ),
    ];
    productionOrders[index] = order.copyWith(
      outputProductId: order.outputProductId ?? int.tryParse(outputProduct.id),
      presentation: order.outputs.isEmpty
          ? outputProduct.presentation
          : order.presentation,
      outputKg: nextOutputKg,
      outputs: outputs,
    );
    notifyListeners();
  }

  void completeProductionOffline({required ProductionOrder order}) {
    if (order.status != 'En proceso' || order.outputs.isEmpty) {
      throw StateError('Agrega al menos un detalle antes de finalizar.');
    }
    final index = productionOrders.indexWhere(
      (item) => item.id == order.id && item.code == order.code,
    );
    if (index < 0) throw StateError('La orden ya no está disponible.');
    for (final output in order.outputs) {
      final product = products.firstWhere(
        (item) => item.id == output.productId,
        orElse: () => throw StateError('No se encontró el producto de salida.'),
      );
      product.stock += output.quantity;
      frozenStockBags += output.quantity;
    }
    activeLotCount += order.outputs.length;
    dashboardUpdatedAt = DateTime.now();
    productionOrders[index] = order.copyWith(
      wasteKg: order.inputKg - order.outputKg,
      status: 'Finalizada',
      finalizedAt: DateTime.now(),
    );
    notifyListeners();
  }

  void finalizeProductionOffline({
    required ProductionOrder order,
    required Product outputProduct,
    required int packageCount,
  }) {
    addProductionDetailOffline(
      order: order,
      outputProduct: outputProduct,
      packageCount: packageCount,
    );
    completeProductionOffline(
      order: productionOrders.firstWhere((item) => item.code == order.code),
    );
  }

  Future<void> addProductionDetailOnline({
    required ProductionOrder order,
    required Product outputProduct,
    required int packageCount,
    required DateTime expiry,
  }) async {
    final productionId = order.id;
    final productId = int.tryParse(outputProduct.id);
    final weightPerBag = outputProduct.weightPerUnitKg;
    final locationId = _originLotFor(order)?.locationId;
    if (productionId == null ||
        productId == null ||
        weightPerBag == null ||
        locationId == null) {
      throw StateError(
        'La producción requiere identificadores, peso válido y ubicación '
        'heredada del lote de origen.',
      );
    }
    if (order.status != 'En proceso' ||
        packageCount < 1 ||
        order.outputKg + packageCount * weightPerBag > order.inputKg) {
      throw StateError('La cantidad de bolsas supera los kilos disponibles.');
    }
    final formattedExpiry = '${expiry.year.toString().padLeft(4, '0')}-'
        '${expiry.month.toString().padLeft(2, '0')}-'
        '${expiry.day.toString().padLeft(2, '0')}';
    final response = await api.post('/produccion/$productionId/detalles', {
      'id_producto': productId,
      'cantidad_obtenida': packageCount,
      'id_ubicacion': locationId,
      'fecha_vencimiento': formattedExpiry,
    });
    final body = response['produccion'];
    if (body is! Map<String, dynamic>) {
      throw const FormatException(
          'Respuesta inválida al registrar detalle de producción.');
    }
    final updatedOrder = _productionFromApi(
      body,
      {for (final product in products) product.id: product},
    );
    final index =
        productionOrders.indexWhere((item) => item.id == updatedOrder.id);
    if (index >= 0) productionOrders[index] = updatedOrder;
    dashboardUpdatedAt = DateTime.now();
    notifyListeners();
    await refreshProductionOrders();
  }

  Future<void> completeProductionOnline({
    required ProductionOrder order,
  }) async {
    final productionId = order.id;
    if (productionId == null || order.outputs.isEmpty) {
      throw StateError('Agrega al menos un detalle antes de finalizar.');
    }
    final response = await api.post('/produccion/$productionId/finalizar', {});
    final body = response['produccion'];
    if (body is! Map<String, dynamic>) {
      throw const FormatException(
          'Respuesta inválida al finalizar producción.');
    }
    final updatedOrder = _productionFromApi(
      body,
      {for (final product in products) product.id: product},
    );
    final index =
        productionOrders.indexWhere((item) => item.id == updatedOrder.id);
    if (index >= 0) productionOrders[index] = updatedOrder;
    for (final output in updatedOrder.outputs) {
      final product = products.firstWhere(
        (item) => item.id == output.productId,
        orElse: () => throw StateError('No se encontró el producto de salida.'),
      );
      product.stock += output.quantity;
      frozenStockBags += output.quantity;
    }
    activeLotCount += updatedOrder.outputs.length;
    dashboardUpdatedAt = DateTime.now();
    notifyListeners();
    await refreshProductionOrders();
  }

  Future<void> finalizeProductionOnline({
    required ProductionOrder order,
    required Product outputProduct,
    required int packageCount,
    required DateTime expiry,
  }) async {
    await addProductionDetailOnline(
      order: order,
      outputProduct: outputProduct,
      packageCount: packageCount,
      expiry: expiry,
    );
    await completeProductionOnline(
      order: productionOrders.firstWhere((item) => item.id == order.id),
    );
  }

  FreshLot? _originLotFor(ProductionOrder order) {
    for (final lot in freshLots) {
      if (order.originLotId != null
          ? lot.id == order.originLotId
          : lot.code == order.lotCode) {
        return lot;
      }
    }
    return null;
  }

  bool _isNotExpired(DateTime expiry) {
    final today = DateTime.now();
    return !DateTime(expiry.year, expiry.month, expiry.day)
        .isBefore(DateTime(today.year, today.month, today.day));
  }

  String _dateOnly(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Sale completeSale({
    required String customerName,
    required String customerType,
    required double discount,
    required double taxRate,
    required String paymentMethod,
    required String paymentReference,
  }) {
    if (cart.isEmpty) throw StateError('Agrega productos antes de cobrar.');
    if (discount < 0 || discount > subtotal) {
      throw StateError('El descuento no puede superar el subtotal.');
    }
    final quantitiesByProduct = <String, double>{};
    final quantitiesByLot = <int, double>{};
    for (final line in cart) {
      quantitiesByProduct.update(
        line.product.id,
        (quantity) => quantity + line.quantity,
        ifAbsent: () => line.quantity,
      );
      if (line.lotId != null) {
        quantitiesByLot.update(
          line.lotId!,
          (quantity) => quantity + line.quantity,
          ifAbsent: () => line.quantity,
        );
      }
    }
    for (final line in cart) {
      if (quantitiesByProduct[line.product.id]! > stockFor(line.product)) {
        throw StateError('Stock insuficiente para ${line.product.name}.');
      }
    }
    for (final entry in quantitiesByLot.entries) {
      final lot = saleLots.where((item) => item.id == entry.key);
      if (lot.isEmpty || entry.value > lot.first.remainingQuantity) {
        throw StateError('El saldo del lote cambió; revisa la orden.');
      }
    }

    final saleSubtotal = subtotal;
    final tax = (saleSubtotal - discount) * taxRate;
    final total = saleSubtotal - discount + tax;
    final saleLines = cart
        .map(
          (line) => SaleLine(
            name: line.product.name,
            presentation: line.product.presentation,
            quantity: line.quantity,
            unit: line.product.unit,
            unitPrice: line.product.priceFor(customerType),
            subtotal: line.quantity * line.product.priceFor(customerType),
            lotId: line.lotId,
            lotCode: line.lotCode,
          ),
        )
        .toList();

    // El inventario se consume por vencimiento más próximo (FEFO).
    final inventoryLines = [
      ...cart.where((line) => line.lotId != null),
      ...cart.where((line) => line.lotId == null),
    ];
    for (final line in inventoryLines) {
      if (line.lotId != null) {
        final saleLot = saleLots.firstWhere((lot) => lot.id == line.lotId);
        saleLot.remainingQuantity -= line.quantity;
        final freshLot = freshLots.where((lot) => lot.id == line.lotId);
        if (freshLot.isNotEmpty) {
          freshLot.first.remainingKg -= line.quantity;
        } else if (line.product.type == StrawberryType.frozen) {
          line.product.stock -= line.quantity;
        }
        continue;
      }
      if (line.product.type == StrawberryType.fresh) {
        var remaining = line.quantity;
        final lots = freshLots
            .where(
              (lot) =>
                  lot.active &&
                  lot.productId == line.product.id &&
                  _isNotExpired(lot.expiresAt),
            )
            .toList()
          ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
        for (final lot in lots) {
          final consumed =
              remaining < lot.remainingKg ? remaining : lot.remainingKg;
          lot.remainingKg -= consumed;
          final saleLot = saleLots.where((saleLot) => saleLot.id == lot.id);
          if (saleLot.isNotEmpty) {
            saleLot.first.remainingQuantity -= consumed;
          }
          remaining -= consumed;
          if (remaining <= 0) break;
        }
      } else {
        line.product.stock -= line.quantity;
        var remaining = line.quantity;
        for (final lot in availableSaleLots(line.product)) {
          final consumed = remaining < lot.remainingQuantity
              ? remaining
              : lot.remainingQuantity;
          lot.remainingQuantity -= consumed;
          remaining -= consumed;
          if (remaining <= 0) break;
        }
      }
    }

    final number = 1059 + sales.length;
    final sale = Sale(
      number: 'V-${number.toString()}',
      createdAt: DateTime.now(),
      customerName: customerName,
      customerType: customerType,
      lines: saleLines,
      subtotal: saleSubtotal,
      discount: discount,
      tax: tax,
      total: total,
      paymentMethod: paymentMethod,
      paymentReference: paymentReference,
    );
    sales.insert(0, sale);
    cart.clear();
    this.customerType = customerType;
    notifyListeners();
    return sale;
  }

  Product _productFromApi(Map<String, dynamic> row) {
    final productId = _requiredString(row['id_producto'], 'id_producto');
    final presentation = _requiredString(row['presentacion'], 'presentacion');
    final category = _string(row['nombre_categoria']);
    final typeName = _requiredString(row['tipo_producto'], 'tipo_producto');
    final type = switch (typeName) {
      'Fresca' => StrawberryType.fresh,
      'Congelada' => StrawberryType.frozen,
      _ => throw FormatException('Tipo de producto no reconocido: $typeName'),
    };
    return Product(
      id: productId,
      name: category.isEmpty ? presentation : category,
      type: type,
      presentation: presentation,
      priceDetal: _number(row['precio_venta_detal']),
      priceWholesale: _number(row['precio_venta_mayorista']),
      stock: _number(row['stock_vendible']),
      weightPerUnitKg: _nullableNumber(row['peso_unidad_kg']),
      category: category,
    );
  }

  FreshLot _freshLotFromApi(Map<String, dynamic> row) {
    final expiryValue = DateTime.tryParse(
      _requiredString(row['fecha_vencimiento'], 'fecha_vencimiento'),
    );
    if (expiryValue == null) {
      throw const FormatException('Fecha de vencimiento de lote inválida.');
    }
    return FreshLot(
      id: _requiredInt(row['id_lote'], 'id_lote'),
      code: _requiredString(row['numero_lote'], 'numero_lote'),
      productId: _requiredString(row['id_producto'], 'id_producto'),
      grade: _string(row['presentacion']),
      expiresAt: expiryValue.toLocal(),
      remainingKg: _number(row['cantidad_disponible']),
      active: _boolean(row['estado']),
      transformable: _boolean(row['es_transformable']),
      locationId: _nullableInt(row['id_ubicacion']),
    );
  }

  SaleLot _saleLotFromApi(Map<String, dynamic> row) {
    final expiryValue = DateTime.tryParse(
      _requiredString(row['fecha_vencimiento'], 'fecha_vencimiento'),
    );
    if (expiryValue == null) {
      throw const FormatException('Fecha de vencimiento de lote inválida.');
    }
    return SaleLot(
      id: _requiredInt(row['id_lote'], 'id_lote'),
      code: _requiredString(row['numero_lote'], 'numero_lote'),
      productId: _requiredString(row['id_producto'], 'id_producto'),
      expiresAt: expiryValue.toLocal(),
      remainingQuantity: _number(row['cantidad_disponible']),
      active: _boolean(row['estado']),
    );
  }

  ProductionOrder _productionFromApi(
    Map<String, dynamic> row,
    Map<String, Product> productsById,
  ) {
    final outputItems = _objects(row['productos_obtenidos']);
    final outputs = outputItems.map((item) {
      final expiryValue = item['fecha_vencimiento'];
      final expiresAt =
          expiryValue == null ? null : DateTime.tryParse('$expiryValue');
      if (expiryValue != null && expiresAt == null) {
        throw const FormatException(
            'Vencimiento de producto obtenido inválido.');
      }
      return ProductionOutputDetail(
        id: _nullableInt(item['id_detalle_produccion']),
        productId: _requiredInt(item['id_producto'], 'id_producto').toString(),
        productName: _string(item['producto']),
        quantity: _number(item['cantidad_obtenida']),
        unit: _string(item['unidad_medida']),
        weightPerUnitKg: _nullableNumber(item['peso_unidad_kg']),
        lotId: _nullableInt(item['id_lote']),
        lotCode: _string(item['numero_lote']),
        expiresAt: expiresAt?.toLocal(),
        locationId: _nullableInt(item['id_ubicacion']),
      );
    }).toList(growable: false);
    final outputProductId = outputItems.isEmpty
        ? null
        : _nullableInt(outputItems.first['id_producto']);
    final outputProduct = outputProductId == null
        ? null
        : productsById[outputProductId.toString()];
    final outputKg = outputItems.fold<double>(0, (total, item) {
      final itemProduct = productsById[_string(item['id_producto'])];
      return total +
          _number(item['cantidad_obtenida']) *
              (_nullableNumber(item['peso_unidad_kg']) ??
                  itemProduct?.weightPerUnitKg ??
                  0);
    });
    final id = _requiredInt(row['id_produccion'], 'id_produccion');
    final date = DateTime.tryParse(
      _requiredString(row['fecha_produccion'], 'fecha_produccion'),
    );
    if (date == null) {
      throw const FormatException('Fecha de producción inválida.');
    }
    final finalizedValue = row['fecha_finalizacion'];
    final finalizedAt = finalizedValue == null
        ? null
        : DateTime.tryParse('$finalizedValue')?.toLocal();
    if (finalizedValue != null && finalizedAt == null) {
      throw const FormatException('Fecha de finalización inválida.');
    }
    return ProductionOrder(
      id: id,
      originLotId: _nullableInt(row['id_lote_origen']),
      outputProductId: outputProductId,
      code: 'OP-${id.toString().padLeft(4, '0')}',
      lotCode: _string(row['numero_lote_origen']),
      presentation: outputProduct?.presentation ??
          (outputItems.isEmpty
              ? 'Pendiente de finalizar'
              : _string(outputItems.first['producto'])),
      createdAt: date.toLocal(),
      inputKg: _number(row['cantidad_a_procesar']),
      wasteKg: row['merma'] == null ? 0 : _number(row['merma']),
      outputKg: outputKg,
      status: _requiredString(row['estado'], 'estado'),
      responsible: '${_string(row['usuario_nombre'])} '
              '${_string(row['usuario_apellido'])}'
          .trim(),
      outputs: outputs,
      observations: _string(row['observaciones']),
      finalizedAt: finalizedAt,
    );
  }

  Sale _saleFromApi(
    Map<String, dynamic> row,
    Map<String, Product> productsById,
  ) {
    final id = _requiredInt(row['id_venta'], 'id_venta');
    final customerDocument = _string(row['numero_documento']);
    final customer = customers.where(
      (item) => item.document == customerDocument,
    );
    final items = _objects(row['items']).map((item) {
      final product = productsById[_string(item['id_producto'])];
      final quantity = _number(item['cantidad']);
      final price = _number(item['precio_unitario']);
      return SaleLine(
        name: product?.name ?? _string(item['producto']),
        presentation: product?.presentation ?? _string(item['producto']),
        quantity: quantity,
        unit: _string(item['unidad_medida']),
        unitPrice: price,
        subtotal: quantity * price,
        lotId: _nullableInt(item['id_lote']),
        lotCode: _string(item['numero_lote']),
      );
    }).toList();
    final saleDate = DateTime.tryParse(
      _requiredString(row['fecha_venta'], 'fecha_venta'),
    )?.toLocal();
    if (saleDate == null) {
      throw const FormatException('Fecha de venta inválida.');
    }
    return Sale(
      id: id,
      number: 'V-${id.toString().padLeft(4, '0')}',
      createdAt: saleDate,
      customerName: customer.isEmpty ? customerDocument : customer.first.name,
      customerType: _string(row['tipo_venta']),
      lines: items,
      subtotal: items.fold(0, (sum, line) => sum + line.subtotal),
      discount: _number(row['descuento_total']),
      tax: _number(row['iva']),
      total: _number(row['total_pagar']),
      paymentMethod: 'No registrado por el backend',
      paymentReference: '',
      status: _string(row['estado']).isEmpty
          ? 'Registrada'
          : _string(row['estado']),
      cancellationReason: _string(row['motivo_anulacion']),
    );
  }

  double _stockForType(List<Map<String, dynamic>> rows, String type) {
    for (final row in rows) {
      if (_string(row['tipo_producto']) == type) {
        return _number(row['stock_vendible']);
      }
    }
    return 0;
  }

  static List<Map<String, dynamic>> _objects(dynamic value) {
    if (value is! List) {
      throw const FormatException(
          'La respuesta del servidor no contiene una lista.');
    }
    return value.map((item) {
      if (item is! Map) {
        throw const FormatException(
            'El servidor devolvió un elemento inválido.');
      }
      return Map<String, dynamic>.from(item);
    }).toList();
  }

  static String _string(dynamic value) => value?.toString() ?? '';

  static String _requiredString(dynamic value, String field) {
    final result = _string(value);
    if (result.isEmpty) {
      throw FormatException('La respuesta no contiene el campo $field.');
    }
    return result;
  }

  static int _requiredInt(dynamic value, String field) {
    final result = int.tryParse(_string(value));
    if (result == null) {
      throw FormatException('El campo $field no es un entero válido.');
    }
    return result;
  }

  static int? _nullableInt(dynamic value) {
    if (value == null) return null;
    final result = int.tryParse(_string(value));
    if (result == null) {
      throw FormatException('Valor entero inválido: $value');
    }
    return result;
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    final result = double.tryParse(_string(value));
    if (result == null) {
      throw FormatException('Valor numérico inválido: $value');
    }
    return result;
  }

  static double? _nullableNumber(dynamic value) {
    if (value == null) return null;
    return _number(value);
  }

  static bool _boolean(dynamic value) {
    if (value is bool) return value;
    if (value == 'true' || value == 1) return true;
    if (value == 'false' || value == 0) return false;
    throw FormatException('Valor booleano inválido: $value');
  }
}
