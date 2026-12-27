# Indicator-bot-trade

Koleksi Expert Advisors (`Experts/`) dan Custom Indicators (`Indicators/`) untuk MetaTrader 5 (MQL5).

## Isi Repository
- `Experts/` — seluruh file Expert Advisors dari folder `MQL5\Experts\` termasuk:
  - `FirstCandle_Gold_EMA_Rejection_EA.mq5` / `.ex5` (v2.00 — Companion Backtesting & Auto-Trade EA)
  - `Robot Tradet.mq5` / `.ex5`
  - `AMD_H4_Scalping.mq5` / `.ex5`
  - `Sniper_V02_EA.mq5` / `.ex5`
  - Subfolder bawaan MT5 (`Advisors/`, `Examples/`, `Free Robots/`)
- `Indicators/` — Custom Indicator v2.00:
  - `FirstCandle_Gold_EMA_Rejection.mq5` / `.ex5` (v2.00)

## Fitur Utama v2.00 (`FirstCandle_Gold_EMA_Rejection`)
- Sesi London & New York terpisah (tanpa bug potong tengah malam).
- Filter tren EMA 50 / EMA 200 (closed candle, non-repaint).
- Filter Spread maksimum & filter volatilitas ATR (min/max points).
- Dashboard statistik di chart (Win Rate, Profit Factor, Drawdown, BUY vs SELL, LDN vs NY).
- Export otomatis hasil sinyal / jurnal transaksi ke CSV (`MQL5\Files\`).
- Optimasi anti-lag (kalkulasi penuh hanya saat candle M5 baru) dan cleanup objek pada `OnDeinit`.
- EA v2.00 dilengkapi manajemen lot (`Fixed` / `Risk %`), pengecekan `OrderCalcMargin`, dan `SYMBOL_TRADE_STOPS_LEVEL`.

## Penempatan di MetaTrader 5
- Salin isi `Experts/` ke `<DataFolder>\MQL5\Experts\`
- Salin isi `Indicators/` ke `<DataFolder>\MQL5\Indicators\`

