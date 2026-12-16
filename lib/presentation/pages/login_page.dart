import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../components/components.dart';
import '../providers/auth_provider.dart';
import '../widgets/recuperar_password_modal.dart';

/// Azul del botón y de "¿Olvidaste tu contraseña?" en el diseño del cliente.
const _azul = Color(0xFF0052E0);

/// Inicio de sesión, como el diseño del cliente (16/12): fondo blanco, la N azul con "Novi-k"
/// debajo, los dos campos, el enlace para recuperar la contraseña y el botón.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usuarioController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;

  /// El diseño no lleva la casilla "Recordar mis credenciales": quien ya las tenía guardadas
  /// las conserva, y a nadie más se le guardan.
  bool _remember = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefill());
  }

  @override
  void dispose() {
    _usuarioController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _prefill() async {
    final auth = context.read<AuthProvider>();
    await auth.loadSavedCredentials();
    final saved = auth.savedCredentials;
    if (!mounted || saved == null) return;
    setState(() {
      _usuarioController.text = saved.usuario;
      _passwordController.text = saved.password;
      _remember = true;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await context.read<AuthProvider>().login(
      _usuarioController.text,
      _passwordController.text,
      remember: _remember,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: dark ? theme.colorScheme.surface : Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppEntrance(offset: 24, child: _marca(dark)),
                        const SizedBox(height: 64),
                        AppEntrance(delay: const Duration(milliseconds: 200), child: _form()),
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

  Widget _marca(bool dark) {
    return Column(
      children: [
        Image.asset('assets/images/logo_n.png', width: 122, excludeFromSemantics: true),
        const SizedBox(height: 12),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Novi-k',
            style: TextStyle(
              fontSize: 42,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: dark ? Colors.white : const Color(0xFF07163A),
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _campo(String hint, IconData icon, {Widget? suffix}) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    OutlineInputBorder borde(Color color, [double ancho = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: ancho),
        );
    final gris = dark ? scheme.onSurfaceVariant : const Color(0xFF5F6368);
    final linea = dark ? scheme.outlineVariant : const Color(0xFFD5D7DB);
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: gris),
      filled: true,
      fillColor: dark ? scheme.surface : Colors.white,
      prefixIcon: Icon(icon, color: gris),
      suffixIcon: suffix,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: borde(linea),
      enabledBorder: borde(linea),
      disabledBorder: borde(linea),
      focusedBorder: borde(_azul, 1.5),
      errorBorder: borde(scheme.error),
      focusedErrorBorder: borde(scheme.error, 1.5),
      errorMaxLines: 2,
    );
  }

  Widget _form() {
    final auth = context.watch<AuthProvider>();
    final loading = auth.status == AuthStatus.loading;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _usuarioController,
              enabled: !loading,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              validator: (v) => Validators.validateRequired(v, 'El usuario'),
              decoration: _campo('Usuario', Icons.person_outline),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordController,
              enabled: !loading,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => Validators.validateRequired(v, 'La contraseña'),
              decoration: _campo(
                'Contraseña',
                Icons.lock_outline,
                suffix: IconButton(
                  tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: dark ? const Color(0xFF93C5FD) : _azul,
                  padding: const EdgeInsets.only(left: 12),
                  minimumSize: const Size(48, 48),
                ),
                onPressed: loading ? null : () => showRecuperarPasswordModal(context),
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            ),
            if (auth.errorMessage != null) ...[
              ErrorBanner(message: auth.errorMessage!),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _azul,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _azul.withValues(alpha: 0.6),
                disabledForegroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: loading ? null : _submit,
              child: loading
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.login, size: 24),
                        SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            'Iniciar sesión',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
