// =====================================================================
// REPORT_DIALOG.DART
// Popup dialog showing the screening result text (read from the local
// cache .txt file) with a "Salin ke Clipboard" button. This replaces
// the old "results sent to Telegram" flow entirely.
// =====================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> showReportDialog(
  BuildContext context, {
  required String title,
  required String content,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF161D18),
      title: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: SelectableText(
            content,
            style: const TextStyle(fontSize: 13.5, height: 1.4),
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Tutup'),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: content));
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('Disalin ke clipboard.')),
              );
            }
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Salin ke Clipboard'),
        ),
      ],
    ),
  );
}
