import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api/api_client.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class OrderCheckoutScreen extends StatefulWidget {
  const OrderCheckoutScreen({
    super.key,
    required this.controller,
  });
  final PosController controller;

  @override
  State<OrderCheckoutScreen> createState() => _OrderCheckoutScreenState();
}

class _OrderCheckoutScreenState extends State<OrderCheckoutScreen> {
  final _discount = TextEditingController(text: '0');
  final _cashReceived = TextEditingController();
  final _reference = TextEditingController();
  Customer? _customer;
  late String _saleType;
  late double _taxRate;
  String _paymentMethod = 'Efectivo';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final customer in widget.controller.customers) {
      if (customer.type == widget.controller.customerType) {
        _customer = customer;
        break;
      }
    }
    _customer ??= widget.controller.customers.isEmpty
        ? null
        : widget.controller.customers.first;
    _saleType = widget.controller.customerType;
    _taxRate = widget.controller.saleDraftTaxRate;
    _discount.text = widget.controller.saleDraftDiscount.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _discount.dispose();
    _cashReceived.dispose();
    _reference.dispose();
    super.dispose();
  }

  double get _discountValue =>
      double.tryParse(_discount.text.replaceAll(',', '.')) ?? 0;
  double get _subtotal => widget.controller.subtotal;
  double get _tax =>
      (_subtotal - _discountValue > 0 ? _subtotal - _discountValue : 0) *
      _taxRate;
  double get _total =>
      (_subtotal - _discountValue > 0 ? _subtotal - _discountValue : 0) + _tax;
  double get _change =>
      (double.tryParse(_cashReceived.text.replaceAll(',', '.')) ?? 0) - _total;

  Future<void> _addCustomer() async {
    final customer = await showDialog<Customer>(
      context: context,
      builder: (_) => const _QuickCustomerDialog(),
    );
    if (customer == null || !mounted) return;
    try {
      final saved = await widget.controller.saveCustomer(customer);
      if (!mounted) return;
      setState(() {
        _customer = saved;
        _saleType = saved.type;
      });
    } on ApiException catch (error) {
      _message(error.message);
    } on ApiUnavailableException catch (error) {
      _message(error.message);
    } on FormatException catch (error) {
      _message('Respuesta inválida: ${error.message}');
    }
  }

  Future<void> _confirmSale() async {
    if (_saving) return;
    final customer = _customer;
    if (customer == null) {
      _message('Registra o selecciona un cliente antes de cobrar.');
      return;
    }
    if (_discountValue < 0 || _discountValue > _subtotal) {
      _message('El descuento no puede superar el subtotal.');
      return;
    }
    if (_paymentMethod == 'Efectivo' &&
        (double.tryParse(_cashReceived.text.replaceAll(',', '.')) ?? 0) <
            _total) {
      _message('El efectivo recibido debe cubrir el total.');
      return;
    }
    if (_paymentMethod == 'Transferencia / Nequi' &&
        _reference.text.trim().isEmpty) {
      _message('Ingresa la referencia de la transferencia.');
      return;
    }

    setState(() => _saving = true);
    try {
      final sale = await widget.controller.submitSale(
        customerDocument: customer.document,
        customerName: customer.name,
        customerType: _saleType,
        discount: _discountValue,
        taxRate: _taxRate,
        paymentMethod: _paymentMethod,
        paymentReference: _paymentMethod == 'Efectivo'
            ? 'Recibido ${formatCop(double.tryParse(_cashReceived.text.replaceAll(',', '.')) ?? 0)}'
            : _reference.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ReceiptScreen(sale: sale),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        _message(error.statusCode >= 500
            ? 'No se pudo registrar la venta. Inténtalo de nuevo.'
            : error.message);
      }
    } on ApiUnavailableException {
      if (mounted) {
        setState(() => _saving = false);
        _message(
          'No se pudo confirmar la venta. La orden se conserva; verifica el historial antes de intentar nuevamente.',
        );
      }
    } on FormatException {
      if (mounted) {
        setState(() => _saving = false);
        _message('No se pudo registrar la venta. Inténtalo de nuevo.');
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        _message(error.message);
      }
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _adjustCartLine(CartLine line, double amount) {
    final nextQuantity = line.quantity + amount;
    if (nextQuantity <= 0) {
      widget.controller.removeFromCart(line);
      return;
    }
    try {
      widget.controller.setCartLineQuantity(line, nextQuantity);
    } on StateError catch (error) {
      _message(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Detalle venta')),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeading(
                        'Detalle venta',
                        subtitle: '# Venta · número asignado al finalizar.',
                      ),
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.receipt_long_outlined),
                          title: Text('# Pendiente'),
                          subtitle: Text(
                            'Se asigna automáticamente al confirmar.',
                          ),
                          trailing: StatusBadge('Borrador'),
                        ),
                      ),
                      if (widget.controller.cart.isEmpty)
                        const EmptyState(
                          icon: Icon(Icons.shopping_basket_outlined),
                          title: 'Orden vacía',
                          message:
                              'Regresa al punto de venta y agrega productos.',
                        )
                      else
                        ...widget.controller.cart.map((line) {
                          final unitPrice = line.product.priceFor(_saleType);
                          final increment =
                              line.product.type == StrawberryType.fresh
                                  ? 0.5
                                  : 1.0;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              line.product.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              'Lote: ${line.lotCode.isEmpty ? 'Automático · FEFO' : line.lotCode}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                            Text(
                                              '${line.quantity.toStringAsFixed(2)} ${line.product.unit} × ${formatCop(unitPrice)}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        formatCop(line.quantity * unitPrice),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontFamily: 'Outfit',
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 18),
                                  Row(
                                    children: [
                                      IconButton(
                                        tooltip: 'Disminuir cantidad',
                                        onPressed: () => _adjustCartLine(
                                          line,
                                          -increment,
                                        ),
                                        icon: const Icon(
                                            Icons.remove_circle_outline),
                                      ),
                                      Text(
                                        '${line.quantity.toStringAsFixed(2)} ${line.product.unit}',
                                      ),
                                      IconButton(
                                        tooltip: 'Aumentar cantidad',
                                        onPressed: () => _adjustCartLine(
                                          line,
                                          increment,
                                        ),
                                        icon: const Icon(
                                            Icons.add_circle_outline),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: 'Eliminar detalle',
                                        onPressed: () => widget.controller
                                            .removeFromCart(line),
                                        icon: const Icon(Icons.delete_outline),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar detalle'),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Expanded(
                            child: SectionHeading(
                              'Cliente',
                              subtitle: 'El tipo define la tarifa sugerida.',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addCustomer,
                            icon: const Icon(Icons.person_add_alt_1),
                            label: const Text('Nuevo'),
                          ),
                        ],
                      ),
                      DropdownButtonFormField<Customer>(
                        key: ValueKey(_customer?.document),
                        initialValue: _customer,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Cliente existente',
                          hintText: 'Selecciona o registra un cliente',
                        ),
                        items: widget.controller.customers
                            .map((customer) => DropdownMenuItem(
                                  value: customer,
                                  child: Text(
                                    '${customer.name} · ${customer.type}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: (customer) {
                          if (customer == null) return;
                          setState(() {
                            _customer = customer;
                            _saleType = customer.type;
                          });
                          widget.controller.setCustomerType(customer.type);
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: ValueKey(_saleType),
                        initialValue: _saleType,
                        decoration:
                            const InputDecoration(labelText: 'Tipo de venta'),
                        items: const ['Detal', 'Mayorista']
                            .map((type) => DropdownMenuItem(
                                  value: type,
                                  child: Text(type),
                                ))
                            .toList(),
                        onChanged: (type) {
                          if (type == null) return;
                          setState(() {
                            _saleType = type;
                          });
                          widget.controller.setCustomerType(type);
                        },
                      ),
                      const SizedBox(height: 16),
                      const SectionHeading('Resumen de pago'),
                      _moneyLine('Subtotal', _subtotal),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _discount,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) {
                          widget.controller
                              .setSaleDraftDiscount(_discountValue);
                          setState(() {});
                        },
                        decoration: const InputDecoration(
                          labelText: 'Descuento',
                          prefixText: '\$ ',
                        ),
                      ),
                      const SizedBox(height: 8),
                      _moneyLine(
                        'IVA (${(_taxRate * 100).toStringAsFixed(0)}%)',
                        _tax,
                      ),
                      const Divider(height: 22),
                      _moneyLine('Total', _total, strong: true),
                      const SizedBox(height: 16),
                      const SectionHeading('Método de pago'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _paymentChip('Efectivo', Icons.payments_outlined),
                          _paymentChip('Transferencia / Nequi',
                              Icons.account_balance_outlined),
                          _paymentChip('Datáfono', Icons.credit_card_outlined),
                        ],
                      ),
                      if (_paymentMethod == 'Efectivo') ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _cashReceived,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Efectivo recibido',
                            prefixText: '\$ ',
                          ),
                        ),
                        const SizedBox(height: 8),
                        _moneyLine(
                          'Vueltas',
                          _change > 0 ? _change : 0,
                          color: context.appStatus.successText,
                        ),
                      ],
                      if (_paymentMethod == 'Transferencia / Nequi') ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _reference,
                          decoration: const InputDecoration(
                            labelText: 'Referencia de pago',
                            prefixIcon: Icon(Icons.tag),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: ElevatedButton(
                    onPressed: _saving || widget.controller.cart.isEmpty
                        ? null
                        : _confirmSale,
                    child: Text(_saving ? 'Finalizando...' : 'Finalizar venta'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moneyLine(String label, double value,
      {bool strong = false, Color? color}) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: TextStyle(
              color: color ??
                  (strong ? colors.onSurface : colors.onSurfaceVariant),
              fontSize: strong ? 14 : 13,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            )),
        Text(
          formatCop(value),
          style: TextStyle(
            fontFamily: 'Outfit',
            fontVariations: [
              FontVariation('wght', strong ? 800 : 600),
            ],
            color: color ?? colors.onSurface,
            fontSize: strong ? 20 : 15,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _paymentChip(String value, IconData icon) => ChoiceChip(
        selected: _paymentMethod == value,
        avatar: Icon(icon, size: 18),
        label: Text(value == 'Transferencia / Nequi' ? 'Transferencia' : value),
        onSelected: (_) => setState(() => _paymentMethod = value),
      );
}

class _QuickCustomerDialog extends StatefulWidget {
  const _QuickCustomerDialog();

  @override
  State<_QuickCustomerDialog> createState() => _QuickCustomerDialogState();
}

class _QuickCustomerDialogState extends State<_QuickCustomerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _document = TextEditingController();
  final _phone = TextEditingController();
  String _type = 'Detal';

  @override
  void dispose() {
    _name.dispose();
    _document.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Registro rápido de cliente'),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration:
                    const InputDecoration(labelText: 'Nombre / razón social'),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Campo obligatorio.' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _document,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Documento'),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Campo obligatorio.' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Teléfono (opcional)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Tipo de cliente'),
                items: const ['Detal', 'Mayorista']
                    .map((value) =>
                        DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(() => _type = value ?? 'Detal'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (!_formKey.currentState!.validate()) return;
              Navigator.pop(
                context,
                Customer(
                  name: _name.text.trim(),
                  document: _document.text.trim(),
                  phone: _phone.text.trim(),
                  type: _type,
                ),
              );
            },
            child: const Text('Guardar cliente'),
          ),
        ],
      );
}

