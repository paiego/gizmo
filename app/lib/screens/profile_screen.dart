import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:gizmo_rules/gizmo_rules.dart';

import '../account/account.dart';
import '../account/account_repository.dart';
import '../account/firebase_auth.dart';
import '../account/profile_pictures.dart';
import '../layer_animation_scope.dart';
import '../layer_animation_store.dart';
import '../theme.dart';
import '../widgets/gizmo_button.dart';
import 'icon_gallery_screen.dart';
import 'icon_log_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.account,
    required this.repository,
    required this.onAccount,
  });

  final GizmoAccount account;
  final AccountRepository repository;
  final ValueChanged<GizmoAccount> onAccount;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

String _rampSlopeLabel(double slope) {
  if (slope >= 0.999) return 'Instant max';
  if (slope <= 0) return 'Linear';
  return slope.toStringAsFixed(2);
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _username;
  late GizmoAccount _account;
  String? _nameError;
  String? _signInError;
  var _busy = false;
  Map<IconLayerAnimationType, bool> _animationEnabled = {
    for (final type in animatedIconLayerAnimationTypes) type: true,
  };
  Map<int, bool> _shimmerBlockSizeEnabled = {
    for (final size in shimmerPixelBlockSizeOptions) size: true,
  };

  LayerAnimationStore? _layerAnimationsOf(BuildContext context) =>
      LayerAnimationScope.maybeOf(context)?.layerAnimations;

  var _animationPrefsLoaded = false;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _username = TextEditingController(text: _account.username ?? '');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animationPrefsLoaded) return;
    _animationPrefsLoaded = true;
    _loadAnimationPrefs();
  }

  Future<void> _loadAnimationPrefs() async {
    final store = _layerAnimationsOf(context);
    if (store == null) return;
    final enabled = await store.readEnabledByType();
    final blockSizes = await store.readShimmerBlockSizeEnabled();
    if (!mounted) return;
    setState(() {
      _animationEnabled = enabled;
      _shimmerBlockSizeEnabled = blockSizes;
    });
  }

  Future<void> _setAnimationEnabled(
    IconLayerAnimationType type,
    bool enabled,
  ) async {
    final scope = LayerAnimationScope.maybeOf(context);
    final store = scope?.layerAnimations;
    if (scope == null || store == null) return;
    await store.setEnabled(type, enabled);
    final pool = await store.materializePool();
    scope.onMaterializePool(pool);
    if (!mounted) return;
    setState(() {
      _animationEnabled = {..._animationEnabled, type: enabled};
    });
  }

  void _onShimmerDurationChanged(double value) {
    final scope = LayerAnimationScope.maybeOf(context);
    final store = scope?.layerAnimations;
    if (scope == null || store == null) return;
    final ms = value.round().clamp(
          iconLayerAnimationDurationMsMin,
          iconLayerAnimationDurationMsMax,
        );
    scope.onShimmerDurationMs(ms);
    unawaited(store.setShimmerDurationMsOverride(ms));
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _setShimmerBlockSizeEnabled(int blockSize, bool enabled) async {
    final scope = LayerAnimationScope.maybeOf(context);
    final store = scope?.layerAnimations;
    if (store == null || scope == null) return;
    await store.setShimmerBlockSizeEnabled(blockSize, enabled);
    final pool = await store.shimmerPixelBlockSizePool();
    scope.onShimmerPixelBlockSizePool(pool);
    if (!mounted) return;
    setState(() {
      _shimmerBlockSizeEnabled = {..._shimmerBlockSizeEnabled, blockSize: enabled};
    });
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _apply(GizmoAccount next) async {
    await widget.repository.save(next);
    if (!mounted) return;
    setState(() => _account = next);
    widget.onAccount(next);
  }

  Future<void> _saveUsername() async {
    final parsed = parsePlayerName(_username.text);
    if (parsed == null) {
      setState(() {
        _nameError = 'Use 1–20 letters, digits, or spaces.';
      });
      return;
    }
    setState(() => _nameError = null);
    await _apply(_account.copyWith(username: parsed.display));
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _signInError = null;
    });
    try {
      final next = await widget.repository.signIn(_account);
      if (!mounted) return;
      setState(() => _account = next);
      widget.onAccount(next);
    } on GoogleSignInCanceled catch (error) {
      if (!mounted) return;
      setState(() => _signInError = error.toString());
    } on SignInOffline catch (error) {
      if (!mounted) return;
      setState(() {
        _signInError = _account.signedIn
            ? 'Still offline. You can play as the account already on this device.'
            : error.toString();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _signInError = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final next = await widget.repository.signOut(_account);
    if (!mounted) return;
    setState(() {
      _account = next;
      _signInError = null;
    });
    widget.onAccount(next);
  }

  @override
  Widget build(BuildContext context) {
    final look = GizmoLook.of(context);
    return Scaffold(
      backgroundColor: look.board,
      appBar: AppBar(
        backgroundColor: look.board,
        foregroundColor: look.ink,
        elevation: 0,
        title: const Text('Profile'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            Text(
              _account.signedIn ? 'Signed in' : 'Not signed in',
              style: TextStyle(color: look.muted),
            ),
            const SizedBox(height: 4),
            Text(
              _account.signedIn ? _account.firebaseId! : 'No Firebase id yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: look.ink,
              ),
            ),
            const SizedBox(height: 20),
            Text('Picture', style: TextStyle(color: look.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final picture in profilePictures)
                  _PictureChoice(
                    picture: picture,
                    selected: picture.id == _account.pictureId,
                    onSelected: () => _apply(
                      _account.copyWith(pictureId: picture.id),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Username', style: TextStyle(color: look.muted)),
            const SizedBox(height: 8),
            TextField(
              controller: _username,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 20,
              onSubmitted: (_) => _saveUsername(),
              decoration: InputDecoration(
                counterText: '',
                filled: true,
                fillColor: look.paper,
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 8),
            GizmoButton(
              label: 'Save username',
              filled: false,
              onPressed: _saveUsername,
            ),
            const SizedBox(height: 24),
            Text('Decoy similarity', style: TextStyle(color: look.ink)),
            const SizedBox(height: 4),
            Text(
              '1 means decoys are more like the original.',
              style: TextStyle(color: look.muted),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const ValueKey('level-based-calculation'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Level-based calculation'),
              subtitle: Text(
                'When on, each session level ramps max similarity and slope from '
                'start similarity, and scales advanced decoy count, icon layers, '
                'and look duration the same way. When off, only start similarity '
                'applies.',
                style: TextStyle(color: look.muted),
              ),
              value: _account.levelBasedProximity,
              activeThumbColor: look.ink,
              onChanged: (value) =>
                  _apply(_account.copyWith(levelBasedProximity: value)),
            ),
            const SizedBox(height: 8),
            Text('Start similarity', style: TextStyle(color: look.muted)),
            Text(
              _account.decoySimilarity.toStringAsFixed(2),
              style: TextStyle(color: look.ink),
            ),
            Slider(
              key: const ValueKey('decoy-similarity-start'),
              value: _account.decoySimilarity.clamp(0.0, 1.0).toDouble(),
              min: 0,
              max: 1,
              activeColor: look.ink,
              onChanged: (value) =>
                  _apply(_account.copyWith(decoySimilarity: value)),
            ),
            Text('Max similarity', style: TextStyle(color: look.muted)),
            Text(
              _account.decoySimilarityMax.toStringAsFixed(2),
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('decoy-similarity-max'),
              value: _account.decoySimilarityMax.clamp(0.0, 1.0).toDouble(),
              min: 0,
              max: 1,
              activeColor: look.ink,
              onChanged: _account.levelBasedProximity
                  ? (value) =>
                      _apply(_account.copyWith(decoySimilarityMax: value))
                  : null,
            ),
            Text('Ramp slope', style: TextStyle(color: look.muted)),
            Text(
              _rampSlopeLabel(_account.decoySimilarityRampSlope),
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('decoy-similarity-ramp-slope'),
              value:
                  _account.decoySimilarityRampSlope.clamp(0.0, 1.0).toDouble(),
              min: 0,
              max: 1,
              activeColor: look.ink,
              onChanged: _account.levelBasedProximity
                  ? (value) =>
                      _apply(_account.copyWith(decoySimilarityRampSlope: value))
                  : null,
            ),
            const SizedBox(height: 16),
            Text('Advanced decoy count', style: TextStyle(color: look.ink)),
            const SizedBox(height: 4),
            Text(
              'When level-based calculation is on, decoys ramp between min and max '
              'by level (same curve as similarity ramp).',
              style: TextStyle(color: look.muted),
            ),
            const SizedBox(height: 8),
            Text('Min decoys', style: TextStyle(color: look.muted)),
            Text(
              '${_account.advancedDecoysMin}',
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-decoys-min'),
              value: _account.advancedDecoysMin
                  .toDouble()
                  .clamp(
                    advancedDecoysSliderMin.toDouble(),
                    advancedDecoysSliderMax.toDouble(),
                  ),
              min: advancedDecoysSliderMin.toDouble(),
              max: advancedDecoysSliderMax.toDouble(),
              divisions: advancedDecoysSliderMax - advancedDecoysSliderMin,
              activeColor: look.ink,
              label: '${_account.advancedDecoysMin}',
              onChanged: _account.levelBasedProximity
                  ? (value) {
                      final next = value.round();
                      _apply(
                        _account.copyWith(
                          advancedDecoysMin: next,
                          advancedDecoysMax: next > _account.advancedDecoysMax
                              ? next
                              : _account.advancedDecoysMax,
                        ),
                      );
                    }
                  : null,
            ),
            Text('Max decoys', style: TextStyle(color: look.muted)),
            Text(
              '${_account.advancedDecoysMax}',
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-decoys-max'),
              value: _account.advancedDecoysMax
                  .toDouble()
                  .clamp(
                    advancedDecoysSliderMin.toDouble(),
                    advancedDecoysSliderMax.toDouble(),
                  ),
              min: advancedDecoysSliderMin.toDouble(),
              max: advancedDecoysSliderMax.toDouble(),
              divisions: advancedDecoysSliderMax - advancedDecoysSliderMin,
              activeColor: look.ink,
              label: '${_account.advancedDecoysMax}',
              onChanged: _account.levelBasedProximity
                  ? (value) {
                      final next = value.round();
                      _apply(
                        _account.copyWith(
                          advancedDecoysMax: next,
                          advancedDecoysMin: next < _account.advancedDecoysMin
                              ? next
                              : _account.advancedDecoysMin,
                        ),
                      );
                    }
                  : null,
            ),
            Text('Decoy count slope', style: TextStyle(color: look.muted)),
            Text(
              _rampSlopeLabel(_account.advancedDecoysRampSlope),
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-decoys-ramp-slope'),
              value: _account.advancedDecoysRampSlope
                  .clamp(0.0, 1.0)
                  .toDouble(),
              min: 0,
              max: 1,
              activeColor: look.ink,
              onChanged: _account.levelBasedProximity
                  ? (value) => _apply(
                        _account.copyWith(advancedDecoysRampSlope: value),
                      )
                  : null,
            ),
            const SizedBox(height: 16),
            Text('Advanced icon layers', style: TextStyle(color: look.ink)),
            const SizedBox(height: 4),
            Text(
              'When level-based calculation is on, each icon shows between min and '
              'max painted layers by level (back layer first, same curve as decoys).',
              style: TextStyle(color: look.muted),
            ),
            const SizedBox(height: 8),
            Text('Min layers', style: TextStyle(color: look.muted)),
            Text(
              '${_account.advancedIconLayersMin}',
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-icon-layers-min'),
              value: _account.advancedIconLayersMin
                  .toDouble()
                  .clamp(
                    advancedIconLayersSliderMin.toDouble(),
                    advancedIconLayersSliderMax.toDouble(),
                  ),
              min: advancedIconLayersSliderMin.toDouble(),
              max: advancedIconLayersSliderMax.toDouble(),
              divisions: advancedIconLayersSliderMax - advancedIconLayersSliderMin,
              activeColor: look.ink,
              label: '${_account.advancedIconLayersMin}',
              onChanged: _account.levelBasedProximity
                  ? (value) {
                      final next = value.round();
                      _apply(
                        _account.copyWith(
                          advancedIconLayersMin: next,
                          advancedIconLayersMax:
                              next > _account.advancedIconLayersMax
                                  ? next
                                  : _account.advancedIconLayersMax,
                        ),
                      );
                    }
                  : null,
            ),
            Text('Max layers', style: TextStyle(color: look.muted)),
            Text(
              '${_account.advancedIconLayersMax}',
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-icon-layers-max'),
              value: _account.advancedIconLayersMax
                  .toDouble()
                  .clamp(
                    advancedIconLayersSliderMin.toDouble(),
                    advancedIconLayersSliderMax.toDouble(),
                  ),
              min: advancedIconLayersSliderMin.toDouble(),
              max: advancedIconLayersSliderMax.toDouble(),
              divisions: advancedIconLayersSliderMax - advancedIconLayersSliderMin,
              activeColor: look.ink,
              label: '${_account.advancedIconLayersMax}',
              onChanged: _account.levelBasedProximity
                  ? (value) {
                      final next = value.round();
                      _apply(
                        _account.copyWith(
                          advancedIconLayersMax: next,
                          advancedIconLayersMin:
                              next < _account.advancedIconLayersMin
                                  ? next
                                  : _account.advancedIconLayersMin,
                        ),
                      );
                    }
                  : null,
            ),
            Text('Layer count slope', style: TextStyle(color: look.muted)),
            Text(
              _rampSlopeLabel(_account.advancedIconLayersRampSlope),
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-icon-layers-ramp-slope'),
              value: _account.advancedIconLayersRampSlope
                  .clamp(0.0, 1.0)
                  .toDouble(),
              min: 0,
              max: 1,
              activeColor: look.ink,
              onChanged: _account.levelBasedProximity
                  ? (value) => _apply(
                        _account.copyWith(advancedIconLayersRampSlope: value),
                      )
                  : null,
            ),
            const SizedBox(height: 16),
            Text('Original look time', style: TextStyle(color: look.ink)),
            const SizedBox(height: 4),
            Text(
              'How long the original stays on screen before choices appear. '
              'Ramps from min to max by level when level-based calculation is on.',
              style: TextStyle(color: look.muted),
            ),
            const SizedBox(height: 8),
            Text('Min look duration (ms)', style: TextStyle(color: look.muted)),
            Text(
              '${_account.advancedLookDurationMinMs}',
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-look-duration-min-ms'),
              value: _account.advancedLookDurationMinMs
                  .toDouble()
                  .clamp(
                    advancedLookDurationSliderMinMs.toDouble(),
                    advancedLookDurationSliderMaxMs.toDouble(),
                  ),
              min: advancedLookDurationSliderMinMs.toDouble(),
              max: advancedLookDurationSliderMaxMs.toDouble(),
              divisions: (advancedLookDurationSliderMaxMs -
                      advancedLookDurationSliderMinMs) ~/
                  250,
              activeColor: look.ink,
              label: '${_account.advancedLookDurationMinMs}',
              onChanged: _account.levelBasedProximity
                  ? (value) {
                      final next = (value / 250).round() * 250;
                      final clamped = next.clamp(
                        advancedLookDurationSliderMinMs,
                        advancedLookDurationSliderMaxMs,
                      );
                      _apply(
                        _account.copyWith(
                          advancedLookDurationMinMs: clamped,
                          advancedLookDurationMaxMs:
                              clamped > _account.advancedLookDurationMaxMs
                                  ? clamped
                                  : _account.advancedLookDurationMaxMs,
                        ),
                      );
                    }
                  : null,
            ),
            Text('Max look duration (ms)', style: TextStyle(color: look.muted)),
            Text(
              '${_account.advancedLookDurationMaxMs}',
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-look-duration-max-ms'),
              value: _account.advancedLookDurationMaxMs
                  .toDouble()
                  .clamp(
                    advancedLookDurationSliderMinMs.toDouble(),
                    advancedLookDurationSliderMaxMs.toDouble(),
                  ),
              min: advancedLookDurationSliderMinMs.toDouble(),
              max: advancedLookDurationSliderMaxMs.toDouble(),
              divisions: (advancedLookDurationSliderMaxMs -
                      advancedLookDurationSliderMinMs) ~/
                  250,
              activeColor: look.ink,
              label: '${_account.advancedLookDurationMaxMs}',
              onChanged: _account.levelBasedProximity
                  ? (value) {
                      final next = (value / 250).round() * 250;
                      final clamped = next.clamp(
                        advancedLookDurationSliderMinMs,
                        advancedLookDurationSliderMaxMs,
                      );
                      _apply(
                        _account.copyWith(
                          advancedLookDurationMaxMs: clamped,
                          advancedLookDurationMinMs:
                              clamped < _account.advancedLookDurationMinMs
                                  ? clamped
                                  : _account.advancedLookDurationMinMs,
                        ),
                      );
                    }
                  : null,
            ),
            Text('Look time slope', style: TextStyle(color: look.muted)),
            Text(
              _rampSlopeLabel(_account.advancedLookDurationRampSlope),
              style: TextStyle(
                color: _account.levelBasedProximity ? look.ink : look.muted,
              ),
            ),
            Slider(
              key: const ValueKey('advanced-look-duration-ramp-slope'),
              value: _account.advancedLookDurationRampSlope
                  .clamp(0.0, 1.0)
                  .toDouble(),
              min: 0,
              max: 1,
              activeColor: look.ink,
              onChanged: _account.levelBasedProximity
                  ? (value) => _apply(
                        _account.copyWith(
                          advancedLookDurationRampSlope: value,
                        ),
                      )
                  : null,
            ),
            if (_layerAnimationsOf(context) != null) ...[
              const SizedBox(height: 8),
              Text('Layer animations', style: TextStyle(color: look.ink)),
              const SizedBox(height: 4),
              Text(
                'Off types are not assigned to new icons during play.',
                style: TextStyle(color: look.muted),
              ),
              const SizedBox(height: 4),
              for (final type in animatedIconLayerAnimationTypes)
                SwitchListTile(
                  key: ValueKey('layer-animation-${type.name}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(iconLayerAnimationTypeLabel(type)),
                  value: _animationEnabled[type] ?? true,
                  activeThumbColor: look.ink,
                  onChanged: (value) => _setAnimationEnabled(type, value),
                ),
              const SizedBox(height: 8),
              Text('Shimmer duration', style: TextStyle(color: look.ink)),
              const SizedBox(height: 4),
              Builder(
                builder: (context) {
                  final shimmerMs =
                      LayerAnimationScope.maybeShimmerDurationMsOverride(
                            context,
                          ) ??
                          shimmerDurationOverrideMsDefaultDisplay;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$shimmerMs ms — live on play and icon gallery while you drag.',
                        style: TextStyle(color: look.muted),
                      ),
                      Slider(
                        key: const ValueKey('shimmer-duration-ms'),
                        value: shimmerMs
                            .toDouble()
                            .clamp(
                              iconLayerAnimationDurationMsMin.toDouble(),
                              iconLayerAnimationDurationMsMax.toDouble(),
                            ),
                        min: iconLayerAnimationDurationMsMin.toDouble(),
                        max: iconLayerAnimationDurationMsMax.toDouble(),
                        divisions: iconLayerAnimationDurationMsMax -
                            iconLayerAnimationDurationMsMin,
                        activeColor: look.ink,
                        label: '$shimmerMs ms',
                        onChanged: _onShimmerDurationChanged,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 4),
              Text('Shimmer block random pool', style: TextStyle(color: look.ink)),
              const SizedBox(height: 4),
              Text(
                'Each shimmering icon picks its own 1×1, 2×2, or 3×3 block at materialize.',
                style: TextStyle(color: look.muted),
              ),
              for (final size in shimmerPixelBlockSizeOptions)
                SwitchListTile(
                  key: ValueKey('shimmer-block-$size'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('Include ${size}×$size blocks'),
                  value: _shimmerBlockSizeEnabled[size] ?? true,
                  activeThumbColor: look.ink,
                  onChanged: (value) =>
                      _setShimmerBlockSizeEnabled(size, value),
                ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Admin'),
              subtitle: Text(
                'Allows admin mode. This does not check a server.',
                style: TextStyle(color: look.muted),
              ),
              value: _account.admin,
              activeThumbColor: look.ink,
              onChanged: (value) {
                _apply(
                  _account.copyWith(
                    admin: value,
                    adminMode: value && _account.adminMode,
                    iconDebugLog: value && _account.iconDebugLog,
                  ),
                );
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Admin mode'),
              subtitle: Text(
                'Keep playing after misses so later rounds stay on screen.',
                style: TextStyle(color: look.muted),
              ),
              value: _account.playingAdmin,
              activeThumbColor: look.ink,
              onChanged: _account.admin
                  ? (value) => _apply(_account.copyWith(adminMode: value))
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Icon debug log'),
              subtitle: Text(
                'In-memory numeric log of each round’s icons and decoys.',
                style: TextStyle(color: look.muted),
              ),
              value: _account.admin && _account.iconDebugLog,
              activeThumbColor: look.ink,
              onChanged: _account.admin
                  ? (value) => _apply(_account.copyWith(iconDebugLog: value))
                  : null,
            ),
            if (_account.admin && _account.iconDebugLog) ...[
              const SizedBox(height: 8),
              GizmoButton(
                key: const ValueKey('open-icon-log'),
                label: 'Icon log',
                filled: false,
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => const IconLogScreen(),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            Text('Theme', style: TextStyle(fontSize: 16, color: look.muted)),
            const SizedBox(height: 8),
            _ThemePicker(
              selectedId: _account.themeId,
              onSelected: (look) => _apply(_account.copyWith(themeId: look.id)),
            ),
            const SizedBox(height: 16),
            GizmoButton(
              key: const ValueKey('open-icon-gallery'),
              label: 'Icon gallery',
              filled: false,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => IconGalleryScreen(
                      levelBasedProximity: _account.levelBasedProximity,
                      advancedIconLayersMin: _account.advancedIconLayersMin,
                      advancedIconLayersMax: _account.advancedIconLayersMax,
                      advancedIconLayersRampSlope:
                          _account.advancedIconLayersRampSlope,
                    ),
                  ),
                );
              },
            ),
            if (_signInError != null) ...[
              const SizedBox(height: 16),
              Text(
                'Could not sign in.',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: look.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(_signInError!, style: TextStyle(color: look.muted)),
            ],
            const SizedBox(height: 20),
            GizmoButton(
              label: _busy ? 'Signing in…' : 'Sign in',
              onPressed: _busy ? null : _signIn,
            ),
            const SizedBox(height: 12),
            GizmoButton(
              label: 'Sign out',
              filled: false,
              onPressed: _account.signedIn ? _signOut : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _PictureChoice extends StatelessWidget {
  const _PictureChoice({
    required this.picture,
    required this.selected,
    required this.onSelected,
  });

  final ProfilePicture picture;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final look = GizmoLook.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: picture.label,
      child: InkWell(
        onTap: onSelected,
        customBorder: const CircleBorder(),
        child: Container(
          key: ValueKey('picture-${picture.id}'),
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: picture.color,
            border: Border.all(
              color: selected ? look.ink : look.line,
              width: selected ? 3 : 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.selectedId, required this.onSelected});

  final String selectedId;
  final ValueChanged<GizmoLook> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < gizmoLooks.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _ThemeChoice(
              look: gizmoLooks[i],
              selected: gizmoLooks[i].id == selectedId,
              onSelected: onSelected,
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.look,
    required this.selected,
    required this.onSelected,
  });

  final GizmoLook look;
  final bool selected;
  final ValueChanged<GizmoLook> onSelected;

  @override
  Widget build(BuildContext context) {
    final chrome = GizmoLook.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: look.label,
      child: InkWell(
        onTap: () => onSelected(look),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          key: ValueKey('palette-${look.id}'),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: look.board,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? chrome.ink : chrome.line,
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 16,
                  child: Row(
                    children: [
                      for (final color in colorRing)
                        Expanded(
                          child: ColoredBox(
                            color: Color(look.icons.values[color]!),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                look.label,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? chrome.ink : chrome.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
