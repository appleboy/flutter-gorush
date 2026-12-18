/// Data models for the gorush HTTP API.
///
/// See https://github.com/appleboy/gorush/blob/master/docs/api.md
library;

/// gorush platform codes (`platform` field of a notification).
enum PushPlatform {
  /// Apple Push Notification service, sent directly with an APNs device token.
  apns(1, 'APNs'),

  /// Firebase Cloud Messaging, sent with an FCM registration token. Works for
  /// both Android and iOS devices.
  fcm(2, 'FCM');

  const PushPlatform(this.code, this.label);

  final int code;
  final String label;
}

/// A single notification inside a `/api/push` request.
class PushNotification {
  const PushNotification({
    required this.platform,
    required this.tokens,
    this.title,
    this.message,
    this.topic,
    this.production = false,
    this.sound,
    this.data = const {},
  });

  final PushPlatform platform;
  final List<String> tokens;
  final String? title;
  final String? message;

  /// APNs topic (normally the app bundle ID). Only used for [PushPlatform.apns].
  final String? topic;

  /// Send through the APNs production gateway instead of the sandbox.
  /// Only used for [PushPlatform.apns].
  final bool production;

  final String? sound;
  final Map<String, String> data;

  Map<String, dynamic> toJson() {
    final isApns = platform == PushPlatform.apns;
    return {
      'platform': platform.code,
      'tokens': tokens,
      if (_hasText(title)) 'title': title,
      if (_hasText(message)) 'message': message,
      if (_hasText(sound)) 'sound': sound,
      if (data.isNotEmpty) 'data': data,
      if (isApns && _hasText(topic)) 'topic': topic,
      if (isApns && production) 'production': true,
      if (isApns && !production) 'development': true,
    };
  }

  static bool _hasText(String? s) => s != null && s.trim().isNotEmpty;
}

/// Body of `POST /api/push`.
class PushRequest {
  const PushRequest(this.notifications);

  final List<PushNotification> notifications;

  Map<String, dynamic> toJson() => {
    'notifications': [for (final n in notifications) n.toJson()],
  };
}

/// A failed push reported in the `logs` field (sync mode only).
class PushLog {
  const PushLog({
    required this.type,
    required this.platform,
    required this.token,
    required this.message,
    required this.error,
  });

  factory PushLog.fromJson(Map<String, dynamic> json) => PushLog(
    type: json['type'] as String? ?? '',
    platform: json['platform'] as String? ?? '',
    token: json['token'] as String? ?? '',
    message: json['message'] as String? ?? '',
    error: json['error'] as String? ?? '',
  );

  final String type;
  final String platform;
  final String token;
  final String message;
  final String error;
}

/// Response of `POST /api/push`.
class PushResponse {
  const PushResponse({
    required this.success,
    required this.counts,
    required this.logs,
  });

  factory PushResponse.fromJson(Map<String, dynamic> json) => PushResponse(
    success: json['success'] as String? ?? '',
    counts: (json['counts'] as num?)?.toInt() ?? 0,
    logs: [
      for (final l in (json['logs'] as List<dynamic>? ?? const []))
        PushLog.fromJson(l as Map<String, dynamic>),
    ],
  );

  final String success;

  /// Number of pushes gorush accepted.
  final int counts;

  /// Failures. Always empty unless gorush runs with `core.sync: true`.
  final List<PushLog> logs;
}

/// Push success/error counters for one platform.
class PlatformStats {
  const PlatformStats({required this.success, required this.error});

  factory PlatformStats.fromJson(Map<String, dynamic>? json) => PlatformStats(
    success: (json?['push_success'] as num?)?.toInt() ?? 0,
    error: (json?['push_error'] as num?)?.toInt() ?? 0,
  );

  final int success;
  final int error;
}

/// Response of `GET /api/stat/app`.
class AppStats {
  const AppStats({
    required this.version,
    required this.busyWorkers,
    required this.successTasks,
    required this.failureTasks,
    required this.submittedTasks,
    required this.totalCount,
    required this.ios,
    required this.android,
    required this.huawei,
  });

  factory AppStats.fromJson(Map<String, dynamic> json) => AppStats(
    version: json['version'] as String? ?? '',
    busyWorkers: (json['busy_workers'] as num?)?.toInt() ?? 0,
    successTasks: (json['success_tasks'] as num?)?.toInt() ?? 0,
    failureTasks: (json['failure_tasks'] as num?)?.toInt() ?? 0,
    submittedTasks: (json['submitted_tasks'] as num?)?.toInt() ?? 0,
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    ios: PlatformStats.fromJson(json['ios'] as Map<String, dynamic>?),
    android: PlatformStats.fromJson(json['android'] as Map<String, dynamic>?),
    huawei: PlatformStats.fromJson(json['huawei'] as Map<String, dynamic>?),
  );

  final String version;
  final int busyWorkers;
  final int successTasks;
  final int failureTasks;
  final int submittedTasks;
  final int totalCount;
  final PlatformStats ios;
  final PlatformStats android;
  final PlatformStats huawei;
}

/// Error returned by gorush (`{"code": 400, "message": "..."}`) or a
/// transport failure.
class GorushException implements Exception {
  const GorushException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() =>
      statusCode == null ? message : 'HTTP $statusCode: $message';
}
