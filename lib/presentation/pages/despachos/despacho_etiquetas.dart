import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/failures.dart';
import '../../../core/utils/either.dart';
import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/entities/document_entity.dart' show DownloadedFile;
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import '../../utils/download_file.dart';
import '../pdf_zoom_page.dart';

/// Etiquetas de despacho del pedido, una por bulto (pedido del cliente). En el celular se ve el PDF que arma el
/// servidor (`GET /gestion-despachos/{saleId}/etiquetas?formato=`), igual al que la web descarga o comparte, con el
/// cambio entre A4 (dos por hoja) y ticket de 80 mm, e imprimir, compartir y descargar.
Future<void> openDespachoEtiquetas(
  BuildContext context, {
  required int saleId,
  required String codigo,
  required String documento,
}) {
  final repo = context.read<DespachoAlmacenRepository>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _DespachoPdfPage(
        icono: Icons.sell_outlined,
        titulo: 'Etiquetas Nro: $codigo',
        subtitulo: codigo == documento ? null : documento,
        conFormato: true,
        nombre: (f) => 'Etiquetas $codigo (${f.key}).pdf',
        cargar: (f) => repo.getEtiquetas(saleId, f),
      ),
    ),
  );
}

/// La guía de remisión del pedido en PDF (el del servidor), para imprimirla o compartirla desde el embalaje.
Future<void> openDespachoGuiaPdf(BuildContext context, {required DespachoGuia guia, String? documento}) {
  final repo = context.read<DespachoAlmacenRepository>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _DespachoPdfPage(
        icono: Icons.description_outlined,
        titulo: 'Guía de remisión ${guia.numero}',
        subtitulo: documento,
        conFormato: false,
        nombre: (_) => '${guia.numero}.pdf',
        cargar: (_) => repo.getGuiaPdf(guia.id),
      ),
    ),
  );
}

class _DespachoPdfPage extends StatefulWidget {
  final IconData icono;
  final String titulo;
  final String? subtitulo;

  /// Con el cambio entre A4 y ticket de 80 mm.
  final bool conFormato;
  final String Function(DespachoFormatoEtiqueta formato) nombre;
  final Future<Either<Failure, Uint8List>> Function(DespachoFormatoEtiqueta formato) cargar;

  const _DespachoPdfPage({
    required this.icono,
    required this.titulo,
    required this.subtitulo,
    required this.conFormato,
    required this.nombre,
    required this.cargar,
  });

  @override
  State<_DespachoPdfPage> createState() => _DespachoPdfPageState();
}

class _DespachoPdfPageState extends State<_DespachoPdfPage> {
  var _formato = DespachoFormatoEtiqueta.a4;

  /// Cada formato se pide una sola vez: volver al anterior no lo vuelve a descargar.
  final _pdfs = <DespachoFormatoEtiqueta, Uint8List>{};
  final _errores = <DespachoFormatoEtiqueta, String>{};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final formato = _formato;
    setState(() => _errores.remove(formato));
    final r = await widget.cargar(formato);
    if (!mounted) return;
    setState(() {
      if (r.isLeft) {
        _errores[formato] = r.left.message;
      } else {
        _pdfs[formato] = r.right;
      }
    });
  }

  void _cambiar(DespachoFormatoEtiqueta formato) {
    setState(() => _formato = formato);
    if (!_pdfs.containsKey(formato)) _cargar();
  }

  Widget _contenido() {
    final error = _errores[_formato];
    if (error != null) {
      return AppEmptyState(
        icon: Icons.cloud_off_outlined,
        error: true,
        title: 'No se pudo cargar el PDF',
        message: error,
        action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: _cargar),
      );
    }
    final pdf = _pdfs[_formato];
    if (pdf == null) return const Center(child: CircularProgressIndicator());
    final nombre = widget.nombre(_formato);
    return PdfPreview(
      key: ValueKey(_formato),
      build: (_) async => pdf,
      pdfFileName: nombre,
      canChangePageFormat: false,
      canChangeOrientation: false,
      canDebug: false,
      allowSharing: true,
      allowPrinting: true,
      actions: [
        // La lupa abre la hoja a pantalla completa para acercarla con los dedos.
        PdfPreviewAction(
          icon: const Icon(Icons.zoom_in),
          onPressed: (context, build, pageFormat) =>
              openPdfZoom(context, pdf: pdf, title: widget.titulo, subtitle: widget.subtitulo),
        ),
        PdfPreviewAction(
          icon: const Icon(Icons.download_outlined),
          onPressed: (context, build, pageFormat) => downloadFile(context, DownloadedFile(name: nombre, bytes: pdf)),
        ),
      ],
      loadingWidget: const CircularProgressIndicator(),
      onError: (context, error) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text('No se pudo mostrar el PDF: $error')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: widget.icono,
            title: widget.titulo,
            subtitle: widget.subtitulo,
            trailing: IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ),
          if (widget.conFormato)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<DespachoFormatoEtiqueta>(
                  showSelectedIcon: false,
                  selected: {_formato},
                  onSelectionChanged: (s) => _cambiar(s.first),
                  segments: const [
                    ButtonSegment(
                      value: DespachoFormatoEtiqueta.a4,
                      icon: Icon(Icons.description_outlined),
                      label: Text('A4'),
                    ),
                    ButtonSegment(
                      value: DespachoFormatoEtiqueta.ticket,
                      icon: Icon(Icons.receipt_outlined),
                      label: Text('Ticket 80 mm'),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(child: _contenido()),
        ],
      ),
    );
  }
}
