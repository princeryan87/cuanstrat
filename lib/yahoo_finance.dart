// =====================================================================
// YAHOO_FINANCE.DART
// Fetches OHLCV candles directly from Yahoo Finance's public chart API,
// replacing yf.Ticker().history() / yf.download() from the Python bot.
// No pandas/numpy equivalent needed: we parse JSON straight into
// List<Candle>.
// =====================================================================

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'indicators.dart';

class YahooFinanceClient {
  // Yahoo's public (undocumented but widely used) chart endpoint.
  // range=6mo + interval=1d mirrors yf.Ticker(t).history(period="6mo").
  static const _baseUrl = 'https://query1.finance.yahoo.com/v8/finance/chart';

  final http.Client _client;

  YahooFinanceClient({http.Client? client}) : _client = client ?? http.Client();

  String tickerToJk(String code) {
    final c = code.trim().toUpperCase();
    if (c.isEmpty || c.length > 6) return '';
    return '$c.JK';
  }

  /// Fetches daily candles for [ticker] (must already include ".JK").
  /// Returns an empty list on any failure (network error, no data, etc.)
  /// — callers should treat empty as "skip this stock", matching the
  /// original script's broad try/except around yfinance calls.
  Future<List<Candle>> fetchDaily(String ticker,
      {String range = '6mo'}) async {
    return _fetchChart(ticker, range: range, interval: '1d');
  }

  /// Fetches 5-minute candles for [ticker]. Yahoo limits intraday history
  /// to the last 60 days; we request the maximum sensible window.
  Future<List<Candle>> fetch5m(String ticker, {String range = '5d'}) async {
    return _fetchChart(ticker, range: range, interval: '5m');
  }

  Future<List<Candle>> _fetchChart(String ticker,
      {required String range, required String interval}) async {
    final url = Uri.parse(
        '$_baseUrl/$ticker?range=$range&interval=$interval&includePrePost=false');
    try {
      final resp = await _client.get(
        url,
        headers: const {
          // Yahoo blocks requests with no User-Agent.
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        },
      ).timeout(const Duration(seconds: 20));

      if (resp.statusCode != 200) return [];

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final chart = json['chart'] as Map<String, dynamic>?;
      if (chart == null) return [];
      final resultList = chart['result'] as List<dynamic>?;
      if (resultList == null || resultList.isEmpty) return [];

      final result = resultList[0] as Map<String, dynamic>;
      final timestamps = (result['timestamp'] as List<dynamic>?) ?? [];
      final indicators = result['indicators'] as Map<String, dynamic>?;
      if (indicators == null) return [];
      final quoteList = indicators['quote'] as List<dynamic>?;
      if (quoteList == null || quoteList.isEmpty) return [];
      final quote = quoteList[0] as Map<String, dynamic>;

      final opens = quote['open'] as List<dynamic>?;
      final highs = quote['high'] as List<dynamic>?;
      final lows = quote['low'] as List<dynamic>?;
      final closes = quote['close'] as List<dynamic>?;
      final volumes = quote['volume'] as List<dynamic>?;

      if (opens == null ||
          highs == null ||
          lows == null ||
          closes == null ||
          volumes == null) {
        return [];
      }

      final candles = <Candle>[];
      for (var i = 0; i < timestamps.length; i++) {
        final o = opens[i];
        final h = highs[i];
        final l = lows[i];
        final c = closes[i];
        final v = volumes[i];
        // Yahoo returns null for gaps (holidays, halted trading, etc.)
        // auto_adjust=True in the python script adjusts for splits/divs;
        // we approximate by using the raw close (IDX stocks rarely have
        // dividend-adjustment discrepancies material to these strategies).
        if (o == null || h == null || l == null || c == null) continue;
        candles.add(Candle(
          date: DateTime.fromMillisecondsSinceEpoch(
              (timestamps[i] as int) * 1000,
              isUtc: true),
          open: (o as num).toDouble(),
          high: (h as num).toDouble(),
          low: (l as num).toDouble(),
          close: (c as num).toDouble(),
          volume: v == null ? 0.0 : (v as num).toDouble(),
        ));
      }
      return candles;
    } catch (_) {
      return [];
    }
  }

  void close() => _client.close();
}
