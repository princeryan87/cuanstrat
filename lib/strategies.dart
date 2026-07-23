// =====================================================================
// STRATEGIES.DART
// Strategi screening teknikal. UPDATE berdasarkan backtest 2 tahun +
// MFE/MAE 2 bulan:
// - Semua strategi (kecuali Gorengan Hunter) sekarang punya filter
//   minVolume (likuiditas absolut, lembar saham) - temuan paling
//   konsisten dari backtest: makin likuid, makin baik hasilnya.
// - analyze_bandarmology() yang lama DIPECAH jadi 3 fungsi terpisah
//   (analyzeBandarBreakout, analyzeBandarSpike, analyzeBandarAkumulasi)
//   karena data MFE/MAE menunjukkan ketiga sub-kondisi punya karakter
//   risk/reward yang sangat berbeda.
// =====================================================================

import 'indicators.dart';
import 'strategy_params.dart';

class StrategyResult {
  final String label; // e.g. "🚀 BSJP" or "SKIP"
  final String reason;

  const StrategyResult(this.label, this.reason);

  bool get isHit => label != 'SKIP';
}

double _fmt1(double v) => double.parse(v.toStringAsFixed(1));

/// analyze_bsjp() - threshold sama, ditambah filter minVolume.
StrategyResult analyzeBsjp(TechRow last, TechRow prev, BsjpParams p) {
  if (last.volume < p.minVolume) return const StrategyResult('SKIP', '');

  final volRatio = last.volMa20 > 0 ? last.volume / last.volMa20 : 0.0;
  final body = last.close - last.open;
  final upperShadow = last.high - last.close;
  final isStrongClose =
      body > 0 ? (upperShadow <= body * p.strongCloseRatio) : false;

  if (last.close > last.sma20 &&
      volRatio > p.volRatioMin &&
      isStrongClose &&
      (last.rsi >= p.rsiMin && last.rsi <= p.rsiMax)) {
    return StrategyResult(
        '🚀 BSJP', 'Vol ${_fmt1(volRatio)}x, Strong Close');
  }
  return const StrategyResult('SKIP', '');
}

/// Pecahan 1/3 dari analyze_bandarmology() lama: kondisi breakout.
/// Close > High20 AND vol_ratio >= breakout threshold.
StrategyResult analyzeBandarBreakout(
    TechRow last, TechRow prev, BandarBreakoutParams p) {
  if (last.volume < p.minVolume) return const StrategyResult('SKIP', '');

  final volRatio = last.volMa20 > 0 ? last.volume / last.volMa20 : 0.0;

  if (last.close > last.high20 && volRatio >= p.volRatioBreakout) {
    return StrategyResult(
        '🔥 BANDAR BREAKOUT', 'Mark-up: Tembus High 20D, Vol ${_fmt1(volRatio)}x');
  }
  return const StrategyResult('SKIP', '');
}

/// Pecahan 2/3 dari analyze_bandarmology() lama: kondisi spike anomali.
/// vol_ratio >= spike threshold AND |chg| < max_change (volume besar,
/// harga relatif stagnan).
StrategyResult analyzeBandarSpike(
    TechRow last, TechRow prev, BandarSpikeParams p) {
  if (last.volume < p.minVolume) return const StrategyResult('SKIP', '');

  final volRatio = last.volMa20 > 0 ? last.volume / last.volMa20 : 0.0;
  final chg = prev.close > 0
      ? ((last.close - prev.close) / prev.close * 100)
      : 0.0;

  if (volRatio >= p.volRatioSpike && chg.abs() < p.spikeMaxChangePct) {
    return StrategyResult(
        '⚡ BANDAR SPIKE', 'Anomaly: Vol ${_fmt1(volRatio)}x, Harga Stagnan');
  }
  return const StrategyResult('SKIP', '');
}

/// Pecahan 3/3 dari analyze_bandarmology() lama: kondisi squeeze
/// akumulasi (sideways ketat). Karakter (dari MFE/MAE): rasio
/// MFE/MAE TERBAIK (1.18) tapi win rate pasif TERLEMAH (41.3%) -
/// sinyal "gerak kecil", cocok untuk trader yang mau MENUNGGU
/// breakout terjadi, bukan exit cepat.
StrategyResult analyzeBandarAkumulasi(
    TechRow last, TechRow prev, BandarAkumulasiParams p) {
  if (last.volume < p.minVolume) return const StrategyResult('SKIP', '');

  if (last.bbWidth > 0 && last.bbWidth < p.bbWidthSqueezeMax) {
    return const StrategyResult(
        '💤 BANDAR AKUMULASI', 'Squeeze: Sideways Ketat - tunggu breakout');
  }
  return const StrategyResult('SKIP', '');
}

