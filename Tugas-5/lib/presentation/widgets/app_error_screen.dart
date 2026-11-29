import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Tampilan pemulihan yang dipakai saat startup atau render aplikasi gagal.
class AppErrorScreen extends StatelessWidget {
  const AppErrorScreen({
    required this.title,
    required this.message,
    required this.onRetry,
    this.details,
    this.inline = false,
    super.key,
  });

  final String title;
  final String message;
  final String? details;
  final VoidCallback onRetry;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Card(
        margin: const EdgeInsets.all(24),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 52,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              if (kDebugMode && details != null) ...[
                const SizedBox(height: 12),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Detail teknis'),
                  children: [
                    SelectableText(
                      details!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      ),
    );

    if (inline) {
      return Material(
        color: theme.scaffoldBackgroundColor,
        child: Center(child: SingleChildScrollView(child: content)),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(child: SingleChildScrollView(child: content)),
      ),
    );
  }
}
