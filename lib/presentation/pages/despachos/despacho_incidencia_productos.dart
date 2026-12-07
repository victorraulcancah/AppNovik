import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_repository.dart';
import '../../components/components.dart';

// Los productos afectados de una incidencia (video del cliente del 07/12): al registrarla se eligen los códigos del
// pedido y cuántos están dañados o faltan; en el producto dañado, además, su serie y una foto. Y cómo se ven después.

String _unidades(double n) => NumberFormat('#,##0.##', 'en_US').format(n);

/// Pide la foto a la cámara o a la galería, achicada para subirla. Cambiable en las pruebas.
Future<Uint8List?> Function(BuildContext context) elegirFotoEvidencia = _elegirFoto;

Future<Uint8List?> _elegirFoto(BuildContext context) async {
  final origen = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (origen == null) return null;
  final foto = await ImagePicker().pickImage(source: origen, maxWidth: 1600, maxHeight: 1600, imageQuality: 70);
  return foto?.readAsBytes();
}

/// Una línea de "Productos afectados".
class FilaAfectada {
  ProductoDelPedido? producto;
  final cantidad = TextEditingController(text: '1');
  final serie = TextEditingController();

  /// Se quiso escribir más de lo solicitado: se avisa hasta el siguiente cambio válido.
  bool excedido = false;

  FilaAfectada([this.producto]) {
    _ajustar();
  }

  double? get valor => double.tryParse(cantidad.text.trim());

  bool get completa {
    final p = producto, n = valor;
    return p != null && n != null && n > 0 && n <= p.cantidad;
  }

  void elegir(ProductoDelPedido p) {
    producto = p;
    excedido = false;
    _ajustar();
  }

  // Al cambiar de producto, la cantidad no puede quedar por encima de lo solicitado.
  void _ajustar() {
    final p = producto, n = valor;
    if (p != null && (n == null || n > p.cantidad)) cantidad.text = _unidades(n == null ? 1 : p.cantidad);
  }

  void dispose() {
    cantidad.dispose();
    serie.dispose();
  }
}

/// Lo que se va llenando en "Registrar incidencia".
class ReporteIncidencia extends ChangeNotifier {
  String? motivo;
  List<ProductoDelPedido> _delPedido = const [];
  final filas = <FilaAfectada>[];
  final comentario = TextEditingController();
  Uint8List? foto;
  String? errorFoto;

  /// Habilita "Registrar incidencia".
  final listo = ValueNotifier<bool>(false);

  List<ProductoDelPedido> get delPedido => _delPedido;

  bool get pideProductos => motivosConProductos.contains(motivo) && _delPedido.isNotEmpty;

  bool get danado => motivo == 'producto_danado';

  void cargar(List<ProductoDelPedido> productos) {
    if (identical(_delPedido, productos)) return;
    _delPedido = productos;
  }

  void cambiar([VoidCallback? f]) {
    f?.call();
    if (pideProductos && filas.isEmpty) filas.add(FilaAfectada(_delPedido.first));
    listo.value = motivo != null && (!pideProductos || filas.every((x) => x.completa));
    notifyListeners();
  }

  /// Los productos que se pueden elegir en una fila: los que no están en otra.
  List<ProductoDelPedido> libres(FilaAfectada fila) => [
    for (final p in _delPedido)
      if (!filas.any((f) => f != fila && f.producto?.productSaleId == p.productSaleId)) p,
  ];

  bool get quedanProductos => filas.length < _delPedido.length;

  void quitar(FilaAfectada fila) {
    cambiar(() => filas.remove(fila));
    // Se libera cuando la pantalla ya soltó sus campos.
    WidgetsBinding.instance.addPostFrameCallback((_) => fila.dispose());
  }

  List<ProductoReportado> get productos => !pideProductos
      ? const []
      : [
          for (final f in filas)
            ProductoReportado(
              productSaleId: f.producto!.productSaleId,
              cantidad: f.valor!,
              serie: danado && f.serie.text.trim().isNotEmpty ? f.serie.text.trim() : null,
            ),
        ];

  /// La foto como data URL (solo en el producto dañado).
  String? get evidencia {
    final bytes = foto;
    if (!danado || bytes == null) return null;
    final png = bytes.length > 3 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47;
    return 'data:image/${png ? 'png' : 'jpeg'};base64,${base64Encode(bytes)}';
  }

  @override
  void dispose() {
    for (final f in filas) {
      f.dispose();
    }
    comentario.dispose();
    listo.dispose();
    super.dispose();
  }
}

/// "Productos afectados": una tarjeta por producto y "Agregar producto".
class ProductosAfectadosForm extends StatelessWidget {
  final ReporteIncidencia r;
  const ProductosAfectadosForm({super.key, required this.r});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppSectionTitle('Productos afectados'),
      for (var i = 0; i < r.filas.length; i++)
        Padding(
          key: ObjectKey(r.filas[i]),
          padding: const EdgeInsets.only(bottom: 8),
          child: _TarjetaProducto(r: r, fila: r.filas[i], numero: i + 1),
        ),
      OutlinedButton.icon(
        onPressed: r.quedanProductos ? () => r.cambiar(() => r.filas.add(FilaAfectada())) : null,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Agregar producto'),
      ),
    ],
  );
}

class _TarjetaProducto extends StatelessWidget {
  final ReporteIncidencia r;
  final FilaAfectada fila;
  final int numero;

