import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'dashboard_screen.dart';
import 'production_screen.dart';
import 'profile_screen.dart';
import 'sales_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.darkModeEnabled,
    required this.onDarkModeChanged,
  });

  final PosController controller;
  final bool darkModeEnabled;
  final ValueChanged<bool> onDarkModeChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _destinations = <_Destination>[
    _Destination('Home', Icon(Icons.home_outlined)),
    _Destination('Producción', RadialProductionIcon()),
    _Destination('Ventas', Icon(Icons.shopping_cart_outlined)),
    _Destination('Perfil', Icon(Icons.person_outline)),
  ];

  int _selectedIndex = 0;

  Widget _screenAt(int index) {
    switch (index) {
      case 0:
        return DashboardScreen(controller: widget.controller);
      case 1:
        return ProductionScreen(controller: widget.controller);
      case 2:
        return SalesScreen(controller: widget.controller);
      default:
        return ProfileScreen(
          controller: widget.controller,
          darkModeEnabled: widget.darkModeEnabled,
          onDarkModeChanged: widget.onDarkModeChanged,
        );
    }
  }

  int get _activeAlertCount =>
      widget.controller.expiryAlerts.length +
      (widget.controller.freshStockCritical ? 1 : 0);

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: const Text('La orden activa se limpiará al salir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.controller.logout();
  }

  Future<void> _showNotifications() async {
    final alerts = widget.controller.expiryAlerts;
    final hasCriticalStock = widget.controller.freshStockCritical;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Notificaciones'),
        content: SizedBox(
          width: 420,
          child: alerts.isEmpty && !hasCriticalStock
              ? const Text('No tienes alertas activas.')
              : ListView(
                  shrinkWrap: true,
                  children: [
                    if (hasCriticalStock)
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.warning_amber_rounded,
                          color: AppTokens.warning,
                        ),
                        title: Text('Stock fresco crítico'),
                        subtitle: Text('Revisa las existencias disponibles.'),
                      ),
                    ...alerts.map((alert) {
                      final rawDate =
                          alert['fecha_vencimiento']?.toString() ?? '';
                      final expiresAt = DateTime.tryParse(rawDate);
                      final presentation =
                          alert['presentacion']?.toString() ?? 'Lote';
                      final lot = alert['numero_lote']?.toString() ?? '—';
                      final quantity =
                          alert['cantidad_disponible']?.toString() ?? '0';
                      final unit = alert['unidad_medida']?.toString() ?? '';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.schedule_outlined,
                          color: AppTokens.warning,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                presentation,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(lot, lot: true),
                          ],
                        ),
                        subtitle: Text(
                          '$quantity $unit · vence '
                          '${expiresAt == null ? rawDate : formatDate(expiresAt)}',
                        ),
                      );
                    }),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        if (widget.controller.currentUser == null) {
          return const SizedBox.shrink();
        }
        final title = _selectedIndex == 0
            ? 'Fresas del Oriente'
            : _destinations[_selectedIndex].label;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final headerForeground =
            isDark ? Colors.white : const Color(0xFF3B2930);
        final headerGradientColors = isDark
            ? const [Color(0xFF7A3D49), Color(0xFF365D4D)]
            : const [Color(0xFFF6D5D8), Color(0xFFCDE8DC)];
        final activeAlertCount = _activeAlertCount;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: headerForeground,
            iconTheme: IconThemeData(color: headerForeground),
            flexibleSpace: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: headerGradientColors,
                ),
              ),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontVariations: [FontVariation('wght', 800)],
                    fontWeight: FontWeight.w800,
                  ).copyWith(color: headerForeground),
                ),
                Text(
                  '${widget.controller.currentUser!.name} · '
                  '${widget.controller.currentUser!.role.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: headerForeground.withValues(alpha: 0.82),
                      ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: activeAlertCount == 0
                    ? 'Notificaciones'
                    : '$activeAlertCount alertas activas',
                onPressed: _showNotifications,
                icon: Badge(
                  isLabelVisible: activeAlertCount > 0,
                  label: Text(
                    activeAlertCount > 9 ? '9+' : '$activeAlertCount',
                  ),
                  child: const Icon(Icons.notifications_none_outlined),
                ),
              ),
              IconButton(
                tooltip: widget.darkModeEnabled
                    ? 'Cambiar a modo claro'
                    : 'Cambiar a modo oscuro',
                onPressed: () =>
                    widget.onDarkModeChanged(!widget.darkModeEnabled),
                icon: Icon(
                  widget.darkModeEnabled
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Cerrar sesión',
                onPressed: _logout,
                icon:
                    Icon(Icons.meeting_room_outlined, color: headerForeground),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: IndexedStack(
            index: _selectedIndex,
            children: List<Widget>.generate(
              _destinations.length,
              _screenAt,
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) =>
                setState(() => _selectedIndex = index),
            destinations: _destinations
                .map(
                  (item) => NavigationDestination(
                    icon: item.icon,
                    label: item.label,
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }
}

class _Destination {
  const _Destination(this.label, this.icon);
  final String label;
  final Widget icon;
}
