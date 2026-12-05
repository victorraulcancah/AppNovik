import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Tinta de la firma: la misma de la web (azul pizarra casi negro).
const _tinta = Color(0xFF0F172A);
const _grosor = 2.2;

/// Alto del recuadro para firmar, el de la web.
const _alto = 140.0;

/// Los trazos de la firma. [aDataUrl] la entrega como PNG en data URL (`data:image/png;base64,...`), como el
/// `toDataURL` del lienzo de la web, que es lo que espera `POST /gestion-despachos/{saleId}/entregado`.
class DespachoFirmaController extends ChangeNotifier {
  final List<List<Offset>> _trazos = [];
  Size _tamano = Size.zero;

  bool get vacia => _trazos.isEmpty;

  void _empezar(Offset p) {
    // Un toque suelto también deja un punto (como en la web).
    _trazos.add([p, p + const Offset(0.1, 0.1)]);
    notifyListeners();
  }

  void _seguir(Offset p) {
    if (_trazos.isEmpty) return;
    _trazos.last.add(p);
    notifyListeners();
  }

  void limpiar() {
    _trazos.clear();
    notifyListeners();
  }

  /// La firma en PNG con fondo transparente, al doble de resolución para que se vea nítida en la Orden de despacho.
  /// `null` si no se firmó.
  Future<String?> aDataUrl({double escala = 2}) async {
    if (vacia || _tamano.isEmpty) return null;
    final grabadora = ui.PictureRecorder();
    final lienzo = Canvas(grabadora)..scale(escala);
    _pintar(lienzo, _trazos);
    final imagen = await grabadora.endRecording().toImage(
      (_tamano.width * escala).ceil(),
      (_tamano.height * escala).ceil(),
    );
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
    imagen.dispose();
    if (datos == null) return null;
    return 'data:image/png;base64,${base64Encode(datos.buffer.asUint8List())}';
  }
}

void _pintar(Canvas canvas, List<List<Offset>> trazos) {
  final pincel = Paint()
    ..color = _tinta
    ..strokeWidth = _grosor
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final t in trazos) {
    if (t.isEmpty) continue;
    final camino = Path()..moveTo(t.first.dx, t.first.dy);
    for (final p in t.skip(1)) {
      camino.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(camino, pincel);
  }
}

class _FirmaPainter extends CustomPainter {
  final DespachoFirmaController controller;
  _FirmaPainter(this.controller) : super(repaint: controller);

  @override
  void paint(Canvas canvas, Size size) => _pintar(canvas, controller._trazos);

  @override
  bool shouldRepaint(_FirmaPainter old) => old.controller != controller;
}

/// Recuadro para firmar con el dedo (pedido del cliente: que quien recibe firme en el celular o la tablet y la
/// entrega quede registrada). El recuadro es siempre claro, también en modo oscuro, porque la tinta es oscura (la
/// misma imagen va a la Orden de despacho). Toma el dedo apenas toca: así firmar no desliza la ventana ni la cierra.
class DespachoFirmaPad extends StatefulWidget {
  final DespachoFirmaController controller;
  const DespachoFirmaPad({super.key, required this.controller});

  @override
  State<DespachoFirmaPad> createState() => _DespachoFirmaPadState();
}

class _DespachoFirmaPadState extends State<DespachoFirmaPad> {
  /// Solo un dedo dibuja; un segundo dedo se ignora.
  int? _dedo;

  Offset _dentro(Offset p, Size s) => Offset(p.dx.clamp(0, s.width), p.dy.clamp(0, s.height));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: _alto,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border.all(color: scheme.outline),
            borderRadius: BorderRadius.circular(10),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final tamano = Size(box.maxWidth, box.maxHeight);
              widget.controller._tamano = tamano;
              return RawGestureDetector(
                // Gana el gesto apenas se toca: si no, el deslizamiento de la ventana (o el de cerrarla) se lleva
                // el trazo hacia abajo.
                gestures: {
                  EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    EagerGestureRecognizer.new,
                    (_) {},
                  ),
                },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (_dedo != null) return;
                    _dedo = e.pointer;
                    widget.controller._empezar(_dentro(e.localPosition, tamano));
                  },
                  onPointerMove: (e) {
                    if (e.pointer != _dedo) return;
                    widget.controller._seguir(_dentro(e.localPosition, tamano));
                  },
                  onPointerUp: (e) {
                    if (e.pointer == _dedo) _dedo = null;
                  },
                  onPointerCancel: (e) {
                    if (e.pointer == _dedo) _dedo = null;
                  },
                  child: Semantics(
                    label: 'Recuadro para firmar',
                    child: CustomPaint(
                      painter: _FirmaPainter(widget.controller),
                      child: ListenableBuilder(
                        listenable: widget.controller,
                        builder: (context, _) => widget.controller.vacia
                            ? const Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.draw_outlined, size: 20, color: Color(0xFF64748B)),
                                    SizedBox(width: 8),
                                    Text('Firma aquí', style: TextStyle(color: Color(0xFF64748B))),
                                  ],
                                ),
                              )
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => TextButton.icon(
              onPressed: widget.controller.vacia ? null : widget.controller.limpiar,
              icon: const Icon(Icons.cleaning_services_outlined, size: 18),
              label: const Text('Borrar firma'),
            ),
          ),
        ),
      ],
    );
  }
}
