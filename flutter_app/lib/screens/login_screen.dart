import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';
import 'access_flow_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.controller,
    required this.darkModeEnabled,
    required this.onDarkModeChanged,
  });

  final PosController controller;
  final bool darkModeEnabled;
  final ValueChanged<bool> onDarkModeChanged;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _isLoggingIn = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoggingIn = true;
      _error = null;
    });
    try {
      final authenticated = await widget.controller.loginRemote(
        _email.text,
        _password.text,
      );
      if (!mounted) return;
      if (!authenticated) {
        setState(() {
          _error = widget.controller.lastError == null
              ? 'Correo o contraseña incorrectos.'
              : 'No se pudo conectar al servidor. Revisa tu conexión e inténtalo de nuevo.';
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ApiUnavailableException {
      if (mounted) {
        setState(() => _error =
            'No fue posible iniciar sesión. Revisa tu conexión e inténtalo de nuevo.');
      }
    } on FormatException {
      if (mounted) {
        setState(() => _error =
            'No se pudo completar el inicio de sesión. Inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _isLoggingIn = false);
    }
  }

  Future<void> _openFlow(AccessFlow flow) async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => AccessFlowScreen(
          controller: widget.controller,
          flow: flow,
        ),
      ),
    );
    if (!mounted) return;
    if (flow == AccessFlow.registration && result is String) {
      _email.text = result;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Cuenta creada. Ya puedes iniciar sesión.')),
      );
    } else if (flow == AccessFlow.recovery && result == 'password-updated') {
      _password.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contraseña actualizada. Inicia sesión.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        if (widget.controller.currentUser != null) {
          return HomeScreen(
            controller: widget.controller,
            darkModeEnabled: widget.darkModeEnabled,
            onDarkModeChanged: widget.onDarkModeChanged,
          );
        }
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final loginGradient = isDark
            ? const [
                AppTokens.loginDarkStart,
                AppTokens.darkBackground,
                AppTokens.loginDarkEnd,
              ]
            : const [
                AppTokens.brandSoft,
                AppTokens.lightBackground,
                AppTokens.successLightBackground,
              ];
        return Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: loginGradient,
                      stops: const [0, 0.4, 1],
                      transform: const GradientRotation(145 * math.pi / 180),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: -110,
                right: -80,
                child: IgnorePointer(
                  child: Container(
                    width: 360,
                    height: 360,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: isDark
                            ? [
                                AppTokens.brandDarkAction
                                    .withValues(alpha: 0.13),
                                AppTokens.brandDarkAction.withValues(alpha: 0),
                              ]
                            : [
                                AppTokens.brandPink.withValues(alpha: 0.14),
                                AppTokens.brandPink.withValues(alpha: 0),
                              ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -180,
                left: -140,
                child: IgnorePointer(
                  child: Container(
                    width: 420,
                    height: 420,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          AppTokens.success
                              .withValues(alpha: isDark ? 0.11 : 0.16),
                          AppTokens.success.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Column(
                        children: [
                          _buildBrandHeader(theme),
                          const SizedBox(height: 24),
                          Card(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusLogin,
                              ),
                              side: BorderSide(color: colors.outline, width: 1),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Iniciar sesión',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 22),
                                    TextFormField(
                                      controller: _email,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.email
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'Usuario / correo',
                                        prefixIcon: Icon(Icons.person_outline),
                                      ),
                                      validator: (value) {
                                        final email = value?.trim() ?? '';
                                        if (email.isEmpty) {
                                          return 'Ingresa tu usuario o correo.';
                                        }
                                        if (!RegExp(
                                          r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                        ).hasMatch(email)) {
                                          return 'Ingresa un correo válido.';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      controller: _password,
                                      obscureText: _obscure,
                                      autofillHints: const [
                                        AutofillHints.password,
                                      ],
                                      decoration: InputDecoration(
                                        labelText: 'Clave',
                                        prefixIcon:
                                            const Icon(Icons.lock_outline),
                                        suffixIcon: IconButton(
                                          tooltip: _obscure
                                              ? 'Mostrar contraseña'
                                              : 'Ocultar contraseña',
                                          onPressed: () => setState(
                                            () => _obscure = !_obscure,
                                          ),
                                          icon: Icon(
                                            _obscure
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                          ),
                                        ),
                                      ),
                                      validator: (value) =>
                                          (value ?? '').isEmpty
                                              ? 'Ingresa tu clave.'
                                              : null,
                                      onFieldSubmitted: (_) => _login(),
                                    ),
                                    if (_error != null) ...[
                                      const SizedBox(height: 12),
                                      Text(
                                        _error!,
                                        style: TextStyle(color: colors.error),
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                    const SizedBox(height: 20),
                                    ElevatedButton(
                                      onPressed: _isLoggingIn ? null : _login,
                                      child: _isLoggingIn
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Text('Iniciar sesión'),
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: _isLoggingIn
                                          ? null
                                          : () => _openFlow(
                                                AccessFlow.recovery,
                                              ),
                                      child: const Text('¿Olvidaste tu clave?'),
                                    ),
                                    const Divider(height: 18),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Flexible(
                                          child: Text('¿No tienes cuenta?'),
                                        ),
                                        TextButton(
                                          onPressed: _isLoggingIn
                                              ? null
                                              : () => _openFlow(
                                                    AccessFlow.registration,
                                                  ),
                                          child: const Text('Registrarse'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Medellín, Antioquia · Colombia · 2026',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBrandHeader(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
            border: Border.all(color: theme.colorScheme.outline),
          ),
          child: const Text('🍓', style: TextStyle(fontSize: 31)),
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Fresas del Oriente',
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 23),
              ),
              const SizedBox(height: 3),
              Text(
                AppTokens.locationName,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppTokens.darkSecondaryText
                      : AppTokens.lightSecondaryText,
                ),
              ),
              Text(
                AppTokens.locationDetails,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppTokens.darkSecondaryText
                      : AppTokens.lightSecondaryText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
