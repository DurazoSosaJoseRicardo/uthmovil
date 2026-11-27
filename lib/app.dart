import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'catalog_store.dart';
import 'geo_service.dart';
import 'models.dart';
import 'permissions_service.dart';
import 'theme.dart';
import 'ui/widgets.dart';

enum AppPage {
  welcome,
  home,
  directory,
  map,
  detail,
  compass,
  arrival,
  settings
}

const _defaultCategories = [
  'Todos',
  'Administrativo',
  'Docencia',
  'Talleres y laboratorios',
  'Recreación y deporte'
];

Color colorFor(String category) => switch (category) {
      'Administrativo' => const Color(0xFF5E6F69),
      'Docencia' || 'Académico' => const Color(0xFF0E8FA6),
      'Talleres y laboratorios' ||
      'Laboratorio / Taller' =>
        const Color(0xFF2C4BA0),
      _ => const Color(0xFFD9860F),
    };

class UTHApp extends StatefulWidget {
  const UTHApp({super.key});
  @override
  State<UTHApp> createState() => _UTHAppState();
}

class _UTHAppState extends State<UTHApp> with WidgetsBindingObserver {
  final CatalogStore catalog = CatalogStore();
  final GeoService geo = GeoService();
  final PermissionsService perms = PermissionsService();
  AppPage page = AppPage.welcome;
  int selectedId = 6;
  String search = '';
  final TextEditingController searchController = TextEditingController();
  final FocusNode searchFocus = FocusNode();
  String filter = 'Todos';
  bool exploring = false;
  final MapController mapController = MapController();

  /// Último aviso por edificio: true = dentro, false = cerca. Evita repetirlos.
  final Map<int, bool> _alerted = {};

  /// Duración del splash: suficiente para que la marca se asiente sin
  /// hacer esperar al usuario (límite solicitado: 10 s).
  static const _splashDuration = Duration(milliseconds: 2000);
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    catalog.addListener(_updated);
    geo.addListener(_updated);
    perms.addListener(_updated);
    UTTheme.dark.addListener(_updated);
    geo.onPosition = _onPosition;

    unawaited(catalog.load());
    unawaited(perms.refresh());

