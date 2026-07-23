// =====================================================================
// DONATION_DIALOG.DART
// Popup shown when the user tries to exit the app (back button on the
// home screen). Shows the QRIS image loaded from a remote GitHub URL
// (Image.network) plus a "Kritik & Saran" mailto: button. Has a "Tutup
// App" button to actually exit afterwards, and a plain "Batal" to stay.
// =====================================================================

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'donation_config.dart';

/// Shows the donation dialog. Returns true if the user chose to exit
/// the app, false if they cancelled (stay in app).
Future<bool> showDonationExitDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const _DonationExitDialog(),
  );
  return result ?? false;
}

class _DonationExitDialog extends StatelessWidget {
  const _DonationExitDialog();

  Future<void> _openFeedbackEmail(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: DonationConfig.feedbackEmail,
      query: 'subject=${Uri.encodeComponent("Kritik & Saran - Cuanstrat")}',
    );
    final launched = await launchUrl(uri);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Tidak ada aplikasi email yang terpasang.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasQris = DonationConfig.qrisImageUrl.isNotEmpty &&
        DonationConfig.qrisImageUrl != 'PASTE_RAW_GITHUB_QRIS_IMAGE_URL_HERE';

    return AlertDialog(
      backgroundColor: const Color(0xFF161D18),
      title: const Text(
        'Dukung Pengembangan',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Aplikasi ini gratis dan dikembangkan secara mandiri. '
                'Kalau bermanfaat, donasi via QRIS DANA di bawah ini sangat dihargai 🙏',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              if (hasQris)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    imageUrl: DonationConfig.qrisImageUrl,
                    fit: BoxFit.contain,
                    placeholder: (ctx, url) => const SizedBox(
                      height: 200,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    errorWidget: (ctx, url, error) => const SizedBox(
                      height: 80,
                      child: Center(
                        child: Text(
                          'Gagal memuat QRIS (cek koneksi internet)',
                          style: TextStyle(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'QRIS belum dikonfigurasi.',
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () => _openFeedbackEmail(context),
                icon: const Icon(Icons.email_outlined, size: 18),
                label: const Text('Kritik & Saran'),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.of(context).pop(true);
            exit(0);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent.withOpacity(0.85),
          ),
          child: const Text('Tutup App'),
        ),
      ],
    );
  }
}
