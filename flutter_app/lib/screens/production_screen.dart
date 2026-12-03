import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class ProductionScreen extends StatefulWidget {
  const ProductionScreen({super.key, required this.controller});
  final PosController controller;

  @override
  State<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends State<ProductionScreen> {
  final _search = TextEditingController();
  String _filter = 'Todas';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await widget.controller.refreshProductionOrders();
    final error = widget.controller.productionError;
    if (error != null) _showMessage(error);
  }

  Future<void> _register() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ProductionDialog(controller: widget.controller),
    );
    if (saved == true && mounted) {
      _showMessage('Producción registrada correctamente.');
    }
  }

  Future<void> _edit(ProductionOrder order) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ProductionDialog(
        controller: widget.controller,
        order: order,
      ),
    );
    if (saved == true && mounted) {
      _showMessage('Producción actualizada.');
    }
  }

  Future<void> _delete(ProductionOrder order) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Eliminar ${order.code}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'La orden se anulará y los kilos volverán al lote de origen.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Motivo (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, reasonController.text.trim()),
            child: const Text('Eliminar orden'),
          ),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || !mounted) return;
    try {
      await widget.controller.cancelProduction(order: order, reason: reason);
      if (mounted) _showMessage('Orden anulada; el lote fue repuesto.');
    } on ApiException catch (error) {
      _showMessage(error.message);
    } on ApiUnavailableException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage('Respuesta inválida: ${error.message}');
    } on StateError catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _showDetails(ProductionOrder order) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ProductionDetailsDialog(
        order: order,
        controller: widget.controller,
        onAddDetail: _addDetail,
        onEdit: _edit,
        onDelete: _delete,
        onFinalize: _finalize,
      ),
    );
  }

  Future<void> _addDetail(ProductionOrder order) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RegisterProductionDetailDialog(
        controller: widget.controller,
        order: order,
      ),
    );
    if (saved == true && mounted) {
      _showMessage('Detalle agregado a la producción.');
    }
  }

  Future<void> _finalize(ProductionOrder order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Finalizar ${order.code}?'),
        content: Text(
          'Se activarán ${order.outputs.length} lote(s) de salida y '
          'se calculará la merma final con ${order.outputKg.toStringAsFixed(2)} kg obtenidos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finalizar producción'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      if (widget.controller.isOfflineMode) {
        widget.controller.completeProductionOffline(order: order);
      } else {
        await widget.controller.completeProductionOnline(order: order);
      }
      if (mounted) _showMessage('Producción finalizada correctamente.');
    } on StateError catch (error) {
      _showMessage(error.message);
    } on ApiUnavailableException catch (error) {
      _showMessage(error.message);
    } on ApiException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage('Respuesta inválida: ${error.message}');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  bool _hasOriginLot(ProductionOrder order) => widget.controller.freshLots.any(
        (lot) => order.originLotId != null
            ? lot.id == order.originLotId
            : lot.code == order.lotCode,
      );

  Widget _buildFreshLotAvailability(BuildContext context) {
    final lots = widget.controller.availableLots();
    final largestLot = lots.fold<double>(
      0,
      (largest, lot) => lot.remainingKg > largest ? lot.remainingKg : largest,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lotes frescos disponibles',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 3),
            Text(
              '${lots.length} lotes · '
              '${lots.fold<double>(0, (total, lot) => total + lot.remainingKg).toStringAsFixed(1)} kg',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (lots.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('No hay lotes vigentes para transformar.'),
              )
            else
              ...lots.take(3).map(
                    (lot) => Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  lot.code,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              Text(
                                '${lot.remainingKg.toStringAsFixed(1)} kg',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius:
                                BorderRadius.circular(AppTokens.radiusBadge),
                            child: LinearProgressIndicator(
                              value: largestLot == 0
                                  ? 0
                                  : lot.remainingKg / largestLot,
                              minHeight: 6,
                              color: AppTokens.successStrong,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerLow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final searchTerm = _search.text.toLowerCase().trim();
        final orders = widget.controller.productionOrders.where((order) {
          final matchesFilter = _filter == 'Todas' || order.status == _filter;
          final matchesSearch =
              '${order.code} ${order.id ?? ''} ${order.lotCode} '
                      '${order.presentation} ${order.status}'
                  .toLowerCase()
                  .contains(searchTerm);
          return matchesFilter && matchesSearch;
        }).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

        return Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                      children: [
                        const SectionHeading(
                          'Producción',
                          subtitle:
                              'Órdenes, transformación y lotes de salida.',
                          icon: RadialProductionIcon(),
                        ),
                        _buildFreshLotAvailability(context),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Buscar orden, lote o producto',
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
                          decoration: const InputDecoration(
                            labelText: 'Filtrar por estado',
                          ),
                          items: const [
                            'Todas',
                            'En proceso',
                            'Finalizada',
                            'Anulada',
                          ]
                              .map(
                                (status) => DropdownMenuItem(
                                  value: status,
                                  child: Text(status),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) setState(() => _filter = value);
                          },
                        ),
                        if (widget.controller.productionLoading &&
                            orders.isEmpty)
                          const SizedBox(
                            height: 240,
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else ...[
                          if (widget.controller.productionError != null)
                            _ProductionLoadError(onRetry: _refresh),
                          if (orders.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 18),
                              child: EmptyState(
                                icon: const RadialProductionIcon(),
                                title: searchTerm.isEmpty
                                    ? 'Sin órdenes de producción'
                                    : 'No hay coincidencias',
                                message: searchTerm.isEmpty
                                    ? 'Registra una orden para comenzar.'
                                    : 'Prueba con otro código, lote o producto.',
                              ),
                            )
                          else ...[
                            if (widget.controller.productionLoading)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 8),
                                child: LinearProgressIndicator(),
                              ),
                            ...orders.map(_buildOrderCard),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 14,
              child: FloatingActionButton.extended(
                heroTag: 'new-production',
                onPressed: _register,
                icon: const Icon(Icons.add),
                label: const Text('Nueva producción'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrderCard(ProductionOrder order) {
    final active = order.status == 'En proceso';
    final canEdit = active && _hasOriginLot(order);
    final identifier =
        order.id == null ? order.code : 'Producción #${order.id}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        identifier,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        order.code,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (active)
                  _ProductionStatusDropdown(
                    canFinalize: order.outputs.isNotEmpty,
                    onFinalize: () => _finalize(order),
                  )
                else
                  StatusBadge(order.status),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(order.lotCode, lot: true),
                const Icon(Icons.arrow_forward, size: 16),
                Text(
                  order.presentation,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
            const SizedBox(height: 9),
            _OrderInfoRow(
              icon: Icons.calendar_today_outlined,
              label: 'Fecha producción',
              value: formatDate(order.createdAt),
            ),
            const SizedBox(height: 5),
            _OrderInfoRow(
              icon: Icons.scale_outlined,
              label: 'Cantidad',
              value: '${order.inputKg.toStringAsFixed(2)} kg',
            ),
            const SizedBox(height: 5),
            _OrderInfoRow(
              icon: Icons.trending_down,
              label: active ? 'Merma estimada' : 'Merma',
              value: '${order.wasteKg.toStringAsFixed(2)} kg',
            ),
            if (order.finalizedAt != null) ...[
              const SizedBox(height: 5),
              _OrderInfoRow(
                icon: Icons.event_available_outlined,
                label: 'Fecha finalización',
                value: formatDateTime(order.finalizedAt!),
              ),
            ],
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ProductionActionButton(
                  tooltip: 'Ver detalle',
                  icon: Icons.visibility_outlined,
                  color: AppTokens.detailBlue,
                  onPressed: () => _showDetails(order),
                ),
                if (canEdit)
                  _ProductionActionButton(
                    tooltip: 'Editar producción',
                    icon: Icons.edit_outlined,
                    color: AppTokens.editAmber,
                    onPressed: () => _edit(order),
                  ),
                if (active)
                  _ProductionActionButton(
                    tooltip: 'Eliminar producción',
                    icon: Icons.delete_outline,
                    color: AppTokens.error,
                    onPressed: () => _delete(order),
                  ),
                if (active)
                  _ProductionActionButton(
                    tooltip: 'Agregar detalle',
                    icon: Icons.add_circle_outline,
                    color: AppTokens.actionGreen,
                    onPressed: () => _addDetail(order),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductionStatusDropdown extends StatelessWidget {
  const _ProductionStatusDropdown({
    required this.canFinalize,
    required this.onFinalize,
  });

  final bool canFinalize;
  final VoidCallback onFinalize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        color: context.appStatus.warningBackground,
        borderRadius: BorderRadius.circular(AppTokens.radiusBadge),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const ValueKey('production-status'),
          value: 'En proceso',
          isDense: true,
          borderRadius: BorderRadius.circular(AppTokens.radiusStandard),
          icon: Icon(
            Icons.expand_more,
            color: context.appStatus.warningText,
          ),
          style: TextStyle(
            color: context.appStatus.warningText,
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          items: [
            const DropdownMenuItem(
              value: 'En proceso',
              child: Text('En proceso'),
            ),
            DropdownMenuItem(
              value: 'Finalizar',
              enabled: canFinalize,
              child: const Text('Finalizar'),
            ),
          ],
          onChanged: (value) {
            if (value == 'Finalizar') onFinalize();
          },
        ),
      ),
    );
  }
}

class _ProductionActionButton extends StatelessWidget {
  const _ProductionActionButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: Icon(icon, color: color),
      );
}

class _ProductionLoadError extends StatelessWidget {
  const _ProductionLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Icon(Icons.cloud_off_outlined, size: 32),
              const SizedBox(height: 8),
              const Text('No se pudieron cargar las órdenes'),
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

class _OrderInfoRow extends StatelessWidget {
  const _OrderInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final labelText =
              Text('$label:', style: Theme.of(context).textTheme.bodySmall);
          final valueText = Text(
            value,
            textAlign:
                constraints.maxWidth < 300 ? TextAlign.start : TextAlign.end,
            style: Theme.of(context).textTheme.bodyMedium,
          );
          if (constraints.maxWidth < 300) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon,
                    size: 16, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [labelText, valueText],
                  ),
                ),
              ],
            );
          }
          return Row(
            children: [
              Icon(icon,
                  size: 16, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 7),
              labelText,
              const SizedBox(width: 4),
              Expanded(child: valueText),
            ],
          );
        },
      );
}

class _ProductionDialog extends StatefulWidget {
  const _ProductionDialog({
    required this.controller,
    this.order,
  });

  final PosController controller;
  final ProductionOrder? order;

  @override
  State<_ProductionDialog> createState() => _ProductionDialogState();
}

class _ProductionDialogState extends State<_ProductionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _input = TextEditingController();
  final _waste = TextEditingController();
  final _observations = TextEditingController();
  FreshLot? _lot;
  String? _category;
  late DateTime _productionDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final order = widget.order;
    _input.text = order?.inputKg.toStringAsFixed(2) ?? '1.00';
    _waste.text = order?.wasteKg.toStringAsFixed(2) ?? '0.00';
    _observations.text = order?.observations ?? '';
    _productionDate = order?.createdAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _input.dispose();
    _waste.dispose();
    _observations.dispose();
    super.dispose();
  }

  String _categoryOf(FreshLot lot) {
    for (final product in widget.controller.freshProducts) {
      if (product.id == lot.productId) {
        return product.category.isEmpty ? 'Sin categoría' : product.category;
      }
    }
    return 'Sin categoría';
  }

  List<FreshLot> _availableLots() {
    final lots = widget.controller.availableLots();
    final order = widget.order;
    if (order != null) {
      for (final lot in widget.controller.freshLots) {
        final isCurrent = order.originLotId != null
            ? lot.id == order.originLotId
            : lot.code == order.lotCode;
        if (isCurrent && !lots.contains(lot)) lots.add(lot);
      }
    }
    return lots;
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.controller.freshProducts
        .map((product) =>
            product.category.isEmpty ? 'Sin categoría' : product.category)
        .toSet()
        .toList()
      ..sort();
    final allLots = _availableLots();
    if (_category == null) {
      if (widget.order == null) {
        _category = categories.isEmpty ? null : categories.first;
      } else {
        final currentLot = allLots.where(
          (lot) => lot.code == widget.order!.lotCode,
        );
        _category = currentLot.isEmpty ? null : _categoryOf(currentLot.first);
      }
    }
    if (_category != null && !categories.contains(_category)) {
      categories.add(_category!);
    }
    final lots = allLots
        .where((lot) => _category == null || _categoryOf(lot) == _category)
        .toList();
    if (_lot == null || !lots.contains(_lot)) {
      _lot = lots.isEmpty ? null : lots.first;
    }
    final quantity = _parse(_input.text);

    return AlertDialog(
      title: Text(widget.order == null
          ? 'Registrar producción'
          : 'Editar ${widget.order!.code}'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: categories
                      .map(
                        (category) => DropdownMenuItem(
                          value: category,
                          child: Text(category),
                        ),
                      )
                      .toList(),
                  onChanged: categories.isEmpty
                      ? null
                      : (value) => setState(() {
                            _category = value;
                            _lot = null;
                          }),
                ),
                const SizedBox(height: 12),
                if (lots.isEmpty)
                  const Text(
                    'No hay lotes frescos activos con saldo disponible para esta categoría.',
                    textAlign: TextAlign.center,
                  )
                else
                  DropdownButtonFormField<FreshLot>(
                    initialValue: _lot,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Lote disponible',
                    ),
                    items: lots
                        .map(
                          (lot) => DropdownMenuItem(
                            value: lot,
                            child: Text(
                              '${lot.code} · ${lot.remainingKg.toStringAsFixed(2)} kg',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (lot) => setState(() => _lot = lot),
                  ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fecha producción'),
                  subtitle: Text(formatDate(_productionDate)),
                  trailing: const Icon(Icons.calendar_month),
                  onTap: _saving ? null : _selectProductionDate,
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Restar 0,1 kg',
                      onPressed: _saving ? null : () => _adjustQuantity(-0.1),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _input,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Kilos a producir',
                          suffixText: 'kg',
                          helperText:
                              'Saldo disponible: ${_availableFor(_lot).toStringAsFixed(2)} kg',
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (value) {
                          final amount = _parse(value ?? '');
                          if (!amount.isFinite) {
                            return 'Ingresa una cantidad válida.';
                          }
                          if (amount <= 0) {
                            return 'Ingresa una cantidad mayor que cero.';
                          }
                          if (!_hasAtMostTwoDecimals(amount)) {
                            return 'Máximo 2 decimales.';
                          }
                          if (_lot != null && amount > _availableFor(_lot)) {
                            return 'Supera el saldo disponible.';
                          }
                          return null;
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sumar 0,1 kg',
                      onPressed: _saving ? null : () => _adjustQuantity(0.1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _waste,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Merma estimada',
                    suffixText: 'kg',
                  ),
                  validator: (value) {
                    final waste = _parse(value ?? '');
                    if (!waste.isFinite || waste < 0) {
                      return 'La merma debe ser un número mayor o igual a cero.';
                    }
                    if (!_hasAtMostTwoDecimals(waste)) {
                      return 'Máximo 2 decimales.';
                    }
                    if (waste >= quantity) {
                      return 'La merma debe ser menor que la cantidad procesada.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                const InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Fecha finalización',
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.event_available_outlined, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Se registra automáticamente al finalizar'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _observations,
                  maxLength: 200,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observaciones',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving || _lot == null ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.order == null ? 'Registrar' : 'Guardar'),
        ),
      ],
    );
  }

  Future<void> _selectProductionDate() async {
    final today = DateTime.now();
    final initial = _productionDate.isAfter(today) ? today : _productionDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (date != null) setState(() => _productionDate = date);
  }

  double _availableFor(FreshLot? lot) {
    if (lot == null) return 0;
    final order = widget.order;
    if (order == null) return lot.remainingKg;
    final sameLot = order.originLotId != null
        ? lot.id == order.originLotId
        : lot.code == order.lotCode;
    return lot.remainingKg + (sameLot ? order.inputKg : 0);
  }

  void _adjustQuantity(double delta) {
    final next = (_parse(_input.text) + delta).clamp(0, double.infinity);
    _input.text = next.toStringAsFixed(2);
    setState(() {});
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true || _lot == null) return;
    final lot = _lot!;
    final inputKg = _parse(_input.text);
    final wasteKg = _parse(_waste.text);
    final observations = _observations.text.trim();
    final productionDate = _productionDate;
    setState(() => _saving = true);
    try {
      final order = widget.order;
      if (order == null) {
        if (widget.controller.isOfflineMode) {
          widget.controller.registerProduction(
            lot: lot,
            inputKg: inputKg,
            wasteKg: wasteKg,
            productionDate: productionDate,
            observations: observations,
          );
        } else {
          await widget.controller.registerProductionOnline(
            lot: lot,
            inputKg: inputKg,
            wasteKg: wasteKg,
            productionDate: productionDate,
            observations: observations,
          );
        }
      } else {
        await widget.controller.updateProduction(
          order: order,
          lot: lot,
          inputKg: inputKg,
          wasteKg: wasteKg,
          productionDate: productionDate,
          observations: observations,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on StateError catch (error) {
      _showError(error.message);
    } on ApiUnavailableException {
      _showError('No se pudo guardar la producción. Inténtalo de nuevo.');
    } on ApiException catch (error) {
      _showError(
        _productionApiErrorMessage(
          error,
          lot: lot,
          inputKg: inputKg,
        ),
      );
    } on FormatException {
      _showError('No se pudo guardar la producción. Inténtalo de nuevo.');
    }
  }

  String _productionApiErrorMessage(
    ApiException error, {
    required FreshLot lot,
    required double inputKg,
  }) {
    final messages = <String>[];
    final message = error.message.trim();
    if (message.isNotEmpty &&
        (error.hasServerMessage || error.detail == null)) {
      messages.add(message);
    }
    final detail = error.detail?.trim();
    if (detail != null && detail.isNotEmpty && !messages.contains(detail)) {
      messages.add(detail);
    }
    if (detail == null || detail.isEmpty) {
      messages.add(
        'Código: ${error.code}; lote: ${lot.code} (ID ${lot.id}); '
        'cantidad enviada: ${inputKg.toStringAsFixed(2)} kg.',
      );
    }
    return messages.join('\n');
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _ProductionDetailsDialog extends StatelessWidget {
  const _ProductionDetailsDialog({
    required this.order,
    required this.controller,
    required this.onAddDetail,
    required this.onEdit,
    required this.onDelete,
    required this.onFinalize,
  });

  final ProductionOrder order;
  final PosController controller;
  final Future<void> Function(ProductionOrder order) onAddDetail;
  final Future<void> Function(ProductionOrder order) onEdit;
  final Future<void> Function(ProductionOrder order) onDelete;
  final Future<void> Function(ProductionOrder order) onFinalize;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          var current = order;
          for (final item in controller.productionOrders) {
            if ((order.id != null && item.id == order.id) ||
                (order.id == null && item.code == order.code)) {
              current = item;
              break;
            }
          }
          final active = current.status == 'En proceso';
          return AlertDialog(
            title: Text(current.id == null
                ? 'Detalle ${current.code}'
                : 'Producción #${current.id}'),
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
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(current.code,
                            style: Theme.of(context).textTheme.titleMedium),
                        StatusBadge(current.status),
                      ],
                    ),
                    const Divider(height: 24),
                    _OrderInfoRow(
                      icon: Icons.inventory_2_outlined,
                      label: 'Lote de origen',
                      value: current.lotCode,
                    ),
                    const SizedBox(height: 10),
                    _OrderInfoRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Fecha producción',
                      value: formatDateTime(current.createdAt),
                    ),
                    const SizedBox(height: 10),
                    _OrderInfoRow(
                      icon: Icons.scale_outlined,
                      label: 'Cantidad procesada',
                      value: '${current.inputKg.toStringAsFixed(2)} kg',
                    ),
                    const SizedBox(height: 10),
                    _OrderInfoRow(
                      icon: Icons.inventory_outlined,
                      label: 'Peso obtenido',
                      value: '${current.outputKg.toStringAsFixed(2)} kg',
                    ),
                    const SizedBox(height: 10),
                    _OrderInfoRow(
                      icon: Icons.trending_down,
                      label: active ? 'Merma estimada' : 'Merma final',
                      value: '${current.wasteKg.toStringAsFixed(2)} kg',
                    ),
                    if (current.finalizedAt != null) ...[
                      const SizedBox(height: 10),
                      _OrderInfoRow(
                        icon: Icons.event_available_outlined,
                        label: 'Fecha finalización',
                        value: formatDateTime(current.finalizedAt!),
                      ),
                    ],
                    if (current.observations.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Observaciones',
                          style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(current.observations),
                    ],
                    if (current.responsible.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Responsable: ${current.responsible}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (current.outputProductId != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Categoría: ${_outputCategory(controller, current)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const Divider(height: 24),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Detalles obtenidos (${current.outputs.length})',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${(current.inputKg - current.outputKg).clamp(0, double.infinity).toStringAsFixed(2)} kg restantes',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    if (current.outputs.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Aún no se han registrado productos.'),
                      )
                    else
                      ...current.outputs.map(
                        (output) => Card(
                          margin: const EdgeInsets.only(top: 8),
                          child: ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            leading: const Icon(Icons.inventory_2_outlined),
                            title: Text(output.productName),
                            subtitle: Text([
                              if (output.lotCode.isNotEmpty)
                                'Lote ${output.lotCode}',
                              if (output.expiresAt != null)
                                'Vence ${formatDate(output.expiresAt!)}',
                              'Disponible al finalizar',
                            ].join(' · ')),
                            trailing: Text(
                              '${output.quantity.toStringAsFixed(0)} ${output.unit}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cerrar'),
              ),
              if (active &&
                  controller.freshLots.any(
                    (lot) => current.originLotId != null
                        ? lot.id == current.originLotId
                        : lot.code == current.lotCode,
                  ))
                IconButton(
                  tooltip: 'Editar producción',
                  onPressed: () {
                    Navigator.pop(context);
                    onEdit(current);
                  },
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (active)
                IconButton(
                  tooltip: 'Eliminar producción',
                  onPressed: () {
                    Navigator.pop(context);
                    onDelete(current);
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              if (active)
                TextButton.icon(
                  onPressed: () => onAddDetail(current),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar detalle'),
                ),
              if (active && current.outputs.isNotEmpty)
                FilledButton(
                  onPressed: () => onFinalize(current),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTokens.actionGreen,
                  ),
                  child: const Text('Finalizar'),
                ),
            ],
          );
        },
      );
}

class _RegisterProductionDetailDialog extends StatefulWidget {
  const _RegisterProductionDetailDialog({
    required this.controller,
    required this.order,
  });

  final PosController controller;
  final ProductionOrder order;

  @override
  State<_RegisterProductionDetailDialog> createState() =>
      _RegisterProductionDetailDialogState();
}

class _RegisterProductionDetailDialogState
    extends State<_RegisterProductionDetailDialog> {
  final _formKey = GlobalKey<FormState>();
  final _packages = TextEditingController();
  Product? _output;
  ProductionOrder? _production;
  String? _category;
  DateTime _expiry = DateTime.now().add(const Duration(days: 180));
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _production = widget.order;
  }

  @override
  void dispose() {
    _packages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productionOrders = widget.controller.productionOrders
        .where((order) => order.status == 'En proceso')
        .toList();
    bool matchesSelectedOrder(ProductionOrder order) =>
        _production != null &&
        (_production!.id != null
            ? order.id == _production!.id
            : order.code == _production!.code);
    if (_production == null || !productionOrders.any(matchesSelectedOrder)) {
      _production =
          productionOrders.isEmpty ? widget.order : productionOrders.first;
    } else {
      _production = productionOrders.firstWhere(matchesSelectedOrder);
    }
    final production = _production!;
    final products = widget.controller.frozenProducts;
    final categories = products
        .map((product) =>
            product.category.isEmpty ? 'Sin categoría' : product.category)
        .toSet()
        .toList()
      ..sort();
    _category ??= categories.isEmpty ? null : categories.first;
    final outputs = products
        .where((product) =>
            (product.category.isEmpty ? 'Sin categoría' : product.category) ==
            _category)
        .toList();
    if (_output == null || !outputs.contains(_output)) {
      _output = outputs.isEmpty ? null : outputs.first;
      _packages.clear();
    }
    final originLot = widget.controller.freshLots.where(
      (lot) => production.originLotId != null
          ? lot.id == production.originLotId
          : lot.code == production.lotCode,
    );
    final outputLocationAvailable =
        originLot.isNotEmpty && originLot.first.locationId != null;
    final weightPerBag = _output?.weightPerUnitKg;
    if (_packages.text.isEmpty && weightPerBag != null) {
      _packages.text = _maxPackages(production, weightPerBag).toString();
    }

    return AlertDialog(
      title: Text('Registrar detalle · ${production.code}'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<ProductionOrder>(
                  initialValue: _production,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Producción'),
                  items: productionOrders
                      .map(
                        (order) => DropdownMenuItem(
                          value: order,
                          child: Text('${order.code} · ${order.lotCode}'),
                        ),
                      )
                      .toList(),
                  onChanged: productionOrders.isEmpty
                      ? null
                      : (order) => setState(() {
                            _production = order;
                            _packages.clear();
                          }),
                ),
                const SizedBox(height: 12),
                Text(
                  'Procesados: ${production.inputKg.toStringAsFixed(2)} kg · '
                  'Obtenidos: ${production.outputKg.toStringAsFixed(2)} kg',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: categories
                      .map(
                        (category) => DropdownMenuItem(
                          value: category,
                          child: Text(category),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() {
                    _category = value;
                    _output = null;
                    _packages.clear();
                  }),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Product>(
                  initialValue: _output,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Producto de salida',
                  ),
                  items: outputs
                      .map(
                        (product) => DropdownMenuItem(
                          value: product,
                          child: Text(
                            '${product.presentation} · ${product.weightPerUnitKg} kg/bolsa',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (product) {
                    if (product == null) return;
                    setState(() {
                      _output = product;
                      final weight = product.weightPerUnitKg;
                      if (weight != null) {
                        _packages.text =
                            _maxPackages(production, weight).toString();
                      }
                    });
                  },
                ),
                const SizedBox(height: 8),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Unidad medida',
                  ),
                  child: Text(
                    _output?.unit ?? 'Selecciona un producto de salida',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Restar una bolsa',
                      onPressed: _saving ? null : () => _adjustPackages(-1),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Expanded(
                      child: TextFormField(
                        controller: _packages,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          labelText: 'Cantidad obtenida',
                          suffixText: 'bolsas',
                        ),
                        validator: (value) {
                          final count = int.tryParse(value ?? '');
                          final weight = _output?.weightPerUnitKg;
                          if (count == null || count < 1) {
                            return 'Ingresa al menos una bolsa.';
                          }
                          if (production.outputs.length >= 100) {
                            return 'La orden alcanzó el límite de detalles.';
                          }
                          if (weight == null ||
                              production.outputKg + count * weight >
                                  production.inputKg) {
                            return 'La cantidad supera los kg restantes.';
                          }
                          return null;
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sumar una bolsa',
                      onPressed: _saving ? null : () => _adjustPackages(1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                if (!widget.controller.isOfflineMode) ...[
                  const SizedBox(height: 10),
                  Text(
                    outputLocationAvailable
                        ? 'La ubicación de salida se hereda del lote de origen.'
                        : 'El lote de origen no tiene una ubicación disponible.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: outputLocationAvailable
                              ? null
                              : Theme.of(context).colorScheme.error,
                        ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Vencimiento del lote de salida'),
                    subtitle: Text(formatDate(_expiry)),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: _selectExpiryDate,
                  ),
                ],
                const Text(
                  'El detalle queda pendiente de disponibilidad hasta finalizar la producción. La merma se calcula al cerrar la orden.',
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ||
                  outputs.isEmpty ||
                  productionOrders.isEmpty ||
                  _output == null ||
                  (!widget.controller.isOfflineMode && !outputLocationAvailable)
              ? null
              : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Registrar'),
        ),
      ],
    );
  }

  void _adjustPackages(int delta) {
    final count = (int.tryParse(_packages.text) ?? 0) + delta;
    final weight = _output?.weightPerUnitKg;
    final production = _production ?? widget.order;
    final maxPackages = weight == null ? 0 : _maxPackages(production, weight);
    _packages.text = count.clamp(0, maxPackages).toString();
    setState(() {});
  }

  int _maxPackages(ProductionOrder production, double weightPerBag) =>
      ((production.inputKg - production.outputKg) / weightPerBag)
          .floor()
          .clamp(0, 1000000)
          .toInt();

  Future<void> _selectExpiryDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _expiry,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date != null) setState(() => _expiry = date);
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true || _output == null) return;
    setState(() => _saving = true);
    try {
      final packageCount = int.parse(_packages.text);
      final production = _production ?? widget.order;
      if (widget.controller.isOfflineMode) {
        widget.controller.addProductionDetailOffline(
          order: production,
          outputProduct: _output!,
          packageCount: packageCount,
        );
      } else {
        await widget.controller.addProductionDetailOnline(
          order: production,
          outputProduct: _output!,
          packageCount: packageCount,
          expiry: _expiry,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on StateError catch (error) {
      _showError(error.message);
    } on ApiUnavailableException {
      _showError('No se pudo registrar el detalle. Inténtalo de nuevo.');
    } on ApiException catch (error) {
      _showError(error.statusCode >= 500
          ? 'No se pudo registrar el detalle. Inténtalo de nuevo.'
          : error.message);
    } on FormatException {
      _showError('No se pudo registrar el detalle. Inténtalo de nuevo.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

String _outputCategory(PosController controller, ProductionOrder order) {
  for (final product in controller.products) {
    if (product.id == order.outputProductId.toString()) {
      return product.category.isEmpty ? 'Sin categoría' : product.category;
    }
  }
  return 'Sin categoría';
}

double _parse(String value) =>
    double.tryParse(value.trim().replaceAll(',', '.')) ?? 0;

bool _hasAtMostTwoDecimals(double value) =>
    (value * 100 - (value * 100).round()).abs() < 1e-8;
