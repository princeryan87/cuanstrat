// =====================================================================
// STRATEGY_PARAMS.DART
// Holds the tunable thresholds for each strategy, with persistence via
// shared_preferences so changes survive app restarts.
//
// UPDATE (berdasarkan backtest 2 tahun + MFE/MAE 2 bulan):
// - Ditambahkan `minVolume` (filter likuiditas absolut, dalam lembar
//   saham) ke semua strategi KECUALI Gorengan Hunter (yang secara
//   desain menyasar saham receh/volatile, filter volume tinggi
//   bertentangan dengan tujuannya).
// - Bandarmology DIPECAH jadi 3 strategi terpisah (Breakout, Spike,
//   Akumulasi) karena data MFE/MAE menunjukkan ketiga karakter sinyal
//   ini sangat berbeda (lihat catatan di masing-masing class).
// - Big Money Flow: volRatioMin default dinaikkan dari 1.5 -> 2.0
//   (sinyal lebih selektif, mengurangi risiko MAE dalam saat ditahan).
//
// "Reset to Default" di settings dialog akan mengembalikan ke nilai-
// nilai BARU ini (hasil optimasi), bukan nilai original sebelum
// backtest.
// =====================================================================

import 'package:shared_preferences/shared_preferences.dart';

class BsjpParams {
  double volRatioMin;
  double rsiMin;
  double rsiMax;
  double strongCloseRatio;
  double minVolume;

  BsjpParams({
    this.volRatioMin = 1.2,
    this.rsiMin = 40,
    this.rsiMax = 75,
    this.strongCloseRatio = 0.4,
    this.minVolume = 500000,
  });

  static BsjpParams defaults() => BsjpParams();
}

/// analyze_bandar_breakout(): Close > High20 AND vol_ratio >= breakout.
/// Karakter (dari MFE/MAE): kemungkinan exit cepat lebih cocok -
/// breakout sering diikuti pergerakan cepat searah.
class BandarBreakoutParams {
  double volRatioBreakout;
  double minVolume;

  BandarBreakoutParams({
    this.volRatioBreakout = 2.0,
    this.minVolume = 500000,
  });

  static BandarBreakoutParams defaults() => BandarBreakoutParams();
}

/// analyze_bandar_spike(): vol_ratio >= spike AND |chg| < max_change.
/// Karakter: volume melonjak tapi harga relatif stagnan - anomali yang
/// mungkin butuh konfirmasi tambahan sebelum entry.
class BandarSpikeParams {
  double volRatioSpike;
  double spikeMaxChangePct;
  double minVolume;

  BandarSpikeParams({
    this.volRatioSpike = 3.0,
    this.spikeMaxChangePct = 3.0,
    this.minVolume = 500000,
  });

  static BandarSpikeParams defaults() => BandarSpikeParams();
}

/// analyze_bandar_akumulasi(): 0 < BB_Width < squeeze_max.
/// Karakter (dari MFE/MAE - rasio TERBAIK 1.18, tapi win rate pasif
/// TERLEMAH 41.3%): sinyal "gerak kecil", momentum sesaat sering
/// terlewat exit di titik tetap. Cocok untuk trader yang mau menunggu
/// breakout terjadi setelah squeeze, bukan exit cepat.
class BandarAkumulasiParams {
  double bbWidthSqueezeMax;
  double minVolume;

  BandarAkumulasiParams({
    this.bbWidthSqueezeMax = 0.10,
    this.minVolume = 500000,
  });

  static BandarAkumulasiParams defaults() => BandarAkumulasiParams();
}

/// Gorengan Hunter: SENGAJA TIDAK ADA minVolume - strategi ini secara
/// desain menyasar saham receh/volatile, filter volume tinggi
/// bertentangan dengan tujuannya. Data MFE/MAE (n=265) menunjukkan
/// strategi ini paling konsisten antara backtest pasif & aktif,
/// sehingga TIDAK diubah dari versi original.
class GorenganParams {
  double priceCeiling;
  double volRatio5Min;
  double atrPctMin;

  GorenganParams({
    this.priceCeiling = 300,
    this.volRatio5Min = 2.0,
    this.atrPctMin = 4.0,
  });

  static GorenganParams defaults() => GorenganParams();
}

