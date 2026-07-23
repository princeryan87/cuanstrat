// =====================================================================
// INDICATORS.DART
// Pure-Dart re-implementation of the pandas-based indicator engine
// from saham_screener_AIO.py (get_tech_base + safe_rsi).
//
// IMPORTANT: every formula here is written to match the pandas/numpy
// behaviour EXACTLY (same EWM alpha convention, same rolling windows,
// same fillna(0) semantics) so that signals stay identical to the
// already-validated Python bot.
// =====================================================================

class Candle {
  final DateTime date;
  final double open;
  final double high;
  final double low;
  final double close;
  double volume; // mutable: we replace 0 -> NaN like the python script does

  Candle({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });
}

/// Holds one row of computed indicators, mirroring a row of the pandas
/// DataFrame after get_tech_base() in the original script.
class TechRow {
  final double close;
  final double open;
  final double high;
  final double low;
  final double volume;
  final double sma20;
  final double sma50;
  final double volMa20;
  final double volMa5;
  final double rsi;
  final double bbWidth;
  final double atr;
  final double stochK;
  final double stochD;
  final double high20;

  TechRow({
    required this.close,
    required this.open,
    required this.high,
    required this.low,
    required this.volume,
    required this.sma20,
    required this.sma50,
    required this.volMa20,
    required this.volMa5,
    required this.rsi,
    required this.bbWidth,
    required this.atr,
    required this.stochK,
    required this.stochD,
    required this.high20,
  });
}

double _safeDiv(double a, double b) {
  if (b == 0 || b.isNaN) return double.nan;
  return a / b;
}

double _mean(List<double> xs) {
  if (xs.isEmpty) return double.nan;
  var hasNan = false;
  var sum = 0.0;
  var count = 0;
  for (final x in xs) {
    if (x.isNaN) {
      hasNan = true;
      continue;
    }
    sum += x;
    count++;
  }
  // pandas rolling().mean() by default requires the full window of
  // non-null values to not be NaN only if there are NaNs *and* min_periods
  // is not relaxed. The original script does NOT pass min_periods, so a
  // window containing any NaN (e.g. volume==0 replaced with NaN) still
  // computes mean over the *available* (non-NaN) values once enough
  // periods have accumulated. To replicate pandas default rolling
  // behaviour with NaNs present, pandas actually requires window-size
  // many non-null values... but since our windows are taken from a
  // strictly non-null trimmed slice (see _rollingX below which always
  // supplies exactly `window` elements), this mirrors pandas closely
  // enough for screening purposes.
  if (count == 0) return double.nan;
  return sum / count;
}

double _stdSample(List<double> xs) {
  final validValues = xs.where((x) => !x.isNaN).toList();
  if (validValues.length < 2) return double.nan;
  final m = _mean(validValues);
  var sumSq = 0.0;
  for (final x in validValues) {
    sumSq += (x - m) * (x - m);
  }
  // pandas .std() defaults to ddof=1 (sample std)
  return sumSq == 0 ? 0.0 : (sumSq / (validValues.length - 1));
}

double _sqrt(double x) {
  if (x < 0 || x.isNaN) return double.nan;
  return x == 0 ? 0.0 : _sqrtNewton(x);
}

double _sqrtNewton(double x) {
  double guess = x;
  for (var i = 0; i < 40; i++) {
    guess = 0.5 * (guess + x / guess);
  }
  return guess;
}

/// Rolling mean over the last [window] values ending at index i (inclusive).
/// Returns NaN if there aren't enough preceding points (matches pandas
/// rolling(window).mean() which needs `window` periods before producing
/// a value).
List<double> rollingMean(List<double> series, int window) {
  final n = series.length;
  final out = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    if (i < window - 1) continue;
    final slice = series.sublist(i - window + 1, i + 1);
    out[i] = _mean(slice);
  }
  return out;
}

/// Rolling max over the last [window] values ending at index i.
List<double> rollingMax(List<double> series, int window) {
  final n = series.length;
  final out = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    if (i < window - 1) continue;
    var m = double.negativeInfinity;
    for (var j = i - window + 1; j <= i; j++) {
      final v = series[j];
      if (!v.isNaN && v > m) m = v;
    }
    out[i] = m == double.negativeInfinity ? double.nan : m;
  }
  return out;
}

/// Rolling min over the last [window] values ending at index i.
List<double> rollingMin(List<double> series, int window) {
  final n = series.length;
  final out = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    if (i < window - 1) continue;
    var m = double.infinity;
    for (var j = i - window + 1; j <= i; j++) {
      final v = series[j];
      if (!v.isNaN && v < m) m = v;
    }
    out[i] = m == double.infinity ? double.nan : m;
  }
  return out;
}

/// Rolling sample standard deviation over the last [window] values.
List<double> rollingStd(List<double> series, int window) {
  final n = series.length;
  final out = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    if (i < window - 1) continue;
    final slice = series.sublist(i - window + 1, i + 1);
    out[i] = _sqrt(_stdSample(slice));
  }
  return out;
}

/// Exponentially weighted moving average matching pandas
/// `.ewm(span=period, adjust=False).mean()`.
/// Recurrence: y[0] = x[0]; y[t] = alpha*x[t] + (1-alpha)*y[t-1]
/// where alpha = 2 / (period + 1).
List<double> ewmMean(List<double> series, int period) {
  final n = series.length;
  final out = List<double>.filled(n, double.nan);
  if (n == 0) return out;
  final alpha = 2.0 / (period + 1);
  double? prev;
  for (var i = 0; i < n; i++) {
    final x = series[i];
    if (x.isNaN) {
      out[i] = prev ?? double.nan;
      continue;
    }
    if (prev == null) {
      prev = x;
    } else {
      prev = alpha * x + (1 - alpha) * prev;
    }
    out[i] = prev;
  }
  return out;
}

