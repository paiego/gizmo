import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gizmo_rules/gizmo_rules.dart';

import 'account/account.dart';
import 'account/account_scope.dart';
import 'firebase_options.dart';
import 'account/account_repository.dart';
import 'api/gizmo_client.dart';
import 'layer_animation_scope.dart';
import 'layer_animation_store.dart';
import 'name_store.dart';
import 'nav.dart';
import 'palette_scope.dart';
import 'palette_store.dart';
import 'screens/home_screen.dart';
import 'screens/icon_gallery_screen.dart';
import 'screens/name_screen.dart';
import 'screens/result_screen.dart';
import 'theme.dart';
import 'widgets/icon_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await IconPainter.preloadShimmerShader();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const GizmoApp());
}

class GizmoApp extends StatefulWidget {
  const GizmoApp({
    super.key,
    this.client,
    this.names,
    this.palettes,
    this.layerAnimations,
    this.accounts,
  });

  final GizmoClient? client;
  final NameStore? names;
  final PaletteStore? palettes;
  final LayerAnimationStore? layerAnimations;
  final AccountRepository? accounts;

  @override
  State<GizmoApp> createState() => _GizmoAppState();
}

class _GizmoAppState extends State<GizmoApp> {
  late final GizmoClient _client = widget.client ?? GizmoClient();
  late final AccountRepository _accounts = widget.accounts ??
      AccountRepository(names: widget.names, palettes: widget.palettes);
  late final LayerAnimationStore _layerAnimations =
      widget.layerAnimations ?? LayerAnimationStore();
  GizmoAccount _account = const GizmoAccount();
  List<IconLayerAnimationType> _materializePool =
      animatedIconLayerAnimationTypes;
  int? _shimmerDurationMsOverride;
  List<int> _shimmerPixelBlockSizePool =
      List<int>.from(shimmerPixelBlockSizeOptions);
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final account = await _accounts.read();
    final pool = await _layerAnimations.materializePool();
    final shimmerDuration = await _layerAnimations.readShimmerDurationMsOverride();
    final shimmerBlockPool = await _layerAnimations.shimmerPixelBlockSizePool();
    if (!mounted) return;
    setState(() {
      _account = account;
      _materializePool = pool;
      _shimmerDurationMsOverride = shimmerDuration;
      _shimmerPixelBlockSizePool = shimmerBlockPool;
      _ready = true;
    });
    clearGalleryAppearanceCache();
  }

  void _onMaterializePool(List<IconLayerAnimationType> pool) {
    clearGalleryAppearanceCache();
    setState(() => _materializePool = pool);
  }

  void _onShimmerDurationMs(int ms) {
    setState(() => _shimmerDurationMsOverride = ms);
  }

  void _onShimmerPixelBlockSizePool(List<int> pool) {
    setState(() => _shimmerPixelBlockSizePool = pool);
  }

  Future<void> _saveName(String name) async {
    final next = _account.copyWith(username: name);
    await _accounts.save(next);
    if (!mounted) return;
    setState(() => _account = next);
  }

  @override
  Widget build(BuildContext context) {
    final look = lookById(_account.themeId);
    final name = _account.username;
    return PaletteScope(
      palette: look.icons,
      child: LayerAnimationScope(
        materializePool: _materializePool,
        layerAnimations: _layerAnimations,
        onMaterializePool: _onMaterializePool,
        shimmerDurationMsOverride: _shimmerDurationMsOverride,
        shimmerPixelBlockSizePool: _shimmerPixelBlockSizePool,
        onShimmerDurationMs: _onShimmerDurationMs,
        onShimmerPixelBlockSizePool: _onShimmerPixelBlockSizePool,
        child: AccountScope(
          account: _account,
          child: GizmoScope(
            client: _client,
            child: MaterialApp(
            title: 'Gizmo',
            debugShowCheckedModeBanner: false,
            theme: buildGizmoTheme(look),
            navigatorObservers: [gizmoRouteObserver],
            home: !_ready
                ? Scaffold(backgroundColor: look.board)
                : name == null
                    ? NameScreen(onSubmit: _saveName)
                    : HomeScreen(
                        account: _account,
                        client: _client,
                        repository: _accounts,
                        onAccount: (value) => setState(() => _account = value),
                      ),
            ),
          ),
        ),
      ),
    );
  }
}
