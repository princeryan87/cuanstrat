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

  void close() => _client.close();
}
