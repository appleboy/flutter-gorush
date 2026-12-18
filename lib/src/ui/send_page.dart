import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../gorush/models.dart';
import '../push/push_controller.dart';
import '../settings/settings.dart';
import 'widgets.dart';

/// Builds a notification and sends it through gorush `POST /api/push`.
class SendPage extends ConsumerStatefulWidget {
  const SendPage({super.key});

  @override
  ConsumerState<SendPage> createState() => _SendPageState();
}

class _SendPageState extends ConsumerState<SendPage> {
  final _formKey = GlobalKey<FormState>();
  final _tokens = TextEditingController();
  final _title = TextEditingController(text: 'Hello from gorush');
  final _message = TextEditingController(
    text: 'This push was sent by gorush 🚀',
  );
  final _data = TextEditingController();

  PushPlatform _platform = PushPlatform.fcm;
  bool _sending = false;
  PushResponse? _response;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fillDeviceToken(ref.read(pushControllerProvider));
  }

  @override
  void dispose() {
    for (final c in [_tokens, _title, _message, _data]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _deviceToken(PushState s) =>
      _platform == PushPlatform.apns ? s.apnsToken : s.fcmToken;

  void _fillDeviceToken(PushState s, {bool force = false}) {
    final token = _deviceToken(s);
    if (token != null && (force || _tokens.text.trim().isEmpty)) {
      _tokens.text = token;
    }
  }

  List<String> get _tokenList =>
      _tokens.text.split(RegExp(r'[\s,]+')).where((t) => t.isNotEmpty).toList();

  Map<String, String> get _dataMap => {
    for (final line in _data.text.split('\n'))
      if (line.contains('='))
        line.substring(0, line.indexOf('=')).trim(): line
            .substring(line.indexOf('=') + 1)
            .trim(),
  };

  PushRequest _buildRequest() {
    final settings = ref.read(settingsProvider);
    return PushRequest([
      PushNotification(
        platform: _platform,
        tokens: _tokenList,
        title: _title.text,
        message: _message.text,
        sound: 'default',
        topic: settings.apnsTopic,
        production: settings.apnsProduction,
        data: _dataMap,
      ),
    ]);
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _response = null;
      _error = null;
    });
    try {
      final res = await ref.read(gorushClientProvider).push(_buildRequest());
      if (mounted) setState(() => _response = res);
    } on GorushException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.isUnauthorized
              ? '$e\nCheck the bearer token in Settings.'
              : e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final push = ref.watch(pushControllerProvider);
    final settings = ref.watch(settingsProvider);
    ref.listen(pushControllerProvider, (_, next) => _fillDeviceToken(next));

    final isApns = _platform == PushPlatform.apns;
    final deviceToken = _deviceToken(push);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Server: ${settings.baseUrl}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          SegmentedButton<PushPlatform>(
            segments: const [
              ButtonSegment(
                value: PushPlatform.fcm,
                label: Text('FCM (platform 2)'),
                icon: Icon(Icons.local_fire_department_outlined),
              ),
              ButtonSegment(
                value: PushPlatform.apns,
                label: Text('APNs (platform 1)'),
                icon: Icon(Icons.apple),
              ),
            ],
            selected: {_platform},
            onSelectionChanged: (s) => setState(() {
              _platform = s.first;
              _fillDeviceToken(push, force: true);
            }),
          ),
          if (isApns)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InfoBanner(
                isError: false,
                message:
                    'APNs topic: ${settings.apnsTopic} · '
                    '${settings.apnsProduction ? 'production' : 'sandbox (development)'} gateway. '
                    'Change in Settings. Debug builds need sandbox.',
              ),
            ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _tokens,
            minLines: 2,
            maxLines: 5,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: InputDecoration(
              labelText: 'Device tokens',
              helperText: 'One per line. Defaults to this device.',
              suffixIcon: IconButton(
                tooltip: 'Use this device',
                icon: const Icon(Icons.smartphone),
                onPressed: deviceToken == null
                    ? null
                    : () => setState(() => _fillDeviceToken(push, force: true)),
              ),
            ),
            validator: (_) =>
                _tokenList.isEmpty ? 'At least one token is required' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _message,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Message'),
            validator: (v) => (v?.trim().isEmpty ?? true) && _title.text.isEmpty
                ? 'Title or message is required'
                : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _data,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Custom data (optional)',
              helperText: 'key=value, one per line',
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: const Text('Send push'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => copyToClipboard(
                  context,
                  ref.read(gorushClientProvider).toCurl(_buildRequest()),
                  'curl command',
                ),
                icon: const Icon(Icons.terminal),
                label: const Text('curl'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_error != null) InfoBanner(message: _error!),
          if (_response != null) _ResultCard(response: _response!),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.response});

  final PushResponse response;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  response.logs.isEmpty ? Icons.check_circle : Icons.warning,
                  color: response.logs.isEmpty
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
                const SizedBox(width: 8),
                Text(
                  'Accepted: ${response.counts} push(es)',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              response.logs.isEmpty
                  ? 'gorush queued the notification. Failures are only '
                        'reported here when gorush runs with core.sync: true.'
                  : '${response.logs.length} failure(s):',
              style: theme.textTheme.bodySmall,
            ),
            for (final log in response.logs)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.error_outline),
                title: Text('${log.platform}: ${log.error}'),
                subtitle: Text(
                  log.token,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
