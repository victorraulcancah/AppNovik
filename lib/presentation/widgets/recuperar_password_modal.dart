import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../components/components.dart';

/// "¿Olvidaste tu contraseña?" del inicio de sesión, como en la web: pide el correo y el servidor
/// le manda el enlace para restablecerla.
Future<void> showRecuperarPasswordModal(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final formKey = GlobalKey<FormState>();
  final correo = TextEditingController();
  final error = ValueNotifier<String?>(null);

  var enviado = false;
  await showAppModal(
    context,
    title: 'Recuperar contraseña',
    subtitle: 'Te enviaremos un correo con un enlace para restablecerla.',
    icon: Icons.mail_outline,
    primaryLabel: 'Enviar',
    formKey: formKey,
    error: error,
    onPrimary: () async {
      error.value = null;
      final problema = await _pedirEnlace(correo.text.trim());
      if (problema != null) {
        error.value = problema;
        throw StateError(problema);
      }
      enviado = true;
    },
    child: AppDisposer(
      onDispose: [correo.dispose, error.dispose],
      child: AppTextField(
        controller: correo,
        label: 'Correo',
        prefixIcon: Icons.alternate_email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        validator: (v) =>
            RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Ingresa un correo válido',
      ),
    ),
  );

  if (!enviado) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Correo enviado. Revisa tu bandeja de entrada o el spam.')));
}

/// `null` si se envió; si no, el motivo. De la respuesta solo se mira el código.
Future<String?> _pedirEnlace(String correo) async {
  try {
    final respuesta = await http
        .post(
          Uri.parse('${ApiConstants.baseUrl}/recuperar-password'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            if (ApiConstants.apiHost.isNotEmpty) 'Host': ApiConstants.apiHost,
          },
          body: jsonEncode({'email': correo}),
        )
        .timeout(const Duration(seconds: 30));
    return switch (respuesta.statusCode) {
      >= 200 && < 300 => null,
      404 => 'No existe un usuario con ese correo',
      422 => 'Ingresa un correo válido',
      _ => 'No se pudo enviar el correo. Intenta de nuevo.',
    };
  } catch (_) {
    return 'Sin conexión con el servidor. Intenta de nuevo.';
  }
}
