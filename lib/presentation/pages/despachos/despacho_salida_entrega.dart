import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import '../../utils/success_snack.dart';
import 'despacho_almacen_comun.dart';
import 'despacho_comprobante.dart';
import 'despacho_firma_pad.dart';

/// "Marcar en camino": el pedido listo sale del almacén. Quién lo lleva: el chofer que lo marca se lo lleva;
/// almacén elige uno de los choferes registrados o, si lo lleva otra persona, escribe su nombre (pedido del
/// cliente). En agencia se anota el número de seguimiento. Devuelve `true` si salió.
Future<bool> showDespachoEnCamino(BuildContext context, {required DespachoEmbalaje embalaje}) async {
  final repo = context.read<DespachoAlmacenRepository>();
  final quien = TextEditingController();
  final seguimiento = TextEditingController();
  final error = ValueNotifier<String?>(null);
  final agencia = embalaje.detalle.modalidad == ModalidadDespacho.agencia;
  String? mensaje;

  final ok = await showAppModal(
    context,
    title: 'Pedido en camino',
    subtitle: embalaje.codigo ?? embalaje.documento,
    icon: Icons.local_shipping_outlined,
    primaryLabel: 'Marcar en camino',
    error: error,
    onPrimary: () async {
      error.value = null;
      // Si el nombre es el de un chofer registrado, se manda su id (el pedido queda a su cargo); si no, el nombre
      // escrito como repartidor.
      final nombre = quien.text.trim();
      DespachoChofer? chofer;
      for (final c in embalaje.choferes) {
        if (c.name.trim().toLowerCase() == nombre.toLowerCase()) chofer = c;
      }
      final r = await repo.enCamino(
        embalaje.saleId,
        choferId: embalaje.esChofer ? null : chofer?.id,
        repartidor: embalaje.esChofer || chofer != null || nombre.isEmpty ? null : nombre,
        seguimiento: agencia && seguimiento.text.trim().isNotEmpty ? seguimiento.text.trim() : null,
      );
      if (r.isLeft) {
        error.value = r.left.message;
        throw StateError(r.left.message);
      }
      mensaje = r.right;
    },
    child: AppDisposer(
      onDispose: [quien.dispose, seguimiento.dispose, error.dispose],
      child: _EnCaminoBody(embalaje: embalaje, quien: quien, seguimiento: seguimiento, agencia: agencia),
    ),
  );
  if (ok == true && context.mounted) showSuccessSnack(context, mensaje ?? 'Pedido en camino');
  return ok == true;
}

class _EnCaminoBody extends StatelessWidget {
  final DespachoEmbalaje embalaje;
  final TextEditingController quien;
  final TextEditingController seguimiento;
  final bool agencia;

  const _EnCaminoBody({required this.embalaje, required this.quien, required this.seguimiento, required this.agencia});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (embalaje.esChofer)
          Row(
            children: [
              Icon(Icons.local_shipping_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              const Expanded(child: Text('Tú llevas este pedido.')),
            ],
          )
        else ...[
          TextField(
            controller: quien,
            maxLength: 120,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Chofer o repartidor (opcional)',
              hintText: embalaje.choferes.isNotEmpty ? 'Elige un chofer o escribe el nombre' : 'Quién lleva el pedido',
              prefixIcon: const Icon(Icons.local_shipping_outlined),
              counterText: '',
            ),
          ),
          // Los choferes registrados como fichas: tocar una la elige (en la web es la lista del campo).
          if (embalaje.choferes.isNotEmpty) ...[
            const SizedBox(height: 10),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: quien,
              builder: (context, valor, _) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in embalaje.choferes)
                    ChoiceChip(
                      label: Text(c.name),
                      selected: valor.text.trim().toLowerCase() == c.name.trim().toLowerCase(),
                      onSelected: (si) => quien.text = si ? c.name : '',
                    ),
                ],
              ),
            ),
          ],
        ],
        if (agencia) ...[
          const SizedBox(height: 16),
          TextField(
            controller: seguimiento,
            maxLength: 60,
            decoration: InputDecoration(
              labelText: 'N° de seguimiento de la agencia (opcional)',
              hintText: 'Clave o guía de ${embalaje.detalle.agencia ?? 'la agencia'}',
              prefixIcon: const Icon(Icons.confirmation_number_outlined),
              counterText: '',
            ),
          ),
        ],
      ],
    );
  }
}

