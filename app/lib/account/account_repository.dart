import 'dart:math';

import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../name_store.dart';
import '../palette_store.dart';
import 'account.dart';
import 'firebase_auth.dart';

/// Local record of the account, plus the Firebase Auth sign-in call.
///
/// Username, admin, picture, and theme are stored on the device so the
/// profile works before a Firebase project is attached. The user id only
/// changes when [signIn] returns one.
class AccountRepository {
  AccountRepository({
    NameStore? names,
    PaletteStore? palettes,
    this.requestUserId = requestFirebaseUserId,
    this.pingReachable = pingFirebaseReachable,
  })  : names = names ?? NameStore(),
        palettes = palettes ?? PaletteStore();

  final NameStore names;
  final PaletteStore palettes;

  /// Google sign-in. Tests pass a stand-in; the app uses Firebase.
  final Future<String> Function() requestUserId;

  /// Network check for cached sessions. Tests pass a stand-in.
  final Future<void> Function() pingReachable;

  static const firebaseIdKey = 'account_firebase_id';
  static const guestIdKey = 'account_guest_id';
  static const adminKey = 'account_admin';
  static const adminModeKey = 'account_admin_mode';
  static const iconDebugLogKey = 'account_icon_debug_log';
  static const pictureKey = 'account_picture';
  static const decoySimilarityKey = 'decoy_similarity';
  static const decoySimilarityMaxKey = 'decoy_similarity_max';
  static const decoySimilarityRampSlopeKey = 'decoy_similarity_ramp_slope';
  static const levelBasedProximityKey = 'level_based_proximity';
  static const advancedDecoysMinKey = 'advanced_decoys_min';
  static const advancedDecoysMaxKey = 'advanced_decoys_max';
  static const advancedDecoysRampSlopeKey = 'advanced_decoys_ramp_slope';
  static const advancedLookDurationMinMsKey = 'advanced_look_duration_min_ms';
  static const advancedLookDurationMaxMsKey = 'advanced_look_duration_max_ms';
  static const advancedLookDurationRampSlopeKey =
      'advanced_look_duration_ramp_slope';
  static const advancedIconLayersMinKey = 'advanced_icon_layers_min';
  static const advancedIconLayersMaxKey = 'advanced_icon_layers_max';
  static const advancedIconLayersRampSlopeKey =
      'advanced_icon_layers_ramp_slope';

  Future<GizmoAccount> read() async {
    final prefs = await SharedPreferences.getInstance();
    final username = await names.read();
    final themeId = await palettes.read();
    final firebaseId = prefs.getString(firebaseIdKey);
    final guestId = prefs.getString(guestIdKey);
    return GizmoAccount(
      firebaseId: firebaseId == null || firebaseId.isEmpty ? null : firebaseId,
      guestId: guestId == null || guestId.isEmpty ? null : guestId,
      username: username,
      admin: prefs.getBool(adminKey) ?? false,
      adminMode: prefs.getBool(adminModeKey) ?? false,
      iconDebugLog: prefs.getBool(iconDebugLogKey) ?? false,
      pictureId: prefs.getString(pictureKey) ?? GizmoAccount.defaultPictureId,
      themeId: themeId ?? 'warm',
      decoySimilarity: _similarity(prefs.getDouble(decoySimilarityKey)),
      decoySimilarityMax: _similarity(prefs.getDouble(decoySimilarityMaxKey), 1),
      decoySimilarityRampSlope:
          _similarity(prefs.getDouble(decoySimilarityRampSlopeKey), 0.5),
      levelBasedProximity: prefs.getBool(levelBasedProximityKey) ?? true,
      advancedDecoysMin: _decoyCount(
        prefs.getInt(advancedDecoysMinKey),
        advancedDecoysMinDefault,
      ),
      advancedDecoysMax: _decoyCount(
        prefs.getInt(advancedDecoysMaxKey),
        advancedDecoysMaxDefault,
      ),
      advancedDecoysRampSlope: _similarity(
        prefs.getDouble(advancedDecoysRampSlopeKey),
        advancedDecoysRampSlopeDefault,
      ),
      advancedLookDurationMinMs: _lookDurationMs(
        prefs.getInt(advancedLookDurationMinMsKey),
        advancedLookDurationMinMsDefault,
      ),
      advancedLookDurationMaxMs: _lookDurationMs(
        prefs.getInt(advancedLookDurationMaxMsKey),
        advancedLookDurationMaxMsDefault,
      ),
      advancedLookDurationRampSlope: _similarity(
        prefs.getDouble(advancedLookDurationRampSlopeKey),
        advancedLookDurationRampSlopeDefault,
      ),
      advancedIconLayersMin: _iconLayerCount(
        prefs.getInt(advancedIconLayersMinKey),
        advancedIconLayersMinDefault,
      ),
      advancedIconLayersMax: _iconLayerCount(
        prefs.getInt(advancedIconLayersMaxKey),
        advancedIconLayersMaxDefault,
      ),
      advancedIconLayersRampSlope: _similarity(
        prefs.getDouble(advancedIconLayersRampSlopeKey),
        advancedIconLayersRampSlopeDefault,
      ),
    );
  }

