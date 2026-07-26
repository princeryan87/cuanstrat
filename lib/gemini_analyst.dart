// =====================================================================
// GEMINI_ANALYST.DART
// Calls the Gemini API (generateContent) with the google_search
// grounding tool enabled, to provide a news/sentiment-aware
// recommendation layered on top of the deterministic math-based
// strategy results.
//
// BYOK (Bring Your Own Key): the API key is supplied by the USER via
// the in-app Settings page (see app_settings.dart), never hardcoded by
// the developer. If the user hasn't entered a key, analyze() simply
// isn't called at all by the caller (Screener checks hasGeminiKey
// first) - this file has no developer-owned key or billing exposure.
// =====================================================================

import 'dart:convert';
import 'package:http/http.dart' as http;

class GeminiAnalysisResult {
  final String text;
  final List<String> sources; // judul/uri sumber yang dipakai Gemini

  const GeminiAnalysisResult({required this.text, required this.sources});
}

/// Structured short trading-level recommendation (support, resistance,
/// entry, cut loss, take profit), decided by the AI on top of the
/// already-computed (math-based) technical data. No news/grounding
/// involved here on purpose - this is meant to be fast & terse.
class TradeRecommendation {
  final String action; // "BUY" | "WAIT" | "AVOID"
  final double support;
  final double resistance;
  final double buyPrice;
  final double cutLoss;
  final double tp1;
  final double tp2;
  final String note;

  const TradeRecommendation({
    required this.action,
    required this.support,
    required this.resistance,
    required this.buyPrice,
    required this.cutLoss,
    required this.tp1,
    required this.tp2,
    required this.note,
  });

  bool get isBuy => action.toUpperCase() == 'BUY';
}

/// One AI-picked stock in the "AI Stockpick" (top-N) feature. Unlike
/// [TradeRecommendation], this always represents a BUY-worthy pick
/// (the AI is only ever asked to select the best candidates), so there
/// is no separate `action` field here.
class StockPick {
  final String code;
  final String status; // "BUY" | "WAIT"
  final double support;
  final double resistance;
  final double buyPrice;
  final double cutLoss;
  final double tp1;
  final double tp2;
  final String note;

  const StockPick({
    required this.code,
    required this.status,
    required this.support,
    required this.resistance,
    required this.buyPrice,
    required this.cutLoss,
    required this.tp1,
    required this.tp2,
    required this.note,
  });

  bool get isBuy => status.toUpperCase() == 'BUY';
}

class GeminiAnalyst {
  final http.Client _client;

  // Gemini 2.5 Flash: cepat & murah, mendukung google_search grounding.
  static const String model = 'gemini-2.5-flash';

  GeminiAnalyst({http.Client? client}) : _client = client ?? http.Client();

  /// Sends the math-based screening summary to Gemini with Google Search
  /// grounding enabled, using the USER-SUPPLIED [apiKey]. Returns null on
  /// any failure (invalid key, network error, etc.) so callers can fall
  /// back gracefully to the math-only report.
  Future<GeminiAnalysisResult?> analyze({
    required String apiKey,
    required String code,
    required double price,
    required double rsi,
    required List<String> strategyLines,
  }) async {
    if (apiKey.trim().isEmpty) return null;

    final prompt = '''
Saya melakukan screening teknikal otomatis untuk saham IDX berikut.
Data teknikal (sudah dihitung secara matematis, JANGAN dihitung ulang):

Kode saham: $code
Harga terakhir: $price
RSI: ${rsi.toStringAsFixed(1)}

Hasil 5 strategi screening teknikal:
${strategyLines.map((l) => '- $l').join('\n')}

Tugas Anda:
1. Cari berita atau sentimen TERBARU (beberapa hari terakhir) terkait
   saham $code di pasar saham Indonesia (IDX), termasuk berita
   korporasi, sektor, atau kondisi makro yang relevan.
2. Pertimbangkan hasil teknikal di atas BERSAMA dengan berita/sentimen
   yang Anda temukan.
3. Berikan kesimpulan singkat (maksimal 4-5 kalimat) dalam Bahasa
   Indonesia: apakah ada dukungan/penolakan dari sisi berita terhadap
   sinyal teknikal di atas, dan rekomendasi singkat (BELI/TUNGGU/HINDARI
   beserta alasan singkat).
4. Beri penilaian apakah $code ini over valuasi, under valuasi, atau netral, dengan penjelasan singkat berdasarkan data historis market.
5. Selalu akhiri dengan kalimat: "Ini bukan nasihat keuangan, lakukan riset sendiri."

Jawab singkat, padat, tanpa basa-basi pembuka.
''';

    final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');

    try {
      final resp = await _client
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey.trim(),
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [{'text': prompt}]
                }
              ],
              'tools': [
                {'google_search': {}}
              ],
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final candidates = json['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) return null;

      final candidate = candidates[0] as Map<String, dynamic>;
      final content = candidate['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) return null;

      final text = parts
          .map((p) => (p as Map<String, dynamic>)['text'] as String? ?? '')
          .join('\n')
          .trim();
      if (text.isEmpty) return null;

      final sources = <String>[];
      final groundingMetadata =
          candidate['groundingMetadata'] as Map<String, dynamic>?;
      final chunks = groundingMetadata?['groundingChunks'] as List<dynamic>?;
      if (chunks != null) {
        for (final c in chunks) {
          final web =
              (c as Map<String, dynamic>)['web'] as Map<String, dynamic>?;
          final title = web?['title'] as String?;
          if (title != null && title.isNotEmpty) sources.add(title);
        }
      }

      return GeminiAnalysisResult(text: text, sources: sources);
    } catch (_) {
      return null;
    }
  }

