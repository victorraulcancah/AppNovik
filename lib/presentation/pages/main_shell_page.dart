import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../components/components.dart';
import '../components/icono_lineal.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/session_context_entity.dart';
import '../providers/auth_provider.dart';
import '../providers/shell_navigation.dart';
import 'account_statement_page.dart';
import 'clients_page.dart';
import 'debts_page.dart';
import 'despachos/despachos_page.dart';
import 'documents_page.dart';
import 'gestion_page.dart';
import 'inicio_page.dart';
import 'price_lists_page.dart';
import 'products_page.dart';
import 'reports_page.dart';
import 'sales_page.dart';
import 'seller_payments_page.dart';
import 'stock_add_page.dart';
import 'stock_page.dart';
import 'stock_transfer_page.dart';
import 'users_page.dart';

/// Módulo que la app sabe mostrar. `slug` coincide con el nombre del módulo
/// en el backend (`Module.name` pasado por `convertToSlug`).
class _AppModulo {
  final String slug;
  final String titulo;
  final IconData icono;
  final IconData iconoActivo;

  /// Sin módulo contratado de por medio: lo ven todos los usuarios (como el Dashboard de la web).
  final bool siempre;

  /// Permiso que también lo muestra aunque el usuario no tenga el módulo completo (p. ej. el Ejecutivo Comercial
  /// solo puede ver el stock: `stock.show`, sin el módulo Stock, que es el de agregar).
  final String? permiso;

  /// Entradas del menú que son una parte de otro módulo (en la web, "Agregar Stock" y "Actualizar Stock" cuelgan
  /// del módulo Stock): se ven con ese módulo contratado ([modulo]) Y el permiso [exige].
  final String? modulo;
  final String? exige;

  const _AppModulo(
    this.slug,
    this.titulo,
    this.icono,
    this.iconoActivo, {
    this.siempre = false,
    this.permiso,
    this.modulo,
    this.exige,
  });

  /// ¿Lo ve este usuario?
  bool visiblePara(SessionContextEntity session) {
    if (siempre) return true;
    if (modulo != null) {
      return session.hasModule(modulo!) && (exige == null || session.can(exige!));
    }
    return session.hasModule(slug) || (permiso != null && session.can(permiso!));
  }

  AppDestination get destino =>
      AppDestination(label: titulo, icon: icono, selectedIcon: iconoActivo);
}

/// Módulos ya construidos que no se muestran por ahora (para mostrarlos, quitar su slug de acá).
const _ocultos = <String>{};

/// El icono de línea de cada módulo en "Más" (muestra del cliente). La barra inferior sigue con los de siempre.
const _lineales = <String, IconoLineal>{
  'inicio': IconoLineal.inicio,
  'ventas': IconoLineal.ventas,
  'reportes': IconoLineal.reportes,
  'stock': IconoLineal.stock,
  'agregar-stock': IconoLineal.agregarStock,
  'actualizar-stock': IconoLineal.actualizarStock,
  'transferir-stock': IconoLineal.transferirStock,
  'documentos': IconoLineal.documentos,
  'productos': IconoLineal.productos,
  'clientes': IconoLineal.clientes,
  'gestion': IconoLineal.gestion,
  'pagos': IconoLineal.deudas,
  'estado-de-cuenta': IconoLineal.estadoDeCuenta,
  'usuarios': IconoLineal.usuarios,
  'pagos-vendedores': IconoLineal.pagosVendedores,
  'lista-de-precios': IconoLineal.listaDePrecios,
  'gestion-despachos': IconoLineal.despachos,
};