  const _TarjetaProducto({required this.r, required this.fila, required this.numero});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = fila.producto;
    final gris = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    // Cantidades enteras salvo que el pedido traiga decimales.
    final entero = p == null || p.cantidad == p.cantidad.roundToDouble();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 32,
            child: Row(
              children: [
                Expanded(child: Text('Producto $numero', style: gris)),
                if (r.filas.length > 1)
                  IconButton(
                    tooltip: 'Quitar producto',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => r.quitar(fila),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          DropdownButtonFormField<int>(
            key: ValueKey('producto-$numero-${p?.productSaleId}'),
            initialValue: p?.productSaleId,
            isExpanded: true,
            hint: const Text('Seleccionar producto'),
            items: [
              for (final o in r.libres(fila))
                DropdownMenuItem(
                  value: o.productSaleId,
                  child: Text(o.codigo, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) => r.cambiar(() => fila.elegir(r.delPedido.firstWhere((o) => o.productSaleId == id))),
          ),
          // El nombre bajo el código, siempre en su línea.
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(p?.nombre ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: gris),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Solicitado', style: gris),
                    SizedBox(
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          p == null ? '—' : '${_unidades(p.cantidad)} und.',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      fila.excedido && p != null
                          ? 'Máximo ${_unidades(p.cantidad)}'
                          : r.danado
                          ? 'Cantidad dañada'
                          : 'Cantidad faltante',
                      style: fila.excedido ? gris?.copyWith(color: scheme.error) : gris,
                    ),
                    TextField(
                      key: Key('cantidad-$numero'),
                      controller: fila.cantidad,
                      enabled: p != null,
                      keyboardType: TextInputType.numberWithOptions(decimal: !entero),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(entero ? r'^\d{0,6}' : r'^\d{0,6}(\.\d{0,2})?')),
                        // Nunca más de lo que pidió el cliente: ese número no se llega a escribir.
                        TextInputFormatter.withFunction((antes, ahora) {
                          final n = double.tryParse(ahora.text);
                          fila.excedido = n != null && p != null && n > p.cantidad;
                          if (fila.excedido) r.cambiar();
                          return fila.excedido ? antes : ahora;
                        }),
                      ],
                      onChanged: (_) => r.cambiar(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (r.danado) ...[
            const SizedBox(height: 8),
            Text('Número de serie (si corresponde)', style: gris),
            TextField(
              key: Key('serie-$numero'),
              controller: fila.serie,
              inputFormatters: [LengthLimitingTextInputFormatter(100)],
              decoration: InputDecoration(
                hintText: 'Escanear o ingresar serie',
                suffixIcon: BarcodeScanButton(
                  onScanned: (s) => r.cambiar(() => fila.serie.text = s),
                  style: const ButtonStyle(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Adjuntar evidencia fotográfica": el recuadro y, con la foto puesta, su miniatura (el mismo alto).
class EvidenciaFotograficaCampo extends StatelessWidget {
  final ReporteIncidencia r;
  const EvidenciaFotograficaCampo({super.key, required this.r});

  Future<void> _elegir(BuildContext context) async {
    try {
      final bytes = await elegirFotoEvidencia(context);
      if (bytes == null) return;
      r.cambiar(() {
        if (bytes.length > 2800000) {
          r.errorFoto = 'La foto es muy pesada, elige otra';
        } else {
          r.foto = bytes;
          r.errorFoto = null;
        }
      });
    } on PlatformException {
      r.cambiar(() => r.errorFoto = 'No se pudo abrir la cámara o la galería');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foto = r.foto;
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _elegir(context),
        child: SizedBox(
          height: 88,
          child: foto == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.photo_camera_outlined, color: scheme.onSurfaceVariant),
                    const SizedBox(height: 6),
                    Text(
                      r.errorFoto ?? 'Adjuntar evidencia fotográfica',
                      style: TextStyle(color: r.errorFoto == null ? null : scheme.error),
                    ),
                  ],
                )
              : Row(
                  children: [
                    const SizedBox(width: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(foto, width: 64, height: 64, fit: BoxFit.cover, gaplessPlayback: true),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('Foto adjunta\nToca para cambiarla')),
                    IconButton(
                      tooltip: 'Quitar foto',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => r.cambiar(() => r.foto = null),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// En una incidencia ya registrada: sus productos afectados y la foto.
class ProductosAfectadosDetalle extends StatelessWidget {
  final IncidenciaDespacho incidencia;
  const ProductosAfectadosDetalle({super.key, required this.incidencia});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gris = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (incidencia.productos.isNotEmpty) ...[
          const AppSectionTitle('Productos afectados'),
          for (final p in incidencia.productos)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.codigo, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: gris),
                        if (p.serie != null) Text('Serie ${p.serie}', style: gris),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${_unidades(p.cantidad)} de ${_unidades(p.solicitado)} und.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
        ],
        if (incidencia.tieneEvidencia)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _verEvidencia(context, incidencia.id),
              icon: const Icon(Icons.photo_outlined, size: 18),
              label: const Text('Ver evidencia fotográfica'),
            ),
          ),
      ],
    );
  }
}

Future<void> _verEvidencia(BuildContext context, int id) {
  final foto = context.read<DespachoRepository>().getEvidencia(id: id);
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        height: 480,
        child: Column(
          children: [
            Expanded(
              child: FutureBuilder(
                future: foto,
                builder: (context, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final r = snap.data!;
                  final bytes = r.isLeft ? null : Uri.tryParse(r.right)?.data?.contentAsBytes();
                  if (bytes == null) {
                    return Center(child: Text(r.isLeft ? r.left.message : 'No se pudo abrir la foto'));
                  }
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: InteractiveViewer(child: Center(child: Image.memory(bytes))),
                  );
                },
              ),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}