  /// Asks Gemini for a terse, structured trading-level recommendation
  /// (support/resistance/buy/cut-loss/TP1/TP2), built ONLY on top of the
  /// already math-computed technical data passed in (no re-computation,
  /// no news grounding - kept fast/cheap on purpose). Called only for
  /// tickers that already passed the deterministic strategy screen.
  /// Returns null on any failure so callers can fall back to showing the
  /// math-only result without an AI block.
  Future<TradeRecommendation?> recommend({
    required String apiKey,
    required String code,
    required double price,
    required double rsi,
    required double sma20,
    required double sma50,
    required double atr,
    required double high20,
    required List<String> hitReasons,
  }) async {
    if (apiKey.trim().isEmpty) return null;

    final prompt = '''
Data teknikal saham IDX $code (sudah dihitung, JANGAN dihitung ulang):
Harga: $price | RSI: ${rsi.toStringAsFixed(1)} | SMA20: ${sma20.toStringAsFixed(0)} | SMA50: ${sma50.toStringAsFixed(0)} | ATR14: ${atr.toStringAsFixed(1)} | High20: ${high20.toStringAsFixed(0)}
Sinyal strategi yang cocok:
${hitReasons.map((l) => '- $l').join('\n')}

Tentukan rekomendasi trading jangka pendek (swing/short-term) berdasarkan data di atas.
Balas HANYA JSON valid (tanpa markdown, tanpa teks lain) dengan struktur PERSIS:
{"action":"BUY atau WAIT atau AVOID","support":angka,"resistance":angka,"buy_price":angka,"cut_loss":angka,"tp1":angka,"tp2":angka,"note":"alasan singkat max 1 kalimat, Bahasa Indonesia"}

Jika action bukan BUY, isi buy_price/cut_loss/tp1/tp2 dengan 0.
''';

    final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');

    try {
      final resp = await _client
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey.trim(),
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
                'thinkingConfig': {'thinkingBudget': 0},
                'maxOutputTokens': 1024,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final candidates = json['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) return null;

      final candidate = candidates[0] as Map<String, dynamic>;
      final content = candidate['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) return null;

      final rawText = parts
          .map((p) => (p as Map<String, dynamic>)['text'] as String? ?? '')
          .join()
          .trim();
      if (rawText.isEmpty) return null;

      // Just in case the model wraps it in ```json fences anyway.
      final cleaned =
          rawText.replaceAll('```json', '').replaceAll('```', '').trim();

      final data = jsonDecode(cleaned) as Map<String, dynamic>;

      double numOf(dynamic v) {
        if (v is num) return v.toDouble();
        if (v is String) return double.tryParse(v) ?? 0;
        return 0;
      }

      return TradeRecommendation(
        action: (data['action'] as String? ?? 'WAIT').toUpperCase(),
        support: numOf(data['support']),
        resistance: numOf(data['resistance']),
        buyPrice: numOf(data['buy_price']),
        cutLoss: numOf(data['cut_loss']),
        tp1: numOf(data['tp1']),
        tp2: numOf(data['tp2']),
        note: (data['note'] as String? ?? '').trim(),
      );
    } catch (_) {
      return null;
    }
  }

  /// AI Stockpick: takes a shortlist of candidates that has ALREADY been
  /// narrowed down locally by math (momentum/trend/volume score - see
  /// Screener.runAiStockPick), and asks Gemini to pick the best [topN]
  /// BUY candidates with structured trading levels. This is a SINGLE
  /// batched request no matter how large the shortlist is (deliberately
  /// kept to one call to save the user's AI credit/quota) - the caller
  /// is responsible for keeping [candidateLines] compact (a few dozen
  /// entries, not hundreds). Returns null on any failure.
  Future<List<StockPick>?> pickTopStocks({
    required String apiKey,
    required List<String> candidateLines,
    int topN = 10,
  }) async {
    if (apiKey.trim().isEmpty || candidateLines.isEmpty) return null;

    final prompt = '''
Berikut daftar kandidat saham IDX hasil pre-filter teknikal matematis
(skor momentum/trend/volume sudah dihitung secara matematis, JANGAN
dihitung ulang):

Kode | Harga | RSI | SMA20 | SMA50 | ATR14 | High20 | Vol/VolMA20
${candidateLines.join('\n')}

Urutkan & pilih TEPAT $topN saham dari daftar di atas, dari yang
paling menarik ke yang paling kurang menarik untuk swing trading
jangka pendek. WAJIB kembalikan tepat $topN item - JANGAN kurang dari
$topN meskipun tidak semuanya layak BUY kuat. Untuk saham yang levelnya
kurang meyakinkan/masih perlu konfirmasi, tetap sertakan dalam list
dengan status "WAIT" (bukan "BUY") dan jelaskan alasan wait-and-see di
note, JANGAN dihilangkan dari list.

Balas HANYA JSON array valid (tanpa markdown, tanpa teks lain), tepat
$topN elemen, masing-masing dengan struktur PERSIS:
{"code":"KODE","status":"BUY atau WAIT","support":angka,"resistance":angka,"buy_price":angka,"cut_loss":angka,"tp1":angka,"tp2":angka,"note":"alasan singkat max 1 kalimat, Bahasa Indonesia"}

Kalau status WAIT, tetap isi support/resistance dengan level teknikal
terdekat yang relevan (boleh isi buy_price/cut_loss/tp1/tp2 dengan 0).
''';

    final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');

    try {
      final resp = await _client
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey.trim(),
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
                // Prompt-nya cukup besar (puluhan kandidat + 10 objek
                // terstruktur) - tanpa ini, sebagian/semua token bisa
                // habis dipakai "thinking" internal Gemini 2.5 Flash,
                // menyisakan output JSON kosong/terpotong.
                'thinkingConfig': {'thinkingBudget': 0},
                'maxOutputTokens': 4096,
              },
            }),
          )
          .timeout(const Duration(seconds: 45));

      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final candidates = json['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) return null;

      final candidate = candidates[0] as Map<String, dynamic>;
      final content = candidate['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) return null;

      final rawText = parts
          .map((p) => (p as Map<String, dynamic>)['text'] as String? ?? '')
          .join()
          .trim();
      if (rawText.isEmpty) return null;

      var cleaned =
          rawText.replaceAll('```json', '').replaceAll('```', '').trim();

      dynamic decoded;
      try {
        decoded = jsonDecode(cleaned);
      } catch (_) {
        // Kalau output terpotong/ada teks liar di luar JSON, coba
        // ekstrak substring dari '[' pertama sampai ']' terakhir
        // sebelum benar-benar menyerah.
        final start = cleaned.indexOf('[');
        final end = cleaned.lastIndexOf(']');
        if (start == -1 || end == -1 || end <= start) return null;
        cleaned = cleaned.substring(start, end + 1);
        decoded = jsonDecode(cleaned);
      }

      // Be defensive: accept either a bare JSON array, or an object
      // wrapping it (in case the model doesn't follow the format
      // instruction exactly), e.g. {"picks": [...]}.
      final list = decoded is List
          ? decoded
          : (decoded is Map && decoded['picks'] is List)
              ? decoded['picks'] as List
              : null;
      if (list == null) return null;

      double numOf(dynamic v) {
        if (v is num) return v.toDouble();
        if (v is String) return double.tryParse(v) ?? 0;
        return 0;
      }

      final picks = <StockPick>[];
      for (final item in list) {
        if (item is! Map) continue;
        final code = (item['code'] as String? ?? '').trim().toUpperCase();
        if (code.isEmpty) continue;
        final status =
            (item['status'] as String? ?? item['action'] as String? ?? 'BUY')
                .trim()
                .toUpperCase();
        picks.add(StockPick(
          code: code,
          status: status,
          support: numOf(item['support']),
          resistance: numOf(item['resistance']),
          buyPrice: numOf(item['buy_price']),
          cutLoss: numOf(item['cut_loss']),
          tp1: numOf(item['tp1']),
          tp2: numOf(item['tp2']),
          note: (item['note'] as String? ?? '').trim(),
        ));
      }
      return picks.isEmpty ? null : picks;
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close();
}
