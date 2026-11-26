import 'package:flutter/services.dart';

/// Bridge to the Kotlin code in MainActivity.kt.
class Native {
  static const _ch = MethodChannel('kindersicherung/native');

  /// Launchable apps only (apps with a launcher icon).
  static Future<List<Map<String, String>>> installedApps() async {
    final res = await _ch.invokeListMethod<Map>('getInstalledApps') ?? [];
    return res.map((m) => {'name': '${m['name']}', 'package': '${m['package']}'}).toList();
  }

  /// Minutes in foreground per package for today.
  static Future<List<Map<String, dynamic>>> usageToday() async {
    final res = await _ch.invokeListMethod<Map>('getUsageToday') ?? [];
    return res.map((m) => {'package': '${m['package']}', 'minutes': (m['minutes'] as num).toInt()}).toList();
  }

  static Future<bool> hasUsageAccess() async => await _ch.invokeMethod<bool>('hasUsageAccess') ?? false;
  static Future<void> openUsageSettings() => _ch.invokeMethod('openUsageSettings');

  /// Permanent "supervised" notification (cannot be hidden by this app).
  static Future<void> showSupervisionNotice(bool show) => _ch.invokeMethod('showNotice', {'show': show});
}
