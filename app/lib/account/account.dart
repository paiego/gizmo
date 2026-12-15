import 'package:gizmo_rules/gizmo_rules.dart';

/// A player account.
///
/// [firebaseId] is the Firebase Auth user id. It stays null until sign-in
/// returns one. The app does not invent that id.
class GizmoAccount {
  const GizmoAccount({
    this.firebaseId,
    this.guestId,
    this.username,
    this.admin = false,
    this.adminMode = false,
    this.iconDebugLog = false,
    this.pictureId = defaultPictureId,
    this.themeId = 'warm',
    this.decoySimilarity = 0,
    this.decoySimilarityMax = 1,
    this.decoySimilarityRampSlope = 0.5,
    this.levelBasedProximity = true,
    this.advancedDecoysMin = advancedDecoysMinDefault,
    this.advancedDecoysMax = advancedDecoysMaxDefault,
    this.advancedDecoysRampSlope = advancedDecoysRampSlopeDefault,
    this.advancedLookDurationMinMs = advancedLookDurationMinMsDefault,
    this.advancedLookDurationMaxMs = advancedLookDurationMaxMsDefault,
    this.advancedLookDurationRampSlope = advancedLookDurationRampSlopeDefault,
    this.advancedIconLayersMin = advancedIconLayersMinDefault,
    this.advancedIconLayersMax = advancedIconLayersMaxDefault,
    this.advancedIconLayersRampSlope = advancedIconLayersRampSlopeDefault,
  });

  static const defaultPictureId = 'disc';

  final String? firebaseId;

  /// Device-local id for play without Firebase sign-in. Scores stay on device.
  final String? guestId;

  final String? username;
  final bool admin;

  /// Play continues after misses so high rounds can be inspected.
  /// Only meaningful while [admin] is on.
  final bool adminMode;

  /// Records icon numeric vectors in memory for the hidden log screen.
  /// Only meaningful while [admin] is on.
  final bool iconDebugLog;
  final String pictureId;
  final String themeId;

  /// Start decoy similarity (0 wider, 1 tightest) for level 1 or fixed play.
  final double decoySimilarity;

  /// Target similarity at high levels when [levelBasedProximity] is on.
  final double decoySimilarityMax;

  /// Ramp steepness 0..1 when level-based calculation is on (1 = instant max).
  final double decoySimilarityRampSlope;

  /// When true, similarity ramps from [decoySimilarity] to [decoySimilarityMax]
  /// by level. When false, only [decoySimilarity] applies.
  final bool levelBasedProximity;

  /// Min decoys on the board when [levelBasedProximity] is on (level 1 band).
  final int advancedDecoysMin;

  /// Max decoys at high levels when [levelBasedProximity] is on.
  final int advancedDecoysMax;

  /// Ramp steepness 0..1 for decoy count (same curve as similarity ramp).
  final double advancedDecoysRampSlope;

  /// Min original look duration (ms) at low levels when [levelBasedProximity] on.
  final int advancedLookDurationMinMs;

  /// Max look duration (ms) at high levels when [levelBasedProximity] on.
  final int advancedLookDurationMaxMs;

  /// Ramp steepness for look duration (same curve as decoy count).
  final double advancedLookDurationRampSlope;

  /// Min painted layers per icon when [levelBasedProximity] is on (level 1).
  final int advancedIconLayersMin;

  /// Max painted layers at high levels when [levelBasedProximity] is on.
  final int advancedIconLayersMax;

  /// Ramp steepness 0..1 for icon layer count (same curve as decoy count).
  final double advancedIconLayersRampSlope;

  bool get signedIn => firebaseId != null && firebaseId!.isNotEmpty;

  /// Firebase id when signed in; otherwise the saved guest id for local scores.
  String? get localScoreUserId {
    if (signedIn) return firebaseId;
    final id = guestId;
    return id == null || id.isEmpty ? null : id;
  }

  bool get playingAdmin => admin && adminMode;

