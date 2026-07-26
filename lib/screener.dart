// =====================================================================
// SCREENER.DART
// Orchestrates: read ticker CSV -> fetch OHLCV per ticker -> compute
// indicators -> run a strategy (using current tunable params) -> write
// results to a local cache .txt file (NO Telegram, NO developer
// server). The caller (UI) reads the returned file content and shows
// it in a popup with a "Copy to Clipboard" button.
//
// Gemini AI analysis (BYOK) is only attempted for single-stock search,
// and only if the user has supplied their own API key.
// =====================================================================

import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import 'gemini_analyst.dart';
import 'indicators.dart';
import 'local_report.dart';
import 'strategies.dart';
import 'strategy_params.dart';
import 'yahoo_finance.dart';

typedef ProgressCallback = void Function(String message);

/// Result of a screening run: the text content (to show in a popup)
/// and the File it was written to (in case the caller wants the path).
class ScreenResult {
  final String text;
  final File file;
  final int hitCount;

  const ScreenResult(
      {required this.text, required this.file, required this.hitCount});
}

class Screener {
  final YahooFinanceClient _yahoo;
  final GeminiAnalyst _gemini;
  final LocalReportWriter _reportWriter;
  final StrategyParamsStore params;

  Screener({
    YahooFinanceClient? yahoo,
    GeminiAnalyst? gemini,
    LocalReportWriter? reportWriter,
    required this.params,
  })  : _yahoo = yahoo ?? YahooFinanceClient(),
        _gemini = gemini ?? GeminiAnalyst(),
        _reportWriter = reportWriter ?? LocalReportWriter();

  Future<List<String>> loadTickerCodes() async {
    final raw = await rootBundle.loadString('assets/idx_stocks.csv');
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];

    final header = lines.first.split(',');
    final codeIdx = header.indexOf('Code');
    if (codeIdx == -1) return [];

