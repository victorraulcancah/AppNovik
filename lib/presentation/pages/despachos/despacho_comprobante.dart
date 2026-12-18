import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/document_entity.dart' show DownloadedFile;
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import '../../utils/download_file.dart';
import '../pdf_zoom_page.dart';
import 'despacho_almacen_comun.dart';
import 'despacho_incidencia_productos.dart' show elegirFotoEvidencia;

// El comprobante de la agencia (video del cliente del 07/12): al entregar se escanea con la cámara, se convierte a un
// PDF liviano y queda en el seguimiento del pedido.

/// La foto convertida a un PDF de una hoja liviano: en sus colores (pedido del cliente, 11/12), con el lado mayor de
/// 1400 px y JPEG al 55 %.
Future<Uint8List> comprobanteAPdf(Uint8List foto) async {
  final original = img.decodeImage(foto);
  if (original == null) throw const FormatException('No es una imagen');
  var imagen = img.bakeOrientation(original);
  if (math.max(imagen.width, imagen.height) > 1400) {
    final apaisada = imagen.width >= imagen.height;
    imagen = img.copyResize(
      imagen,
      width: apaisada ? 1400 : null,
      height: apaisada ? null : 1400,
      interpolation: img.Interpolation.average,
    );
  }
  final jpg = img.encodeJpg(imagen, quality: 55);

  // La hoja tiene la forma de la foto (sin márgenes en blanco) y el ancho de una A4.
  final ancho = PdfPageFormat.a4.width;
  final doc = pw.Document()
    ..addPage(
      pw.Page(
        pageFormat: PdfPageFormat(ancho, ancho * imagen.height / imagen.width),
        build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
      ),
    );
  return doc.save();
}

/// La conversión fuera del hilo de la pantalla. Cambiable en las pruebas.
Future<Uint8List> Function(Uint8List foto) convertirComprobante = (foto) => compute(comprobanteAPdf, foto);

/// La foto derecha (según cómo la guardó el teléfono) y girada [giro] cuartos de vuelta a la derecha, en JPEG.
Uint8List girarFotoComprobante((Uint8List, int) e) {
  final (foto, giro) = e;
  final original = img.decodeImage(foto);
  if (original == null) throw const FormatException('No es una imagen');
  var imagen = img.bakeOrientation(original);
  if (math.max(imagen.width, imagen.height) > 1400) {
    final apaisada = imagen.width >= imagen.height;
    imagen = img.copyResize(imagen, width: apaisada ? 1400 : null, height: apaisada ? null : 1400);
  }
  if (giro % 4 != 0) imagen = img.copyRotate(imagen, angle: 90 * (giro % 4));
  return img.encodeJpg(imagen, quality: 85);
}

/// El giro fuera del hilo de la pantalla. Cambiable en las pruebas.
Future<Uint8List> Function(Uint8List foto, int giro) girarComprobante = (foto, giro) =>
    compute(girarFotoComprobante, (foto, giro));

/// El comprobante que se está adjuntando. La foto se ve antes de guardar y se puede girar (pedido del cliente, 17/12:
/// salía echada y no se acordaban cómo la subieron).
class ComprobanteEscaneado extends ChangeNotifier {
  Uint8List? pdf;
  bool convirtiendo = false;
  String? error;

  /// La foto tal como se tomó, la que se ve (ya girada) y los cuartos de vuelta a la derecha.
  Uint8List? _foto;
  Uint8List? vista;
  int giro = 0;

  /// Habilita "Marcar entregado".
  final listo = ValueNotifier<bool>(false);
  bool _cerrado = false;

  Future<void> escanear(BuildContext context) async {
    if (convirtiendo) return;
    final Uint8List? foto;
    try {
      foto = await elegirFotoEvidencia(context);
    } on PlatformException {
      if (_cerrado) return;
      error = 'No se pudo abrir la cámara: revisa el permiso';
      notifyListeners();
      return;
    }
    if (foto == null || _cerrado) return;
    _foto = foto;
    giro = 0;
    await _convertir();
  }

  /// Un cuarto de vuelta a la derecha.
  Future<void> girar() async {
    if (convirtiendo || _foto == null) return;
    giro = (giro + 1) % 4;
    await _convertir();
  }

  Future<void> _convertir() async {
    final foto = _foto!;
    convirtiendo = true;
    error = null;
    listo.value = false;
    notifyListeners();
    try {
      final derecha = await girarComprobante(foto, giro);
      if (_cerrado) return;
      vista = derecha;
      pdf = await convertirComprobante(derecha);
    } catch (_) {
      pdf = null;
      vista = null;
      error = 'No se pudo leer la foto: vuelve a escanear';
    }
    if (_cerrado) return;
    convirtiendo = false;
    listo.value = pdf != null;
    notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    listo.dispose();
    super.dispose();
  }
}

/// Alto del recuadro del comprobante, igual vacío y con la foto.
const double _altoCampo = 168;

