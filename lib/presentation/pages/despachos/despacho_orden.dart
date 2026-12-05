import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/document_entity.dart' show DownloadedFile;
import '../../../domain/repositories/despacho_repository.dart';
import '../../components/components.dart';
import '../../utils/download_file.dart';
import '../pdf_zoom_page.dart';

/// La orden de despacho (D001-0006) en PDF: se ve en pantalla y se puede acercar, descargar, compartir o imprimir.
/// Desde el código de despacho de la lista y desde la preparación.
Future<void> showOrdenDespacho(BuildContext context, {required int saleId, required String despacho}) {
  final repo = context.read<DespachoRepository>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _OrdenDespachoPage(repo: repo, saleId: saleId, despacho: despacho),
    ),
  );
}

class _OrdenDespachoPage extends StatefulWidget {
  final DespachoRepository repo;
  final int saleId;
  final String despacho;

  const _OrdenDespachoPage({required this.repo, required this.saleId, required this.despacho});

  @override
  State<_OrdenDespachoPage> createState() => _OrdenDespachoPageState();
}

class _OrdenDespachoPageState extends State<_OrdenDespachoPage> {
  Uint8List? _pdf;
  String? _error;

  String get _fileName => '${widget.despacho}.pdf';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    final r = await widget.repo.ordenPdf(saleId: widget.saleId);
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
            title: 'Orden de despacho',
            subtitle: widget.despacho,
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
                    title: 'No se pudo cargar la orden',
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
                            openPdfZoom(context, pdf: pdf, title: 'Orden de despacho', subtitle: widget.despacho),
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