const _catalogo = [
  _AppModulo('inicio', 'Inicio', Icons.home_outlined, Icons.home, siempre: true),
  _AppModulo(
    'ventas',
    'Ventas',
    Icons.point_of_sale_outlined,
    Icons.point_of_sale,
  ),
  _AppModulo('reportes', 'Reportes', Icons.bar_chart_outlined, Icons.bar_chart),
  _AppModulo(
    'stock',
    'Stock',
    Icons.inventory_2_outlined,
    Icons.inventory_2,
    permiso: 'stock.show',
  ),
  // Como el menú de la web: "Agregar Stock" y "Actualizar Stock" son parte del módulo Stock.
  _AppModulo(
    'agregar-stock',
    'Agregar stock',
    Icons.add_box_outlined,
    Icons.add_box,
    modulo: 'stock',
    exige: 'stock.store',
  ),
  _AppModulo(
    'actualizar-stock',
    'Actualizar stock',
    Icons.edit_note_outlined,
    Icons.edit_note,
    modulo: 'stock',
    exige: 'stock.update',
  ),
  // "Transferir Stock" es su propio módulo en la web (/transferir-stock); además pide el permiso de crear.
  _AppModulo(
    'transferir-stock',
    'Transferir stock',
    Icons.swap_horiz,
    Icons.swap_horiz,
    modulo: 'transferir-stock',
    exige: 'transferir-stock.store',
  ),
  _AppModulo(
    'documentos',
    'Documentos',
    Icons.description_outlined,
    Icons.description,
  ),
  _AppModulo('productos', 'Productos', Icons.category_outlined, Icons.category),
  _AppModulo('clientes', 'Clientes', Icons.people_alt_outlined, Icons.people_alt),
  // Seguimiento de clientes: no es un módulo de la base, se ve con el permiso `clientes.seguimiento`.
  _AppModulo(
    'gestion',
    'Gestión',
    Icons.handshake_outlined,
    Icons.handshake,
    permiso: 'clientes.seguimiento',
  ),
  // En la web el módulo "Pagos" se llama "Deudas".
  _AppModulo('pagos', 'Deudas', Icons.payments_outlined, Icons.payments),
  _AppModulo(
    'estado-de-cuenta',
    'Estado de cuenta',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
  ),
  _AppModulo(
    'usuarios',
    'Usuarios',
    Icons.manage_accounts_outlined,
    Icons.manage_accounts,
  ),
  _AppModulo(
    'pagos-vendedores',
    'Pagos vendedores',
    Icons.savings_outlined,
    Icons.savings,
  ),
  _AppModulo(
    'lista-de-precios',
    'Lista de precios',
    Icons.attach_money_outlined,
    Icons.attach_money,
  ),
  // Gestión de despachos: no es un módulo de la base; lo ven todos los usuarios (pedido del cliente, 10/12). Lo que
  // puede hacer cada rol lo decide el servidor.
  _AppModulo(
    'gestion-despachos',
    'Despachos',
    Icons.local_shipping_outlined,
    Icons.local_shipping,
    siempre: true,
  ),
];

/// Contenedor principal. Solo muestra los módulos que la empresa del usuario
/// tiene habilitados. No tiene barra superior: cada módulo pone su propio
/// encabezado (`AppPageHeader`) en lo más alto de la pantalla.
class MainShellPage extends StatefulWidget {
  /// Solo para pruebas: arma la pantalla de cada módulo (por su slug) en vez de las reales.
  final Widget Function(String slug)? pageBuilder;

  const MainShellPage({super.key, this.pageBuilder});

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

/// Cuántos módulos caben en la barra inferior del celular; si hay más, el último lugar es "Más".
const _maxEnBarra = 5;

class _MainShellPageState extends State<MainShellPage> {
  int _index = 0;

  /// Muestra la lista "Más" (los módulos que no caben en la barra) en vez de un módulo.
  bool _mostrandoMas = false;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthProvider>().session;
    if (session == null) return const SizedBox.shrink();

