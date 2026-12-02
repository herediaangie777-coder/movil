import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

enum DashboardPeriod { daily, weekly, monthly, yearly }

extension DashboardPeriodLabel on DashboardPeriod {
  String get label {
    switch (this) {
      case DashboardPeriod.daily:
        return 'Diario';
      case DashboardPeriod.weekly:
        return 'Semanal';
      case DashboardPeriod.monthly:
        return 'Mensual';
      case DashboardPeriod.yearly:
        return 'Anual';
    }
  }

  String get salesTitle {
    switch (this) {
      case DashboardPeriod.daily:
        return 'Ventas del Día';
      case DashboardPeriod.weekly:
        return 'Ventas de la Semana';
      case DashboardPeriod.monthly:
        return 'Ventas del Mes';
      case DashboardPeriod.yearly:
        return 'Ventas del Año';
    }
  }

  String get comparisonLabel {
    switch (this) {
      case DashboardPeriod.daily:
        return 'vs. ayer';
      case DashboardPeriod.weekly:
        return 'vs. sem. anterior';
      case DashboardPeriod.monthly:
        return 'vs. mes anterior';
      case DashboardPeriod.yearly:
        return 'vs. año anterior';
    }
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.controller});
  final PosController controller;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardPeriod _period = DashboardPeriod.daily;

  Future<void> _refresh(BuildContext context) async {
    try {
      await widget.controller.refreshOperationalData();
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.statusCode >= 500
                ? 'No se pudieron actualizar los datos. Inténtalo de nuevo.'
                : error.message),
          ),
        );
      }
    } on ApiUnavailableException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'No se pudieron actualizar los datos. Inténtalo de nuevo.'),
          ),
        );
      }
    } on FormatException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('No se pudieron actualizar los datos: ${error.message}'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final now = DateTime.now();
        final currentRange = _periodRange(_period, now);
        final previousRange = _previousRange(_period, currentRange);
        final eligibleSales =
            widget.controller.sales.where((sale) => sale.status != 'Anulada');
        final currentSales =
            _sumSales(eligibleSales, currentRange.start, currentRange.end);
        final previousSales =
            _sumSales(eligibleSales, previousRange.start, previousRange.end);
        final thisMonth = _calendarMonthRange(now);
        final lastMonth =
            _calendarMonthRange(DateTime(now.year, now.month - 1));
        final currentIncome = _sumSales(
          eligibleSales,
          thisMonth.start,
          thisMonth.end,
        );
        final previousIncome = _sumSales(
          eligibleSales,
          lastMonth.start,
          lastMonth.end,
        );
        final currentYield = _yieldFor(
          widget.controller.productionOrders,
          currentRange.start,
          currentRange.end,
        );
        final previousYield = _yieldFor(
          widget.controller.productionOrders,
          previousRange.start,
          previousRange.end,
        );

        return RefreshIndicator(
          onRefresh: () => _refresh(context),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              _buildWelcome(context),
              const SizedBox(height: 18),
              _buildPeriodPicker(context),
              const SizedBox(height: 12),
              _buildKpiGrid(
                context,
                currentSales: currentSales,
                previousSales: previousSales,
                currentIncome: currentIncome,
                previousIncome: previousIncome,
                currentYield: currentYield,
                previousYield: previousYield,
              ),
              const SizedBox(height: 18),
              _buildInventorySummary(context),
              const SizedBox(height: 16),
              _buildStockDistribution(context),
              const SizedBox(height: 18),
              _buildExpiryAlerts(context),
              const SizedBox(height: 12),
              _buildRecentSales(context),
              const SizedBox(height: 12),
              _buildLastUpdated(context),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWelcome(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.controller.currentUser;
    final fullName = user?.name.trim() ?? '';
    final firstName = user?.firstName ??
        (fullName.isEmpty ? 'equipo' : fullName.split(RegExp(r'\s+')).first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hola, $firstName',
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 3),
        Text(
          '${AppTokens.locationName} · ${AppTokens.locationDetails}',
          style: theme.textTheme.bodySmall,
        ),
        Row(
          children: [
            const Spacer(),
            IconButton(
              tooltip: 'Actualizar datos',
              visualDensity: VisualDensity.compact,
              onPressed: () => _refresh(context),
              icon: Icon(
                Icons.refresh,
                color: theme.colorScheme.primary,
                size: 21,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPeriodPicker(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Resumen de actividad',
            style: theme.textTheme.titleMedium,
          ),
        ),
        SizedBox(
          width: 142,
          child: DropdownButtonFormField<DashboardPeriod>(
            initialValue: _period,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Periodo',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: DashboardPeriod.values
                .map(
                  (period) => DropdownMenuItem(
                    value: period,
                    child: Text(period.label),
                  ),
                )
                .toList(),
            onChanged: (period) {
              if (period != null) setState(() => _period = period);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildKpiGrid(
    BuildContext context, {
    required double currentSales,
    required double previousSales,
    required double currentIncome,
    required double previousIncome,
    required double? currentYield,
    required double? previousYield,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 820 ? 4 : 2;
    final salesDelta = _delta(currentSales, previousSales);
    final incomeDelta = _delta(currentIncome, previousIncome);
    final yieldDelta = currentYield == null || previousYield == null
        ? null
        : currentYield - previousYield;
    final stockHasStatus = widget.controller.freshStockStatusAvailable;
    final stockIsCritical = widget.controller.freshStockCritical;
    final palette = context.appStatus;

    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: columns == 2 ? 0.85 : 1.25,
      children: [
        _KpiCard(
          title: _period.salesTitle,
          value: formatCop(currentSales),
          icon: Icons.shopping_cart_outlined,
          status: salesDelta == null
              ? 'Sin comparativo'
              : _percentageDelta(salesDelta, suffix: _period.comparisonLabel),
          statusColor: salesDelta == null
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : salesDelta >= 0
                  ? palette.successText
                  : palette.errorText,
          statusBackground: salesDelta == null
              ? Theme.of(context).colorScheme.surfaceContainerLow
              : salesDelta >= 0
                  ? palette.successBackground
                  : palette.errorBackground,
          caption: 'Total en COP',
        ),
        _KpiCard(
          title: 'Ingresos del Mes',
          value: formatCop(currentIncome),
          icon: Icons.shopping_bag_outlined,
          status: incomeDelta == null
              ? 'Sin comparativo'
              : _percentageDelta(incomeDelta, suffix: 'vs. mes anterior'),
          statusColor: incomeDelta == null
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : incomeDelta > 0
                  ? palette.warningText
                  : palette.successText,
          statusBackground: incomeDelta == null
              ? Theme.of(context).colorScheme.surfaceContainerLow
              : incomeDelta > 0
                  ? palette.warningBackground
                  : palette.successBackground,
          caption: 'Ventas registradas en COP',
        ),
        _KpiCard(
          title: 'Stock Fresco Crítico',
          value: '${widget.controller.freshStockKg.toStringAsFixed(1)} kg',
          icon: Icons.eco_outlined,
          status: !stockHasStatus
              ? 'Sin indicador'
              : stockIsCritical
                  ? 'Crítico'
                  : 'En nivel',
          statusColor: !stockHasStatus
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : stockIsCritical
                  ? palette.errorText
                  : palette.successText,
          statusBackground: !stockHasStatus
              ? Theme.of(context).colorScheme.surfaceContainerLow
              : stockIsCritical
                  ? palette.errorBackground
                  : palette.successBackground,
          caption: stockHasStatus
              ? stockIsCritical
                  ? 'Revisar mínimo de inventario'
                  : 'Sobre el mínimo configurado'
              : 'No disponible en este modo',
        ),
        _KpiCard(
          title: 'Rend. Transformación',
          value: currentYield == null
              ? '—'
              : '${currentYield.toStringAsFixed(1)}%',
          icon: Icons.autorenew_outlined,
          status: yieldDelta == null
              ? 'Sin comparativo'
              : '${yieldDelta >= 0 ? '+' : ''}${yieldDelta.toStringAsFixed(1)} pp',
          statusColor: yieldDelta == null
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : yieldDelta >= 0
                  ? palette.successText
                  : palette.errorText,
          statusBackground: yieldDelta == null
              ? Theme.of(context).colorScheme.surfaceContainerLow
              : yieldDelta >= 0
                  ? palette.successBackground
                  : palette.errorBackground,
          caption: currentYield == null
              ? 'Sin producción finalizada en el periodo'
              : _period.comparisonLabel,
        ),
      ],
    );
  }

  Widget _buildInventorySummary(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading(
          'Existencias y categorías',
          subtitle: 'Inventario disponible y lotes activos.',
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 1,
          children: [
            _InventoryCard(
              title: 'Fresa Fresca',
              value: '${widget.controller.freshStockKg.toStringAsFixed(1)} kg',
              icon: Icons.eco_outlined,
              accent: AppTokens.successStrong,
            ),
            _InventoryCard(
              title: 'Fresa Congelada',
              value:
                  '${widget.controller.frozenStockBags.toStringAsFixed(0)} bolsas',
              icon: Icons.ac_unit_outlined,
              accent: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStockDistribution(BuildContext context) {
    final freshKg = widget.controller.freshStockKg;
    final frozenBags = widget.controller.frozenStockBags;
    final maximum = freshKg > frozenBags
        ? (freshKg > 0 ? freshKg : 1)
        : (frozenBags > 0 ? frozenBags : 1);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Distribución de stock',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 3),
            Text(
              'Existencias disponibles por tipo de fresa.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            _StockBar(
              label: 'Fresa Fresca',
              valueLabel: '${freshKg.toStringAsFixed(1)} kg',
              value: freshKg / maximum,
              color: AppTokens.successStrong,
            ),
            const SizedBox(height: 14),
            _StockBar(
              label: 'Fresa Congelada',
              valueLabel: '${frozenBags.toStringAsFixed(0)} bolsas',
              value: frozenBags / maximum,
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpiryAlerts(BuildContext context) {
    final alerts = widget.controller.expiryAlerts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          'Lotes próximos a vencer',
          subtitle:
              '${alerts.length} alertas del inventario · ventana de 2 días',
        ),
        if (alerts.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('Sin alertas de vencimiento'),
            ),
          )
        else
          ...alerts.take(4).map((alert) {
            final rawDate = alert['fecha_vencimiento']?.toString() ?? '';
            final expiresAt = DateTime.tryParse(rawDate);
            final presentation = alert['presentacion']?.toString() ?? 'Lote';
            final lot = alert['numero_lote']?.toString() ?? '—';
            final quantity = alert['cantidad_disponible']?.toString() ?? '0';
            final unit = alert['unidad_medida']?.toString() ?? '';
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: context.appStatus.warningBackground,
                          child: Icon(
                            Icons.schedule,
                            size: 18,
                            color: context.appStatus.warningText,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            presentation,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(lot, lot: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$quantity $unit',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Vence ${expiresAt == null ? rawDate : formatDate(expiresAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildRecentSales(BuildContext context) {
    final recent = widget.controller.sales
        .where((sale) => sale.status != 'Anulada')
        .take(4)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('Últimas ventas'),
        if (recent.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.receipt_long_outlined),
              title: Text('Aún no hay ventas registradas'),
            ),
          )
        else
          ...recent.map(
            (sale) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(sale.number),
                subtitle: Text(
                  '${sale.customerName} · ${formatDateTime(sale.createdAt)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                trailing: Text(
                  formatCop(sale.total),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLastUpdated(BuildContext context) {
    final updatedAt = widget.controller.dashboardUpdatedAt;
    return Center(
      child: Text(
        updatedAt == null
            ? 'Desliza para actualizar los datos'
            : 'Actualizado ${formatDateTime(updatedAt)}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.status,
    required this.statusColor,
    required this.statusBackground,
    required this.caption,
  });

  final String title;
  final String value;
  final IconData icon;
  final String status;
  final Color statusColor;
  final Color statusBackground;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 21, color: theme.colorScheme.primary),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
              ),
            ),
            const Spacer(),
            Container(
              constraints: const BoxConstraints(maxWidth: double.infinity),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: statusBackground,
                borderRadius: BorderRadius.circular(AppTokens.radiusBadge),
              ),
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _InventoryCard extends StatelessWidget {
  const _InventoryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StockBar extends StatelessWidget {
  const _StockBar({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.color,
  });

  final String label;
  final String valueLabel;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Text(valueLabel, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTokens.radiusBadge),
            child: LinearProgressIndicator(
              value: value.clamp(0, 1),
              minHeight: 8,
              color: color,
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerLow,
            ),
          ),
        ],
      );
}

double _sumSales(Iterable<Sale> sales, DateTime start, DateTime end) => sales
    .where((sale) =>
        !sale.createdAt.isBefore(start) && sale.createdAt.isBefore(end))
    .fold<double>(0, (sum, sale) => sum + sale.total);

double? _yieldFor(
  Iterable<ProductionOrder> orders,
  DateTime start,
  DateTime end,
) {
  final finalized = orders.where(
    (order) =>
        order.status == 'Finalizada' &&
        !order.createdAt.isBefore(start) &&
        order.createdAt.isBefore(end),
  );
  final input = finalized.fold<double>(0, (sum, order) => sum + order.inputKg);
  if (input <= 0) return null;
  final output =
      finalized.fold<double>(0, (sum, order) => sum + order.outputKg);
  return output / input * 100;
}

double? _delta(double current, double previous) {
  if (previous == 0) return current == 0 ? 0 : null;
  return (current - previous) / previous * 100;
}

String _percentageDelta(double delta, {required String suffix}) {
  final sign = delta > 0 ? '+' : '';
  return '$sign${delta.toStringAsFixed(1)}% $suffix';
}

({DateTime start, DateTime end}) _periodRange(
  DashboardPeriod period,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final start = switch (period) {
    DashboardPeriod.daily => today,
    DashboardPeriod.weekly => today.subtract(Duration(days: today.weekday - 1)),
    DashboardPeriod.monthly => DateTime(now.year, now.month),
    DashboardPeriod.yearly => DateTime(now.year),
  };
  return (start: start, end: now.add(const Duration(microseconds: 1)));
}

({DateTime start, DateTime end}) _previousRange(
  DashboardPeriod period,
  ({DateTime start, DateTime end}) current,
) {
  switch (period) {
    case DashboardPeriod.daily:
      return (
        start: current.start.subtract(const Duration(days: 1)),
        end: current.start,
      );
    case DashboardPeriod.weekly:
      return (
        start: current.start.subtract(const Duration(days: 7)),
        end: current.start,
      );
    case DashboardPeriod.monthly:
      final previous = DateTime(current.start.year, current.start.month - 1);
      return (
        start: previous,
        end: DateTime(current.start.year, current.start.month),
      );
    case DashboardPeriod.yearly:
      return (
        start: DateTime(current.start.year - 1),
        end: current.start,
      );
  }
}

({DateTime start, DateTime end}) _calendarMonthRange(DateTime date) => (
      start: DateTime(date.year, date.month),
      end: DateTime(date.year, date.month + 1),
    );
