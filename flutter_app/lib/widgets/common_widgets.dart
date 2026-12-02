import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';

String formatCop(num value) {
  final digits = value.round().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => '.',
  );
  return '\$$grouped';
}

String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String formatDateTime(DateTime date) =>
    '${formatDate(date)} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.subtitle, this.icon});

  final String title;
  final String? subtitle;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final titleWidget = Text(
      title,
      style: Theme.of(context).textTheme.titleLarge,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon == null)
            titleWidget
          else
            Row(
              children: [
                IconTheme.merge(
                  data: IconThemeData(
                    color: Theme.of(context).colorScheme.primary,
                    size: 24,
                  ),
                  child: icon!,
                ),
                const SizedBox(width: 8),
                Expanded(child: titleWidget),
              ],
            ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class RadialProductionIcon extends StatelessWidget {
  const RadialProductionIcon({super.key, this.size});

  final double? size;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final iconSize = size ?? iconTheme.size ?? 24;
    return SizedBox.square(
      dimension: iconSize,
      child: CustomPaint(
        painter: _RadialProductionPainter(
          iconTheme.color ?? Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _RadialProductionPainter extends CustomPainter {
  const _RadialProductionPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final innerRadius = size.shortestSide * 0.25;
    final outerRadius = size.shortestSide * 0.46;
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.shortestSide * 0.07
      ..strokeCap = StrokeCap.round;

    for (var ray = 0; ray < 8; ray++) {
      final angle = ray * math.pi / 4;
      canvas.drawLine(
        center.translate(
          innerRadius * math.cos(angle),
          innerRadius * math.sin(angle),
        ),
        center.translate(
          outerRadius * math.cos(angle),
          outerRadius * math.sin(angle),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RadialProductionPainter oldDelegate) =>
      color != oldDelegate.color;
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, this.lot = false});
  final String label;
  final bool lot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final success = label == 'Finalizada' || label == 'Completada';
    final warning = label == 'En proceso' ||
        label == 'Próximo a vencer' ||
        label == 'Bajo' ||
        label == 'Crítico';
    final negative = label == 'Anulada' || label == 'Inactiva';
    final background = lot
        ? context.appStatus.lotBackground
        : success
            ? context.appStatus.successBackground
            : warning
                ? context.appStatus.warningBackground
                : negative
                    ? context.appStatus.errorBackground
                    : theme.colorScheme.secondaryContainer;
    final foreground = lot
        ? context.appStatus.lotText
        : success
            ? context.appStatus.successText
            : warning
                ? context.appStatus.warningText
                : negative
                    ? context.appStatus.errorText
                    : theme.colorScheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTokens.radiusBadge),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final Widget icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 24),
        child: Column(
          children: [
            IconTheme.merge(
              data: IconThemeData(
                size: 42,
                color: Theme.of(context).colorScheme.primary,
              ),
              child: icon,
            ),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      );
}

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.stock,
    required this.selected,
    required this.onTap,
    this.customerType = 'Detal',
  });

  final Product product;
  final double stock;
  final bool selected;
  final VoidCallback onTap;
  final String customerType;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selectedBorder =
        selected && Theme.of(context).brightness == Brightness.dark
            ? AppTokens.darkSelectedBorder
            : colors.outline;
    final presentation = product.presentation.toLowerCase();
    final imagePath =
        presentation.contains('bandeja') || presentation.contains('canastilla')
            ? 'assets/images/strawberry_tray.png'
            : product.type == StrawberryType.fresh
                ? 'assets/images/strawberry_fresh.png'
                : 'assets/images/strawberry_frozen.png';
    return Card(
      color: selected ? colors.secondaryContainer : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
        side: BorderSide(color: selectedBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: stock > 0 ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 56,
                width: double.infinity,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppTokens.radiusStandard),
                  child: Image.asset(
                    imagePath,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: colors.secondaryContainer,
                      alignment: Alignment.center,
                      child: Icon(
                        presentation.contains('bandeja')
                            ? Icons.shopping_basket_outlined
                            : product.type == StrawberryType.fresh
                                ? Icons.eco_outlined
                                : Icons.ac_unit_outlined,
                        color: colors.primary,
                        size: 30,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    product.type == StrawberryType.fresh
                        ? Icons.eco_outlined
                        : Icons.ac_unit,
                    color: colors.primary,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                product.presentation,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${formatCop(product.priceFor(customerType))} / ${product.unit}',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontVariations: const [FontVariation('wght', 700)],
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'Stock: ${stock.toStringAsFixed(product.type == StrawberryType.fresh ? 1 : 0)} ${product.unit}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
