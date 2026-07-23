// =====================================================================
// SETTINGS_DIALOG.DART
// Per-strategy parameter tuning dialog: shows numeric fields for each
// threshold, a "Default" button to restore original values, and a
// "Simpan" button that persists changes via StrategyParamsStore.
// =====================================================================

import 'package:flutter/material.dart';
import 'strategies.dart';
import 'strategy_params.dart';

class _FieldSpec {
  final String label;
  final double initialValue;
  final TextEditingController controller;

  _FieldSpec(this.label, this.initialValue)
      : controller = TextEditingController(text: _fmt(initialValue));

  static String _fmt(double v) {
    // Show without trailing .0 noise for whole numbers, but keep
    // decimals where they matter (e.g. 0.4, 0.10).
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toString();
  }
}

/// Shows the tuning dialog for [kind] and returns true if the user saved
/// changes (so the caller can show a confirmation snackbar).
Future<bool> showStrategySettingsDialog(
  BuildContext context,
  StrategyKind kind,
  StrategyParamsStore store,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => _StrategySettingsDialog(kind: kind, store: store),
  );
  return result ?? false;
}

class _StrategySettingsDialog extends StatefulWidget {
  final StrategyKind kind;
  final StrategyParamsStore store;

  const _StrategySettingsDialog({required this.kind, required this.store});

  @override
  State<_StrategySettingsDialog> createState() =>
      _StrategySettingsDialogState();
}

class _StrategySettingsDialogState extends State<_StrategySettingsDialog> {
  late List<_FieldSpec> _fields;

  @override
  void initState() {
    super.initState();
    _fields = _buildFields();
  }

  List<_FieldSpec> _buildFields() {
    switch (widget.kind) {
      case StrategyKind.bsjp:
        final p = widget.store.bsjp;
        return [
          _FieldSpec('Vol Ratio Min (x rata-rata 20D)', p.volRatioMin),
          _FieldSpec('RSI Min', p.rsiMin),
          _FieldSpec('RSI Max', p.rsiMax),
          _FieldSpec('Strong Close Ratio', p.strongCloseRatio),
          _FieldSpec('Volume Minimum (lembar)', p.minVolume),
        ];
      case StrategyKind.bandarBreakout:
        final p = widget.store.bandarBreakout;
        return [
          _FieldSpec('Vol Ratio Breakout', p.volRatioBreakout),
          _FieldSpec('Volume Minimum (lembar)', p.minVolume),
        ];
      case StrategyKind.bandarSpike:
        final p = widget.store.bandarSpike;
        return [
          _FieldSpec('Vol Ratio Spike', p.volRatioSpike),
          _FieldSpec('Spike Max Change %', p.spikeMaxChangePct),
          _FieldSpec('Volume Minimum (lembar)', p.minVolume),
        ];
      case StrategyKind.bandarAkumulasi:
        final p = widget.store.bandarAkumulasi;
        return [
          _FieldSpec('BB Width Squeeze Max', p.bbWidthSqueezeMax),
          _FieldSpec('Volume Minimum (lembar)', p.minVolume),
        ];
      case StrategyKind.gorengan:
        final p = widget.store.gorengan;
        return [
          _FieldSpec('Price Ceiling (Rp)', p.priceCeiling),
          _FieldSpec('Vol Ratio 5D Min', p.volRatio5Min),
          _FieldSpec('ATR % Min', p.atrPctMin),
        ];
      case StrategyKind.bigMoney:
        final p = widget.store.bigMoney;
        return [
          _FieldSpec('Vol Ratio Min', p.volRatioMin),
          _FieldSpec('Gain From Open % Min', p.gainOpenPctMin),
          _FieldSpec('Volume Minimum (lembar)', p.minVolume),
        ];
      case StrategyKind.sesi2:
        final p = widget.store.sesi2;
        return [
          _FieldSpec('Price Ceiling (Rp)', p.priceCeiling),
          _FieldSpec('Change % Max', p.changePctMax),
          _FieldSpec('Near High Ratio', p.nearHighRatio),
          _FieldSpec('Vol Ratio 5D Min', p.volRatio5Min),
          _FieldSpec('Volume Minimum (lembar)', p.minVolume),
        ];
    }
  }

