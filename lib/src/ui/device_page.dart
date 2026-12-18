import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../push/push_controller.dart';
import 'widgets.dart';

/// Shows this device's push tokens and the notifications it received.
class DevicePage extends ConsumerWidget {
  const DevicePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final push = ref.watch(pushControllerProvider);
    final controller = ref.read(pushControllerProvider.notifier);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: controller.refreshTokens,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatusRow(state: push),
          if (push.error != null) InfoBanner(message: push.error!),
          const SizedBox(height: 8),
          TokenCard(
            label: 'FCM token',
            subtitle: 'gorush platform 2 — Android & iOS via Firebase',
            token: push.fcmToken,
          ),
          if (push.isIOS)
            TokenCard(
              label: 'APNs token',
              subtitle: 'gorush platform 1 — iOS direct to Apple',
              token: push.apnsToken,
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Received (${push.messages.length})',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (push.messages.isNotEmpty)
                TextButton(
                  onPressed: controller.clearMessages,
                  child: const Text('Clear'),
                ),
            ],
          ),
          if (push.messages.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No notifications yet. Go to Send to push one to this device.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          for (final m in push.messages) _MessageTile(message: m),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.state});

  final PushState state;

  @override
  Widget build(BuildContext context) {
    final (fbLabel, fbOk) = switch (state.firebase) {
      FirebaseStatus.initializing => ('Firebase: starting…', null),
      FirebaseStatus.ready => ('Firebase: ready', true),
      FirebaseStatus.unavailable => ('Firebase: not configured', false),
    };
    final (permLabel, permOk) = switch (state.permission) {
      null => ('Permission: unknown', null),
      AuthorizationStatus.authorized => ('Permission: granted', true),
      AuthorizationStatus.provisional => ('Permission: provisional', true),
      AuthorizationStatus.denied ||
      AuthorizationStatus.deniedPermanently => ('Permission: denied', false),
      AuthorizationStatus.notDetermined => ('Permission: not asked', null),
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _chip(context, fbLabel, fbOk),
        _chip(context, permLabel, permOk),
      ],
    );
  }

  Widget _chip(BuildContext context, String label, bool? ok) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (ok) {
      true => Icon(Icons.check_circle, color: scheme.primary),
      false => Icon(Icons.cancel, color: scheme.error),
      null => const Icon(Icons.hourglass_empty),
    };
    return Chip(avatar: icon, label: Text(label));
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message});

  final ReceivedMessage message;

  @override
  Widget build(BuildContext context) {
    final t = message.receivedAt.toLocal();
    final time =
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}';
    final lines = [
      if (message.body != null) message.body!,
      if (message.data.isNotEmpty) 'data: ${message.data}',
      '$time · ${message.source}',
    ];
    return Card(
      child: ListTile(
        leading: const Icon(Icons.notifications_active_outlined),
        title: Text(message.title ?? '(no title)'),
        subtitle: Text(lines.join('\n')),
        isThreeLine: lines.length > 1,
      ),
    );
  }
}
