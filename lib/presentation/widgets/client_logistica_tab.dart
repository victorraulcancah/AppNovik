part of 'client_record_form.dart';

/// Lo que se va llenando en la pestaña "Logística" del cliente: su despacho habitual, el mismo de la web. Se guarda
/// con el botón "Guardar" del cliente, y solo si se cambió algo aquí.
class _LogisticaDraft extends ChangeNotifier {
  final ClienteLogisticaRepository repo;
  final int clientId;

  /// Para encender el "Guardar" del cliente.
  final VoidCallback alCambiar;

  _LogisticaDraft({required this.repo, required this.clientId, required this.alCambiar}) {
    for (final c in _textos) {
      c.addListener(_textoCambiado);
    }
    for (final n in [department, province, district]) {
      n.addListener(_cambio);
    }
    cargar();
  }

  LogisticaCliente? datos;
  String? errorCarga;
  bool cambiado = false;
  bool _llenando = false;
  bool _cerrado = false;

  ModalidadDespacho modalidad = ModalidadDespacho.agencia;
  int? agenciaId;
  int? sucursalId;
  String entregaAgencia = entregaRecojo;
  String pagoFlete = fleteDestino;
  int? almacenId;
  String tipoDocumento = 'dni';
  List<ReceptorCliente> receptores = [];

  final documento = TextEditingController();
  final nombre = TextEditingController();
  final telefono = TextEditingController();
  final direccion = TextEditingController();
  final referencia = TextEditingController();
  final department = ValueNotifier<String?>(null);
  final province = ValueNotifier<String?>(null);
  final district = ValueNotifier<String?>(null);

  List<TextEditingController> get _textos => [documento, nombre, telefono, direccion, referencia];
  List<String> _ultimos = List.filled(5, '');

  // Un controlador avisa también al mover el cursor: solo cuenta si cambió lo escrito.
  void _textoCambiado() {
    final ahora = [for (final c in _textos) c.text];
    if (listEquals(ahora, _ultimos)) return;
    _ultimos = ahora;
    _cambio();
  }

  void _cambio() {
    if (_llenando || _cerrado) return;
    cambiado = true;
    alCambiar();
  }

  void cambiar(VoidCallback cambio) {
    cambio();
    _cambio();
    notifyListeners();
  }

  bool get conDireccion =>
      modalidad == ModalidadDespacho.delivery ||
      (modalidad == ModalidadDespacho.agencia && entregaAgencia == entregaDomicilio);

  /// Solo las agencias activas; la ya elegida se mantiene.
  List<AgenciaDespacho> get agencias => [
    for (final a in datos?.agencias ?? const <AgenciaDespacho>[])
      if (a.activo || a.id == agenciaId) a,
  ];

  /// Las sedes de destino de la agencia elegida; la ya elegida se mantiene.
  List<SucursalAgencia> get sucursales => [
    for (final a in datos?.agencias ?? const <AgenciaDespacho>[])
      if (a.id == agenciaId)
        for (final s in a.sucursales)
          if (!s.esOrigen || s.id == sucursalId) s,
  ];

  Future<void> cargar() async {
    errorCarga = null;
    if (datos != null) return;
    notifyListeners();
    final result = await repo.get(clientId);
    if (_cerrado) return;
    if (result.isLeft) {
      errorCarga = result.left.message;
    } else {
      _llenar(result.right);
    }
    notifyListeners();
  }

