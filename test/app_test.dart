import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gorush/src/app.dart';
import 'package:gorush/src/push/push_controller.dart';
import 'package:gorush/src/settings/settings.dart';
import 'package:gorush/src/ui/server_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Skips Firebase entirely and exposes a fixed state.
class FakePushController extends PushController {
  FakePushController(this.initial);

  final PushState initial;

  @override
  PushState build() => initial;

  @override
  Future<void> refreshTokens() async {}
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  PushState push = const PushState(
    firebase: FirebaseStatus.ready,
    fcmToken: 'fcm-token-123',
  ),
  Map<String, Object> prefs = const {},
}) async {
  // A phone-sized, tall viewport so the whole send form fits on screen.
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        pushControllerProvider.overrideWith(() => FakePushController(push)),
        serverOverviewProvider.overrideWith(
          (ref) async => const ServerOverview(healthy: true, version: 'test'),
        ),
      ],
      child: const GorushApp(),
    ),
  );
  await tester.pump();
  return ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
}

void main() {
  testWidgets('device page shows FCM token and empty inbox', (tester) async {
    await _pump(tester);

    expect(find.text('FCM token'), findsOneWidget);
    expect(find.text('fcm-token-123'), findsOneWidget);
    expect(find.text('Firebase: ready'), findsOneWidget);
    expect(find.textContaining('No notifications yet'), findsOneWidget);
  });

  testWidgets('shows a hint when Firebase is not configured', (tester) async {
    await _pump(
      tester,
      push: const PushState(
        firebase: FirebaseStatus.unavailable,
        error: 'Firebase is not configured.',
      ),
    );
    expect(find.text('Firebase: not configured'), findsOneWidget);
    expect(find.text('Firebase is not configured.'), findsOneWidget);
  });

  testWidgets('send page pre-fills this device token', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    final tokens = tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, 'Device tokens'),
        matching: find.byType(TextField),
      ),
    );
    expect(tokens.controller!.text, 'fcm-token-123');
    expect(
      find.text('Server: ${ServerSettings.defaultBaseUrl}'),
      findsOneWidget,
    );
  });

  testWidgets('send validates that a token is present', (tester) async {
    await _pump(tester, push: const PushState(firebase: FirebaseStatus.ready));

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send push'));
    await tester.pumpAndSettle();

    expect(find.text('At least one token is required'), findsOneWidget);
  });

  testWidgets('settings are loaded from and saved to preferences', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      prefs: {'gorush.baseUrl': 'http://10.0.2.2:8088'},
    );
    expect(container.read(settingsProvider).baseUrl, 'http://10.0.2.2:8088');

    await container
        .read(settingsProvider.notifier)
        .save(
          container
              .read(settingsProvider)
              .copyWith(baseUrl: 'https://push.example.com', bearerToken: 'x'),
        );

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('gorush.baseUrl'), 'https://push.example.com');
    expect(sp.getString('gorush.bearerToken'), 'x');
    expect(
      container.read(gorushClientProvider).baseUri.host,
      'push.example.com',
    );
  });
}