/// Big Money Flow: volRatioMin dinaikkan 1.5 -> 2.0 berdasarkan data
/// MFE/MAE yang menunjukkan rasio MFE/MAE terlemah (0.80) di antara
/// semua strategi - sinyal lebih selektif untuk mengurangi risiko MAE
/// dalam kalau ditahan lebih dari semalam.
class BigMoneyParams {
  double volRatioMin;
  double gainOpenPctMin;
  double minVolume;

  BigMoneyParams({
    this.volRatioMin = 2.0,
    this.gainOpenPctMin = 1.0,
    this.minVolume = 500000,
  });

  static BigMoneyParams defaults() => BigMoneyParams();
}

class Sesi2Params {
  double priceCeiling;
  double changePctMax;
  double nearHighRatio;
  double volRatio5Min;
  double minVolume;

  Sesi2Params({
    this.priceCeiling = 400,
    this.changePctMax = 4.0,
    this.nearHighRatio = 0.97,
    this.volRatio5Min = 1.5,
    this.minVolume = 500000,
  });

  static Sesi2Params defaults() => Sesi2Params();
}

/// Central holder for all strategies' params, with load/save to disk.
class StrategyParamsStore {
  BsjpParams bsjp = BsjpParams.defaults();
  BandarBreakoutParams bandarBreakout = BandarBreakoutParams.defaults();
  BandarSpikeParams bandarSpike = BandarSpikeParams.defaults();
  BandarAkumulasiParams bandarAkumulasi = BandarAkumulasiParams.defaults();
  GorenganParams gorengan = GorenganParams.defaults();
  BigMoneyParams bigMoney = BigMoneyParams.defaults();
  Sesi2Params sesi2 = Sesi2Params.defaults();

  static const _prefix = 'idx_screener_param_';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    bsjp = BsjpParams(
      volRatioMin: prefs.getDouble('${_prefix}bsjp_volRatioMin') ??
          BsjpParams.defaults().volRatioMin,
      rsiMin: prefs.getDouble('${_prefix}bsjp_rsiMin') ??
          BsjpParams.defaults().rsiMin,
      rsiMax: prefs.getDouble('${_prefix}bsjp_rsiMax') ??
          BsjpParams.defaults().rsiMax,
      strongCloseRatio:
          prefs.getDouble('${_prefix}bsjp_strongCloseRatio') ??
              BsjpParams.defaults().strongCloseRatio,
      minVolume: prefs.getDouble('${_prefix}bsjp_minVolume') ??
          BsjpParams.defaults().minVolume,
    );

    bandarBreakout = BandarBreakoutParams(
      volRatioBreakout:
          prefs.getDouble('${_prefix}bandarBreakout_volRatioBreakout') ??
              BandarBreakoutParams.defaults().volRatioBreakout,
      minVolume: prefs.getDouble('${_prefix}bandarBreakout_minVolume') ??
          BandarBreakoutParams.defaults().minVolume,
    );

    bandarSpike = BandarSpikeParams(
      volRatioSpike:
          prefs.getDouble('${_prefix}bandarSpike_volRatioSpike') ??
              BandarSpikeParams.defaults().volRatioSpike,
      spikeMaxChangePct:
          prefs.getDouble('${_prefix}bandarSpike_spikeMaxChangePct') ??
              BandarSpikeParams.defaults().spikeMaxChangePct,
      minVolume: prefs.getDouble('${_prefix}bandarSpike_minVolume') ??
          BandarSpikeParams.defaults().minVolume,
    );

    bandarAkumulasi = BandarAkumulasiParams(
      bbWidthSqueezeMax:
          prefs.getDouble('${_prefix}bandarAkumulasi_bbWidthSqueezeMax') ??
              BandarAkumulasiParams.defaults().bbWidthSqueezeMax,
      minVolume: prefs.getDouble('${_prefix}bandarAkumulasi_minVolume') ??
          BandarAkumulasiParams.defaults().minVolume,
    );

    gorengan = GorenganParams(
      priceCeiling: prefs.getDouble('${_prefix}goreng_priceCeiling') ??
          GorenganParams.defaults().priceCeiling,
      volRatio5Min: prefs.getDouble('${_prefix}goreng_volRatio5Min') ??
          GorenganParams.defaults().volRatio5Min,
      atrPctMin: prefs.getDouble('${_prefix}goreng_atrPctMin') ??
          GorenganParams.defaults().atrPctMin,
    );

