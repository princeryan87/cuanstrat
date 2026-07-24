// =====================================================================
// MAIN.DART
// "Cuanstrat" - generic-branded stock screening tool.
// - 5 strategy buttons (each with a ⚙️ tuning icon)
// - 1 search box (math + optional BYOK Gemini AI analysis)
// - Results shown via local popup (no Telegram/server dependency)
// - Settings page (header icon) for BYOK Gemini API key
// - Donation (QRIS) popup shown on app-exit attempt
// - Update checker on startup (compares against remote version.json)
// =====================================================================

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'app_settings.dart';
import 'donation_dialog.dart';
import 'report_dialog.dart';
import 'screener.dart';
import 'settings_dialog.dart';
import 'settings_page.dart';
import 'strategies.dart';
import 'strategy_params.dart';
import 'update_checker.dart';

void main() {
  runApp(const ScreenerApp());
}

class ScreenerApp extends StatelessWidget {
  const ScreenerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cuanstrat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B3D2E),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0E1410),
        fontFamily: 'Roboto',
      ),
      home: const ScreenerHomePage(),
    );
  }
}

class ScreenerHomePage extends StatefulWidget {
  const ScreenerHomePage({super.key});

  @override
  State<ScreenerHomePage> createState() => _ScreenerHomePageState();
}

class _StrategyButtonSpec {
  final StrategyKind kind;
  final String emoji;
  final Color color;
  const _StrategyButtonSpec(this.kind, this.emoji, this.color);
}

class _ScreenerHomePageState extends State<ScreenerHomePage> {
  final StrategyParamsStore _params = StrategyParamsStore();
  final AppSettingsStore _appSettings = AppSettingsStore();
  late Screener _screener;
  final TextEditingController _searchController = TextEditingController();

  bool _busy = false;
  bool _settingsLoaded = false;
  String _status = 'Memuat setting...';

  static const _buttons = [
    _StrategyButtonSpec(StrategyKind.bsjp, '🚀', Color(0xFF2E7D5B)),
    _StrategyButtonSpec(StrategyKind.bandarBreakout, '🔥', Color(0xFFB1502A)),
    _StrategyButtonSpec(StrategyKind.bandarSpike, '⚡', Color(0xFF8B5A2B)),
    _StrategyButtonSpec(StrategyKind.bandarAkumulasi, '💤', Color(0xFF6B4423)),
    _StrategyButtonSpec(StrategyKind.gorengan, '🌶️', Color(0xFFB23A48)),
    _StrategyButtonSpec(StrategyKind.bigMoney, '💰', Color(0xFFB68A1E)),
    _StrategyButtonSpec(StrategyKind.sesi2, '🟢', Color(0xFF2E8B7E)),
  ];

  @override
  void initState() {
    super.initState();
    _screener = Screener(params: _params);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await Future.wait([_params.load(), _appSettings.load()]);
    if (mounted) {
      setState(() {
        _settingsLoaded = true;
        _status = 'Siap. Pilih strategi atau cari kode saham.';
      });
    }
    _checkForUpdateSilently();
  }

  Future<void> _checkForUpdateSilently() async {
    final checker = UpdateChecker();
    final info = await checker.checkForUpdate();
    checker.close();
    if (info != null && mounted) {
      _showUpdateDialog(info);
    }
  }

