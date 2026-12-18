import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../gorush/gorush_client.dart';

/// Overridden in `main()` with the real instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

/// Connection settings for the gorush server.
class ServerSettings {
  const ServerSettings({
    this.baseUrl = defaultBaseUrl,
    this.bearerToken = '',
    this.apnsTopic = defaultApnsTopic,
    this.apnsProduction = false,
  });

  /// The Android emulator reaches the host machine through 10.0.2.2, the iOS
  /// simulator through localhost. Real devices need the host's LAN address.
  static const defaultBaseUrl = 'http://localhost:8088';

  /// The app bundle ID, used as the APNs topic.
  static const defaultApnsTopic = 'com.appleboy.gorush';

  final String baseUrl;

  /// Sent as `Authorization: Bearer <token>` when gorush auth is enabled.
  final String bearerToken;

  final String apnsTopic;

  /// Debug builds get sandbox APNs tokens, so default to development.
  final bool apnsProduction;

  ServerSettings copyWith({
    String? baseUrl,
    String? bearerToken,
    String? apnsTopic,
    bool? apnsProduction,
  }) => ServerSettings(
    baseUrl: baseUrl ?? this.baseUrl,
    bearerToken: bearerToken ?? this.bearerToken,
    apnsTopic: apnsTopic ?? this.apnsTopic,
    apnsProduction: apnsProduction ?? this.apnsProduction,
  );
}

class SettingsController extends Notifier<ServerSettings> {
  static const _kBaseUrl = 'gorush.baseUrl';
  static const _kBearerToken = 'gorush.bearerToken';
  static const _kApnsTopic = 'gorush.apnsTopic';
  static const _kApnsProduction = 'gorush.apnsProduction';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  ServerSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return ServerSettings(
      baseUrl: prefs.getString(_kBaseUrl) ?? ServerSettings.defaultBaseUrl,
      bearerToken: prefs.getString(_kBearerToken) ?? '',
      apnsTopic:
          prefs.getString(_kApnsTopic) ?? ServerSettings.defaultApnsTopic,
      apnsProduction: prefs.getBool(_kApnsProduction) ?? false,
    );
  }

  Future<void> save(ServerSettings settings) async {
    state = settings;
    await Future.wait([
      _prefs.setString(_kBaseUrl, settings.baseUrl.trim()),
      _prefs.setString(_kBearerToken, settings.bearerToken.trim()),
      _prefs.setString(_kApnsTopic, settings.apnsTopic.trim()),
      _prefs.setBool(_kApnsProduction, settings.apnsProduction),
    ]);
  }
}

final settingsProvider = NotifierProvider<SettingsController, ServerSettings>(
  SettingsController.new,
);

/// A [GorushClient] for the current settings; rebuilt when they change.
final gorushClientProvider = Provider<GorushClient>((ref) {
  final settings = ref.watch(settingsProvider);
  final client = GorushClient(
    baseUrl: settings.baseUrl,
    bearerToken: settings.bearerToken,
  );
  ref.onDispose(client.close);
  return client;
});
