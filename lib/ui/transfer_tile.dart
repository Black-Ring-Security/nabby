import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/sftp_transfer.dart';
import 'sftp_browser.dart';

class TransferTile extends StatelessWidget {
  const TransferTile({
    super.key,
    required this.transfer,
    required this.onDismiss,
  });

  final Transfer transfer;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = transfer;
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) {
        final speed = t.bytesPerSecond;
        final status = switch (t) {
          Transfer(error: final String error) => error,
          Transfer(cancelled: true) =>
            t.finished ? l10n.transferCancelled : l10n.cancellingTransfer,
          Transfer(finished: true) => l10n.transferComplete,
          Transfer(finalizing: true) => l10n.finishingTransfer,
          _ => [
            [
              formatSize(t.done),
              if (t.total != null) formatSize(t.total),
            ].join(' / '),
            if (speed != null) l10n.transferSpeed(formatSize(speed)),
          ].join('  ·  '),
        };
        final icon = switch (t) {
          Transfer(error: final String _) => Icons.error_outline,
          Transfer(cancelled: true) => Icons.cancel_outlined,
          Transfer(finished: true) => Icons.check_circle_outline,
          _ => t.upload ? Icons.upload_rounded : Icons.download_rounded,
        };
        return Material(
          color: cs.surface,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 4, 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: t.error != null ? cs.error : cs.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        status,
                        textDirection: t.canCancel ? TextDirection.ltr : null,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: t.error == null
                              ? cs.onSurfaceVariant
                              : cs.error,
                        ),
                      ),
                      if (!t.finished) ...[
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: t.canCancel ? t.progress : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ],
                  ),
                ),
                if (t.finished)
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: l10n.dismiss,
                    onPressed: onDismiss,
                  )
                else if (t.canCancel)
                  IconButton(
                    icon: const Icon(Icons.cancel_outlined),
                    tooltip: l10n.cancelTransfer(t.name),
                    onPressed: t.cancel,
                  )
                else
                  const SizedBox(width: 48),
              ],
            ),
          ),
        );
      },
    );
  }
}
