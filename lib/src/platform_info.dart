import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Mobile platform for key platform restrictions.
enum EzconPlatform {
  /// Android: identified by its package name (applicationId).
  android,

  /// iOS: identified by its bundle ID.
  ios,
}

/// Identity of the running app, checked by the gateway against the
/// platform restrictions of a publishable key.
///
/// Sent as `X-Ezg-Platform` + `X-Ezg-App-Id` on API requests and as
/// `app=<platform>:<appId>` on the style URL (MapLibre's tile requests carry
/// no custom headers by default).
@immutable
class EzconPlatformInfo {
  /// Creates a platform identity.
  const EzconPlatformInfo({required this.platform, required this.appId});

  /// An Android app with the given package name.
  const EzconPlatformInfo.android(String packageName)
    : this(platform: EzconPlatform.android, appId: packageName);

  /// An iOS app with the given bundle ID.
  const EzconPlatformInfo.ios(String bundleId)
    : this(platform: EzconPlatform.ios, appId: bundleId);

  /// The platform.
  final EzconPlatform platform;

  /// Package name (Android) or bundle ID (iOS).
  final String appId;

  /// Value of the `app` query parameter: `android:<package>` or
  /// `ios:<bundle id>`.
  String get appParam => '${platform.name}:$appId';

  /// Request headers carrying this identity.
  Map<String, String> get headers => {
    'X-Ezg-Platform': platform.name,
    'X-Ezg-App-Id': appId,
  };

  /// Reads the package name / bundle ID of the running app with
  /// `package_info_plus`.
  ///
  /// Returns `null` on web and desktop (no platform restriction applies
  /// there), and when the platform cannot be read.
  static Future<EzconPlatformInfo?> detect() async {
    if (kIsWeb) return null;
    final EzconPlatform platform;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        platform = EzconPlatform.android;
      case TargetPlatform.iOS:
        platform = EzconPlatform.ios;
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return null;
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.packageName.isEmpty) return null;
      return EzconPlatformInfo(platform: platform, appId: info.packageName);
    } on Object catch (error) {
      debugPrint('ezcon_geo: could not read the app id ($error)');
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is EzconPlatformInfo &&
      other.platform == platform &&
      other.appId == appId;

  @override
  int get hashCode => Object.hash(platform, appId);

  @override
  String toString() => 'EzconPlatformInfo($appParam)';
}
