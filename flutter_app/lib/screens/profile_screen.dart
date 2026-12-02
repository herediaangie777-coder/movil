import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/app_models.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.controller,
    required this.darkModeEnabled,
    required this.onDarkModeChanged,
  });

  final PosController controller;
  final bool darkModeEnabled;
  final ValueChanged<bool> onDarkModeChanged;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _surname = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _syncFields(widget.controller.currentUser);
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldUser = oldWidget.controller.currentUser;
    final newUser = widget.controller.currentUser;
    if (oldUser?.id != newUser?.id || oldUser?.email != newUser?.email) {
      _syncFields(newUser);
    }
  }

  void _syncFields(DemoUser? user) {
    final parts = (user?.name ?? '').trim().split(RegExp(r'\s+'));
    _name.text = user?.firstName ??
        (parts.isEmpty || parts.first.isEmpty ? '' : parts.first);
    _surname.text = user?.surname.isNotEmpty == true
        ? user!.surname
        : parts.length > 1
            ? parts.skip(1).join(' ')
            : '';
    _email.text = user?.email ?? '';
    _phone.text = user?.phone ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _surname.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.controller.updateProfile(
        name: _name.text,
        surname: _surname.text,
        email: _email.text,
        phone: _phone.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perfil actualizado.')),
        );
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ApiUnavailableException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _logout() async {
    final shouldLogout = await showDialog<bool>(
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
    if (shouldLogout == true) await widget.controller.logout();
  }

  String _roleBadge(DemoUser? user) {
    final role = user?.apiRoleName ?? user?.role.label ?? 'Usuario';
    if (role.toLowerCase().contains('admin')) return 'Admin';
    if (role.toLowerCase().contains('venta') ||
        role.toLowerCase().contains('vendedor') ||
        role.toLowerCase().contains('mostrador')) {
      return 'Vendedor';
    }
    if (role.toLowerCase().contains('bodega') ||
        role.toLowerCase().contains('producci')) {
      return 'Bodega';
    }
    return role;
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.controller.currentUser;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(
              child: SectionHeading(
                'Perfil',
                subtitle: 'Consulta y actualiza tus datos personales.',
              ),
            ),
            Chip(
              avatar: const Icon(Icons.verified_user_outlined, size: 18),
              label: Text(_roleBadge(user)),
              backgroundColor: colors.secondaryContainer,
              side: BorderSide(color: colors.outline),
            ),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _profileField(
                    controller: _name,
                    label: 'Nombre',
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Ingresa tu nombre.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _profileField(
                    controller: _surname,
                    label: 'Apellido',
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Ingresa tu apellido.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _profileField(
                    controller: _email,
                    label: 'Correo',
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isEmpty) return 'Ingresa tu correo.';
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                          .hasMatch(email)) {
                        return 'Ingresa un correo válido.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  _profileField(
                    controller: _phone,
                    label: 'Teléfono',
                    keyboardType: TextInputType.phone,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: colors.error),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _isSaving ||
                            widget.controller.isOfflineMode ||
                            widget.controller.api.accessToken == null
                        ? null
                        : _saveProfile,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: const Text('Guardar cambios'),
                  ),
                ],
              ),
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Apariencia', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Claro'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Oscuro'),
                    ),
                  ],
                  selected: {widget.darkModeEnabled},
                  onSelectionChanged: (selection) =>
                      widget.onDarkModeChanged(selection.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _logout,
          icon: const Icon(Icons.meeting_room_outlined),
          label: const Text('Cerrar sesión'),
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.error,
            side: BorderSide(color: colors.error),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '${AppTokens.brandName} · ${AppTokens.locationName} · '
          '${AppTokens.locationDetails}',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _profileField({
    required TextEditingController controller,
    required String label,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: label == 'Correo'
          ? TextCapitalization.none
          : TextCapitalization.words,
      decoration: InputDecoration(labelText: label),
      validator: validator,
    );
  }
}