class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key, required this.sale});
  final Sale sale;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  String get _receiptText {
    final sale = widget.sale;
    final lines = sale.lines.map((line) {
      return '${line.name} (${line.presentation})\n'
          '  Lote: ${line.lotCode.isEmpty ? 'Asignación FEFO' : line.lotCode}\n'
          '  ${line.quantity.toStringAsFixed(2)} ${line.unit} x ${formatCop(line.unitPrice)} = ${formatCop(line.subtotal)}';
    }).join('\n');
    return 'FRESAS DEL ORIENTE\nComercializadora · Plaza Minorista\n'
        'Comprobante ${sale.number}\n${formatDateTime(sale.createdAt)}\n'
        'Cliente: ${sale.customerName} (${sale.customerType})\n'
        '--------------------------------\n$lines\n'
        'Subtotal: ${formatCop(sale.subtotal)}\n'
        'Descuento: ${formatCop(sale.discount)}\n'
        'IVA: ${formatCop(sale.tax)}\n'
        'TOTAL: ${formatCop(sale.total)}\n'
        'Pago: ${sale.paymentMethod}\n'
        '${sale.paymentReference.isEmpty ? '' : 'Referencia: ${sale.paymentReference}\n'}'
        '¡Gracias por tu compra!';
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comprobante de venta'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: context.appStatus.successBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Icon(Icons.check_circle,
                        color: context.appStatus.successText, size: 38),
                    const SizedBox(height: 8),
                    Text('Venta registrada',
                        style: TextStyle(
                            color: context.appStatus.successText,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    Text('${sale.number} · ${formatCop(sale.total)}'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const SectionHeading('Vista previa de tirilla'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(
                    _receiptText,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      height: 1.45,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _receiptText));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Comprobante copiado para compartir.')),
                    );
                  }
                },
                icon: const Icon(Icons.share_outlined),
                label: const Text('Copiar / compartir comprobante'),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () =>
                    Navigator.of(context)..popUntil((route) => route.isFirst),
                child: const Text('Volver al punto de venta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
