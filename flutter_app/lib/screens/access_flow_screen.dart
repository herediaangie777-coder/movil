import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../state/pos_controller.dart';
import '../theme/app_theme.dart';

enum AccessFlow { recovery, registration }

class AccessFlowScreen extends StatefulWidget {
  const AccessFlowScreen({
    super.key,
    required this.controller,
    required this.flow,
  });

  final PosController controller;
  final AccessFlow flow;

  @override
  State<AccessFlowScreen> createState() => _AccessFlowScreenState();
}

class _AccessFlowScreenState extends State<AccessFlowScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _surname = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _code = List.generate(6, (_) => TextEditingController());
  final _codeFocus = List.generate(6, (_) => FocusNode());
  int _step = 0;
  bool _isLoading = false;
  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  String? _error;
  String? _resetToken;

  bool get _isRecovery => widget.flow == AccessFlow.recovery;

  String _recoveryConnectionError() {
    if (_step == 0) {
      return 'No se pudo enviar el correo de recuperación. Inténtalo de nuevo más tarde.';
    }
    if (_step == 1) {
      return 'No se pudo validar el código. Revisa tu conexión e inténtalo de nuevo.';
    }
    return 'No se pudo actualizar la contraseña. Inténtalo de nuevo.';
  }

  String _apiErrorMessage(ApiException error) {
    if (error.code == 'MAIL_NOT_CONFIGURED' ||
        error.code == 'MAIL_DELIVERY_FAILED') {
      return 'No se pudo enviar el correo de recuperación. Inténtalo de nuevo más tarde.';
    }
    if (error.statusCode >= 500) {
      return _isRecovery
          ? 'No se pudo completar la recuperación. Inténtalo de nuevo más tarde.'
          : 'No se pudo crear la cuenta. Inténtalo de nuevo más tarde.';
    }
    return error.message;
  }

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _surname.dispose();
    _phone.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    for (final controller in _code) {
      controller.dispose();
    }
    for (final focus in _codeFocus) {
      focus.dispose();
    }
    super.dispose();
  }

  String? _validEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Ingresa tu correo.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Ingresa un correo válido.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isRecovery && _step == 1 && _code.any((input) => input.text.isEmpty)) {
      setState(() => _error = 'Ingresa los 6 dígitos del código.');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (!_isRecovery) {
        await widget.controller.register(
          name: _name.text,
          surname: _surname.text,
          email: _email.text,
          phone: _phone.text,
          password: _password.text,
        );
        if (mounted) Navigator.pop(context, _email.text.trim());
      } else if (_step == 0) {
        await widget.controller.requestPasswordReset(_email.text);
        if (mounted) setState(() => _step = 1);
      } else if (_step == 1) {
        _resetToken = await widget.controller.verifyPasswordResetCode(
          email: _email.text,
          code: _code.map((input) => input.text).join(),
        );
        if (mounted) setState(() => _step = 2);
      } else {
        await widget.controller.resetPassword(
          email: _email.text,
          resetToken: _resetToken!,
          password: _password.text,
        );
        if (mounted) Navigator.pop(context, 'password-updated');
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = _apiErrorMessage(error));
      }
    } on ApiUnavailableException {
      if (mounted) {
        setState(() => _error = _isRecovery
            ? _recoveryConnectionError()
            : 'No se pudo crear la cuenta. Revisa tu conexión.');
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _error = _isRecovery
            ? 'No se pudo completar la recuperación. Verifica los datos e inténtalo de nuevo.'
            : error.message);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback toggleObscure,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      autofillHints: const [AutofillHints.newPassword],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
          onPressed: toggleObscure,
          icon: Icon(obscure
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined),
        ),
      ),
      validator: (value) {
        final password = value ?? '';
        if (password.length < 8) return 'Usa al menos 8 caracteres.';
        if (password.length > 255) return 'Máximo 255 caracteres.';
        if (label == 'Confirmar contraseña' && password != _password.text) {
          return 'Las contraseñas no coinciden.';
        }
        return null;
      },
    );
  }

  Widget _emailField({String label = 'Usuario / correo'}) {
    return TextFormField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.email_outlined),
      ),
      validator: _validEmail,
    );
  }

  Widget _pinFields() {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Código de 6 dígitos',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final gap = constraints.maxWidth < 300 ? 4.0 : 8.0;
            return Row(
              children: List.generate(6, (index) {
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: index == 0 ? 0 : gap),
                    child: TextField(
                      controller: _code[index],
                      focusNode: _codeFocus[index],
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 1,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      style: Theme.of(context).textTheme.titleLarge,
                      decoration: InputDecoration(
                        counterText: '',
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 12),
                        filled: true,
                        fillColor: colors.surface,
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusStandard),
                          borderSide: BorderSide(color: colors.outline),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusStandard),
                          borderSide: BorderSide(
                            color: colors.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                      onChanged: (value) {
                        if (value.isNotEmpty && index < 5) {
                          _codeFocus[index + 1].requestFocus();
                        } else if (value.isEmpty && index > 0) {
                          _codeFocus[index - 1].requestFocus();
                        }
                        setState(() => _error = null);
                      },
                    ),
                  ),
                );
              }),
            );
          },
        ),
      ],
    );
  }

  List<Widget> _recoveryFields() {
    if (_step == 0) {
      return [
        Text(
          'Ingresa usuario',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Te enviaremos un código de 6 dígitos a tu correo.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        _emailField(),
      ];
    }
    if (_step == 1) {
      return [
        Text(
          'Validar código',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Si el correo está registrado, enviamos un código de 6 dígitos. '
          'Revisa tu bandeja de entrada y spam.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 22),
        _pinFields(),
      ];
    }
    return [
      Text(
        'Ingresar nueva contraseña',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 18),
      _passwordField(
        controller: _password,
        label: 'Nueva contraseña',
        obscure: _hidePassword,
        toggleObscure: () => setState(() => _hidePassword = !_hidePassword),
      ),
      const SizedBox(height: 14),
      _passwordField(
        controller: _confirmPassword,
        label: 'Confirmar contraseña',
        obscure: _hideConfirmPassword,
        toggleObscure: () =>
            setState(() => _hideConfirmPassword = !_hideConfirmPassword),
      ),
    ];
  }

  List<Widget> _registrationFields() => [
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre'),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Ingresa tu nombre.'
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _surname,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Apellido'),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Ingresa tu apellido.'
              : null,
        ),
        const SizedBox(height: 12),
        _emailField(),
        const SizedBox(height: 12),
        TextFormField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Teléfono (opcional)'),
        ),
        const SizedBox(height: 12),
        _passwordField(
          controller: _password,
          label: 'Contraseña',
          obscure: _hidePassword,
          toggleObscure: () => setState(() => _hidePassword = !_hidePassword),
        ),
        const SizedBox(height: 12),
        _passwordField(
          controller: _confirmPassword,
          label: 'Confirmar contraseña',
          obscure: _hideConfirmPassword,
          toggleObscure: () =>
              setState(() => _hideConfirmPassword = !_hideConfirmPassword),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final title = _isRecovery ? 'Recuperar clave' : 'Registrarse';
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusLogin),
                  side: BorderSide(color: theme.colorScheme.outline),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_isRecovery) ...[
                          Text(
                            'Las cuentas nuevas se crean con perfil de Vendedor.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                        ],
                        ...(_isRecovery
                            ? _recoveryFields()
                            : _registrationFields()),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _isLoading ? null : _submit,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isRecovery
                                      ? [
                                          'Recuperar clave',
                                          'Validar',
                                          'Actualizar'
                                        ][_step]
                                      : 'Crear cuenta',
                                ),
                        ),
                        if (_isRecovery && _step > 0) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : () => setState(() {
                                      _error = null;
                                      _step--;
                                    }),
                            child: const Text('Volver'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