/// "Marcar entregado". En delivery y retiro: quién lo recibió (puede ser otra persona, por ejemplo un familiar: con su
/// DNI se trae el nombre), una observación y la firma con el dedo (pedido del cliente: queda en el registro de la
/// entrega y en la Orden de despacho). Por agencia: el comprobante escaneado (video del 07/12).
/// Devuelve `true` si se entregó.
Future<bool> showDespachoEntregado(BuildContext context, {required DespachoEmbalaje embalaje}) async {
  if (embalaje.detalle.modalidad == ModalidadDespacho.agencia) return _entregadoPorAgencia(context, embalaje);
  final repo = context.read<DespachoAlmacenRepository>();
  final documento = TextEditingController(text: embalaje.detalle.documento ?? '');
  final recibido = TextEditingController(text: embalaje.detalle.receptor ?? '');
  final observacion = TextEditingController();
  final firma = DespachoFirmaController();
  final error = ValueNotifier<String?>(null);
  final formKey = GlobalKey<FormState>();
  String? mensaje;

  final ok = await showAppModal(
    context,
    title: 'Pedido entregado',
    subtitle: embalaje.codigo ?? embalaje.documento,
    icon: Icons.task_alt,
    primaryLabel: 'Marcar entregado',
    formKey: formKey,
    error: error,
    onPrimary: () async {
      error.value = null;
      final png = await firma.aDataUrl();
      final r = await repo.entregado(
        embalaje.saleId,
        DespachoEntrega(
          recibidoPor: recibido.text,
          recibidoDocumento: documento.text,
          observacion: observacion.text,
          firma: png,
        ),
      );
      if (r.isLeft) {
        error.value = r.left.message;
        throw StateError(r.left.message);
      }
      mensaje = r.right;
    },
    child: AppDisposer(
      onDispose: [documento.dispose, recibido.dispose, observacion.dispose, firma.dispose, error.dispose],
      child: _EntregaBody(repo: repo, documento: documento, recibido: recibido, observacion: observacion, firma: firma),
    ),
  );
  if (ok == true && context.mounted) showSuccessSnack(context, mensaje ?? 'Pedido entregado');
  return ok == true;
}

/// "Confirmar entrega" por agencia (diseño del cliente): la agencia con sus bultos y peso, el comprobante escaneado
/// (sin él no se puede marcar entregado) y una observación.
Future<bool> _entregadoPorAgencia(BuildContext context, DespachoEmbalaje embalaje) async {
  final repo = context.read<DespachoAlmacenRepository>();
  final comprobante = ComprobanteEscaneado();
  final observacion = TextEditingController();
  final error = ValueNotifier<String?>(null);
  String? mensaje;
  final bultos = embalaje.bultos ?? 0;
  final envio = [
    if (bultos > 0) '$bultos bulto${bultos == 1 ? '' : 's'}',
    if (embalaje.peso > 0) despachoKg(embalaje.peso),
  ].join(' · ');

  final ok = await showAppModal(
    context,
    title: 'Confirmar entrega',
    subtitle: [embalaje.documento, embalaje.codigo].whereType<String>().join(' · '),
    icon: Icons.inventory_2_outlined,
    primaryLabel: 'Marcar entregado',
    primaryEnabled: comprobante.listo,
    error: error,
    onPrimary: () async {
      error.value = null;
      final r = await repo.entregado(
        embalaje.saleId,
        DespachoEntrega(
          observacion: observacion.text,
          comprobante: 'data:application/pdf;base64,${base64Encode(comprobante.pdf!)}',
        ),
      );
      if (r.isLeft) {
        error.value = r.left.message;
        throw StateError(r.left.message);
      }
      mensaje = r.right;
    },
    child: AppDisposer(
      onDispose: [comprobante.dispose, observacion.dispose, error.dispose],
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final gris = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
          final seccion = theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Agencia de transporte', style: gris),
                    Text(
                      nombrePropio(embalaje.detalle.agencia ?? '—'),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (envio.isNotEmpty) Text(envio, style: gris),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text('Comprobante de agencia', style: seccion),
              const SizedBox(height: 8),
              ComprobanteCampo(c: comprobante),
              const SizedBox(height: 16),
              Text('Observación (opcional)', style: seccion),
              const SizedBox(height: 8),
              TextField(
                controller: observacion,
                maxLength: 200,
                maxLines: 2,
                decoration: const InputDecoration(hintText: 'Ingresar observación'),
              ),
            ],
          );
        },
      ),
    ),
  );
  if (ok == true && context.mounted) showSuccessSnack(context, mensaje ?? 'Pedido entregado');
  return ok == true;
}