  /// Lo guardado y, en lo que falte, los datos del cliente (como la web).
  void _llenar(LogisticaCliente d) {
    _llenando = true;
    datos = d;
    receptores = d.habitual.receptores;
    final p = d.habitual.preferencia;
    final c = d.cliente;
    // Sin nadie guardado, quien recibe es el titular de la cuenta.
    final conReceptor = p?.receptorNombre != null;
    final doc = (conReceptor ? p!.receptorDocumento : c.documento) ?? '';
    modalidad = p?.modalidad ?? ModalidadDespacho.agencia;
    nombre.text = (conReceptor ? p!.receptorNombre : c.nombre) ?? '';
    tipoDocumento = tipoDocumentoDe(guardado: conReceptor ? p!.receptorTipoDocumento : c.tipoDocumento, numero: doc);
    documento.text = doc;
    telefono.text = (conReceptor ? p!.receptorTelefono : c.telefono) ?? '';
    agenciaId = p?.agenciaId;
    sucursalId = p?.agenciaSucursalId;
    entregaAgencia = p?.entregaAgencia ?? entregaRecojo;
    pagoFlete = p?.pagoFlete ?? fleteDestino;
    almacenId = p?.warehouseId;
    final conLugar = p?.departmentId != null;
    department.value = conLugar ? p!.departmentId : c.departmentId;
    province.value = conLugar ? p!.provinceId : c.provinceId;
    district.value = conLugar ? p!.districtId : c.districtId;
    final conDir = p?.direccion != null;
    direccion.text = (conDir ? p!.direccion : c.direccion) ?? '';
    referencia.text = (conDir ? p!.referencia : c.referencia) ?? '';
    _ultimos = [for (final t in _textos) t.text];
    _llenando = false;
  }

  Map<String, dynamic> armar() {
    String? texto(TextEditingController c) {
      final t = c.text.trim();
      return t.isEmpty ? null : t;
    }

    final esAgencia = modalidad == ModalidadDespacho.agencia;
    return {
      'modalidad': modalidad.key,
      'receptor_nombre': texto(nombre),
      'receptor_tipo_documento': tipoDocumento,
      'receptor_documento': texto(documento),
      'receptor_telefono': texto(telefono),
      if (esAgencia) ...{
        'agencia_id': agenciaId,
        'agencia_sucursal_id': sucursalId,
        'entrega_agencia': entregaAgencia,
        'pago_flete': pagoFlete,
      },
      if (modalidad == ModalidadDespacho.tienda) 'warehouse_id': almacenId,
      if (conDireccion) ...{
        'department_id': department.value,
        'province_id': province.value,
        'district_id': district.value,
        'direccion': texto(direccion),
        'referencia': texto(referencia),
      },
    };
  }

  /// Guarda la pestaña si se cambió. Devuelve el error, o `null` si salió bien (o no había qué guardar).
  Future<String?> guardar() async {
    if (!cambiado || datos == null) return null;
    final result = await repo.guardar(clientId, armar());
    if (result.isLeft) return 'Logística: ${result.left.message}';
    cambiado = false;
    return null;
  }

  Future<String?> quitar(ReceptorCliente r) async {
    final result = await repo.quitarReceptor(clientId, r.id);
    if (_cerrado) return null;
    if (result.isLeft) return result.left.message;
    receptores = result.right;
    notifyListeners();
    return null;
  }

  @override
  void dispose() {
    _cerrado = true;
    for (final c in _textos) {
      c.dispose();
    }
    department.dispose();
    province.dispose();
    district.dispose();
    super.dispose();
  }
}

class _LogisticaTab extends StatefulWidget {
  final _LogisticaDraft draft;
  final ValueNotifier<String?> error;

  const _LogisticaTab({required this.draft, required this.error});

  @override
  State<_LogisticaTab> createState() => _LogisticaTabState();
}

class _LogisticaTabState extends State<_LogisticaTab> {
  bool _buscando = false;

  _LogisticaDraft get _d => widget.draft;