/// El recuadro "Escanear comprobante": siempre del mismo alto, antes, mientras convierte y ya con el PDF. Con la foto
/// puesta se ve cómo quedó, con "Girar" y "Cambiar".
class ComprobanteCampo extends StatelessWidget {
  final ComprobanteEscaneado c;
  const ComprobanteCampo({super.key, required this.c});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final pdf = c.pdf;
        final vista = c.vista;
        if (pdf != null && vista != null) return _ConVista(c: c, vista: vista);
        final (titulo, detalle) = c.convirtiendo
            ? ('Convirtiendo a PDF…', 'Un momento')
            : c.error != null
            ? ('Escanear comprobante', c.error!)
            : pdf != null
            ? ('Comprobante listo', 'PDF de ${NumberFormat('#,##0', 'en_US').format(pdf.length / 1024)} KB · tocar para cambiarlo')
            : ('Escanear comprobante', 'Conversión automática a PDF');
        // Azul como en el diseño del cliente; verde con el PDF listo.
        final azul = theme.brightness == Brightness.dark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);
        final color = pdf != null && !c.convirtiendo ? despachoVerde(context) : azul;
        return Semantics(
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => c.escanear(context),
            child: Container(
              height: _altoCampo,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 32,
                    width: 32,
                    child: c.convirtiendo
                        ? const Padding(padding: EdgeInsets.all(4), child: CircularProgressIndicator(strokeWidth: 2.4))
                        : Icon(
                            pdf != null ? Icons.check_circle_outline : Icons.document_scanner_outlined,
                            size: 30,
                            color: color,
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(titulo, style: theme.textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    detalle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.error != null ? scheme.error : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// La foto ya convertida: se ve cómo quedó (por si salió echada) con "Girar" y "Cambiar". Mismo alto que el recuadro
/// vacío, para que la ventana no salte.
class _ConVista extends StatelessWidget {
  final ComprobanteEscaneado c;
  final Uint8List vista;
  const _ConVista({required this.c, required this.vista});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      key: const Key('comprobante-vista'),
      height: _altoCampo,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 112,
            height: double.infinity,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.memory(vista, fit: BoxFit.contain, cacheWidth: 400, gaplessPlayback: true),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle_outline, size: 20, color: despachoVerde(context)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Comprobante listo',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: despachoVerde(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Revisa que se lea derecho',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                // Uno debajo del otro: en un teléfono angosto, lado a lado no entran.
                SizedBox(
                  height: 36,
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('girar-comprobante'),
                    onPressed: c.convirtiendo ? null : c.girar,
                    icon: c.convirtiendo
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.rotate_right, size: 18),
                    label: const Text('Girar'),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: c.convirtiendo ? null : () => c.escanear(context),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Cambiar'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// El PDF del comprobante de un pedido entregado: se ve, se acerca, se descarga, se comparte o se imprime. Con
/// [constancia], la constancia de entrega (delivery y retiro en tienda) en vez del comprobante de la agencia.
Future<void> showComprobante(BuildContext context, {required int saleId, required String codigo, bool constancia = false}) {
  final repo = context.read<DespachoAlmacenRepository>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _ComprobantePage(repo: repo, saleId: saleId, codigo: codigo, constancia: constancia),
    ),
  );
}

class _ComprobantePage extends StatefulWidget {
  final DespachoAlmacenRepository repo;
  final int saleId;
  final String codigo;
  final bool constancia;

  const _ComprobantePage({required this.repo, required this.saleId, required this.codigo, required this.constancia});

  @override
  State<_ComprobantePage> createState() => _ComprobantePageState();
}

class _ComprobantePageState extends State<_ComprobantePage> {
  Uint8List? _pdf;
  String? _error;

  String get _fileName => '${widget.constancia ? 'Constancia' : 'Comprobante'} ${widget.codigo}.pdf';
  String get _titulo => widget.constancia ? 'Constancia de entrega' : 'Comprobante de agencia';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    final r = widget.constancia
        ? await widget.repo.getConstancia(widget.saleId)
        : await widget.repo.getComprobante(widget.saleId);
    if (!mounted) return;
    setState(() {
      if (r.isLeft) {
        _error = r.left.message;
      } else {
        _pdf = r.right;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pdf = _pdf;
    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.picture_as_pdf_outlined,
            title: _titulo,
            subtitle: widget.codigo,
            trailing: IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: _error != null
                ? AppEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: widget.constancia ? 'No se pudo cargar la constancia' : 'No se pudo cargar el comprobante',
                    message: _error,
                    action: AppButton(label: 'Reintentar', onPressed: _cargar),
                  )
                : pdf == null
                ? const Center(child: CircularProgressIndicator())
                : PdfPreview(
                    build: (_) async => pdf,
                    pdfFileName: _fileName,
                    canChangePageFormat: false,
                    canChangeOrientation: false,
                    canDebug: false,
                    allowSharing: true,
                    allowPrinting: true,
                    actions: [
                      PdfPreviewAction(
                        icon: const Icon(Icons.zoom_in),
                        onPressed: (context, build, pageFormat) =>
                            openPdfZoom(context, pdf: pdf, title: _titulo, subtitle: widget.codigo),
                      ),
                      PdfPreviewAction(
                        icon: const Icon(Icons.download_outlined),
                        onPressed: (context, build, pageFormat) =>
                            downloadFile(context, DownloadedFile(name: _fileName, bytes: pdf)),
                      ),
                    ],
                    loadingWidget: const CircularProgressIndicator(),
                    onError: (context, error) => Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(child: Text('No se pudo mostrar el PDF: $error')),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
