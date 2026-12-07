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

/// La foto convertida a un PDF de una hoja que pese lo menos posible (pedido del cliente): en grises, con el lado
/// mayor de 1400 px y JPEG al 55 %.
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
  final jpg = img.encodeJpg(img.grayscale(imagen), quality: 55);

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

/// El comprobante que se está adjuntando.
class ComprobanteEscaneado extends ChangeNotifier {
  Uint8List? pdf;
  bool convirtiendo = false;
  String? error;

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
    convirtiendo = true;
    error = null;
    listo.value = false;
    notifyListeners();
    try {
      pdf = await convertirComprobante(foto);
    } catch (_) {
      pdf = null;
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

/// El recuadro "Escanear comprobante": siempre del mismo alto, antes, mientras convierte y ya con el PDF.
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
              height: 118,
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

/// El PDF del comprobante de un pedido entregado: se ve, se acerca, se descarga, se comparte o se imprime.
Future<void> showComprobante(BuildContext context, {required int saleId, required String codigo}) {
  final repo = context.read<DespachoAlmacenRepository>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _ComprobantePage(repo: repo, saleId: saleId, codigo: codigo),
    ),
  );
}

class _ComprobantePage extends StatefulWidget {
  final DespachoAlmacenRepository repo;
  final int saleId;
  final String codigo;

  const _ComprobantePage({required this.repo, required this.saleId, required this.codigo});

  @override
  State<_ComprobantePage> createState() => _ComprobantePageState();
}

class _ComprobantePageState extends State<_ComprobantePage> {
  Uint8List? _pdf;
  String? _error;

  String get _fileName => 'Comprobante ${widget.codigo}.pdf';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    final r = await widget.repo.getComprobante(widget.saleId);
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
            title: 'Comprobante de agencia',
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
                    title: 'No se pudo cargar el comprobante',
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
                            openPdfZoom(context, pdf: pdf, title: 'Comprobante de agencia', subtitle: widget.codigo),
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