    _splashTimer = Timer(_splashDuration, () async {
      if (!mounted || page != AppPage.welcome) return;

      go(AppPage.home);

      // Solicitar permisos.
      await perms.requestAll();

      if (!mounted) return;

      // Activar automáticamente el radar.
      if (perms.states[AppPermission.location] == PermState.granted) {
        await setExploring(true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver de Ajustes del sistema, refleja lo que el usuario cambió.
    if (state == AppLifecycleState.resumed) unawaited(perms.refresh());
  }

  void _updated() {
    if (mounted) setState(() {});
  }

  CampusBuilding? get chosen => catalog.byId(selectedId);

  List<String> get allCategories {
    final used = {
      for (final b in catalog.buildings)
        if (b.category.trim().isNotEmpty) b.category
    };
    final known = _defaultCategories.skip(1).where(used.contains);
    final others = used.where((c) => !_defaultCategories.contains(c)).toList()
      ..sort();
    return ['Todos', ...known, ...others];
  }

  /// Historial de pantallas (con el edificio que tenían seleccionado) para que
  /// "Atrás" regrese a la pantalla anterior en vez de cerrar la app.
  final List<({AppPage page, int id})> _history = [];

  /// Primer "Atrás" en Inicio: muestra un aviso; el segundo (en 2 s) sale.
  DateTime? _exitArmedAt;
  bool get _exitArmed =>
      _exitArmedAt != null &&
      DateTime.now().difference(_exitArmedAt!) < const Duration(seconds: 2);

  /// [fromTab]: cambio desde la barra inferior. Como en Android, las pestañas
  /// no se apilan: "Atrás" desde una pestaña vuelve a Inicio.
  /// [replace]: sustituye la pantalla actual (p. ej. brújula → llegada).
  void go(AppPage next, {int? id, bool fromTab = false, bool replace = false}) {
    if (next == page && (id == null || id == selectedId)) return;
    setState(() {
      if (next == AppPage.home || page == AppPage.welcome) {
        _history.clear(); // Inicio es la raíz.
      } else if (fromTab) {
        _history
          ..clear()
          ..add((page: AppPage.home, id: selectedId));
      } else if (!replace) {
        _history.add((page: page, id: selectedId));
      }
      if (id != null) selectedId = id;
      _pageEnteredAt = DateTime.now();
      _exitArmedAt = null;
      page = next;
    });
    if ((next == AppPage.detail || next == AppPage.compass) && chosen != null) {
      unawaited(catalog.refreshBuilding(chosen!));
    }
    // La brújula solo recibe datos con el GPS encendido: si ya hay permiso,
    // se activa sola al entrar en ruta en vez de quedarse estática.
    if (next == AppPage.compass) {
      geo.startCompass();
      if (!geo.tracking &&
          perms.states[AppPermission.location] == PermState.granted) {
        unawaited(geo.start());
      }
    }
  }

  void back() {
    if (_history.isNotEmpty) {
      final prev = _history.removeLast();
      setState(() {
        selectedId = prev.id;
        _pageEnteredAt = DateTime.now();
        page = prev.page;
      });
    } else if (page != AppPage.home && page != AppPage.welcome) {
      go(AppPage.home);
    }
  }

  /// Botón "Atrás" del sistema (y gesto de deslizar).
  void _onSystemBack(bool didPop, Object? _) {
    if (didPop) return;
    if (page == AppPage.home && _history.isEmpty) {
      setState(() => _exitArmedAt = DateTime.now());
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            content: Text('Presiona atrás otra vez para salir'),
            duration: Duration(seconds: 2)));
      // Al vencer el plazo, vuelve a interceptar el botón.
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() {});
      });
      return;
    }
    back();
  }

  /// Solo se permite cerrar la app desde el splash o con doble "Atrás" en Inicio.
  bool get _canExit =>
      page == AppPage.welcome ||
      (page == AppPage.home && _history.isEmpty && _exitArmed);

  void notify(String text, {CampusBuilding? open}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        action: open == null
            ? null
            : SnackBarAction(
                label: 'Ver',
                textColor: const Color(0xFF7CF0C9),
                onPressed: () => go(AppPage.detail, id: open.id)),
      ));
  }

  /// Relación del usuario con un edificio según el GPS actual.
  Presence? presenceOf(CampusBuilding b) {
    final pos = geo.position;
    return pos == null
        ? null
        : presenceIn(b, pos.latitude, pos.longitude, accuracy: pos.accuracy);
  }

  void _onPosition(Position pos) {
    // Bajo techo el GPS suele dar 20-35 m; aún sirve para saber en qué edificio estás.
    if (!mounted || pos.accuracy > 35) return;
    final destination = chosen;
    if (page == AppPage.compass && destination != null) {
      final here = presenceIn(destination, pos.latitude, pos.longitude,
          accuracy: pos.accuracy);
      final m = nearestAccess(destination, pos.latitude, pos.longitude);
      if ((here?.inside ?? false) ||
          (m != null && m.meters <= 15 && pos.accuracy <= 15)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && page == AppPage.compass)
            go(AppPage.arrival, replace: true);
        });
      }
    }
    if (!exploring) return;
    for (final b in catalog.buildings) {
      final p =
          presenceIn(b, pos.latitude, pos.longitude, accuracy: pos.accuracy);
      if (p == null) continue;
      if (p.meters > 35) {
        _alerted.remove(b.id);
        continue;
      }
      if (!p.inside && p.meters > 20) continue;
      // Ya avisado (o ya se dijo "estás en", y no se rebaja a "estás cerca").
      if (_alerted[b.id] == p.inside || _alerted[b.id] == true) continue;
      _alerted[b.id] = p.inside;
      final text = p.inside
          ? '${b.hereText}.'
          : 'Estás cerca de ${b.name} · ${_distanceText(p.meters)}';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (p.inside) HapticFeedback.mediumImpact();
        notify(text, open: b);
      });
    }
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    perms.removeListener(_updated);
    UTTheme.dark.removeListener(_updated);
    perms.dispose();
    catalog.removeListener(_updated);
    geo.removeListener(_updated);
    geo.dispose();
    searchController.dispose();
    searchFocus.dispose();
    mapController.dispose();
    catalog.dispose();
    super.dispose();
  }

  bool get rootTab =>
      [AppPage.home, AppPage.directory, AppPage.map].contains(page);

  int get tabIndex => switch (page) {
        AppPage.directory => 1,
        AppPage.map => 2,
        _ => 0,
      };

  // ───────────────────────────── Estructura ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isWelcome = page == AppPage.welcome;
    final reduced = UTMotion.reduced(context);
    final body = AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
      reverseDuration:
          reduced ? Duration.zero : const Duration(milliseconds: 120),
      switchInCurve: UTMotion.easeOut,
      switchOutCurve: Curves.easeOut,
      layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, if (current != null) current]),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
            position: Tween(begin: const Offset(0, .012), end: Offset.zero)
                .animate(animation),
            child: child),
      ),
      child: KeyedSubtree(
          key: ValueKey(page),
          child: switch (page) {
            AppPage.welcome => welcomePage(),
            AppPage.home => homePage(),
            AppPage.directory => directoryPage(),
            AppPage.map => mapPage(),
            AppPage.detail => detailPage(),
            AppPage.compass => compassPage(),
            AppPage.arrival => arrivalPage(),
            AppPage.settings => settingsPage(),
          }),
    );
    // Intercepta "Atrás" del sistema: navega dentro de la app en lugar de
    // cerrar la única ruta (que terminaba la actividad de Android).
    return PopScope(
        canPop: _canExit,
        onPopInvokedWithResult: _onSystemBack,
        child: Scaffold(
          appBar: isWelcome
              ? null
              : AppBar(
                  toolbarHeight: 60,
                  titleSpacing: rootTab ? 18 : 0,
                  leading: rootTab
                      ? null
                      : IconButton(
                          onPressed: back,
                          tooltip: 'Atrás',
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              size: 18)),
                  title: Row(mainAxisSize: MainAxisSize.min, children: [
                    const _LogoMark(size: 36),
                    const SizedBox(width: 10),
                    Text.rich(
                        TextSpan(children: [
                          TextSpan(
                              text: 'UTH',
                              style: TextStyle(color: UTColors.deep)),
                          TextSpan(
                              text: 'Móvil',
                              style: TextStyle(
                                  color:
                                      UTColors.orange.withValues(alpha: .95))),
                        ]),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            letterSpacing: -.4)),
                  ]),
                  actions: [
                    if (page != AppPage.settings)
                      Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: IconButton(
                              tooltip: 'Ajustes',
                              onPressed: () => go(AppPage.settings),
                              style: IconButton.styleFrom(
                                  backgroundColor: UTColors.surface,
                                  side: BorderSide(color: UTColors.line)),
                              icon: Icon(Icons.settings_outlined,
                                  size: 20, color: UTColors.deep))),
                  ],
                ),
          body: isWelcome ? body : SafeArea(top: false, child: body),
          bottomNavigationBar: rootTab
              ? DecoratedBox(
                  decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: UTColors.line))),
                  child: NavigationBar(
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    selectedIndex: tabIndex,
                    animationDuration: const Duration(milliseconds: 220),
                    onDestinationSelected: (i) => go(
                        [AppPage.home, AppPage.directory, AppPage.map][i],
                        fromTab: true),
                    destinations: const [
                      NavigationDestination(
                          icon: Icon(Icons.explore_outlined),
                          selectedIcon: Icon(Icons.explore_rounded),
                          label: 'Explorar'),
                      NavigationDestination(
                          icon: Icon(Icons.search_rounded),
                          label: 'Directorio'),
                      NavigationDestination(
                          icon: Icon(Icons.map_outlined),
                          selectedIcon: Icon(Icons.map_rounded),
                          label: 'Mapa'),
                    ],
                  ),
                )
              : null,
        ));
  }

  /// Momento en que se entró a la página actual. La entrada escalonada solo
  /// se reproduce justo al llegar; al filtrar o hacer scroll los elementos
  /// aparecen al instante (y no se crean controladores de animación de más).
  DateTime _pageEnteredAt = DateTime.now();
  bool get _entering =>
      DateTime.now().difference(_pageEnteredAt) <
      const Duration(milliseconds: 400);

  Widget pageList(List<Widget> children) {
    final animate = _entering;
    return Center(
        child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      // builder: solo construye lo visible (más un margen), no toda la lista.
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        itemCount: children.length,
        // Siempre el mismo envoltorio (para no remontar campos de texto al
        // reconstruir); `animate` solo se lee al montar el elemento.
        itemBuilder: (context, i) =>
            FadeIn(index: i, animate: animate, child: children[i]),
      ),
    ));
  }

  Widget gap([double h = 12]) => SizedBox(height: h);

  /// Tarjeta oscura de encabezado (navegación, exploración).
  Widget heroCard(
          {required String eyebrow,
          required String title,
          required String subtitle,
          Widget? trailing}) =>
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [UTColors.green, UTColors.forest],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(eyebrow,
                    style: UTText.eyebrow
                        .copyWith(color: const Color(0xFF9FE0C6))),
                const SizedBox(height: 10),
                Text(title, style: UTText.title.copyWith(color: Colors.white)),
                const SizedBox(height: 6),
                Text(subtitle,
                    style: const TextStyle(
                        color: Color(0xFFCFEBDF), fontSize: 13, height: 1.45)),
              ])),
          if (trailing != null) ...[const SizedBox(width: 12), trailing],
        ]),
      );

  Widget buildingTile(CampusBuilding b, {Presence? presence}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Surface(
          onTap: () => go(AppPage.detail, id: b.id),
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          radius: 18,
          color: (presence?.inside ?? false) ? UTColors.here : null,
          child: Row(children: [
            CodeBadge(b.code, colorFor(b.category), size: 46),
            const SizedBox(width: 13),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(b.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: UTColors.ink,
                          height: 1.25)),
                  const SizedBox(height: 3),
                  Text(
                      b.alias != null
                          ? '${b.alias} · ${b.category}'
                          : b.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: UTText.small),
                ])),
            if (presence != null)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                    color: presence.inside ? UTColors.green : UTColors.pale,
                    borderRadius: BorderRadius.circular(99)),
                child: presence.inside
                    ? const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.place_rounded,
                            size: 13, color: Colors.white),
                        SizedBox(width: 3),
                        Text('Aquí',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)),
                      ])
                    : Text(_distanceText(presence.meters),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: UTColors.dark,
                            fontFeatures: UTText.tabular)),
              ),
            Icon(Icons.chevron_right_rounded, color: UTColors.subtle),
          ]),
        ),
      );

  // ───────────────────────────── Splash ─────────────────────────────

  /// Splash de arranque: solo logo centrado y nombre debajo, sobre el mismo
  /// fondo de la antigua pantalla de bienvenida. Avanza solo a Inicio.
  Widget welcomePage() => Semantics(
        label: 'UTHMóvil, cargando',
        child: Container(
          decoration: const BoxDecoration(
              gradient: LinearGradient(
            colors: [Color(0xFF09A58A), UTColors.forest],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )),
          child: const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            _SplashEnter(child: _LogoMark(size: 120, onDark: true)),
            SizedBox(height: 28),
            _SplashEnter(
                delay: Duration(milliseconds: 120),
                child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'UTH'),
                      TextSpan(
                          text: 'Móvil',
                          style: TextStyle(color: Color(0xFFFFB25C))),
                    ]),
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.4))),
          ])),
        ),
      );

  // ───────────────────────────── Inicio ─────────────────────────────

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Buenos días'
        : h < 19
            ? 'Buenas tardes'
            : 'Buenas noches';
  }

  /// Búsquedas que más hace un alumno nuevo; solo se muestran las que
  /// realmente tienen resultados en el catálogo.
  static const _suggestedSearches = [
    (Icons.restaurant_rounded, 'Comedor'),
    (Icons.account_balance_outlined, 'Rectoría'),
    (Icons.science_outlined, 'Laboratorio'),
    (Icons.fitness_center_rounded, 'Gimnasio'),
    (Icons.computer_rounded, 'Tecnologías'),
    (Icons.sports_basketball_outlined, 'Cancha'),
  ];

  /// Abre el directorio con el buscador enfocado (y opcionalmente una búsqueda).
  void openSearch([String? query]) {
    if (query != null) {
      searchController.text = query;
      search = query;
      filter = 'Todos';
    }
    go(AppPage.directory, fromTab: true);
    if (query == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && page == AppPage.directory) searchFocus.requestFocus();
      });
    }
  }

  /// Cambia al instante (como un interruptor de Android) y enciende el GPS
  /// en segundo plano; si no se puede, regresa a apagado y explica por qué.
  Future<void> setExploring(bool value) async {
    if (value == exploring) return;
    HapticFeedback.selectionClick();
    setState(() => exploring = value);
    if (!value) {
      _alerted.clear();
      return;
    }
    if (geo.tracking) return;
    final ok = await geo.start();
    if (!ok && mounted) {
      setState(() => exploring = false);
      notify(geo.status);
    }
  }

  Widget homePage() {
    final suggestions = _suggestedSearches
        .where((s) => catalog.buildings.any((b) => b.matches(s.$2)))
        .toList();
    return pageList([
      PageHeader('Tu campus, más cerca.',
          '¿A dónde vas hoy? Encuentra edificios, laboratorios y servicios de la UTH.',
          eyebrow: '$_greeting 👋'),
      Pressable(
        onTap: openSearch,
        scale: .98,
        semanticLabel: 'Buscar un lugar',
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
              color: UTColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: UTColors.line),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x0F000000),
                    blurRadius: 16,
                    offset: Offset(0, 6))
              ]),
          child: Row(children: [
            Icon(Icons.search_rounded, color: UTColors.green, size: 22),
            SizedBox(width: 12),
            Expanded(
                child: Text('Busca un edificio, carrera o servicio',
                    style: TextStyle(color: UTColors.subtle, fontSize: 14.5))),
          ]),
        ),
      ),
      gap(18),
      _radarCard(),
      gap(10),
      const Note(
          'Con el radar activo te avisamos cuando entres o pases cerca de un edificio.'),
      if (suggestions.isNotEmpty) ...[
        gap(26),
        const SectionTitle('Búsquedas frecuentes'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in suggestions)
            Pressable(
              onTap: () => openSearch(s.$2),
              scale: .95,
              semanticLabel: 'Buscar ${s.$2}',
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                decoration: BoxDecoration(
                    color: UTColors.surface,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: UTColors.line)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(s.$1, size: 17, color: UTColors.green),
                  const SizedBox(width: 7),
                  Text(s.$2,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: UTColors.ink)),
                ]),
              ),
            ),
        ]),
      ],
      if (catalog.buildings.isEmpty) ...[
        gap(18),
        const Note('Cargando lugares del campus…')
      ],
    ]);
  }

  /// Radar de exploración (Inicio y Explorar). El interruptor y la tarjeta
  /// tienen áreas táctiles separadas para que el toque nunca se pierda.
  Widget _radarCard() {
    final pos = geo.position;
    final blips = <RadarBlip>[];
    ({CampusBuilding building, Presence presence})? located;
    if (exploring && pos != null) {
      located = locateUser(catalog.buildings, pos.latitude, pos.longitude,
          accuracy: pos.accuracy);
      for (final b in catalog.buildings) {
        final p =
            presenceIn(b, pos.latitude, pos.longitude, accuracy: pos.accuracy);
        if (p == null) continue;
        blips.add(RadarBlip(
            bearing: p.bearing,
            meters: p.meters,
            label: b.code,
            nearest: identical(b, located?.building)));
      }
    }
    final inside = located != null && located.presence.inside;
    final subtitle = !exploring
        ? 'Enciéndelo y verás los edificios a tu alrededor.'
        : pos == null
            ? 'Buscando señal GPS…'
            : located == null
                ? 'No hay edificios con guía cerca de ti.'
                : inside
                    ? (located.building.alias ?? located.building.name)
                    : 'Lo más cercano: ${located.building.name} · ${_distanceText(located.presence.meters)}';
    final width = MediaQuery.sizeOf(context).width.clamp(0.0, 680.0);
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [UTColors.green, UTColors.forest],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('RADAR',
                      style: UTText.eyebrow
                          .copyWith(color: const Color(0xFF9FE0C6))),
                  const SizedBox(height: 8),
                  const Text('Explora cerca de ti',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          letterSpacing: -.4)),
                ])),
          ]),
        ),
        const SizedBox(height: 14),
        RadarScope(
          active: exploring,
          blips: blips,
          heading: geo.headingNotifier,
          size: (width - 110).clamp(200.0, 280.0),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AnimatedSwitcher(
            duration: UTMotion.fast,
            child: inside
                ? Pressable(
                    key: ValueKey('in-${located.building.id}'),
                    onTap: () => go(AppPage.detail, id: located!.building.id),
                    semanticLabel: located.building.hereText,
                    child: Column(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                            color: UTColors.surface,
                            borderRadius: BorderRadius.circular(99)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.place_rounded,
                              size: 18, color: UTColors.green),
                          const SizedBox(width: 6),
                          Text(located.building.hereText,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: UTColors.deep)),
                        ]),
                      ),
                      const SizedBox(height: 6),
                      Text(subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Color(0xFFCFEBDF),
                              fontSize: 13,
                              height: 1.45)),
                    ]),
                  )
                : Text(subtitle,
                    key: ValueKey(subtitle),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Color(0xFFCFEBDF), fontSize: 13, height: 1.45)),
          ),
        ),
        const SizedBox(height: 10),
        Container(height: 1, color: Colors.white.withValues(alpha: .14)),
        // Fila tipo Ajustes de Android: tocar cualquier parte cambia el interruptor.
        MergeSemantics(
            child: InkWell(
          onTap: () => setExploring(!exploring),
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 14, 8),
            child: Row(children: [
              Icon(
                  exploring ? Icons.radar_rounded : Icons.location_off_outlined,
                  color: Colors.white,
                  size: 20),
              const SizedBox(width: 10),
              Expanded(
                  child: AnimatedSwitcher(
                duration: UTMotion.fast,
                child: Text(exploring ? 'Radar activado' : 'Radar desactivado',
                    key: ValueKey(exploring),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15)),
              )),
              _androidSwitch(exploring, setExploring, onDark: true),
            ]),
          ),
        )),
      ]),
    );
  }

  /// Interruptor estilo Android (Material 3): palomita al encender, cambia
  /// al instante y vibra levemente.
  /// [onIcon]/[offIcon] sustituyen la palomita y la cruz del pulgar.
  Widget _androidSwitch(bool value, ValueChanged<bool> onChanged,
          {bool onDark = false, IconData? onIcon, IconData? offIcon}) =>
      Switch(
        value: value,
        onChanged: onChanged,
        thumbIcon: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Icon(onIcon ?? Icons.check_rounded,
                    size: 16, color: UTColors.green)
                : Icon(offIcon ?? Icons.close_rounded,
                    size: 16,
                    color: onDark
                        ? UTColors.forest
                        : UTTheme.dark.value
                            ? UTColors.surface
                            : UTColors.muted)),
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Colors.white
                : (onDark ? const Color(0xFFCFEBDF) : UTColors.switchOffFg)),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? (onDark ? UTColors.orange : UTColors.green)
                : (onDark
                    ? Colors.white.withValues(alpha: .18)
                    : UTColors.switchOff)),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Colors.transparent
                : (onDark ? const Color(0xFFCFEBDF) : UTColors.switchOffFg)),
      );

  // ───────────────────────────── Directorio ─────────────────────────────

  Widget directoryPage() {
    final filtered = catalog.buildings
        .where((b) =>
            (filter == 'Todos' || b.category == filter) && b.matches(search))
        .toList();
    return pageList([
      PageHeader('Directorio',
          'Explora los ${catalog.buildings.length} espacios del campus.',
          eyebrow: 'Directorio UTH'),
      TextField(
        controller: searchController,
        focusNode: searchFocus,
        onChanged: (v) => setState(() => search = v),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: Icon(Icons.search_rounded, color: UTColors.muted),
          hintText: 'Edificio, carrera, trámite o servicio...',
          suffixIcon: search.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Limpiar',
                  icon: Icon(Icons.close_rounded,
                      size: 19, color: UTColors.muted),
                  onPressed: () {
                    searchController.clear();
                    setState(() => search = '');
                  },
                ),
        ),
      ),
      gap(14),
      SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final cat in allCategories)
              Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterPill(cat,
                      selected: filter == cat,
                      dot: cat == 'Todos' ? null : colorFor(cat),
                      onTap: () => setState(() => filter = cat))),
          ])),
      if (catalog.tags.isNotEmpty) ...[
        gap(14),
        Text('Temas populares', style: UTText.small),
        gap(8),
        SizedBox(
            height: 34,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final tag in catalog.tags.take(15))
                Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterPill('#$tag',
                        compact: true, selected: search == tag, onTap: () {
                      searchController.text = tag;
                      setState(() {
                        search = tag;
                        filter = 'Todos';
                      });
                      FocusScope.of(context).unfocus();
                    })),
            ])),
      ],
      gap(16),
      Surface(
        onTap: () => go(AppPage.map),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Icon(Icons.map_outlined, color: UTColors.green, size: 20),
          SizedBox(width: 12),
          Expanded(
              child: Text('Ver ubicación en el mapa',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: UTColors.ink))),
          Icon(Icons.chevron_right_rounded, color: UTColors.subtle),
        ]),
      ),
      gap(22),
      Row(children: [
        Text('${filtered.length}',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: UTColors.deep,
                fontSize: 16,
                fontFeatures: UTText.tabular)),
        const SizedBox(width: 6),
        Text(filtered.length == 1 ? 'resultado' : 'resultados',
            style: TextStyle(color: UTColors.muted, fontSize: 14)),
      ]),
      gap(12),
      if (filtered.isEmpty)
        const Note(
            'No se encontraron coincidencias. Prueba con el código, nombre, carrera o dependencia.'),
      for (final b in filtered) buildingTile(b),
    ]);
  }

  // ───────────────────────────── Mapa ─────────────────────────────

  static const _campusCenter =
      LatLng(29.00847, -110.90121); // Referencia general del campus UTH.

  Widget mapPage() {
    final b = chosen;
    final located = b == null ? null : centerOf(b);
    return pageList([
      const PageHeader(
          'Mapa del campus', 'Toca un edificio para ver su información.',
          eyebrow: 'Mapa'),
      Wrap(spacing: 14, runSpacing: 8, children: [
        for (final cat in allCategories.skip(1))
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: colorFor(cat), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(cat, style: TextStyle(fontSize: 11.5, color: UTColors.muted)),
          ])
      ]),
      gap(14),
      campusMap(),
      gap(14),
      if (b != null)
        AnimatedSwitcher(
          duration: UTMotion.fast,
          switchInCurve: UTMotion.easeOut,
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
          child: Surface(
              key: ValueKey(b.id),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      CodeBadge(b.code, colorFor(b.category), size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(b.name,
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: UTColors.deep,
                                    fontSize: 15)),
                            const SizedBox(height: 2),
                            Text(
                                b.alias != null
                                    ? '${b.alias} · ${b.category}'
                                    : b.category,
                                style: UTText.small),
                          ])),
                    ]),
                    if (located == null) ...[
                      const SizedBox(height: 12),
                      const Note(
                          'Este lugar aún no aparece en el mapa. Búscalo en el directorio para ver sus datos.'),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      if (b.hasGpsAccess) ...[
                        Expanded(
                            child: AppButton('Cómo llegar',
                                icon: Icons.navigation_rounded,
                                kind: ButtonKind.secondary,
                                onTap: () => go(AppPage.compass))),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                          child: AppButton('Ver ficha',
                              icon: Icons.arrow_forward_rounded,
                              onTap: () => go(AppPage.detail, id: b.id))),
                    ]),
                  ])),
        ),
    ]);
  }

  /// Mapa de calles con el contorno de cada edificio (perímetro de Orionis),
  /// su letra al centro y tu ubicación. Abre centrado en el lugar elegido.
  Widget campusMap() {
    final selected = chosen;
    final focus = selected == null ? null : centerOf(selected);
    final polygons = <Polygon>[];
    final markers = <Marker>[];
    for (final b in catalog.buildings) {
      final isSel = selected?.id == b.id;
      final color = isSel ? UTColors.orange : colorFor(b.category);
      final outline = footprintOf(b);
      if (outline.isNotEmpty) {
        polygons.add(Polygon(
          points: [for (final p in outline) LatLng(p.$1, p.$2)],
          color: color.withValues(alpha: isSel ? .35 : .2),
          borderColor: color,
          borderStrokeWidth: isSel ? 3 : 1.5,
        ));
      }
      for (final p in b.gpsPoints) {
        markers.add(Marker(
            point: LatLng(p.latitude, p.longitude),
            width: 12,
            height: 12,
            child: IgnorePointer(
                child: Container(
                    decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: color, width: 3))))));
      }
      final c = centerOf(b);
      if (c == null) continue;
      markers.add(Marker(
          point: LatLng(c.$1, c.$2),
          width: 40,
          height: 40,
          child: Tooltip(
              message: b.name,
              child: Pressable(
                onTap: () => setState(() => selectedId = b.id),
                scale: .9,
                semanticLabel: '${b.code} ${b.name}',
                child: AnimatedScale(
                  scale: isSel ? 1.15 : 1,
                  duration: UTMotion.base,
                  curve: UTMotion.easeOut,
                  child: AnimatedContainer(
                    duration: UTMotion.fast,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 6,
                            offset: Offset(0, 2))
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(b.code,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ),
              ))));
    }
    final pos = geo.position;
    if (pos != null) {
      markers.add(Marker(
          point: LatLng(pos.latitude, pos.longitude),
          width: 22,
          height: 22,
          child: IgnorePointer(
              child: Container(
                  decoration: BoxDecoration(
                      color: const Color(0xFF2F7BF6),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                BoxShadow(
                    color: Color(0x552F7BF6), blurRadius: 10, spreadRadius: 4)
              ])))));
    }
    return Column(children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
              height: 440,
              child: Stack(children: [
                FlutterMap(
                  mapController: mapController,
                  options: MapOptions(
                    initialCenter: focus == null
                        ? _campusCenter
                        : LatLng(focus.$1, focus.$2),
                    initialZoom: focus == null ? 16.5 : 18,
                    interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                  ),
                  children: [
                    TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'mx.uth.uthmovil',
                        // En modo oscuro las calles se invierten para no deslumbrar.
                        tileBuilder:
                            UTTheme.dark.value ? darkModeTileBuilder : null),
                    PolygonLayer(polygons: polygons),
                    MarkerLayer(markers: markers),
                    const RichAttributionWidget(attributions: [
                      TextSourceAttribution('OpenStreetMap contributors')
                    ]),
                  ],
                ),
                Positioned(
                    right: 12,
                    top: 12,
                    child: Column(children: [
                      _mapButton(Icons.apartment_rounded, 'Ver todo el campus',
                          () => mapController.move(_campusCenter, 16.5)),
                      const SizedBox(height: 8),
                      _mapButton(Icons.my_location_rounded, 'Mi ubicación',
                          () async {
                        var p = geo.position;
                        if (p == null) {
                          final ok = await geo.start();
                          if (!ok) {
                            notify(geo.status);
                            return;
                          }
                          p = geo.position;
                          if (p == null) {
                            notify('Buscando señal GPS…');
                            return;
                          }
                        }
                        mapController.move(LatLng(p.latitude, p.longitude), 18);
                      }),
                    ])),
              ]))),
      gap(12),
      const Note('El mapa necesita internet. El punto azul eres tú.'),
    ]);
  }

  Widget _mapButton(IconData icon, String tooltip, VoidCallback onTap) =>
      Tooltip(
        message: tooltip,
        child: Pressable(
          onTap: onTap,
          scale: .92,
          semanticLabel: tooltip,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: UTColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: UTColors.line),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 8,
                      offset: Offset(0, 2))
                ]),
            child: Icon(icon, size: 20, color: UTColors.deep),
          ),
        ),
      );

  // ───────────────────────────── Ficha ─────────────────────────────

  Widget buildingPhoto(CampusBuilding b, {double height = 210}) => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          height: height, width: double.infinity,
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: UTTheme.dark.value
                      ? const [Color(0xFF1A2E28), Color(0xFF12221D)]
                      : const [Color(0xFFE6F4EE), Color(0xFFC9E5D7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight)),
          // Las fotos del servidor pueden venir a resolución de cámara; decodificarlas
          // completas congela la UI. Se limitan al ancho real de la pantalla.
          child: b.photos.isNotEmpty
              ? Image.network(b.photos.first,
                  fit: BoxFit.cover,
                  cacheWidth: (MediaQuery.sizeOf(context).width.clamp(0, 680) *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  frameBuilder: (context, child, frame, sync) => sync
                      ? child
                      : AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: UTMotion.base,
                          curve: UTMotion.easeOut,
                          child: child),
                  errorBuilder: (_, __, ___) => const Center(
                      child: Icon(Icons.apartment_rounded,
                          size: 64, color: Color(0xFF86B8A5))))
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.apartment_rounded,
                      size: 64, color: Color(0xFF86B8A5)),
                  SizedBox(height: 8),
                  Text('Foto próximamente',
                      style: TextStyle(fontSize: 12, color: UTColors.dark)),
                ]),
        ),
      );

  Widget detailPage() {
    final b = chosen;
    if (b == null)
      return pageList([
        const PageHeader(
            'Edificio no disponible', 'No hay registros en el catálogo.')
      ]);
    final color = colorFor(b.category);
    return pageList([
      Stack(children: [
        buildingPhoto(b),
        Positioned(
            left: 14,
            top: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                  color: UTColors.surface.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 7,
                    height: 7,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(b.category,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: UTColors.deep)),
              ]),
            )),
      ]),
      gap(18),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CodeBadge(b.code, color, size: 52),
        const SizedBox(width: 14),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(b.name, style: UTText.title),
        ])),
      ]),
      gap(14),
      Text(b.description, style: UTText.body),
      if (b.isFromOrionis &&
          b.croquisName != null &&
          b.croquisName != b.name) ...[
        gap(12),
        Note('También conocido como: ${b.croquisName}.'),
      ],
      gap(16),
      Row(children: [
        Expanded(
            child: _infoTile(
                'Clave de identificación', b.code, Icons.tag_rounded)),
        const SizedBox(width: 10),
        Expanded(child: _infoTile('Horario', b.hours, Icons.schedule_rounded)),
      ]),
      gap(12),
      if (!b.hasGpsAccess) ...[
        Note(
            centerOf(b) != null
                ? 'Este lugar aún no tiene guía con brújula. Puedes verlo en el mapa.'
                : 'Pronto podrás ubicar este lugar en el mapa.',
            warning: true),
        gap(16),
      ] else
        gap(4),
      if (b.hasGpsAccess) ...[
        AppButton('Cómo llegar',
            icon: Icons.navigation_rounded, onTap: () => go(AppPage.compass)),
        gap(10),
      ],
      if (centerOf(b) != null)
        AppButton('Ver en el mapa',
            icon: Icons.map_outlined,
            kind: b.hasGpsAccess ? ButtonKind.secondary : ButtonKind.primary,
            onTap: () => go(AppPage.map)),
      if (b.services.isNotEmpty) ...[
        gap(26),
        const SectionTitle('Dependencias y servicios'),
        Surface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < b.services.length; i++) ...[
                if (i > 0) const Divider(),
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(children: [
                      const Icon(Icons.check_circle_rounded,
                          color: UTColors.green, size: 18),
                      const SizedBox(width: 11),
                      Expanded(
                          child: Text(b.services[i],
                              style: TextStyle(
                                  fontSize: 13.5, color: UTColors.ink))),
                    ])),
              ],
            ])),
      ],
    ]);
  }

  Widget _infoTile(String label, String value, IconData icon) => Surface(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 14, color: UTColors.subtle),
            const SizedBox(width: 5),
            Flexible(
                child: Text(label.toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10,
                        letterSpacing: .8,
                        color: UTColors.muted,
                        fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: UTColors.deep)),
        ]),
      );

  // ───────────────────────────── Brújula ─────────────────────────────

  Widget compassPage() {
    final b = chosen;
    if (b == null)
      return pageList([
        const PageHeader('Destino no disponible', 'Selecciona un edificio.')
      ]);
    final pos = geo.position;
    final measure =
        pos == null ? null : nearestAccess(b, pos.latitude, pos.longitude);
    final here = presenceOf(b)?.inside ?? false;
    final width = MediaQuery.sizeOf(context).width;
    return pageList([
      heroCard(
          eyebrow: 'CÓMO LLEGAR',
          title: b.name,
          subtitle: measure == null
              ? 'Activa tu ubicación para guiarte hasta la entrada.'
              : 'Entrada: ${measure.access.label}',
          trailing: CodeBadge(b.code, Colors.white, size: 48)),
      if (!b.hasGpsAccess) ...[
        gap(14),
        Note(
            '${b.name} aún no tiene guía con brújula. Puedes verlo en el mapa.',
            warning: true)
      ],
      gap(26),
      // Solo la esfera escucha la brújula; el resto de la pantalla no se reconstruye.
      Center(
          child: RepaintBoundary(
              child: CompassDial(
        heading: geo.headingNotifier,
        bearing: measure?.bearing,
        size: (width - 60).clamp(240.0, 320.0),
      ))),
      gap(20),
      Center(
          child: ValueListenableBuilder<double?>(
        valueListenable: geo.headingNotifier,
        builder: (context, h, _) {
          final String hint;
          if (h == null) {
            hint =
                'Si no se mueve, agita el teléfono en forma de 8 para calibrar.';
          } else if (measure == null) {
            hint = 'Apuntas hacia ${h.toStringAsFixed(0)}° ${cardinalName(h)}';
          } else {
            final turn = signedAngle(h, measure.bearing);
            hint = turn.abs() <= 12
                ? 'Vas en la dirección correcta. ¡Sigue de frente!'
                : turn > 0
                    ? 'Gira a la derecha ${turn.toStringAsFixed(0)}°'
                    : 'Gira a la izquierda ${(-turn).toStringAsFixed(0)}°';
          }
          return Text(hint,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: UTColors.deep));
        },
      )),
      gap(14),
      Center(
          child: AnimatedSwitcher(
        duration: UTMotion.fast,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
        child: Text(
            here
                ? 'Aquí'
                : measure == null
                    ? '— m'
                    : _distanceText(measure.meters),
            key: ValueKey(here ? -1 : measure?.meters.round()),
            style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 44,
                color: UTColors.deep,
                letterSpacing: -1.5,
                fontFeatures: UTText.tabular)),
      )),
      Center(
          child: Text(
              here
                  ? b.hereText
                  : measure == null
                      ? 'Distancia no disponible'
                      : 'hasta la entrada',
              style: UTText.small)),
      gap(18),
      if (measure != null)
        Row(children: [
          Expanded(
              child: ValueListenableBuilder<double?>(
                  valueListenable: geo.headingNotifier,
                  builder: (context, h, _) => StatTile(
                      h == null
                          ? '—'
                          : '${h.toStringAsFixed(0)}° ${cardinalName(h)}',
                      'Tu dirección',
                      icon: Icons.explore_outlined))),
          const SizedBox(width: 8),
          Expanded(
              child: StatTile(
                  '${(measure.meters / 1.3 / 60).ceil()} min', 'Caminando',
                  icon: Icons.directions_walk_rounded)),
          const SizedBox(width: 8),
          Expanded(
              child: StatTile(
                  '±${pos!.accuracy.toStringAsFixed(0)} m', 'Precisión',
                  icon: Icons.gps_fixed_rounded)),
        ]),
      gap(16),
      if (!geo.tracking && b.hasGpsAccess) ...[
        AppButton('Activar ubicación', icon: Icons.my_location_rounded,
            onTap: () async {
          final ok = await geo.start();
          if (!ok) notify(geo.status);
        }),
        gap(10),
      ],
      AppButton('Ver en el mapa',
          icon: Icons.map_outlined,
          kind: ButtonKind.secondary,
          onTap: () => go(AppPage.map)),
    ]);
  }

  static String _distanceText(double m) => m >= 1000
      ? '${(m / 1000).toStringAsFixed(1)} km'
      : '${m.toStringAsFixed(0)} m';

  // ───────────────────────────── Llegada ─────────────────────────────

  Widget arrivalPage() {
    final b = chosen;
    final reduced = UTMotion.reduced(context);
    return pageList([
      gap(32),
      Center(
          child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduced ? 1 : .85, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: UTMotion.easeOut,
        builder: (context, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(
              color: UTColors.pale,
              shape: BoxShape.circle,
              border: Border.all(color: UTColors.surface, width: 6),
              boxShadow: [
                BoxShadow(
                    color: UTColors.green.withValues(alpha: .18),
                    blurRadius: 30,
                    spreadRadius: 4)
              ]),
          child:
              const Icon(Icons.check_rounded, color: UTColors.green, size: 62),
        ),
      )),
      gap(22),
      Center(child: Text('DESTINO ALCANZADO', style: UTText.eyebrow)),
      gap(10),
      Center(child: Text('¡Llegaste!', style: UTText.display)),
      gap(8),
      Center(
          child: Text(
              b == null
                  ? 'Llegaste a tu destino.'
                  : '${b.hereText}${b.alias != null ? ' · ${b.alias}' : ''}.',
              textAlign: TextAlign.center,
              style: UTText.body)),
      gap(24),
      if (b != null) buildingPhoto(b, height: 180),
      gap(18),
      AppButton('Conocer el edificio',
          icon: Icons.apartment_rounded, onTap: () => go(AppPage.detail)),
      gap(10),
      AppButton('Volver a Explorar',
          icon: Icons.explore_outlined,
          kind: ButtonKind.secondary,
          onTap: () => go(AppPage.home)),
      gap(18),
      const Note(
          'Si no ves el edificio, revisa los señalamientos del campus: el GPS puede variar unos metros.'),
    ]);
  }

  // ───────────────────────────── Ajustes ─────────────────────────────

  /// Ajustes de la app: permisos, sensores y acerca de.
  Widget settingsPage() => pageList([
        const PageHeader(
            'Ajustes', 'Controla la ubicación y los permisos que usa UTHMóvil.',
            eyebrow: 'Configuración'),
        const SectionTitle('Apariencia'),
        _darkModeRow(),
        gap(28),
        const SectionTitle('Permisos y sensores'),
        ..._permissionSection(),
        gap(28),
        const SectionTitle('Acerca de'),
        Surface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              _aboutRow(Icons.info_outline_rounded, 'Versión', '1.0.0'),
              const Divider(),
              _aboutRow(Icons.apartment_rounded, 'Lugares en el catálogo',
                  '${catalog.buildings.length}'),
              const Divider(),
              _aboutRow(
                  Icons.cloud_sync_outlined,
                  'Última sincronización',
                  catalog.syncing
                      ? 'Sincronizando…'
                      : _syncText(catalog.lastSync)),
              const Divider(),
              _aboutRow(Icons.lock_outline_rounded, 'Privacidad',
                  'Tu ubicación nunca sale del teléfono'),
            ])),
        gap(12),
        AppButton(catalog.syncing ? 'Sincronizando…' : 'Sincronizar ahora',
            icon: Icons.sync_rounded,
            kind: ButtonKind.secondary,
            loading: catalog.syncing,
            onTap: catalog.syncing ? null : _syncNow),
        gap(32),
        Center(
            child: Column(children: [
          // En modo oscuro, versión con fondo transparente (se conserva el círculo blanco del ícono).
          Image.asset(
              UTTheme.dark.value
                  ? 'assets/images/logo_full_dark.png'
                  : 'assets/images/logo_full.png',
              height: 110,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              semanticLabel: 'Logo UTHMóvil'),
          gap(10),
          Text('UNIVERSIDAD TECNOLÓGICA\nDE HERMOSILLO, SONORA.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  letterSpacing: .6,
                  color: UTColors.muted,
                  height: 1.4)),
        ])),
      ]);

  /// Interruptor de modo oscuro: el ícono cambia de sol a luna con un giro.
  Widget _darkModeRow() {
    final dark = UTTheme.dark.value;
    void toggle(bool v) {
      HapticFeedback.selectionClick();
      unawaited(UTTheme.setDark(v));
    }

    return Surface(
      padding: const EdgeInsets.fromLTRB(16, 4, 10, 4),
      child: MergeSemantics(
          child: InkWell(
        onTap: () => toggle(!dark),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            AnimatedContainer(
              duration: UTMotion.base,
              curve: UTMotion.easeOut,
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                  color:
                      dark ? const Color(0xFF26304A) : const Color(0xFFFFF1DC),
                  borderRadius: BorderRadius.circular(12)),
              child: AnimatedSwitcher(
                duration:
                    UTMotion.reduced(context) ? Duration.zero : UTMotion.base,
                switchInCurve: UTMotion.easeOut,
                transitionBuilder: (c, a) => RotationTransition(
                    turns: Tween(begin: .6, end: 1.0).animate(a),
                    child: FadeTransition(
                        opacity: a,
                        child: ScaleTransition(
                            scale: Tween(begin: .6, end: 1.0).animate(a),
                            child: c))),
                child: Icon(
                    dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    key: ValueKey(dark),
                    size: 20,
                    color: dark ? const Color(0xFFB9C7FF) : UTColors.orange),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Modo oscuro',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: UTColors.ink)),
                  const SizedBox(height: 2),
                  Text(dark ? 'Activado · más cómodo de noche' : 'Desactivado',
                      style: UTText.small),
                ])),
            _androidSwitch(dark, toggle,
                onIcon: Icons.dark_mode_rounded,
                offIcon: Icons.light_mode_rounded),
          ]),
        ),
      )),
    );
  }

  /// Descarga manual del catálogo desde Orionis y avisa el resultado.
  Future<void> _syncNow() async {
    final ok = await catalog.sync();
    notify(ok
        ? 'Datos actualizados: ${_syncText(catalog.lastSync)}'
        : (catalog.error ?? 'No se pudo sincronizar con el servidor.'));
  }

  /// Convierte la marca guardada ("2026-11-25 14:30") a "25/11/2026 · 14:30".
  String _syncText(String raw) {
    final d = DateTime.tryParse(raw);
    if (d == null) return 'Nunca';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} · ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _aboutRow(IconData icon, String title, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Icon(icon, size: 19, color: UTColors.green),
          const SizedBox(width: 12),
          Text(title,
              style:
                  TextStyle(fontWeight: FontWeight.w700, color: UTColors.ink)),
          const SizedBox(width: 12),
          Expanded(
              child:
                  Text(value, textAlign: TextAlign.end, style: UTText.small)),
        ]),
      );

  List<Widget> _permissionSection() => [
        const Note(
            'Puedes usar el directorio y el mapa sin activar tu ubicación. Tu ubicación solo se usa en este teléfono para guiarte.'),
        gap(12),
        Surface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              _sensorRow(
                  Icons.my_location_rounded,
                  'Ubicación',
                  perms.states[AppPermission.location] == PermState.granted &&
                          geo.tracking
                      ? geo.status
                      : _permText(perms.states[AppPermission.location]!),
                  perms.states[AppPermission.location] == PermState.granted),
              const Divider(),
              ValueListenableBuilder<double?>(
                  valueListenable: geo.headingNotifier,
                  builder: (context, h, _) => _sensorRow(
                      Icons.explore_outlined,
                      'Brújula',
                      h != null
                          ? 'Activa · ${h.toStringAsFixed(0)}°'
                          : 'No requiere permiso · se activa junto con el GPS',
                      h != null)),
              const Divider(),
              _sensorRow(
                  Icons.wifi_rounded,
                  'Redes cercanas',
                  _permText(perms.states[AppPermission.nearbyWifi]!),
                  _permOk(perms.states[AppPermission.nearbyWifi]!)),
              const Divider(),
              _sensorRow(
                  Icons.bluetooth_rounded,
                  'Bluetooth',
                  _permText(perms.states[AppPermission.bluetooth]!),
                  _permOk(perms.states[AppPermission.bluetooth]!)),
            ])),
        gap(16),
        if (!perms.allGranted && perms.supported) ...[
          AppButton(
              perms.anyPending
                  ? 'Conceder permisos'
                  : 'Abrir ajustes del teléfono',
              icon: perms.anyPending
                  ? Icons.verified_user_outlined
                  : Icons.settings_outlined,
              loading: perms.busy, onTap: () async {
            if (perms.anyPending) {
              await perms.requestAll();
              if (mounted && perms.anyBlocked) {
                notify(
                    'Algunos permisos están bloqueados. Actívalos en los ajustes del teléfono > Permisos.');
              }
            } else {
              await perms.openSettings();
            }
          }),
          gap(10),
        ],
        AppButton(
            geo.tracking ? 'Actualizar ubicación' : 'Activar GPS y brújula',
            icon: Icons.my_location_rounded,
            kind: perms.allGranted ? ButtonKind.primary : ButtonKind.secondary,
            onTap: () async {
          final ok = await geo.start();
          if (mounted) notify(ok ? 'Ubicación y brújula activas.' : geo.status);
        }),
        if (geo.tracking) ...[
          gap(10),
          AppButton('Detener ubicación',
              icon: Icons.location_disabled_rounded,
              kind: ButtonKind.secondary, onTap: () async {
            await geo.stop();
            if (!mounted) return;
            setState(() {
              exploring = false;
              _alerted.clear();
            });
            notify('Ubicación y radar detenidos.');
          }),
        ],
        gap(16),
        const Note(
            'Si rechazaste un permiso dos veces, Android ya no vuelve a preguntar: usa "Abrir ajustes del teléfono" > Permisos. La ubicación también debe estar encendida en el panel rápido del teléfono.',
            warning: true),
      ];

  static bool _permOk(PermState s) =>
      s == PermState.granted || s == PermState.notRequired;

  static String _permText(PermState s) => switch (s) {
        PermState.granted => 'Permitido',
        PermState.denied => 'Pendiente · toca "Conceder permisos"',
        PermState.blocked => 'Bloqueado · actívalo en los ajustes del teléfono',
        PermState.notRequired => 'Incluido en esta versión del sistema',
        PermState.unsupported => 'No aplica en esta plataforma',
      };

  Widget _sensorRow(IconData icon, String title, String status, bool on) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(children: [
          Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                  color: UTColors.pale,
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 19, color: UTColors.green)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: UTColors.ink)),
                const SizedBox(height: 2),
                Text(status, style: UTText.small),
              ])),
          AnimatedContainer(
              duration: UTMotion.fast,
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? const Color(0xFF22B573) : UTColors.switchOff)),
        ]),
      );
}

