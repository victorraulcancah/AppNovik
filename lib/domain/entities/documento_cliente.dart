/// Tipos de documento de un cliente, como en la web (video "campo cliente", 14/12): reemplazan al selector
/// Persona / Empresa y a la marca "Extranjero", que salen del tipo. Cada uno con lo que se puede escribir, cómo debe
/// ser el número y si se consulta en RENIEC o SUNAT.
class ReglaDocumento {
  final String nombre;

  /// Para donde hay poco ancho.
  final String corto;
  final bool soloDigitos;
  final int largo;
  final RegExp valido;
  final String mensaje;

  /// Se puede traer el nombre con la lupa (RENIEC o SUNAT).
  final bool consulta;

  const ReglaDocumento({
    required this.nombre,
    required this.corto,
    required this.soloDigitos,
    required this.largo,
    required this.valido,
    required this.mensaje,
    required this.consulta,
  });

  /// Lo que queda de lo escrito. Los ceros de adelante se conservan (hay carnés que empiezan con 0).
  String limpiar(String v) {
    final t = soloDigitos ? v.replaceAll(RegExp(r'\D'), '') : v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return t.length > largo ? t.substring(0, largo) : t;
  }
}

/// En el orden en que se ofrecen.
final Map<String, ReglaDocumento> tiposDocumentoCliente = {
  'dni': ReglaDocumento(
    nombre: 'DNI',
    corto: 'DNI',
    soloDigitos: true,
    largo: 8,
    valido: RegExp(r'^\d{8}$'),
    mensaje: 'El DNI debe tener 8 dígitos',
    consulta: true,
  ),
  'ce': ReglaDocumento(
    nombre: 'Carné de extranjería',
    corto: 'C. E.',
    soloDigitos: false,
    largo: 12,
    valido: RegExp(r'^[A-Z0-9]{6,12}$'),
    mensaje: 'El carné de extranjería tiene de 6 a 12 caracteres',
    consulta: false,
  ),
  'pasaporte': ReglaDocumento(
    nombre: 'Pasaporte',
    corto: 'Pasaporte',
    soloDigitos: false,
    largo: 12,
    valido: RegExp(r'^[A-Z0-9]{6,12}$'),
    mensaje: 'El pasaporte tiene de 6 a 12 caracteres',
    consulta: false,
  ),
  'ruc': ReglaDocumento(
    nombre: 'RUC',
    corto: 'RUC',
    soloDigitos: true,
    largo: 11,
    valido: RegExp(r'^(10|15|17|20)\d{9}$'),
    mensaje: 'El RUC debe tener 11 dígitos y empezar con 10, 15, 17 o 20',
    consulta: true,
  ),
};

/// El tipo de documento de un cliente: el guardado o, si no tiene (clientes antiguos), el que se deduce como en la
/// web: extranjero, carné; empresa u 11 dígitos, RUC; 8 dígitos o sin número, DNI; otro número, carné.
String tipoDocumentoDe({String? guardado, bool extranjero = false, String? tipo, String? numero}) {
  if (guardado != null && tiposDocumentoCliente.containsKey(guardado)) return guardado;
  final n = (numero ?? '').trim();
  if (extranjero) return 'ce';
  if (tipo == 'e' || RegExp(r'^\d{11}$').hasMatch(n)) return 'ruc';
  return n.isEmpty || RegExp(r'^\d{8}$').hasMatch(n) ? 'dni' : 'ce';
}