  List<double> _defaultsFor(StrategyKind kind) {
    switch (kind) {
      case StrategyKind.bsjp:
        final d = BsjpParams.defaults();
        return [
          d.volRatioMin,
          d.rsiMin,
          d.rsiMax,
          d.strongCloseRatio,
          d.minVolume
        ];
      case StrategyKind.bandarBreakout:
        final d = BandarBreakoutParams.defaults();
        return [d.volRatioBreakout, d.minVolume];
      case StrategyKind.bandarSpike:
        final d = BandarSpikeParams.defaults();
        return [d.volRatioSpike, d.spikeMaxChangePct, d.minVolume];
      case StrategyKind.bandarAkumulasi:
        final d = BandarAkumulasiParams.defaults();
        return [d.bbWidthSqueezeMax, d.minVolume];
      case StrategyKind.gorengan:
        final d = GorenganParams.defaults();
        return [d.priceCeiling, d.volRatio5Min, d.atrPctMin];
      case StrategyKind.bigMoney:
        final d = BigMoneyParams.defaults();
        return [d.volRatioMin, d.gainOpenPctMin, d.minVolume];
      case StrategyKind.sesi2:
        final d = Sesi2Params.defaults();
        return [
          d.priceCeiling,
          d.changePctMax,
          d.nearHighRatio,
          d.volRatio5Min,
          d.minVolume,
        ];
    }
  }

  void _resetToDefault() {
    final defaults = _defaultsFor(widget.kind);
    setState(() {
      for (var i = 0; i < _fields.length; i++) {
        _fields[i].controller.text = _FieldSpec._fmt(defaults[i]);
      }
    });
  }

  Future<void> _save() async {
    final values = _fields
        .map((f) =>
            double.tryParse(f.controller.text.trim().replaceAll(',', '.')))
        .toList();

    if (values.any((v) => v == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pastikan semua nilai berupa angka.')),
      );
      return;
    }

    final v = values.cast<double>();

    switch (widget.kind) {
      case StrategyKind.bsjp:
        await widget.store.saveBsjp(BsjpParams(
          volRatioMin: v[0],
          rsiMin: v[1],
          rsiMax: v[2],
          strongCloseRatio: v[3],
          minVolume: v[4],
        ));
        break;
      case StrategyKind.bandarBreakout:
        await widget.store.saveBandarBreakout(BandarBreakoutParams(
          volRatioBreakout: v[0],
          minVolume: v[1],
        ));
        break;
      case StrategyKind.bandarSpike:
        await widget.store.saveBandarSpike(BandarSpikeParams(
          volRatioSpike: v[0],
          spikeMaxChangePct: v[1],
          minVolume: v[2],
        ));
        break;
      case StrategyKind.bandarAkumulasi:
        await widget.store.saveBandarAkumulasi(BandarAkumulasiParams(
          bbWidthSqueezeMax: v[0],
          minVolume: v[1],
        ));
        break;
      case StrategyKind.gorengan:
        await widget.store.saveGorengan(GorenganParams(
          priceCeiling: v[0],
          volRatio5Min: v[1],
          atrPctMin: v[2],
        ));
        break;
      case StrategyKind.bigMoney:
        await widget.store.saveBigMoney(BigMoneyParams(
          volRatioMin: v[0],
          gainOpenPctMin: v[1],
          minVolume: v[2],
        ));
        break;
      case StrategyKind.sesi2:
        await widget.store.saveSesi2(Sesi2Params(
          priceCeiling: v[0],
          changePctMax: v[1],
          nearHighRatio: v[2],
          volRatio5Min: v[3],
          minVolume: v[4],
        ));
        break;
    }

    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    for (final f in _fields) {
      f.controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF161D18),
      title: Text(
        'Setting: ${widget.kind.displayName}',
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in _fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: TextField(
                    controller: f.controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: f.label,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: _resetToDefault,
          child: const Text('Default'),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Batal'),
            ),
            const SizedBox(width: 4),
            ElevatedButton(
              onPressed: _save,
              child: const Text('Simpan'),
            ),
          ],
        ),
      ],
    );
  }
}