    bigMoney = BigMoneyParams(
      volRatioMin: prefs.getDouble('${_prefix}bigmoney_volRatioMin') ??
          BigMoneyParams.defaults().volRatioMin,
      gainOpenPctMin:
          prefs.getDouble('${_prefix}bigmoney_gainOpenPctMin') ??
              BigMoneyParams.defaults().gainOpenPctMin,
      minVolume: prefs.getDouble('${_prefix}bigmoney_minVolume') ??
          BigMoneyParams.defaults().minVolume,
    );

    sesi2 = Sesi2Params(
      priceCeiling: prefs.getDouble('${_prefix}sesi2_priceCeiling') ??
          Sesi2Params.defaults().priceCeiling,
      changePctMax: prefs.getDouble('${_prefix}sesi2_changePctMax') ??
          Sesi2Params.defaults().changePctMax,
      nearHighRatio: prefs.getDouble('${_prefix}sesi2_nearHighRatio') ??
          Sesi2Params.defaults().nearHighRatio,
      volRatio5Min: prefs.getDouble('${_prefix}sesi2_volRatio5Min') ??
          Sesi2Params.defaults().volRatio5Min,
      minVolume: prefs.getDouble('${_prefix}sesi2_minVolume') ??
          Sesi2Params.defaults().minVolume,
    );
  }

  Future<void> saveBsjp(BsjpParams p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_prefix}bsjp_volRatioMin', p.volRatioMin);
    await prefs.setDouble('${_prefix}bsjp_rsiMin', p.rsiMin);
    await prefs.setDouble('${_prefix}bsjp_rsiMax', p.rsiMax);
    await prefs.setDouble(
        '${_prefix}bsjp_strongCloseRatio', p.strongCloseRatio);
    await prefs.setDouble('${_prefix}bsjp_minVolume', p.minVolume);
    bsjp = p;
  }

  Future<void> saveBandarBreakout(BandarBreakoutParams p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
        '${_prefix}bandarBreakout_volRatioBreakout', p.volRatioBreakout);
    await prefs.setDouble('${_prefix}bandarBreakout_minVolume', p.minVolume);
    bandarBreakout = p;
  }

  Future<void> saveBandarSpike(BandarSpikeParams p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
        '${_prefix}bandarSpike_volRatioSpike', p.volRatioSpike);
    await prefs.setDouble(
        '${_prefix}bandarSpike_spikeMaxChangePct', p.spikeMaxChangePct);
    await prefs.setDouble('${_prefix}bandarSpike_minVolume', p.minVolume);
    bandarSpike = p;
  }

  Future<void> saveBandarAkumulasi(BandarAkumulasiParams p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
        '${_prefix}bandarAkumulasi_bbWidthSqueezeMax', p.bbWidthSqueezeMax);
    await prefs.setDouble(
        '${_prefix}bandarAkumulasi_minVolume', p.minVolume);
    bandarAkumulasi = p;
  }

  Future<void> saveGorengan(GorenganParams p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_prefix}goreng_priceCeiling', p.priceCeiling);
    await prefs.setDouble('${_prefix}goreng_volRatio5Min', p.volRatio5Min);
    await prefs.setDouble('${_prefix}goreng_atrPctMin', p.atrPctMin);
    gorengan = p;
  }

  Future<void> saveBigMoney(BigMoneyParams p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_prefix}bigmoney_volRatioMin', p.volRatioMin);
    await prefs.setDouble(
        '${_prefix}bigmoney_gainOpenPctMin', p.gainOpenPctMin);
    await prefs.setDouble('${_prefix}bigmoney_minVolume', p.minVolume);
    bigMoney = p;
  }

  Future<void> saveSesi2(Sesi2Params p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_prefix}sesi2_priceCeiling', p.priceCeiling);
    await prefs.setDouble('${_prefix}sesi2_changePctMax', p.changePctMax);
    await prefs.setDouble('${_prefix}sesi2_nearHighRatio', p.nearHighRatio);
    await prefs.setDouble('${_prefix}sesi2_volRatio5Min', p.volRatio5Min);
    await prefs.setDouble('${_prefix}sesi2_minVolume', p.minVolume);
    sesi2 = p;
  }
}
