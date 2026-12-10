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

  Future<GizmoAccount> read() async {
    final prefs = await SharedPreferences.getInstance();
    final username = await names.read();
    final themeId = await palettes.read();
    final firebaseId = prefs.getString(firebaseIdKey);
    return GizmoAccount(
      firebaseId: firebaseId == null || firebaseId.isEmpty ? null : firebaseId,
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
      levelBasedProximity: prefs.getBool(levelBasedProximityKey) ?? false,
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
  }

  static int _decoyCount(int? value, int fallback) {
    if (value == null) return fallback;
    return value.clamp(advancedDecoysSliderMin, advancedDecoysSliderMax);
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
  /// When [current] already has a saved Firebase id, play starts without
  /// opening the Google picker again until [signOut] clears it.
  ///
  /// Otherwise a successful sign-in starts an online game as the id it
  /// returned. An offline or network failure starts a game only when a user
  /// id is already saved, and only as that id. The score then stays on the
  /// device. A first launch with nothing saved still has to sign in.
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
    try {
      final id = await requestUserId();
      if (id.isEmpty) {
        throw StateError('Firebase did not return a user id.');
      }
      final next = current.copyWith(firebaseId: id);
      await save(next);
      return PlayTicket(userId: id, localOnly: false, account: next);
    } on SignInOffline {
      if (!current.signedIn) throw const PlayRequiresSignIn();
      return PlayTicket(
        userId: current.firebaseId!,
        localOnly: true,
        account: current,
      );
    }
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
