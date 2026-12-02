import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'pos_screen.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key, required this.controller});
  final PosController controller;

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final _search = TextEditingController();
  String _filter = 'Todas';
  bool _showHistory = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.refreshSales();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() => widget.controller.refreshSales();

  Future<void> _register() async {
    final draft = await showDialog<_SaleDraft>(
      context: context,
      builder: (_) => const _SaleSetupDialog(),
    );
    if (draft == null || !mounted) return;
    widget.controller.configureSaleDraft(
      type: draft.type,
      discount: draft.discount,
      taxRate: draft.taxRate,
    );
    setState(() => _showHistory = false);
  }

  Future<void> _showDetails(Sale sale) => showDialog<void>(
        context: context,
        builder: (_) => _SaleDetailsDialog(sale: sale),
      );

  Future<void> _annul(Sale sale) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CancelSaleDialog(sale: sale),
    );
    if (reason == null || !mounted) return;
    try {
      await widget.controller.cancelSale(sale: sale, reason: reason);
      if (mounted) _showMessage('Venta anulada y stock repuesto.');
    } on ApiException catch (error) {
      _showMessage(error.statusCode >= 500
          ? 'No se pudo anular la venta. Inténtalo de nuevo.'
          : error.message);
    } on ApiUnavailableException {
      _showMessage('No se pudo anular la venta. Inténtalo de nuevo.');
    } on StateError catch (error) {
      _showMessage(error.message);
    } on FormatException {
      _showMessage('No se pudo anular la venta. Inténtalo de nuevo.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeading(
                    'Ventas',
                    subtitle: 'Punto de venta e historial de comprobantes.',
                    icon: Icon(Icons.shopping_cart_outlined),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Punto de venta'),
                        icon: Icon(Icons.shopping_cart_outlined),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Historial'),
                        icon: Icon(Icons.receipt_long_outlined),
                      ),
                    ],
                    selected: {_showHistory},
                    onSelectionChanged: (value) =>
                        setState(() => _showHistory = value.first),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _showHistory
                  ? _buildHistory(context)
                  : PosScreen(
                      controller: widget.controller,
                      onConfigureSale: _register,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHistory(BuildContext context) {
    final term = _search.text.trim().toLowerCase();
    final sales = widget.controller.sales.where((sale) {
      final matchesStatus = _filter == 'Todas' || sale.status == _filter;
      final matchesSearch =
          '${sale.number} ${sale.customerName} ${sale.customerType} '
                  '${sale.status}'
              .toLowerCase()
              .contains(term);
      return matchesStatus && matchesSearch;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Buscar por venta o cliente',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _filter,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Filtrar por estado'),
                items: const ['Todas', 'Registrada', 'Anulada']
                    .map((status) => DropdownMenuItem(
                          value: status,
                          child: Text(status),
                        ))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _filter = value);
                },
              ),
              if (widget.controller.salesLoading && sales.isEmpty)
                const SizedBox(
                  height: 220,
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (widget.controller.salesError != null)
                  _SalesLoadError(onRetry: _refresh),
                if (sales.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: EmptyState(
                      icon: const Icon(Icons.shopping_cart_outlined),
                      title: term.isEmpty
                          ? 'Sin ventas registradas'
                          : 'No hay coincidencias',
                      message: term.isEmpty
                          ? 'Inicia una venta para verla en este historial.'
                          : 'Prueba con otro número de venta o cliente.',
                    ),
                  )
                else ...[
                  if (widget.controller.salesLoading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: LinearProgressIndicator(),
                    ),
                  ...sales.map(_saleCard),
                ],
              ],
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 14,
          child: FloatingActionButton.extended(
            heroTag: 'new-sale',
            onPressed: _register,
            icon: const Icon(Icons.add),
            label: const Text('Registrar venta'),
          ),
        ),
      ],
    );
  }

  Widget _saleCard(Sale sale) {
    final canCancel = sale.status != 'Anulada' &&
        !widget.controller.isOfflineMode &&
        sale.id != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '# ${sale.number}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusBadge(sale.status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              sale.customerName,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            _SaleInfoRow(
              label: 'Fecha',
              value: formatDateTime(sale.createdAt),
            ),
            _SaleInfoRow(label: 'Tipo venta', value: sale.customerType),
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Total venta',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Text(
                  formatCop(sale.total),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: 'Outfit',
                    fontVariations: const [FontVariation('wght', 700)],
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Ver detalle',
                  onPressed: () => _showDetails(sale),
                  icon: const Icon(Icons.visibility_outlined),
                  style: IconButton.styleFrom(
                    foregroundColor: AppTokens.detailBlue,
                  ),
                ),
                const IconButton(
                  tooltip: 'Ingresar detalle',
                  onPressed: null,
                  icon: Icon(Icons.add_circle_outline),
                  style: ButtonStyle(
                    foregroundColor:
                        WidgetStatePropertyAll(AppTokens.actionGreen),
                  ),
                ),
                const IconButton(
                  tooltip: 'Editar venta',
                  onPressed: null,
                  icon: Icon(Icons.edit_outlined),
                  style: ButtonStyle(
                    foregroundColor:
                        WidgetStatePropertyAll(AppTokens.editAmber),
                  ),
                ),
                IconButton(
                  tooltip: 'Anular venta',
                  onPressed: canCancel ? () => _annul(sale) : null,
                  icon: const Icon(Icons.delete_outline),
                  style: IconButton.styleFrom(
                    foregroundColor: AppTokens.error,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SaleDraft {
  const _SaleDraft({
    required this.type,
    required this.discount,
    required this.taxRate,
  });

  final String type;
  final double discount;
  final double taxRate;
}

class _SaleSetupDialog extends StatefulWidget {
  const _SaleSetupDialog();

  @override
  State<_SaleSetupDialog> createState() => _SaleSetupDialogState();
}

class _SaleSetupDialogState extends State<_SaleSetupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _taxRate = TextEditingController(text: '19');
  final _discount = TextEditingController(text: '0');
  String _type = 'Detal';

  @override
  void dispose() {
    _taxRate.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Registrar venta'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _ReadOnlySaleField(
                    label: '# Venta',
                    value: 'Autogenerado al confirmar',
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: 'Tipo venta'),
                    items: const ['Detal', 'Mayorista']
                        .map((type) =>
                            DropdownMenuItem(value: type, child: Text(type)))
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _type = value ?? 'Detal'),
                  ),
                  const SizedBox(height: 10),
                  const _ReadOnlySaleField(
                    label: 'Fecha venta',
                    value: 'Fecha actual al registrar',
                    icon: Icons.calendar_today_outlined,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _taxRate,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'IVA',
                      suffixText: '%',
                    ),
                    validator: (value) {
                      final rate = _number(value);
                      if (rate == null || rate < 0 || rate > 100) {
                        return 'Ingresa un porcentaje entre 0 y 100.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _discount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Descuento',
                      prefixText: '\$ ',
                      helperText: 'Valor en COP; se valida contra el subtotal.',
                    ),
                    validator: (value) {
                      final discount = _number(value);
                      if (discount == null || discount < 0) {
                        return 'Ingresa un descuento válido.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  const _ReadOnlySaleField(
                    label: 'Total a pagar',
                    value: 'Se calcula al ingresar los productos',
                    icon: Icons.calculate_outlined,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (_formKey.currentState?.validate() != true) return;
              Navigator.pop(
                context,
                _SaleDraft(
                  type: _type,
                  discount: _number(_discount.text)!,
                  taxRate: _number(_taxRate.text)! / 100,
                ),
              );
            },
            child: const Text('Continuar a detalles'),
          ),
        ],
      );
}

