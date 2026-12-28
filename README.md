# Indicator-bot-trade

Repository MetaTrader 5 (MQL5) yang berfokus pada **`Robot Tradet` v2.36** untuk **`XAUUSD.m` (M5)**.

## Isi Repository
- `Experts/Robot Tradet.mq5` & `Experts/Robot Tradet.ex5` — Expert Advisor utama (v2.36)
- `Experts/Advisors/`, `Experts/Examples/`, `Experts/Free Robots/` — folder bawaan MetaTrader 5

## Pembaruan v2.36
- **Pre-Entry Anti-MC Guard (`InpMaxEntrySlRiskPct = 15.0`):** Menurunkan lot otomatis atau memblokir entry apabila estimasi kerugian 1× Hard SL melebihi persentase aman saldo akun (ditampilkan jelas di dashboard `BLK:`).
- **Anti-Spike / Pucuk Guard (`InpUseSpikeGuard = true`, `InpMaxSpikeBodyAtr = 2.2`, `InpMaxSpikeRangeAtr = 3.0`):** Memblokir entry di pucuk candle lonjakan ekstrem (`PATTERN_EMA50_FLIP` dan gate `noSpike`).
- Mempertahankan 5 parameter pemenang backtest 1 tahun (`InpAtrSnapDropMult = 0.0`, `InpSnapDropPct = 0.0`, `InpBalancePerStep = 500.0`, `InpCapLotByRisk = true`, `InpResetWaveOnSL = true`, `InpResetWaveOnOppRibbon = true`).

## Penempatan di MetaTrader 5
- Salin `Experts/Robot Tradet.mq5` dan `Experts/Robot Tradet.ex5` ke `<DataFolder>\MQL5\Experts\`
