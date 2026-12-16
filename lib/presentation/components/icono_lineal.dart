import 'package:flutter/material.dart';
import 'package:path_parsing/path_parsing.dart';

/// Los iconos de línea del menú "Más" (muestra del cliente del 14/12). Son trazos de Lucide (lucide.dev, licencia
/// ISC) sobre una cuadrícula de 24 × 24.
enum IconoLineal {
  inicio([
    'M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8',
    'M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
  ]),
  ventas([
    'm2.05 2.05 1.099-.028a1 1 0 0 1 1.008.815l2.69 14.347A1 1 0 0 0 7.83 18H18',
    'M4.563 5h16.435a1 1 0 0 1 .981 1.204l-1.026 6.226A2 2 0 0 1 18.962 14H6.25',
    'M16 20a2 2 0 1 0 4 0a2 2 0 1 0 -4 0z',
    'M6 20a2 2 0 1 0 4 0a2 2 0 1 0 -4 0z',
  ]),
  reportes([
    'M3 3v16a2 2 0 0 0 2 2h16',
    'M18 17V9',
    'M13 17V5',
    'M8 17v-3',
  ]),
  stock([
    'M3 3H21A1 1 0 0 1 22 4V7A1 1 0 0 1 21 8H3A1 1 0 0 1 2 7V4A1 1 0 0 1 3 3z',
    'M4 8v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8',
    'M10 12h4',
  ]),
  agregarStock([
    'M12 22V12',
    'M16 17h6',
    'M19 14v6',
    'M21 10.535V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.729l7 4a2 2 0 0 0 2 .001l1.675-.955',
    'M3.29 7 12 12l8.71-5',
    'm7.5 4.27 8.997 5.148',
  ]),
  actualizarStock([
    'M16 4h2a2 2 0 0 1 2 2v2',
    'M21.34 15.664a1 1 0 1 0-3.004-3.004l-5.01 5.012a2 2 0 0 0-.506.854l-.837 2.87a.5.5 0 0 0 .62.62l2.87-.837a2 2 0 0 0 .854-.506z',
    'M8 22H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2',
    'M9 2H15A1 1 0 0 1 16 3V5A1 1 0 0 1 15 6H9A1 1 0 0 1 8 5V3A1 1 0 0 1 9 2z',
  ]),
  transferirStock([
    'M8 3 4 7l4 4',
    'M4 7h16',
    'm16 21 4-4-4-4',
    'M20 17H4',
  ]),
  documentos([
    'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    'M14 2v5a1 1 0 0 0 1 1h5',
    'M10 9H8',
    'M16 13H8',
    'M16 17H8',
  ]),
  productos([
    'M2.97 12.92A2 2 0 0 0 2 14.63v3.24a2 2 0 0 0 .97 1.71l3 1.8a2 2 0 0 0 2.06 0L12 19v-5.5l-5-3z',
    'm7 16.5-4.74-2.85',
    'm7 16.5 5-3',
    'M7 16.5v5.17',
    'M12 13.5V19l3.97 2.38a2 2 0 0 0 2.06 0l3-1.8a2 2 0 0 0 .97-1.71v-3.24a2 2 0 0 0-.97-1.71L17 10.5z',
    'm17 16.5-5-3',
    'm17 16.5 4.74-2.85',
    'M17 16.5v5.17',
    'M7.97 4.42A2 2 0 0 0 7 6.13v4.37l5 3 5-3V6.13a2 2 0 0 0-.97-1.71l-3-1.8a2 2 0 0 0-2.06 0z',
    'M12 8 7.26 5.15',
    'm12 8 4.74-2.85',
    'M12 13.5V8',
  ]),
  clientes([
    'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2',
    'M16 3.128a4 4 0 0 1 0 7.744',
    'M22 21v-2a4 4 0 0 0-3-3.87',
    'M5 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0z',
  ]),
  gestion([
    'm11 17 2 2a1 1 0 1 0 3-3',
    'm14 14 2.5 2.5a1 1 0 1 0 3-3l-3.88-3.88a3 3 0 0 0-4.24 0l-.88.88a1 1 0 1 1-3-3l2.81-2.81a5.79 5.79 0 0 1 7.06-.87l.47.28a2 2 0 0 0 1.42.25L21 4',
    'm21 3 1 11h-2',
    'M3 3 2 14l6.5 6.5a1 1 0 1 0 3-3',
    'M3 4h8',
  ]),
  deudas([
    'M4 6H20A2 2 0 0 1 22 8V16A2 2 0 0 1 20 18H4A2 2 0 0 1 2 16V8A2 2 0 0 1 4 6z',
    'M10 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0z',
    'M6 12h.01M18 12h.01',
  ]),
  estadoDeCuenta([
    'M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1',
    'M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4',
  ]),
  usuarios([
    'M10 15H6a4 4 0 0 0-4 4v2',
    'm14.305 16.53.923-.382',
    'm15.228 13.852-.923-.383',
    'm16.852 12.228-.383-.923',
    'm16.852 17.772-.383.924',
    'm19.148 12.228.383-.923',
    'm19.53 18.696-.382-.924',
    'm20.772 13.852.924-.383',
    'm20.772 16.148.924.383',
    'M15 15a3 3 0 1 0 6 0a3 3 0 1 0 -6 0z',
    'M5 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0z',
  ]),
  pagosVendedores([
    'M11 17h3v2a1 1 0 0 0 1 1h2a1 1 0 0 0 1-1v-3a3.16 3.16 0 0 0 2-2h1a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1h-1a5 5 0 0 0-2-4V3a4 4 0 0 0-3.2 1.6l-.3.4H11a6 6 0 0 0-6 6v1a5 5 0 0 0 2 4v3a1 1 0 0 0 1 1h2a1 1 0 0 0 1-1z',
    'M16 10h.01',
    'M2 8v1a2 2 0 0 0 2 2h1',
  ]),
  listaDePrecios([
    'M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0z',
    'M16 8h-6a2 2 0 1 0 0 4h4a2 2 0 1 1 0 4H8',
    'M12 18V6',
  ]),
  despachos([
    'M14 18V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v11a1 1 0 0 0 1 1h2',
    'M15 18H9',
    'M19 18h2a1 1 0 0 0 1-1v-3.65a1 1 0 0 0-.22-.624l-3.48-4.35A1 1 0 0 0 17.52 8H14',
    'M15 18a2 2 0 1 0 4 0a2 2 0 1 0 -4 0z',
    'M5 18a2 2 0 1 0 4 0a2 2 0 1 0 -4 0z',
  ]);

  const IconoLineal(this.trazos);

  final List<String> trazos;
}

/// Dibuja un [IconoLineal] con trazo redondeado, sin relleno ni fondo.
class IconoDeLinea extends StatelessWidget {
  final IconoLineal icono;
  final double size;
  final Color color;

  const IconoDeLinea(this.icono, {super.key, this.size = 24, required this.color});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _Trazos(icono, color));
}

class _Trazos extends CustomPainter {
  final IconoLineal icono;
  final Color color;

  const _Trazos(this.icono, this.color);

  /// Cada icono se lee una sola vez.
  static final _caminos = <IconoLineal, Path>{};

  static Path _leer(IconoLineal icono) {
    final camino = _Camino();
    for (final trazo in icono.trazos) {
      writeSvgPathDataToPath(trazo, camino);
    }
    return camino.path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      _caminos.putIfAbsent(icono, () => _leer(icono)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Trazos old) => old.icono != icono || old.color != color;
}

class _Camino extends PathProxy {
  final path = Path();

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) =>
      path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}
