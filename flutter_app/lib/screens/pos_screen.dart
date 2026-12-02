import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../widgets/common_widgets.dart';
import 'order_checkout_screen.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({
    super.key,
    required this.controller,
    this.onConfigureSale,
  });
  final PosController controller;
  final VoidCallback? onConfigureSale;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _search = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  StrawberryType _type = StrawberryType.fresh;
  Product? _selectedProduct;
  SaleLot? _selectedLot;

  @override
  void dispose() {
    _search.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _addProduct() {
    final product = _selectedProduct;
    final quantity = double.tryParse(_quantity.text.replaceAll(',', '.'));
    if (product == null || quantity == null || quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Selecciona un producto y una cantidad válida.')),
      );
      return;
    }
    try {
      widget.controller.addToCart(product, quantity, lot: _selectedLot);
      _quantity.text = '1';
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Detalle agregado a la venta.')),
      );
    } on StateError catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  void _adjustQuantity(double amount) {
    final current = double.tryParse(_quantity.text.replaceAll(',', '.')) ?? 1;
    final next = current + amount;
    if (next <= 0) return;
    _quantity.text = next.toStringAsFixed(
      next.truncateToDouble() == next ? 0 : 2,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final colors = Theme.of(context).colorScheme;
        final all = _type == StrawberryType.fresh
            ? widget.controller.freshProducts
            : widget.controller.frozenProducts;
        final products = all
            .where((product) => '${product.name} ${product.presentation}'
                .toLowerCase()
                .contains(_search.text.trim().toLowerCase()))
            .toList();
        final selectedProductLots = _selectedProduct == null
            ? <SaleLot>[]
            : widget.controller.availableSaleLots(_selectedProduct!);
        if (_selectedProduct != null &&
            !all.any((product) => product.id == _selectedProduct!.id)) {
          _selectedProduct = null;
        }
        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeading('1. Tipo de fresa'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: const Text('Venta nueva · número automático'),
                          subtitle: Text(
                            '${widget.controller.customerType} · fecha actual · '
                            'IVA ${(widget.controller.saleDraftTaxRate * 100).toStringAsFixed(0)}% · '
                            'Desc. ${formatCop(widget.controller.saleDraftDiscount)}',
                          ),
                          trailing: Text(
                            'Configurar',
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onTap: widget.onConfigureSale,
                        ),
                      ),
                    ),
                    SegmentedButton<StrawberryType>(
                      segments: const [
                        ButtonSegment(
                          value: StrawberryType.fresh,
                          label: Text('Fresa Fresca'),
                          icon: Icon(Icons.eco_outlined),
                        ),
                        ButtonSegment(
                          value: StrawberryType.frozen,
                          label: Text('Fresa Congelada'),
                          icon: Icon(Icons.ac_unit),
                        ),
                      ],
                      selected: {_type},
                      onSelectionChanged: (value) => setState(() {
                        _type = value.first;
                        _selectedProduct = null;
                        _selectedLot = null;
                      }),
                    ),
                    const SizedBox(height: 17),
                    const SectionHeading(
                      '2. Calibre / productos',
                      subtitle:
                          'Selecciona un producto para ver su disponibilidad.',
                    ),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {
                        final selected = _selectedProduct;
                        if (selected != null &&
                            !'${selected.name} ${selected.presentation}'
                                .toLowerCase()
                                .contains(_search.text.trim().toLowerCase())) {
                          _selectedProduct = null;
                          _selectedLot = null;
                        }
                      }),
                      decoration: const InputDecoration(
                        hintText: 'Buscar producto o presentación',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (products.isEmpty)
                      const EmptyState(
                        icon: Icon(Icons.search_off),
                        title: 'Sin resultados',
                        message: 'No encontramos productos con esa búsqueda.',
                      )
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: products.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 0.9,
                        ),
                        itemBuilder: (context, index) {
                          final product = products[index];
                          return ProductCard(
                            product: product,
                            stock: widget.controller.stockFor(product),
                            selected: _selectedProduct?.id == product.id,
                            customerType: widget.controller.customerType,
                            onTap: () => setState(() {
                              _selectedProduct = product;
                              _selectedLot = null;
                              _quantity.text = '1';
                            }),
                          );
                        },
                      ),
                    if (_selectedProduct != null) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int?>(
                        key: ValueKey(
                            '${_selectedProduct!.id}:${_selectedLot?.id}'),
                        initialValue: selectedProductLots
                                .any((lot) => lot.id == _selectedLot?.id)
                            ? _selectedLot?.id
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Lote'),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('Asignación automática · FEFO'),
                          ),
                          ...selectedProductLots
                              .where((lot) => lot.id != null)
                              .map(
                                (lot) => DropdownMenuItem<int?>(
                                  value: lot.id,
                                  child: Text(
                                    '${lot.code} · ${lot.remainingQuantity.toStringAsFixed(2)} ${_selectedProduct!.unit} · vence ${formatDateTime(lot.expiresAt)}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                        ],
                        onChanged: (lotId) {
                          setState(() {
                            _selectedLot = lotId == null
                                ? null
                                : selectedProductLots
                                    .firstWhere((lot) => lot.id == lotId);
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      const SectionHeading('3. Cantidad'),
                    ],
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Disminuir cantidad',
                          onPressed: _selectedProduct == null
                              ? null
                              : () => _adjustQuantity(
                                    _selectedProduct!.type ==
                                            StrawberryType.fresh
                                        ? -0.5
                                        : -1,
                                  ),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _quantity,
                            onChanged: (_) => setState(() {}),
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText:
                                  'Cantidad (${_selectedProduct?.unit ?? (_type == StrawberryType.fresh ? 'kg' : 'bolsas')})',
                              prefixIcon: const Icon(Icons.scale_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton(
                          tooltip: 'Aumentar cantidad',
                          onPressed: _selectedProduct == null
                              ? null
                              : () => _adjustQuantity(
                                    _selectedProduct!.type ==
                                            StrawberryType.fresh
                                        ? 0.5
                                        : 1,
                                  ),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    if (_selectedProduct != null) ...[
                      const SizedBox(height: 10),
                      InputDecorator(
                        decoration:
                            const InputDecoration(labelText: 'Unidad medida'),
                        child: Text(_selectedProduct!.unit),
                      ),
                      const SizedBox(height: 10),
                      InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Precio unitario',
                          helperText: 'Precio según el tipo de venta.',
                        ),
                        child: Text(formatCop(_selectedProduct!
                            .priceFor(widget.controller.customerType))),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Expanded(child: Text('Subtotal')),
                          Text(
                            _selectedProduct == null
                                ? formatCop(0)
                                : formatCop(
                                    (double.tryParse(_quantity.text
                                                .replaceAll(',', '.')) ??
                                            0) *
                                        _selectedProduct!.priceFor(
                                            widget.controller.customerType),
                                  ),
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontVariations: const [
                                FontVariation('wght', 700)
                              ],
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 11),
                    OutlinedButton.icon(
                      onPressed: _selectedProduct == null ? null : _addProduct,
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('Agregar a la orden'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _OrderSummary(controller: widget.controller),
          ],
        );
      },
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({required this.controller});
  final PosController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final subtotal = controller.subtotal;
        final taxable = subtotal > controller.saleDraftDiscount
            ? subtotal - controller.saleDraftDiscount
            : 0;
        final total = taxable * (1 + controller.saleDraftTaxRate);
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
              top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${controller.cart.length} productos · '
                        'IVA ${formatCop(taxable * controller.saleDraftTaxRate)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        'Total ${formatCop(total)}',
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontVariations: [FontVariation('wght', 700)],
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: controller.cart.isEmpty
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => OrderCheckoutScreen(
                                controller: controller,
                              ),
                            ),
                          ),
                  child: const Text('Ver orden y cobrar'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