class _ReadOnlySaleField extends StatelessWidget {
  const _ReadOnlySaleField({
    required this.label,
    required this.value,
    this.icon,
  });

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
        child: Text(value),
      );
}

class _SaleDetailsDialog extends StatelessWidget {
  const _SaleDetailsDialog({required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Detalle ${sale.number}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StatusBadge(sale.status),
                    StatusBadge(sale.customerType),
                  ],
                ),
                const SizedBox(height: 12),
                _SaleInfoRow(
                    label: 'Fecha', value: formatDateTime(sale.createdAt)),
                _SaleInfoRow(label: 'Cliente', value: sale.customerName),
                _SaleInfoRow(
                    label: 'Número de productos',
                    value: '${sale.lines.length}'),
                const Divider(height: 22),
                if (sale.lines.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Esta venta no contiene detalles disponibles.'),
                  )
                else
                  ...sale.lines.map(
                    (line) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        title: Text(line.name),
                        subtitle: Text(
                          'Lote: ${line.lotCode.isEmpty ? 'No disponible' : line.lotCode}\n'
                          '${line.quantity.toStringAsFixed(2)} ${line.unit} × ${formatCop(line.unitPrice)}',
                        ),
                        trailing: Text(
                          formatCop(line.subtotal),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 22),
                _SaleMoneyRow(label: 'Subtotal', amount: sale.subtotal),
                _SaleMoneyRow(label: 'Descuento', amount: -sale.discount),
                _SaleMoneyRow(label: 'IVA', amount: sale.tax),
                const Divider(),
                _SaleMoneyRow(
                  label: 'Total a pagar',
                  amount: sale.total,
                  strong: true,
                ),
                if (sale.cancellationReason.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Motivo de anulación',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(sale.cancellationReason),
                ],
                const SizedBox(height: 12),
                Text(
                  'Las ventas confirmadas no se editan. Para corregir una, anúlala con motivo y registra una nueva.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      );
}

class _CancelSaleDialog extends StatefulWidget {
  const _CancelSaleDialog({required this.sale});
  final Sale sale;

  @override
  State<_CancelSaleDialog> createState() => _CancelSaleDialogState();
}

class _CancelSaleDialogState extends State<_CancelSaleDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Anular ${widget.sale.number}?'),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('El stock de esta venta se repondrá.'),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reason,
                maxLength: 200,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Motivo de anulación',
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return 'El motivo es obligatorio.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () {
              if (_formKey.currentState?.validate() != true) return;
              Navigator.pop(context, _reason.text.trim());
            },
            child: const Text('Confirmar anulación'),
          ),
        ],
      );
}

class _SaleInfoRow extends StatelessWidget {
  const _SaleInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 118,
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Expanded(child: Text(value, textAlign: TextAlign.end)),
          ],
        ),
      );
}

class _SaleMoneyRow extends StatelessWidget {
  const _SaleMoneyRow({
    required this.label,
    required this.amount,
    this.strong = false,
  });

  final String label;
  final double amount;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: strong
                  ? Theme.of(context).textTheme.titleSmall
                  : Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              formatCop(amount),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontFamily: strong ? 'Outfit' : null,
                    fontVariations:
                        strong ? const [FontVariation('wght', 700)] : null,
                  ),
            ),
          ],
        ),
      );
}

class _SalesLoadError extends StatelessWidget {
  const _SalesLoadError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Icon(Icons.cloud_off_outlined, size: 32),
              const SizedBox(height: 8),
              const Text('No se pudieron cargar las ventas'),
              const SizedBox(height: 4),
              Text(
                'Comprueba tu conexión e inténtalo de nuevo.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
}

double? _number(String? value) =>
    double.tryParse((value ?? '').trim().replaceAll(',', '.'));