    final modulos = _catalogo.where((m) => !_ocultos.contains(m.slug) && m.visiblePara(session)).toList();
    // Otra pantalla pidió pasar a un módulo (por ejemplo, Documentos → Ventas al culminar una
    // cotización): se atiende en cuanto termina de dibujarse este cuadro.
    final navigation = context.watch<ShellNavigation>();
    final requested = navigation.requested;
    if (requested != null) {
      final target = modulos.indexWhere((m) => m.slug == requested);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        navigation.take();
        if (mounted && target >= 0 && (target != _index || _mostrandoMas)) {
          setState(() {
            _index = target;
            _mostrandoMas = false;
          });
        }
      });
    }

    final index = modulos.isEmpty ? 0 : _index.clamp(0, modulos.length - 1);
    final actual = modulos.isEmpty ? null : modulos[index];

    // En celular, con más de cinco módulos la barra muestra los primeros y un "Más" con el resto.
    // En tablet el riel lateral los muestra todos.
    final esTablet =
        MediaQuery.sizeOf(context).width >= AppConstants.tabletBreakpoint;
    final conMas = !esTablet && modulos.length > _maxEnBarra;
    final enBarra = conMas ? _maxEnBarra - 1 : modulos.length;
    final mostrandoMas = conMas && _mostrandoMas;

    return AdaptiveScaffold(
      destinations: [
        for (final m in modulos.take(enBarra)) m.destino,
        if (conMas)
          const AppDestination(
            label: 'Más',
            icon: Icons.more_horiz,
            selectedIcon: Icons.more_horiz,
          ),
      ],
      selectedIndex: mostrandoMas || (conMas && index >= enBarra)
          ? enBarra
          : index,
      onDestinationSelected: (i) {
        HapticFeedback.selectionClick();
        setState(() {
          if (conMas && i == enBarra) {
            _mostrandoMas = true;
          } else {
            _index = i;
            _mostrandoMas = false;
          }
        });
      },
      body: AppFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey(mostrandoMas ? 'mas' : actual?.slug ?? 'vacio'),
          child: mostrandoMas
              ? _MasModulos(
                  modulos: modulos.skip(enBarra).toList(),
                  actual: actual,
                  onSelect: (m) => setState(() {
                    _index = modulos.indexOf(m);
                    _mostrandoMas = false;
                  }),
                )
              : _contenido(actual),
        ),
      ),
    );
  }

  Widget _contenido(_AppModulo? actual) {
    final custom = actual == null ? null : widget.pageBuilder;
    if (custom != null) return custom(actual!.slug);
    return actual == null
        ? const _ModuloVacio(
            icono: Icons.apps_outlined,
            titulo: 'Novik',
            mensaje: 'Tu empresa no tiene módulos habilitados para la app.',
          )
        : switch (actual.slug) {
            'inicio' => const InicioPage(),
            'ventas' => const SalesPage(),
            'reportes' => const ReportsPage(),
            'productos' => const ProductsPage(),
            'clientes' => const ClientsPage(),
            'gestion' => const GestionPage(),
            'estado-de-cuenta' => const AccountStatementPage(),
            'pagos' => const DebtsPage(),
            'usuarios' => const UsersPage(),
            'pagos-vendedores' => const SellerPaymentsPage(),
            'lista-de-precios' => const PriceListsPage(),
            'gestion-despachos' => const DespachosPage(),
            'stock' => const StockPage(),
            'agregar-stock' => const StockAddPage(embedded: true),
            'actualizar-stock' => const StockPage(mode: StockMode.update),
            'transferir-stock' => const StockTransferPage(embedded: true),
            'documentos' => const DocumentsPage(),
            _ => _ModuloVacio(
              icono: actual.iconoActivo,
              titulo: actual.titulo,
              mensaje: 'Este módulo está en construcción.',
            ),
          };
  }
}

/// Lista de los módulos que no caben en la barra inferior.
class _MasModulos extends StatelessWidget {
  final List<_AppModulo> modulos;
  final _AppModulo? actual;
  final ValueChanged<_AppModulo> onSelect;

  const _MasModulos({
    required this.modulos,
    required this.actual,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // El azul de la muestra del cliente (14/12); más claro en modo oscuro.
    final azul = theme.brightness == Brightness.dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    return Column(
      children: [
        const AppPageHeader(
          icon: Icons.apps_outlined,
          title: 'Más',
          trailing: AppAccountMenu(),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              // Tarjetas bajas, como en la muestra; crecen con la letra grande.
              mainAxisExtent: 56 + MediaQuery.textScalerOf(context).scale(20),
            ),
            itemCount: modulos.length,
            itemBuilder: (context, i) {
              final m = modulos[i];
              final activo = m.slug == actual?.slug;
              return AppEntrance(
                delay: Duration(milliseconds: 40 * i),
                offset: 12,
                child: AppPressScale(
                  scale: 0.96,
                  child: Material(
                    color: activo
                        ? azul.withValues(alpha: 0.08)
                        : scheme.surfaceContainerLowest,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: activo ? azul : scheme.outlineVariant,
                      ),
                    ),
                    child: InkWell(
                      onTap: () => onSelect(m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconoDeLinea(_lineales[m.slug]!, color: azul),
                            const SizedBox(height: 8),
                            Text(
                              m.titulo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Módulo sin pantalla todavía: encabezado estándar y un estado vacío.
class _ModuloVacio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String mensaje;

  const _ModuloVacio({
    required this.icono,
    required this.titulo,
    required this.mensaje,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppPageHeader(
          icon: icono,
          title: titulo,
          trailing: const AppAccountMenu(),
        ),
        Expanded(
          child: AppEmptyState(icon: icono, title: titulo, message: mensaje),
        ),
      ],
    );
  }
}