  void _showUpdateDialog(UpdateInfo info) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161D18),
        title: const Text('Update Tersedia'),
        content: Text(
          'Versi baru (${info.latestVersion}) sudah tersedia. '
          'Update untuk mendapatkan perbaikan & fitur terbaru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Nanti'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await launchUrlString(info.releaseUrl);
            },
            child: const Text('Update Sekarang'),
          ),
        ],
      ),
    );
  }

  Future<void> _openSettingsPage() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SettingsPage(store: _appSettings)),
    );
    setState(() {}); // refresh in case the key changed
  }

  Future<void> _openStrategySettings(StrategyKind kind) async {
    final saved = await showStrategySettingsDialog(context, kind, _params);
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Setting ${kind.displayName} disimpan.')),
      );
    }
  }

  Future<void> _runFullScreen(StrategyKind kind, String label) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = 'Memulai screening $label...';
    });

    // Cegah layar auto-lock (yang bikin proses screening terasa
    // "pause") selama proses berjalan. Dimatikan lagi di finally.
    await WakelockPlus.enable();

    try {
      final result = await _screener.runFullScreen(
        kind,
        geminiApiKey: _appSettings.geminiApiKey,
        onProgress: (msg) {
          if (mounted) setState(() => _status = msg);
        },
      );
      if (mounted) {
        setState(() {
          _status = 'Selesai. ${result.hitCount} saham cocok kriteria $label.';
        });
        await showReportDialog(
          context,
          title: 'Hasil: $label',
          content: result.text,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Gagal: $e');
    } finally {
      await WakelockPlus.disable();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runAiStockPick() async {
    if (_busy) return;

    if (_appSettings.geminiApiKey.trim().isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF161D18),
          title: const Text('API Key Gemini Belum Diisi'),
          content: const Text(
            'AI Stockpick butuh API Key Gemini milik Anda sendiri (BYOK) '
            'untuk memilih 10 saham rekomendasi. Isi dulu di halaman '
            'Settings (ikon gear di pojok kanan atas).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _openSettingsPage();
              },
              child: const Text('Buka Settings'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() {
      _busy = true;
      _status = 'Memulai AI Stockpick...';
    });

    await WakelockPlus.enable();

    try {
      final result = await _screener.runAiStockPick(
        geminiApiKey: _appSettings.geminiApiKey,
        onProgress: (msg) {
          if (mounted) setState(() => _status = msg);
        },
      );
      if (mounted) {
        setState(() {
          _status = result.hitCount > 0
              ? 'Selesai. ${result.hitCount} saham pilihan AI.'
              : 'AI tidak memberikan rekomendasi saat ini.';
        });
        await showReportDialog(
          context,
          title: 'AI Stockpick',
          content: result.text,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Gagal: $e');
    } finally {
      await WakelockPlus.disable();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runSearch() async {
    final code = _searchController.text.trim();
    if (code.isEmpty || _busy) return;

    setState(() {
      _busy = true;
      _status = 'Mencari $code...';
    });

    await WakelockPlus.enable();

    try {
      final result = await _screener.runManualCheck(
        code,
        geminiApiKey: _appSettings.geminiApiKey,
        onProgress: (msg) {
          if (mounted) setState(() => _status = msg);
        },
      );
      if (mounted) {
        setState(() {
          _status = result != null
              ? 'Selesai mencari $code.'
              : 'Kode saham tidak valid.';
        });
        if (result != null) {
          await showReportDialog(
            context,
            title: 'Hasil: $code',
            content: result.text,
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Gagal: $e');
    } finally {
      await WakelockPlus.disable();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _screener.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await showDonationExitDialog(context);
        // showDonationExitDialog itself calls exit(0) if the user
        // confirms "Tutup App"; if they cancel, we simply stay.
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CUANSTRAT',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.3,
                              color: Colors.white.withOpacity(0.95),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Ini hanyalah tools bantu analisa, BUKAN ajakan '
                            'atau rekomendasi jual/beli saham. Segala '
                            'keputusan transaksi adalah risiko & tanggung '
                            'jawab pengguna sendiri.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.4,
                              color: Colors.amber.withOpacity(0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _openSettingsPage,
                      icon: const Icon(Icons.settings),
                      tooltip: 'Settings',
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                _AiStockPickButton(
                  busy: _busy || !_settingsLoaded,
                  onTap: _runAiStockPick,
                ),
                const SizedBox(height: 18),
                Divider(color: Colors.white.withOpacity(0.12)),
                const SizedBox(height: 18),

                for (final spec in _buttons) ...[
                  _StrategyButton(
                    spec: spec,
                    busy: _busy || !_settingsLoaded,
                    onTap: () =>
                        _runFullScreen(spec.kind, spec.kind.displayName),
                    onSettingsTap: () => _openStrategySettings(spec.kind),
                  ),
                  const SizedBox(height: 12),
                ],

                const SizedBox(height: 12),
                Divider(color: Colors.white.withOpacity(0.12)),
                const SizedBox(height: 16),

                Text(
                  'CEK SATU SAHAM',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: Colors.white.withOpacity(0.5),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          hintText: 'Misal: BBRI',
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.06),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                        ),
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, letterSpacing: 1.0),
                        onSubmitted: (_) => _runSearch(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _busy ? null : _runSearch,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2E7D5B),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        child: const Text('Cari',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Row(
                    children: [
                      if (_busy)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          _status,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.75),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Text(
                      'Created by: Muslimin Juni',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withOpacity(0.35),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AiStockPickButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onTap;

  const _AiStockPickButton({
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: ElevatedButton(
        onPressed: busy ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF6C3FC5),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF6C3FC5).withOpacity(0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: Row(
          children: [
            const Text('🎯', style: TextStyle(fontSize: 30)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'AI STOCKPICK',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '10 saham pilihan AI + support/resistance/CL/TP',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withOpacity(0.85),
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

class _StrategyButton extends StatelessWidget {
  final _StrategyButtonSpec spec;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onSettingsTap;

  const _StrategyButton({
    required this.spec,
    required this.busy,
    required this.onTap,
    required this.onSettingsTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton(
              onPressed: busy ? null : onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: spec.color,
                foregroundColor: Colors.white,
                disabledBackgroundColor: spec.color.withOpacity(0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              child: Row(
                children: [
                  Text(spec.emoji, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 12),
                  Text(
                    spec.kind.displayName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 48,
            height: 56,
            child: Material(
              color: Colors.white.withOpacity(0.07),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: busy ? null : onSettingsTap,
                child: Icon(
                  Icons.settings,
                  size: 20,
                  color: Colors.white.withOpacity(busy ? 0.3 : 0.85),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