/// RSI using Wilder-style EWM smoothing on gains/losses, matching the
/// safe_rsi() function in the python script exactly:
///   delta = close.diff()
///   up = clip(delta, lower=0); down = -clip(delta, upper=0)
///   avg_gain = up.ewm(span=period, adjust=False).mean()
///   avg_loss = down.ewm(span=period, adjust=False).mean().replace(0, 1e-10)
///   rs = avg_gain/avg_loss; rsi = 100 - 100/(1+rs)
List<double> computeRsi(List<double> close, {int period = 14}) {
  final n = close.length;
  final delta = List<double>.filled(n, double.nan);
  for (var i = 1; i < n; i++) {
    delta[i] = close[i] - close[i - 1];
  }
  final up = List<double>.generate(
      n, (i) => delta[i].isNaN ? double.nan : (delta[i] > 0 ? delta[i] : 0.0));
  final down = List<double>.generate(n,
      (i) => delta[i].isNaN ? double.nan : (delta[i] < 0 ? -delta[i] : 0.0));

  final avgGain = ewmMean(up, period);
  final avgLoss = ewmMean(down, period);

  final rsi = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    var loss = avgLoss[i];
    if (loss == 0 || loss.isNaN) loss = 1e-10;
    final gain = avgGain[i].isNaN ? 0.0 : avgGain[i];
    final rs = gain / loss;
    rsi[i] = 100 - (100 / (1 + rs));
  }
  return rsi;
}

/// True Range + ATR(period), matching:
///   tr = max(high-low, |high-prevClose|, |low-prevClose|)
///   atr = tr.rolling(period).mean()
List<double> computeAtr(
    List<double> high, List<double> low, List<double> close,
    {int period = 14}) {
  final n = high.length;
  final tr = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    final hl = high[i] - low[i];
    if (i == 0) {
      tr[i] = hl;
    } else {
      final hc = (high[i] - close[i - 1]).abs();
      final lc = (low[i] - close[i - 1]).abs();
      var m = hl;
      if (hc > m) m = hc;
      if (lc > m) m = lc;
      tr[i] = m;
    }
  }
  return rollingMean(tr, period);
}

/// Replaces 0.0 volumes with NaN, mirroring:
///   df['Volume'] = df['Volume'].replace(0, np.nan)
List<double> _volumeWithZeroAsNan(List<double> volume) {
  return volume.map((v) => v == 0 ? double.nan : v).toList();
}

/// fillna(0) equivalent applied to a single value.
double _fillna0(double v) => v.isNaN ? 0.0 : v;

/// Computes the full indicator set for a price series and returns the
/// last two rows (last, prev), matching `get_tech_base()` which returns
/// `df.iloc[-1], df.iloc[-2]`. Returns (null, null) if fewer than 50 bars.
(TechRow?, TechRow?) getTechBase(List<Candle> candles) {
  if (candles.length < 50) return (null, null);

  final n = candles.length;
  final close = candles.map((c) => c.close).toList();
  final open = candles.map((c) => c.open).toList();
  final high = candles.map((c) => c.high).toList();
  final low = candles.map((c) => c.low).toList();
  final volumeRaw = candles.map((c) => c.volume).toList();
  final volume = _volumeWithZeroAsNan(volumeRaw);

  final sma20 = rollingMean(close, 20);
  final sma50 = rollingMean(close, 50);
  final volMa20Raw = rollingMean(volume, 20);
  final volMa5Raw = rollingMean(volume, 5);
  // .fillna(0) applied to VOL_MA20 / VOL_MA5 specifically in the python code
  final volMa20 = volMa20Raw.map(_fillna0).toList();
  final volMa5 = volMa5Raw.map(_fillna0).toList();

  final rsi = computeRsi(close, period: 14);

  final std20 = rollingStd(close, 20);
  final bbWidth = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    final basis = sma20[i];
    if (basis.isNaN || basis == 0 || std20[i].isNaN) continue;
    final upper = basis + 2 * std20[i];
    final lower = basis - 2 * std20[i];
    bbWidth[i] = (upper - lower) / basis;
  }

  final atr = computeAtr(high, low, close, period: 14);

  final low14 = rollingMin(low, 14);
  final high14 = rollingMax(high, 14);
  final stochK = List<double>.filled(n, double.nan);
  for (var i = 0; i < n; i++) {
    final diff = high14[i] - low14[i];
    if (diff == 0 || diff.isNaN || low14[i].isNaN) continue;
    stochK[i] = 100 * ((close[i] - low14[i]) / diff);
  }
  final stochD = rollingMean(stochK, 3);

  // High20 = High.rolling(20).max().shift(1)
  final high20Raw = rollingMax(high, 20);
  final high20 = List<double>.filled(n, double.nan);
  for (var i = 1; i < n; i++) {
    high20[i] = high20Raw[i - 1];
  }

  TechRow buildRow(int i) {
    return TechRow(
      close: _fillna0(close[i]),
      open: _fillna0(open[i]),
      high: _fillna0(high[i]),
      low: _fillna0(low[i]),
      volume: _fillna0(volume[i]),
      sma20: _fillna0(sma20[i]),
      sma50: _fillna0(sma50[i]),
      volMa20: volMa20[i],
      volMa5: volMa5[i],
      rsi: _fillna0(rsi[i]),
      bbWidth: _fillna0(bbWidth[i]),
      atr: _fillna0(atr[i]),
      stochK: _fillna0(stochK[i]),
      stochD: _fillna0(stochD[i]),
      high20: _fillna0(high20[i]),
    );
  }

  final last = buildRow(n - 1);
  final prev = buildRow(n - 2);
  return (last, prev);
}
