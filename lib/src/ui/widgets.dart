import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Card showing a long token with a copy button.
class TokenCard extends StatelessWidget {
  const TokenCard({
    super.key,
    required this.label,
    required this.subtitle,
    required this.token,
    this.placeholder = 'Not available',
  });

  final String label;
  final String subtitle;
  final String? token;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.titleMedium),
                      Text(subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy $label',
                  icon: const Icon(Icons.copy),
                  onPressed: token == null
                      ? null
                      : () => copyToClipboard(context, token!, label),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              token ?? placeholder,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: token == null ? theme.colorScheme.outline : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> copyToClipboard(
  BuildContext context,
  String text,
  String label,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$label copied')));
}

/// Coloured banner for errors and hints.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.message, this.isError = true});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = isError ? scheme.errorContainer : scheme.secondaryContainer;
    final fg = isError ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    return Card(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(isError ? Icons.error_outline : Icons.info_outline, color: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(message, style: TextStyle(color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}