class _EntregaBody extends StatefulWidget {
  final DespachoAlmacenRepository repo;
  final TextEditingController documento;
  final TextEditingController recibido;
  final TextEditingController observacion;
  final DespachoFirmaController firma;

  const _EntregaBody({
    required this.repo,
    required this.documento,
    required this.recibido,
    required this.observacion,
    required this.firma,
  });

  @override
  State<_EntregaBody> createState() => _EntregaBodyState();
}

class _EntregaBodyState extends State<_EntregaBody> {
  static const _ayuda = 'Con 8 dígitos (DNI) u 11 (RUC) se busca el nombre';
  Timer? _espera;
  bool _buscando = false;

  /// Lo que se ve bajo el campo del documento: la ayuda o el resultado de la búsqueda. Siempre ocupa su línea,
  /// así el formulario no salta al buscar.
  String _nota = _ayuda;

  /// La búsqueda en curso: una respuesta vieja (de otro número) se descarta.
  String? _buscado;

  static bool _completo(String n) => RegExp(r'^(\d{8}|\d{11})$').hasMatch(n);

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }

  /// Busca solo cuando se deja de escribir con el número completo (así un RUC no se busca como DNI a la mitad).
  void _alEscribir(String texto) {
    _espera?.cancel();
    final numero = texto.trim();
    if (_nota != _ayuda) setState(() => _nota = _ayuda);
    if (_completo(numero)) _espera = Timer(const Duration(milliseconds: 700), () => _buscar(avisar: false));
  }

  Future<void> _buscar({required bool avisar}) async {
    _espera?.cancel();
    final numero = widget.documento.text.trim();
    if (!_completo(numero)) {
      if (avisar) setState(() => _nota = 'Escribe un DNI de 8 dígitos o un RUC de 11 para buscar');
      return;
    }
    setState(() {
      _buscando = true;
      _buscado = numero;
    });
    final r = await widget.repo.consultarDocumento(numero);
    if (!mounted || _buscado != numero) return;
    final nombre = r.isRight ? r.right : null;
    setState(() {
      _buscando = false;
      if (nombre != null) {
        widget.recibido.text = nombre;
        _nota = 'Encontrado: se llenó el nombre';
      } else {
        _nota = 'No se encontró el documento: escribe el nombre a mano';
      }
    });
    if (nombre != null) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Primero el DNI con la lupa (pedido del cliente): puede recibir otra persona; al buscar su DNI se llena el
        // nombre, y si no se encuentra se escribe a mano.
        TextField(
          controller: widget.documento,
          keyboardType: TextInputType.number,
          maxLength: 20,
          onChanged: _alEscribir,
          onSubmitted: (_) => _buscar(avisar: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Za-z]'))],
          decoration: InputDecoration(
            labelText: 'DNI / RUC de quien recibe',
            prefixIcon: const Icon(Icons.badge_outlined),
            counterText: '',
            helperText: _nota,
            helperMaxLines: 1,
            suffixIcon: _buscando
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
                  )
                : IconButton(
                    tooltip: 'Buscar en RENIEC / SUNAT',
                    icon: const Icon(Icons.search),
                    onPressed: () => _buscar(avisar: true),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: widget.recibido,
          maxLength: 150,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Recibido por',
            prefixIcon: Icon(Icons.person_outline),
            counterText: '',
          ),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido' : null,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: widget.observacion,
          maxLength: 200,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Observación (opcional)',
            prefixIcon: Icon(Icons.notes_outlined),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Firma de quien recibe (opcional)',
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        DespachoFirmaPad(controller: widget.firma),
      ],
    );
  }
}
