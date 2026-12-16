/// Un cambio en los datos de un cliente (pestaña "Historial"): qué campo, qué decía, qué dice, quién y cuándo.
class CambioCliente {
  final DateTime? fecha;

  /// "Sistema" cuando lo cambió la categorización automática.
  final String? usuario;
  final String campo;
  final String? anterior;
  final String? nuevo;

  /// El registro del cliente: no tiene valor anterior ni nuevo.
  final bool creacion;

  const CambioCliente({
    this.fecha,
    this.usuario,
    required this.campo,
    this.anterior,
    this.nuevo,
    this.creacion = false,
  });
}