    final codes = <String>[];
    for (var i = 1; i < lines.length; i++) {
      final cols = lines[i].split(',');
      if (codeIdx >= cols.length) continue;
      final code = cols[codeIdx].trim();
      if (code.isNotEmpty) codes.add(code);
    }
    return codes;
  }

  /// Runs one strategy across every ticker in the bundled CSV. Hits are
  /// written to a local .txt file in the cache dir (no network push to
  /// any third-party server). Returns the text + file for the UI to
  /// display in a popup.
  Future<ScreenResult> runFullScreen(
    StrategyKind kind, {
    required String geminiApiKey,
    ProgressCallback? onProgress,
    Duration delayBetweenRequests = const Duration(milliseconds: 250),
  }) async {
    final codes = await loadTickerCodes();
    final hits = <String>[];
    var processed = 0;
    final useAi = geminiApiKey.trim().isNotEmpty;

    for (final code in codes) {
      processed++;
      if (processed % 25 == 0) {
        onProgress?.call('Memproses $processed/${codes.length}...');
      }

      final ticker = _yahoo.tickerToJk(code);
      if (ticker.isEmpty) continue;

      final candles = await _yahoo.fetchDaily(ticker, range: '6mo');
      if (candles.length < 40) {
        await Future.delayed(delayBetweenRequests);
        continue;
      }

      final techPair = getTechBase(candles);
      final last = techPair.$1;
      final prev = techPair.$2;
      if (last == null || prev == null) {
        await Future.delayed(delayBetweenRequests);
        continue;
      }

      final result = runStrategy(kind, last, prev, params);
      if (result.isHit) {
        var entry =
            '$code (${result.label})\n  - ${result.reason}\n  Price: ${_fmtPrice(last.close)} | RSI: ${last.rsi.toStringAsFixed(1)}';

        // Screening tetap murni matematis di atas; AI HANYA dipanggil
        // untuk saham yang sudah lolos kriteria, untuk menentukan level
        // support/resistance/buy/CL/TP secara singkat.
        if (useAi) {
          onProgress?.call('Meminta rekomendasi AI untuk $code...');
          final rec = await _gemini.recommend(
            apiKey: geminiApiKey,
            code: code,
            price: last.close,
            rsi: last.rsi,
            sma20: last.sma20,
            sma50: last.sma50,
            atr: last.atr,
            high20: last.high20,
            hitReasons: [result.reason],
          );
          if (rec != null) {
            entry += '\n${_formatRecommendation(rec)}';
          }
        }

        hits.add(entry);
      }

      await Future.delayed(delayBetweenRequests);
    }

    onProgress?.call('Menyusun laporan...');

    final header =
        'HASIL SCREENING: ${kind.displayName}\nWaktu: ${DateTime.now()}\nTotal saham dicek: ${codes.length}\nTotal cocok kriteria: ${hits.length}\n${'=' * 36}\n\n';
    final body = hits.isEmpty
        ? 'Tidak ada saham yang memenuhi kriteria ${kind.displayName} saat ini.'
        : hits.join('\n\n');
    final fullText = header + body;

    final file = await _reportWriter.writeReport(fullText,
        prefix: kind.commandName);

    return ScreenResult(text: fullText, file: file, hitCount: hits.length);
  }

  /// "AI Stockpick": scans the WHOLE ticker universe using pure math
  /// (same fetch loop as runFullScreen) and computes a lightweight
  /// momentum/trend/volume score LOCALLY for every ticker - no AI
  /// involved at this stage. Only the top [shortlistSize] candidates
  /// by that score are kept, then sent to Gemini in a SINGLE batched
  /// request asking it to pick the best [pickCount] BUY picks with
  /// support/resistance/buy/CL/TP1/TP2. This means the whole feature
  /// costs exactly ONE Gemini API call, no matter how many tickers are
  /// in the CSV - deliberately cheap on the user's AI credit/quota.
  Future<ScreenResult> runAiStockPick({
    required String geminiApiKey,
    ProgressCallback? onProgress,
    Duration delayBetweenRequests = const Duration(milliseconds: 250),
    int shortlistSize = 40,
    int pickCount = 10,
  }) async {
    final codes = await loadTickerCodes();
    final scored = <_ScoredCandidate>[];
    var processed = 0;

    for (final code in codes) {
      processed++;
      if (processed % 25 == 0) {
        onProgress?.call('Menganalisa $processed/${codes.length}...');
      }

      final ticker = _yahoo.tickerToJk(code);
      if (ticker.isEmpty) continue;

      final candles = await _yahoo.fetchDaily(ticker, range: '6mo');
      if (candles.length < 40) {
        await Future.delayed(delayBetweenRequests);
        continue;
      }

      final techPair = getTechBase(candles);
      final last = techPair.$1;
      if (last == null) {
        await Future.delayed(delayBetweenRequests);
        continue;
      }

      final score = _momentumScore(last);
      if (score.isFinite) {
        scored.add(_ScoredCandidate(code: code, tech: last, score: score));
      }

      await Future.delayed(delayBetweenRequests);
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final shortlist = scored.take(shortlistSize).toList();

    if (shortlist.isEmpty) {
      const text =
          'Tidak ada kandidat saham yang lolos pre-filter teknikal saat ini. Coba lagi nanti.';
      final file =
          await _reportWriter.writeReport(text, prefix: 'ai_stockpick');
      return ScreenResult(text: text, file: file, hitCount: 0);
    }

    onProgress?.call(
        'Meminta AI memilih top $pickCount dari ${shortlist.length} kandidat...');

    final candidateLines = shortlist.map((c) {
      final t = c.tech;
      final volRatio =
          (!t.volMa20.isNaN && t.volMa20 > 0) ? (t.volume / t.volMa20) : 0.0;
      return '${c.code} | ${_fmtPrice(t.close)} | RSI ${t.rsi.toStringAsFixed(1)} | '
          'SMA20 ${_fmtPrice(t.sma20)} | SMA50 ${_fmtPrice(t.sma50)} | '
          'ATR ${t.atr.toStringAsFixed(1)} | High20 ${_fmtPrice(t.high20)} | '
          'Vol/VolMA20 ${volRatio.toStringAsFixed(2)}x';
    }).toList();

    // SATU-SATUNYA panggilan Gemini di seluruh fitur ini - hemat kredit.
    final picks = await _gemini.pickTopStocks(
      apiKey: geminiApiKey,
      candidateLines: candidateLines,
      topN: pickCount,
    );

    onProgress?.call('Menyusun laporan...');

    final header = 'AI STOCKPICK - Top ${picks?.length ?? 0} Rekomendasi AI\n'
        'Waktu: ${DateTime.now()}\n'
        'Total saham dicek: ${codes.length} | Kandidat lolos pre-filter matematis: ${shortlist.length}\n'
        '${'=' * 36}\n\n';

    String body;
    if (picks == null || picks.isEmpty) {
      body = 'AI tidak berhasil memberikan rekomendasi saat ini. Coba lagi '
          'beberapa saat lagi, atau cek API Key Gemini di Settings.';
    } else {
      body = picks
          .asMap()
          .entries
          .map((e) => '${e.key + 1}. ${_formatStockPick(e.value)}')
          .join('\n\n');
    }

    final disclaimer = '\n\n${'-' * 36}\n*Ini adalah analisa otomatis dari '
        'AI sebagai alat bantu, bukan rekomendasi mutlak. Harap analisa '
        'mandiri kembali sebelum mengambil keputusan transaksi.';

    final fullText = header + body + disclaimer;

    final file =
        await _reportWriter.writeReport(fullText, prefix: 'ai_stockpick');

    return ScreenResult(
        text: fullText, file: file, hitCount: picks?.length ?? 0);
  }

  /// Runs all 5 strategies against a single ticker, writes the combined
  /// report to a local .txt file, and — if [geminiApiKey] is non-empty —
  /// also asks Gemini (with the user's own key) for a news/sentiment
  /// informed recommendation, appended to the same text.
  Future<ScreenResult?> runManualCheck(
    String code, {
    required String geminiApiKey,
    ProgressCallback? onProgress,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    final ticker = _yahoo.tickerToJk(cleanCode);
    if (ticker.isEmpty) return null;

    onProgress?.call('Mengambil data $ticker...');
    final candles = await _yahoo.fetchDaily(ticker, range: '6mo');
    if (candles.isEmpty) {
      final text = 'Data tidak ditemukan untuk $ticker.';
      final file = await _reportWriter.writeReport(text, prefix: 'search');
      return ScreenResult(text: text, file: file, hitCount: 0);
    }

    final techPair = getTechBase(candles);
    final last = techPair.$1;
    final prev = techPair.$2;
    if (last == null || prev == null) {
      final text =
          'Data historis $ticker tidak cukup untuk dianalisis (butuh minimal 50 hari data).';
      final file = await _reportWriter.writeReport(text, prefix: 'search');
      return ScreenResult(text: text, file: file, hitCount: 0);
    }

    final results = [
      analyzeBsjp(last, prev, params.bsjp),
      analyzeBandarBreakout(last, prev, params.bandarBreakout),
      analyzeBandarSpike(last, prev, params.bandarSpike),
      analyzeBandarAkumulasi(last, prev, params.bandarAkumulasi),
      analyzeGorengan(last, prev, params.gorengan),
      analyzeBigMoney(last, prev, params.bigMoney),
      analyzeSesi2(last, prev, params.sesi2),
    ];

    String line(int i, String title) {
      final r = results[i];
      final suffix = r.isHit ? ' (${r.reason})' : '';
      return '$title: ${r.label}$suffix';
    }

    final lines = [
      line(0, 'BSJP'),
      line(1, 'Bandar Breakout'),
      line(2, 'Bandar Spike'),
      line(3, 'Bandar Akumulasi'),
      line(4, 'Gorengan'),
      line(5, 'Big Money'),
      line(6, 'Sesi 2'),
    ];

    var report = '''
ANALISIS STRATEGI: $cleanCode
Harga: ${_fmtPrice(last.close)} | RSI: ${last.rsi.toStringAsFixed(1)}
${'-' * 36}
1. ${lines[0]}
2. ${lines[1]}
3. ${lines[2]}
4. ${lines[3]}
5. ${lines[4]}
6. ${lines[5]}
7. ${lines[6]}
${'-' * 36}
Kriteria dipenuhi jika status bukan SKIP.''';

    // BYOK: hanya panggil Gemini kalau user mengisi API key sendiri.
    if (geminiApiKey.trim().isNotEmpty) {
      onProgress?.call('Meminta rekomendasi AI (support/resistance/TP)...');
      final hitReasons = [
        for (final r in results)
          if (r.isHit) r.reason
      ];
      final rec = await _gemini.recommend(
        apiKey: geminiApiKey,
        code: cleanCode,
        price: last.close,
        rsi: last.rsi,
        sma20: last.sma20,
        sma50: last.sma50,
        atr: last.atr,
        high20: last.high20,
        hitReasons: hitReasons.isEmpty ? ['Tidak ada strategi yang match'] : hitReasons,
      );
      if (rec != null) {
        report += '\n\n${_formatRecommendation(rec)}';
      }

      onProgress?.call('Meminta analisa AI (berita & sentimen)...');
      final aiResult = await _gemini.analyze(
        apiKey: geminiApiKey,
        code: cleanCode,
        price: last.close,
        rsi: last.rsi,
        strategyLines: lines,
      );

      if (aiResult != null) {
        final sourcesText = aiResult.sources.isNotEmpty
            ? '\n\nSumber: ${aiResult.sources.take(3).join(", ")}'
            : '';
        report +=
            '\n\n${'=' * 36}\nANALISA AI (Gemini + Google Search):\n${'-' * 36}\n${aiResult.text}$sourcesText';
      } else {
        report +=
            '\n\n${'=' * 36}\n(Analisa AI gagal/tidak tersedia - cek API Key di Settings, atau koneksi internet.)';
      }
    }

    onProgress?.call('Menyusun laporan...');
    final file = await _reportWriter.writeReport(report, prefix: 'search');
    return ScreenResult(text: report, file: file, hitCount: 1);
  }

  String _formatRecommendation(TradeRecommendation rec) {
    final buf = StringBuffer();
    buf.writeln('  🤖 Rekomendasi AI: ${rec.action}');
    if (rec.isBuy) {
      buf.writeln('     Support: ${_fmtPrice(rec.support)}  |  '
          'Resistance: ${_fmtPrice(rec.resistance)}');
      buf.writeln('     Buy: ${_fmtPrice(rec.buyPrice)}  |  '
          'CL: ${_fmtPrice(rec.cutLoss)}');
      buf.writeln('     TP1: ${_fmtPrice(rec.tp1)}  |  '
          'TP2: ${_fmtPrice(rec.tp2)}');
    }
    if (rec.note.isNotEmpty) {
      buf.writeln('     Catatan: ${rec.note}');
    }
    buf.write('     *Ini analisa otomatis dari AI sebagai alat bantu, '
        'bukan rekomendasi mutlak. Harap analisa mandiri kembali.');
    return buf.toString();
  }

  String _formatStockPick(StockPick p) {
    final buf = StringBuffer();
    final statusLabel = p.isBuy ? 'BUY' : 'WAIT & SEE';
    buf.writeln('${p.code}  [$statusLabel]');
    buf.writeln('   Support: ${_fmtPrice(p.support)}  |  '
        'Resistance: ${_fmtPrice(p.resistance)}');
    buf.writeln('   Buy: ${_fmtPrice(p.buyPrice)}  |  '
        'CL: ${_fmtPrice(p.cutLoss)}');
    buf.writeln('   TP1: ${_fmtPrice(p.tp1)}  |  '
        'TP2: ${_fmtPrice(p.tp2)}');
    if (p.note.isNotEmpty) {
      buf.write('   Catatan: ${p.note}');
    }
    return buf.toString();
  }

  /// Purely local/mathematical momentum-trend-volume score used to
  /// shortlist candidates for AI Stockpick BEFORE any AI call is made.
  /// Higher = more attractive short-term swing setup. Returns
  /// double.negativeInfinity for tickers with unusable/NaN data so
  /// they're filtered out (score.isFinite check by the caller).
  double _momentumScore(TechRow t) {
    if (t.rsi.isNaN || t.close.isNaN || t.sma20.isNaN || t.sma50.isNaN) {
      return double.negativeInfinity;
    }
    if (t.close <= 0 || t.volMa20.isNaN || t.volMa20 <= 0) {
      return double.negativeInfinity;
    }

    var score = 0.0;

    // Struktur uptrend: harga di atas MA20 & MA50, MA20 di atas MA50.
    if (t.close > t.sma20) score += 1;
    if (t.close > t.sma50) score += 1;
    if (t.sma20 > t.sma50) score += 1;

    // RSI di zona "sehat" (momentum naik, belum jenuh beli parah).
    if (t.rsi >= 45 && t.rsi <= 70) {
      score += 2;
    } else if (t.rsi > 70 && t.rsi <= 80) {
      score += 0.5;
    } else if (t.rsi < 30) {
      score -= 1;
    }

    // Konfirmasi volume: volume hari ini vs rata-rata 20 hari.
    final volRatio = t.volume / t.volMa20;
    if (!volRatio.isNaN) {
      if (volRatio >= 1.5) {
        score += 2;
      } else if (volRatio >= 1.0) {
        score += 1;
      }
    }

    // Kedekatan dengan breakout: harga dekat/menembus high 20 hari.
    if (!t.high20.isNaN && t.high20 > 0) {
      final distToHigh = (t.high20 - t.close) / t.high20;
      if (distToHigh <= 0) {
        score += 2;
      } else if (distToHigh <= 0.03) {
        score += 1;
      }
    }

    return score;
  }

  String _fmtPrice(double v) {
    final intVal = v.round();
    final s = intVal.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  void dispose() {
    _yahoo.close();
    _gemini.close();
  }
}

/// Internal helper: one ticker + its computed indicators + its local
/// momentum/trend/volume score, used to build the shortlist for AI
/// Stockpick before the (single) Gemini call is made.
class _ScoredCandidate {
  final String code;
  final TechRow tech;
  final double score;

  _ScoredCandidate({
    required this.code,
    required this.tech,
    required this.score,
  });
}