  /// Con DNI o RUC: primero entre quienes ya recibieron y, si no está, en RENIEC o SUNAT.
  Future<void> _buscar() async {
    widget.error.value = null;
    final numero = _d.documento.text.trim();
    final regla = tiposDocumentoCliente[_d.tipoDocumento]!;
    if (!regla.valido.hasMatch(numero)) {
      widget.error.value = regla.mensaje;
      return;
    }
    for (final r in _d.receptores) {
      if (r.documento == numero) {
        _d.nombre.text = r.nombre;
        if (r.telefono != null) _d.telefono.text = r.telefono!;
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() => _buscando = true);
    final result = await context.read<ClientsProvider>().lookup(tipo: _d.tipoDocumento == 'ruc' ? 'e' : 'p', number: numero);
    if (!mounted) return;
    setState(() => _buscando = false);
    if (result.isLeft) {
      widget.error.value = result.left.message;
      return;
    }
    final d = result.right;
    final razon = d.razonSocial?.trim() ?? '';
    final nombre = razon.isNotEmpty
        ? razon
        : [d.name, d.lastName].map((t) => t?.trim() ?? '').where((t) => t.isNotEmpty).join(' ');
    if (nombre.isNotEmpty) _d.nombre.text = nombre;
  }

  void _usar(ReceptorCliente r) {
    _d.cambiar(() => _d.tipoDocumento = tipoDocumentoDe(guardado: r.tipoDocumento, numero: r.documento));
    _d.nombre.text = r.nombre;
    _d.documento.text = r.documento ?? '';
    _d.telefono.text = r.telefono ?? '';
  }

  Future<void> _quitar(ReceptorCliente r) async {
    final si = await showAppConfirm(
      context,
      title: 'Quitar de la lista',
      message: '¿Quitar a ${r.nombre} de quienes ya recibieron? Los despachos ya hechos no cambian.',
      confirmLabel: 'Quitar',
    );
    if (!si || !mounted) return;
    final mensaje = await _d.quitar(r);
    if (mensaje != null && mounted) widget.error.value = mensaje;
  }

  Widget _lista<T>(String label, T? value, List<(T, String)> opciones, ValueChanged<T?>? onChanged) {
    final selected = opciones.any((o) => o.$1 == value) ? value : null;
    return AppDropdownField<T>(
      key: ValueKey('$label-$selected-${opciones.length}'),
      label: label,
      value: selected,
      items: [
        for (final (v, texto) in opciones) DropdownMenuItem(value: v, child: Text(texto, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: opciones.isEmpty ? null : onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pequeno = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return ListenableBuilder(
      listenable: _d,
      builder: (context, _) {
        final datos = _d.datos;
        if (datos == null) {
          final fallo = _d.errorCarga;
          if (fallo == null) return const AppSkeletonForm(fields: 5);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ErrorBanner(message: 'No se pudo cargar la logística del cliente: $fallo'),
              _gap,
              OutlinedButton.icon(
                onPressed: _d.cargar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          );
        }
        final regla = tiposDocumentoCliente[_d.tipoDocumento]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _lista<ModalidadDespacho>('Modalidad habitual', _d.modalidad, const [
              (ModalidadDespacho.agencia, 'Agencia'),
              (ModalidadDespacho.delivery, 'Delivery'),
              (ModalidadDespacho.tienda, 'Retiro en tienda'),
            ], (v) {
              if (v != null) _d.cambiar(() => _d.modalidad = v);
            }),
            if (_d.modalidad == ModalidadDespacho.agencia) ...[
              const AppSectionTitle('Agencia'),
              // Primero el tipo de entrega (pedido del cliente, 18/12): a domicilio la sucursal da igual y no sale.
              _lista<String>('Tipo de entrega en destino', _d.entregaAgencia, const [
                (entregaRecojo, 'Recojo en agencia'),
                (entregaDomicilio, 'Entrega a domicilio'),
              ], (v) {
                if (v != null) _d.cambiar(() => _d.entregaAgencia = v);
              }),
              _gap,
              _lista<int>('Agencia de transporte', _d.agenciaId, [for (final a in _d.agencias) (a.id, a.nombre)], (v) {
                if (v == _d.agenciaId) return;
                _d.cambiar(() {
                  _d.agenciaId = v;
                  _d.sucursalId = null;
                });
              }),
              if (_d.agencias.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 4),
                  child: Text('Sin agencias: regístralas en Despachos > Ajustes.', style: pequeno),
                ),
              _gap,
              if (_d.entregaAgencia != entregaDomicilio) ...[
                _lista<int>('Sucursal de destino', _d.sucursalId, [for (final s in _d.sucursales) (s.id, s.nombre)], (v) {
                  _d.cambiar(() => _d.sucursalId = v);
                }),
                _gap,
              ],
              _lista<String>('Pago del flete', _d.pagoFlete, const [
                (fleteOrigen, 'Flete pagado en origen'),
                (fleteDestino, 'Flete por pagar en destino'),
              ], (v) {
                if (v != null) _d.cambiar(() => _d.pagoFlete = v);
              }),
            ],
            if (_d.modalidad == ModalidadDespacho.tienda) ...[
              const AppSectionTitle('Retiro en tienda'),
              _lista<int>('Lugar de retiro', _d.almacenId, [for (final a in datos.almacenes) (a.id, a.nombre)], (v) {
                _d.cambiar(() => _d.almacenId = v);
              }),
              Padding(
                padding: const EdgeInsets.only(left: 6, top: 4),
                child: Text('Sin elegir, se retira en el almacén de la venta.', style: pequeno),
              ),
            ],
            const AppSectionTitle('Consignatario'),
            _lista<String>(
              'Tipo de documento',
              _d.tipoDocumento,
              [for (final t in tiposDocumentoCliente.entries) (t.key, t.value.nombre)],
              (v) {
                if (v == null || v == _d.tipoDocumento) return;
                _d.documento.clear();
                _d.cambiar(() => _d.tipoDocumento = v);
              },
            ),
            _gap,
            TextField(
              key: const Key('logistica-documento'),
              controller: _d.documento,
              keyboardType: regla.soloDigitos ? TextInputType.number : TextInputType.text,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                TextInputFormatter.withFunction((_, nuevo) {
                  final limpio = regla.limpiar(nuevo.text);
                  if (limpio == nuevo.text) return nuevo;
                  return TextEditingValue(text: limpio, selection: TextSelection.collapsed(offset: limpio.length));
                }),
              ],
              onSubmitted: regla.consulta ? (_) => _buscar() : null,
              decoration: InputDecoration(
                labelText: 'Número de documento',
                prefixIcon: const Icon(Icons.badge_outlined),
                suffixIcon: !regla.consulta
                    ? null
                    : _buscando
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : IconButton(tooltip: 'Buscar nombre', icon: const Icon(Icons.search), onPressed: _buscar),
              ),
            ),
            _gap,
            AppTextField(controller: _d.nombre, label: 'Nombre completo de quien recibe', prefixIcon: Icons.person_outline),
            _gap,
            AppTextField(
              controller: _d.telefono,
              label: 'Teléfono de contacto',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            if (_d.receptores.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Ya recibieron:', style: pequeno),
              const SizedBox(height: 4),
              for (final r in _d.receptores)
                ListTile(
                  key: ValueKey('receptor-${r.id}'),
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 6),
                  title: Text(r.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: [r.documento, r.telefono].whereType<String>().isEmpty
                      ? null
                      : Text([r.documento, r.telefono].whereType<String>().join(' · ')),
                  onTap: () => _usar(r),
                  trailing: IconButton(
                    tooltip: 'Quitar de la lista',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => _quitar(r),
                  ),
                ),
            ],
            if (_d.conDireccion) ...[
              const AppSectionTitle('Dirección de entrega'),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 12),
                child: Text(
                  'Viene de Información básica. Solo para despachar: cambiarla aquí no cambia las direcciones del cliente.',
                  style: pequeno,
                ),
              ),
              _UbigeoPicker(department: _d.department, province: _d.province, district: _d.district),
              _gap,
              AppTextField(controller: _d.direccion, label: 'Dirección de entrega', prefixIcon: Icons.home_outlined),
              _gap,
              AppTextField(controller: _d.referencia, label: 'Referencia', prefixIcon: Icons.signpost_outlined),
            ],
          ],
        );
      },
    );
  }
}
