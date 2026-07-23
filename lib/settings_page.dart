// =====================================================================
// SETTINGS_PAGE.DART
// Standalone Settings screen (separate from the per-strategy tuning
// dialogs) where the user enters their OWN Gemini API key (BYOK).
// Accessed via a ⚙️ icon in the home page header.
// =====================================================================

import 'package:flutter/material.dart';
import 'app_settings.dart';

class SettingsPage extends StatefulWidget {
  final AppSettingsStore store;

  const SettingsPage({super.key, required this.store});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late TextEditingController _apiKeyController;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController(text: widget.store.geminiApiKey);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.store.saveGeminiApiKey(_apiKeyController.text);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Setting disimpan.')),
      );
    }
  }

  Future<void> _clear() async {
    _apiKeyController.clear();
    await widget.store.saveGeminiApiKey('');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('API Key dihapus.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1410),
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: const Color(0xFF0E1410),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Gemini API Key (Opsional)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Isi dengan API Key Gemini milik Anda sendiri untuk '
              'mengaktifkan analisa AI tambahan (berita & sentimen) saat '
              'mencari 1 saham. Jika dikosongkan, aplikasi tetap berjalan '
              'normal hanya dengan analisa matematis lokal — tidak ada '
              'biaya dan tidak ada panggilan ke Gemini sama sekali.',
              style: TextStyle(
                  fontSize: 13, color: Colors.white.withOpacity(0.65)),
            ),
            const SizedBox(height: 8),
            Text(
              'Dapatkan API Key gratis di Google AI Studio '
              '(aistudio.google.com/apikey).',
              style: TextStyle(
                  fontSize: 12, color: Colors.white.withOpacity(0.45)),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _apiKeyController,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Gemini API Key',
                hintText: 'AIza...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _save,
                    child: const Text('Simpan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _clear,
                    child: const Text('Hapus Key'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.store.hasGeminiKey
                        ? Icons.check_circle
                        : Icons.info_outline,
                    size: 18,
                    color: widget.store.hasGeminiKey
                        ? Colors.greenAccent
                        : Colors.white60,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.store.hasGeminiKey
                          ? 'Analisa AI aktif untuk pencarian saham.'
                          : 'Analisa AI tidak aktif (mode matematis saja).',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