/// analyze_gorengan() - TIDAK DIUBAH dari versi original (lihat catatan
/// di GorenganParams: paling konsisten antara backtest pasif & aktif,
/// dan filter volume tinggi bertentangan dengan tujuan strategi ini).
StrategyResult analyzeGorengan(TechRow last, TechRow prev, GorenganParams p) {
  final volRatio5 = last.volMa5 > 0 ? last.volume / last.volMa5 : 0.0;
  final atrPct = last.close > 0 ? (last.atr / last.close * 100) : 0.0;

  if (last.close < p.priceCeiling &&
      volRatio5 > p.volRatio5Min &&
      atrPct > p.atrPctMin &&
      last.stochK > last.stochD) {
    return StrategyResult('🔥 SCALPING', 'ATR ${_fmt1(atrPct)}%, Stoch Cross');
  }
  return const StrategyResult('SKIP', '');
}

/// analyze_big_money() - volRatioMin default dinaikkan 1.5 -> 2.0
/// (lihat catatan di BigMoneyParams), ditambah filter minVolume.
StrategyResult analyzeBigMoney(
    TechRow last, TechRow prev, BigMoneyParams p) {
  if (last.volume < p.minVolume) return const StrategyResult('SKIP', '');

  final volRatio = last.volMa20 > 0 ? last.volume / last.volMa20 : 0.0;
  final gainOpen =
      last.open > 0 ? ((last.close - last.open) / last.open * 100) : 0.0;

  if (last.close > last.sma20 &&
      volRatio > p.volRatioMin &&
      gainOpen > p.gainOpenPctMin) {
    return StrategyResult(
        '💰 BIG MONEY', 'Vol ${_fmt1(volRatio)}x, Strong Flow');
  }
  return const StrategyResult('SKIP', '');
}

/// analyze_sesi2() - threshold sama, ditambah filter minVolume.
StrategyResult analyzeSesi2(TechRow last, TechRow prev, Sesi2Params p) {
  if (last.volume < p.minVolume) return const StrategyResult('SKIP', '');

  final chg = prev.close > 0
      ? ((last.close - prev.close) / prev.close * 100)
      : 0.0;
  final volRatio5 = last.volMa5 > 0 ? last.volume / last.volMa5 : 0.0;
  final isNearHigh = last.close >= (last.high * p.nearHighRatio);

  if (last.close < p.priceCeiling &&
      chg > 0 &&
      chg <= p.changePctMax &&
      isNearHigh &&
      volRatio5 > p.volRatio5Min) {
    return const StrategyResult(
        '🟢 AKUM SESI 2', 'Kenaikan Terkontrol + Vol MA5');
  }
  return const StrategyResult('SKIP', '');
}

enum StrategyKind {
  bsjp,
  bandarBreakout,
  bandarSpike,
  bandarAkumulasi,
  gorengan,
  bigMoney,
  sesi2,
}

extension StrategyKindLabel on StrategyKind {
  String get commandName {
    switch (this) {
      case StrategyKind.bsjp:
        return 'bsjp';
      case StrategyKind.bandarBreakout:
        return 'bandar_breakout';
      case StrategyKind.bandarSpike:
        return 'bandar_spike';
      case StrategyKind.bandarAkumulasi:
        return 'bandar_akumulasi';
      case StrategyKind.gorengan:
        return 'gorengan';
      case StrategyKind.bigMoney:
        return 'bigmoney';
      case StrategyKind.sesi2:
        return 'sesi2';
    }
  }

  String get displayName {
    switch (this) {
      case StrategyKind.bsjp:
        return 'BSJP (Beli Sore Jual Pagi)';
      case StrategyKind.bandarBreakout:
        return 'Bandar Breakout';
      case StrategyKind.bandarSpike:
        return 'Bandar Spike';
      case StrategyKind.bandarAkumulasi:
        return 'Bandar Akumulasi';
      case StrategyKind.gorengan:
        return 'Gorengan Hunter';
      case StrategyKind.bigMoney:
        return 'Big Money Flow';
      case StrategyKind.sesi2:
        return 'Akumulasi Sesi 2';
    }
  }
}

/// Runs a strategy using the params currently stored in [store].
StrategyResult runStrategy(
    StrategyKind kind, TechRow last, TechRow prev, StrategyParamsStore store) {
  switch (kind) {
    case StrategyKind.bsjp:
      return analyzeBsjp(last, prev, store.bsjp);
    case StrategyKind.bandarBreakout:
      return analyzeBandarBreakout(last, prev, store.bandarBreakout);
    case StrategyKind.bandarSpike:
      return analyzeBandarSpike(last, prev, store.bandarSpike);
    case StrategyKind.bandarAkumulasi:
      return analyzeBandarAkumulasi(last, prev, store.bandarAkumulasi);
    case StrategyKind.gorengan:
      return analyzeGorengan(last, prev, store.gorengan);
    case StrategyKind.bigMoney:
      return analyzeBigMoney(last, prev, store.bigMoney);
    case StrategyKind.sesi2:
      return analyzeSesi2(last, prev, store.sesi2);
  }
}