  Future<void> save(GizmoAccount account) async {
    final prefs = await SharedPreferences.getInstance();
    if (account.username == null) {
      await prefs.remove(NameStore.storageKey);
    } else {
      await names.write(account.username!);
    }
    await palettes.write(account.themeId);
    if (account.firebaseId == null) {
      await prefs.remove(firebaseIdKey);
    } else {
      await prefs.setString(firebaseIdKey, account.firebaseId!);
    }
    if (account.guestId != null) {
      await prefs.setString(guestIdKey, account.guestId!);
    }
    await prefs.setBool(adminKey, account.admin);
    await prefs.setBool(adminModeKey, account.admin && account.adminMode);
    await prefs.setBool(iconDebugLogKey, account.admin && account.iconDebugLog);
    await prefs.setString(pictureKey, account.pictureId);
    await prefs.setDouble(
      decoySimilarityKey,
      _similarity(account.decoySimilarity),
    );
    await prefs.setDouble(
      decoySimilarityMaxKey,
      _similarity(account.decoySimilarityMax, 1),
    );
    await prefs.setDouble(
      decoySimilarityRampSlopeKey,
      _similarity(account.decoySimilarityRampSlope, 0.5),
    );
    await prefs.setBool(levelBasedProximityKey, account.levelBasedProximity);
    await prefs.setInt(
      advancedDecoysMinKey,
      _decoyCount(account.advancedDecoysMin, advancedDecoysMinDefault),
    );
    await prefs.setInt(
      advancedDecoysMaxKey,
      _decoyCount(account.advancedDecoysMax, advancedDecoysMaxDefault),
    );
    await prefs.setDouble(
      advancedDecoysRampSlopeKey,
      _similarity(account.advancedDecoysRampSlope, advancedDecoysRampSlopeDefault),
    );
    await prefs.setInt(
      advancedLookDurationMinMsKey,
      _lookDurationMs(
        account.advancedLookDurationMinMs,
        advancedLookDurationMinMsDefault,
      ),
    );
    await prefs.setInt(
      advancedLookDurationMaxMsKey,
      _lookDurationMs(
        account.advancedLookDurationMaxMs,
        advancedLookDurationMaxMsDefault,
      ),
    );
    await prefs.setDouble(
      advancedLookDurationRampSlopeKey,
      _similarity(
        account.advancedLookDurationRampSlope,
        advancedLookDurationRampSlopeDefault,
      ),
    );
    await prefs.setInt(
      advancedIconLayersMinKey,
      _iconLayerCount(account.advancedIconLayersMin, advancedIconLayersMinDefault),
    );
    await prefs.setInt(
      advancedIconLayersMaxKey,
      _iconLayerCount(account.advancedIconLayersMax, advancedIconLayersMaxDefault),
    );
    await prefs.setDouble(
      advancedIconLayersRampSlopeKey,
      _similarity(
        account.advancedIconLayersRampSlope,
        advancedIconLayersRampSlopeDefault,
      ),
    );
  }

  static int _decoyCount(int? value, int fallback) {
    if (value == null) return fallback;
    return value.clamp(advancedDecoysSliderMin, advancedDecoysSliderMax);
  }

  static int _iconLayerCount(int? value, int fallback) {
    if (value == null) return fallback;
    return value.clamp(advancedIconLayersSliderMin, advancedIconLayersSliderMax);
  }

  static int _lookDurationMs(int? value, int fallback) {
    if (value == null) return fallback;
    return value.clamp(
      advancedLookDurationSliderMinMs,
      advancedLookDurationSliderMaxMs,
    );
  }

  static double _similarity(double? value, [double fallback = 0]) {
    if (value == null || value.isNaN) return fallback;
    return value.clamp(0.0, 1.0).toDouble();
  }

  /// Asks Firebase Auth for the account id. See [requestFirebaseUserId].
  Future<GizmoAccount> signIn(GizmoAccount current) async {
    final id = await requestUserId();
    final next = current.copyWith(firebaseId: id);
    await save(next);
    return next;
  }

  /// Decides whether a game may start.
  ///
  /// Signed-in users play online when Firebase is reachable, otherwise local
  /// with their Firebase id. Guests play locally with a device id; Play does
  /// not open Google sign-in. Sign-in from Profile still attaches Firebase.
  Future<PlayTicket> preparePlay(GizmoAccount current) async {
    if (current.signedIn) {
      final id = current.firebaseId!;
      try {
        await pingReachable();
        return PlayTicket(userId: id, localOnly: false, account: current);
      } on SignInOffline {
        return PlayTicket(userId: id, localOnly: true, account: current);
      }
    }
    final guestId = await _ensureGuestId(current);
    final next = current.guestId == guestId
        ? current
        : current.copyWith(guestId: guestId);
    if (next.guestId != current.guestId) await save(next);
    return PlayTicket(userId: guestId, localOnly: true, account: next);
  }

  Future<String> _ensureGuestId(GizmoAccount current) async {
    final existing = current.guestId;
    if (existing != null && existing.isNotEmpty) return existing;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(guestIdKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final id = _mintGuestId();
    await prefs.setString(guestIdKey, id);
    return id;
  }

  static String _mintGuestId() {
    final random = Random.secure();
    final suffix = List.generate(8, (_) => random.nextInt(16).toRadixString(16))
        .join();
    return 'guest-$suffix';
  }

  Future<GizmoAccount> signOut(GizmoAccount current) async {
    await signOutFirebase();
    final next = current.copyWith(clearFirebaseId: true);
    await save(next);
    return next;
  }
}

/// Permission to start one game.
class PlayTicket {
  const PlayTicket({
    required this.userId,
    required this.localOnly,
    required this.account,
  });

  /// The only Firebase user id this game may score.
  final String userId;

  /// The score stays on the device and is not submitted.
  final bool localOnly;
  final GizmoAccount account;
}

/// Sign-in failed offline and this device has no saved user id.
class PlayRequiresSignIn implements Exception {
  const PlayRequiresSignIn();

  @override
  String toString() => 'Sign in to play.';
}
