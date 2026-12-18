import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../gorush/models.dart';
import '../settings/settings.dart';
import 'widgets.dart';

/// Health, version and push statistics of the gorush server.
class ServerOverview {
  const ServerOverview({
    required this.healthy,
    this.version,
    this.stats,
    this.statsError,
  });

  final bool healthy;
  final String? version;
  final AppStats? stats;

  /// `/api/stat/app` needs the `read` scope; keep showing health/version
  /// even when it is rejected.
  final GorushException? statsError;
}

final serverOverviewProvider = FutureProvider.autoDispose<ServerOverview>((
  ref,
) async {
  final client = ref.watch(gorushClientProvider);
  final healthy = await client.health();
  final version = await client.version();
  try {
    return ServerOverview(
      healthy: healthy,
      version: version,
      stats: await client.appStats(),
    );
  } on GorushException catch (e) {
    return ServerOverview(healthy: healthy, version: version, statsError: e);
  }
});

class ServerPage extends ConsumerWidget {
  const ServerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final overview = ref.watch(serverOverviewProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(serverOverviewProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.link),
              title: Text(settings.baseUrl),
              subtitle: Text(
                settings.bearerToken.isEmpty
                    ? 'No bearer token'
                    : 'Bearer token configured',
              ),
            ),
          ),
          switch (overview) {
            AsyncData(:final value) => _OverviewView(overview: value),
            AsyncError(:final error) => InfoBanner(
              message: '$error\n\nPull down to retry, or check Settings.',
            ),
            _ => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          },
        ],
      ),
    );
  }
}

class _OverviewView extends StatelessWidget {
  const _OverviewView({required this.overview});

  final ServerOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = overview.stats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: ListTile(
            leading: Icon(
              overview.healthy ? Icons.favorite : Icons.heart_broken,
              color: overview.healthy
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
            title: Text(overview.healthy ? 'Healthy' : 'Unhealthy'),
            subtitle: Text('gorush ${overview.version ?? '?'}'),
          ),
        ),
        if (overview.statsError != null)
          InfoBanner(
            message:
                'Stats unavailable: ${overview.statsError}'
                '${overview.statsError!.isUnauthorized ? '\nA bearer token with the "read" scope is required.' : ''}',
          ),
        if (stats != null) ...[
          const SizedBox(height: 8),
          Text('Queue', style: theme.textTheme.titleMedium),
          _StatGrid(
            items: {
              'Submitted': stats.submittedTasks,
              'Success': stats.successTasks,
              'Failure': stats.failureTasks,
              'Busy workers': stats.busyWorkers,
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Pushes (total ${stats.totalCount})',
            style: theme.textTheme.titleMedium,
          ),
          _PlatformRow(label: 'iOS', icon: Icons.apple, stats: stats.ios),
          _PlatformRow(
            label: 'Android',
            icon: Icons.android,
            stats: stats.android,
          ),
          _PlatformRow(
            label: 'Huawei',
            icon: Icons.phone_android,
            stats: stats.huawei,
          ),
        ],
      ],
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.items});

  final Map<String, int> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.2,
      children: [
        for (final e in items.entries)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('${e.value}', style: theme.textTheme.headlineSmall),
                  Text(e.key, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _PlatformRow extends StatelessWidget {
  const _PlatformRow({
    required this.label,
    required this.icon,
    required this.stats,
  });

  final String label;
  final IconData icon;
  final PlatformStats stats;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: Text('✓ ${stats.success}   ✗ ${stats.error}'),
      ),
    );
  }
}