  /// Difficulty fields copied into [GameSession] at play start and mid-run sync.
  static bool playSettingsEqual(GizmoAccount a, GizmoAccount b) {
    return a.decoySimilarity == b.decoySimilarity &&
        a.decoySimilarityMax == b.decoySimilarityMax &&
        a.decoySimilarityRampSlope == b.decoySimilarityRampSlope &&
        a.levelBasedProximity == b.levelBasedProximity &&
        a.advancedDecoysMin == b.advancedDecoysMin &&
        a.advancedDecoysMax == b.advancedDecoysMax &&
        a.advancedDecoysRampSlope == b.advancedDecoysRampSlope &&
        a.advancedLookDurationMinMs == b.advancedLookDurationMinMs &&
        a.advancedLookDurationMaxMs == b.advancedLookDurationMaxMs &&
        a.advancedLookDurationRampSlope == b.advancedLookDurationRampSlope &&
        a.advancedIconLayersMin == b.advancedIconLayersMin &&
        a.advancedIconLayersMax == b.advancedIconLayersMax &&
        a.advancedIconLayersRampSlope == b.advancedIconLayersRampSlope;
  }

  GizmoAccount copyWith({
    String? firebaseId,
    bool clearFirebaseId = false,
    String? guestId,
    bool clearGuestId = false,
    String? username,
    bool clearUsername = false,
    bool? admin,
    bool? adminMode,
    bool? iconDebugLog,
    String? pictureId,
    String? themeId,
    double? decoySimilarity,
    double? decoySimilarityMax,
    double? decoySimilarityRampSlope,
    bool? levelBasedProximity,
    int? advancedDecoysMin,
    int? advancedDecoysMax,
    double? advancedDecoysRampSlope,
    int? advancedLookDurationMinMs,
    int? advancedLookDurationMaxMs,
    double? advancedLookDurationRampSlope,
    int? advancedIconLayersMin,
    int? advancedIconLayersMax,
    double? advancedIconLayersRampSlope,
  }) {
    return GizmoAccount(
      firebaseId: clearFirebaseId ? null : (firebaseId ?? this.firebaseId),
      guestId: clearGuestId ? null : (guestId ?? this.guestId),
      username: clearUsername ? null : (username ?? this.username),
      admin: admin ?? this.admin,
      adminMode: adminMode ?? this.adminMode,
      iconDebugLog: iconDebugLog ?? this.iconDebugLog,
      pictureId: pictureId ?? this.pictureId,
      themeId: themeId ?? this.themeId,
      decoySimilarity: decoySimilarity ?? this.decoySimilarity,
      decoySimilarityMax: decoySimilarityMax ?? this.decoySimilarityMax,
      decoySimilarityRampSlope:
          decoySimilarityRampSlope ?? this.decoySimilarityRampSlope,
      levelBasedProximity: levelBasedProximity ?? this.levelBasedProximity,
      advancedDecoysMin: advancedDecoysMin ?? this.advancedDecoysMin,
      advancedDecoysMax: advancedDecoysMax ?? this.advancedDecoysMax,
      advancedDecoysRampSlope:
          advancedDecoysRampSlope ?? this.advancedDecoysRampSlope,
      advancedLookDurationMinMs:
          advancedLookDurationMinMs ?? this.advancedLookDurationMinMs,
      advancedLookDurationMaxMs:
          advancedLookDurationMaxMs ?? this.advancedLookDurationMaxMs,
      advancedLookDurationRampSlope: advancedLookDurationRampSlope ??
          this.advancedLookDurationRampSlope,
      advancedIconLayersMin: advancedIconLayersMin ?? this.advancedIconLayersMin,
      advancedIconLayersMax: advancedIconLayersMax ?? this.advancedIconLayersMax,
      advancedIconLayersRampSlope: advancedIconLayersRampSlope ??
          this.advancedIconLayersRampSlope,
    );
  }
}
