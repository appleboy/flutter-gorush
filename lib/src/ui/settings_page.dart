import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../gorush/gorush_client.dart';
import '../gorush/models.dart';
import '../settings/settings.dart';
import 'widgets.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  late final ServerSettings _initial = ref.read(settingsProvider);
  late final _baseUrl = TextEditingController(text: _initial.baseUrl);
  late final _token = TextEditingController(text: _initial.bearerToken);
  late final _topic = TextEditingController(text: _initial.apnsTopic);
  late bool _production = _initial.apnsProduction;
  bool _obscure = true;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;

  @override
  void dispose() {
    for (final c in [_baseUrl, _token, _topic]) {
      c.dispose();
    }
    super.dispose();
  }

  ServerSettings get _current => ServerSettings(
    baseUrl: _baseUrl.text.trim(),
    bearerToken: _token.text.trim(),
    apnsTopic: _topic.text.trim(),
    apnsProduction: _production,
  );

  Future<void> _test() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final client = GorushClient(
      baseUrl: _current.baseUrl,
      bearerToken: _current.bearerToken,
    );
    try {
      final version = await client.version();
      // Also exercise the auth path, so a bad token shows up here.
      await client.appStats();
      _testOk = true;
      _testResult = 'Connected to gorush $version';
    } on GorushException catch (e) {
      _testOk = false;
      _testResult = e.toString();
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await ref.read(settingsProvider.notifier).save(_current);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Server settings'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _baseUrl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'gorush URL',
                hintText: 'http://192.168.1.10:8088',
                helperText:
                    'Android emulator: http://10.0.2.2:8088 · '
                    'iOS simulator: http://localhost:8088',
                helperMaxLines: 2,
              ),
              validator: (v) {
                final uri = Uri.tryParse(v?.trim() ?? '');
                return uri == null || (v?.trim().isEmpty ?? true)
                    ? 'Enter a valid URL'
                    : null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _token,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Bearer token (optional)',
                helperText:
                    'Needed when gorush auth is enabled. '
                    'Scopes: "push" to send, "read" for stats.',
                helperMaxLines: 2,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('APNs', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextFormField(
              controller: _topic,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Topic (bundle ID)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Production gateway'),
              subtitle: const Text(
                'Off = sandbox. Use production only for TestFlight / App Store builds.',
              ),
              value: _production,
              onChanged: (v) => setState(() => _production = v),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _testing ? null : _test,
              icon: _testing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_tethering),
              label: const Text('Test connection'),
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 8),
              InfoBanner(message: _testResult!, isError: !_testOk),
            ],
          ],
        ),
      ),
    );
  }
}