/// Entrada del splash: opacidad + escala desde 0.95 (nunca desde 0),
/// curva ease-out fuerte. Con movimiento reducido solo hace fundido.
class _SplashEnter extends StatefulWidget {
  const _SplashEnter({required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;
  @override
  State<_SplashEnter> createState() => _SplashEnterState();
}

class _SplashEnterState extends State<_SplashEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 520));
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: const Cubic(0.23, 1, 0.32, 1));
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    _delay = Timer(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = UTMotion.reduced(context);
    return FadeTransition(
      opacity: _t,
      child: reduced
          ? widget.child
          : ScaleTransition(
              scale: _t.drive(Tween(begin: .95, end: 1.0)),
              child: widget.child),
    );
  }
}

/// Logo de la aplicación UTHMóvil (identidad_uth/logouthmovil.jpg).
/// Se usa el símbolo oficial de la app en lugar de imitar las siglas "UT",
/// que el manual de identidad prohíbe reproducir o usar para formar palabras.
class _LogoMark extends StatelessWidget {
  const _LogoMark({required this.size, this.onDark = false});
  final double size;
  final bool onDark;
  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    return _content(context);
  }

  Widget _content(BuildContext context) => Semantics(
        label: 'Logo UTHMóvil',
        image: true,
        child: Container(
          width: size, height: size,
          padding: EdgeInsets.all(size * (onDark ? .12 : .06)),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(size * .28),
            border: onDark ? null : Border.all(color: UTColors.line),
            boxShadow: onDark
                ? [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: .25),
                        blurRadius: 30,
                        offset: const Offset(0, 12))
                  ]
                : null,
          ),
          // Decodifica al tamaño en pantalla, no a 512 px (logo de la AppBar mide 36).
          child: Image.asset('assets/images/logo_icon.png',
              fit: BoxFit.contain,
              cacheWidth:
                  (size * MediaQuery.devicePixelRatioOf(context)).round(),
              filterQuality: FilterQuality.medium),
        ),
      );
}
