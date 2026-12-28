//+------------------------------------------------------------------+
//|                                                 Robot Tradet.mq5 |
//|     Ultra-Fast Auto-Entry & Instant Profit-Close Expert Advisor  |
//|      Multi-Confluence Scoring + OrderSendAsync (<1ms Dispatch)   |
//+------------------------------------------------------------------+
#property copyright "Robot Tradet - High-Accuracy Fast Scalper"
#property version   "2.36"
#property strict

#include <Canvas\Canvas.mqh>

//--- Enums
enum ENUM_PROFIT_CLOSE_MODE
{
   PROFIT_INSTANT_SCALP  = 0, // Instant Target + Peak Snap-Close
   PROFIT_TARGET_ONLY    = 1, // Tutup Seketika Saat Target Tercapai
   PROFIT_PEAK_SNAP_ONLY = 2, // Biarkan Naik, Snap-Close Saat Retrace
   PROFIT_TREND_RUNNER   = 3  // Max Trend Runner (EMA21 Trail + Ribbon Exit + Auto-ATR)
};

enum ENUM_EXEC_TIMING
{
   TIMING_BAR_CLOSE     = 0,  // Bar Close (Non-Repaint / Paling Akurat)
   TIMING_FAST_INTRABAR = 1   // Intrabar Cepat + Konfirmasi Tick
};

enum ENUM_ENTRY_PATTERN
{
   PATTERN_EMA50_FLIP    = 0, // EMA 50 + Ribbon Flip Sniper (1x per Gelombang)
   PATTERN_BOTH          = 1, // Pullback + Cross + Momentum (Multi-Entry)
   PATTERN_PULLBACK_ONLY = 2, // Hanya Pullback + Momentum Trend
   PATTERN_CROSS_ONLY    = 3  // Hanya EMA Crossover
};

enum ENUM_LOT_MODE
{
   LOT_FIXED         = 0,     // Fixed Lot
   LOT_RISK_PERCENT  = 1,     // Auto Lot (% Balance Risiko SL)
   LOT_AUTO_COMPOUND = 2      // Auto Compounding (Naik Seiring Modal)
};

enum ENUM_TIME_REF
{
   TIME_REF_WIB    = 0,       // WIB (UTC+7 Otomatis | Tester: Server)
   TIME_REF_SERVER = 1        // Waktu Server Broker
};

enum ENUM_DASH_POS
{
   DASH_TOP_RIGHT = 0,        // Top Right
   DASH_TOP_LEFT  = 1         // Top Left
};

enum ENUM_TV_THEME
{
   TV_THEME_DARK  = 0,        // TradingView Dark (#131722)
   TV_THEME_LIGHT = 1,        // TradingView Light (Putih)
   TV_THEME_NONE  = 2         // Biarkan Warna Chart Asli
};

//--- Group 1: Eksekusi Super Cepat & Auto-Close Profit
input group "=== 1. Eksekusi Super Cepat & Auto-Close Profit ==="
input bool                   InpAutoTrade         = true;                 // Aktifkan Auto Entry & Auto Close
input bool                   InpUseAsyncExec      = true;                 // Gunakan OrderSendAsync (Kecepatan Maksimal)
input ENUM_PROFIT_CLOSE_MODE InpProfitCloseMode   = PROFIT_TREND_RUNNER;  // Mode Auto-Close Profit
input bool                   InpAutoAtrScale      = true;                 // Skala Otomatis Berbasis ATR (Semua Timeframe & Pair)
input bool                   InpExitOnRibbonFlip  = true;                 // Runner: Auto-Close Profit Saat Awan EMA 8-21 Berbalik
input bool                   InpUseEma21Trail     = true;                 // Runner: Trailing SL Dinamis Mengikuti EMA 21
input double                 InpQuickProfitPct    = 5.0;                  // Target Profit Bersih Mode Scalp (% Balance | 0=Off)
input int                    InpQuickProfitPts    = 450;                  // Target Profit Points Mode Scalp (0 = Off)
input int                    InpMinNetProfitPts   = 30;                   // Minimal Profit Points Sebelum Close (jika AutoATR=false)
input double                 InpQuickProfitMoney  = 0.0;                  // Target Nominal Mata Uang Akun (0=Pakai %/Pts)
input double                 InpMinNetProfitMoney = 0.0;                  // Lantai Nominal Mata Uang Akun (0=Pakai Pts)
input bool                   InpScaleTargetWithLot= true;                 // Skalakan Target Nominal $ Sesuai Lot
input double                 InpAtrSnapArmMult    = 2.4;                  // Auto-ATR: Pemicu Arming Peak-Snap (x ATR)
input double                 InpAtrSnapDropMult   = 0.0;                  // Auto-ATR: Toleransi Retrace Peak-Snap (x ATR)
input int                    InpSnapArmPts        = 140;                  // Fixed: Pemicu Arming Peak-Snap (Points, jika AutoATR=false)
input int                    InpSnapDropPts       = 55;                   // Fixed: Snap-Close Turun dari Peak (Points, jika AutoATR=false)
input double                 InpSnapDropPct       = 0.0;                  // Snap-Close Jika Profit Turun (% dari Peak)
input bool                   InpCloseManualPos    = true;                 // Ikut Auto-Close Posisi Manual (Magic = 0)
input bool                   InpAutoSlManualPos   = true;                 // Auto Pasang Hard SL Awal Posisi Manual (SL = 0, saat Ikut Manual = true)
input bool                   InpCloseOnOpposite   = true;                 // Auto-Close Saat Sinyal Berlawanan Kuat
input double                 InpEstCommPerLot     = 0.0;                  // Estimasi Komisi RT per Lot (0 = Auto)
input int                    InpSlippagePts       = 30;                   // Maksimal Deviasi / Slippage (Points)

//--- Group 2: Mesin Sinyal Akurasi Tinggi
input group "=== 2. Mesin Sinyal Akurasi Tinggi (Multi-Konfluensi) ==="
input ENUM_EXEC_TIMING       InpExecTiming        = TIMING_BAR_CLOSE;     // Timing Evaluasi Sinyal
input ENUM_ENTRY_PATTERN     InpEntryPattern      = PATTERN_EMA50_FLIP;   // Pola Entry yang Diizinkan
input int                    InpMinAccuracyScore  = 65;                   // Minimal Skor Akurasi Entry (0-100%)
input int                    InpEmaFast           = 8;                    // Fast EMA Period
input int                    InpEmaMid            = 21;                   // Mid EMA Period
input int                    InpEmaSlow           = 50;                   // Slow EMA Period
input int                    InpEma50LookbackBars = 6;                    // Sniper: Maks Bar Sejak Sentuh/Tembus EMA 50
input double                 InpMaxBreakDistAtr   = 2.6;                  // Sniper: Maks Jarak Close dari EMA 50 (x ATR)
input bool                   InpUseHtfFilter      = false;                // Wajib Searah Trend HTF (false = Skor Saja)
input ENUM_TIMEFRAMES        InpHtfTimeframe      = PERIOD_M5;            // Timeframe HTF (Otomatis naik jika <= chart)
input bool                   InpUseVwapFilter     = false;                // Wajib Searah VWAP (false = Bobot Skor Saja)
input int                    InpRsiPeriod         = 14;                   // RSI Period
input double                 InpRsiBuyMin         = 50.0;                 // Zona RSI BUY Minimal
input double                 InpRsiBuyMax         = 70.0;                 // Zona RSI BUY Maksimal (Anti-Overbought)
input double                 InpRsiSellMin        = 30.0;                 // Zona RSI SELL Minimal (Anti-Oversold)
input double                 InpRsiSellMax        = 50.0;                 // Zona RSI SELL Maksimal
input int                    InpAdxPeriod         = 14;                   // ADX Period
input double                 InpMinAdx            = 16.0;                 // Minimal ADX (Filter Sideways)
input bool                   InpUseChopGuard      = false;                // Anti-Sideways: Aktifkan Chop Guard (ER + EMA50 Whipsaw)
input int                    InpChopErPeriod      = 14;                   // Anti-Sideways: Periode Kaufman Efficiency Ratio (Bar)
input double                 InpMinEfficiencyRatio= 0.25;                 // Anti-Sideways: Minimal Efficiency Ratio (0.0-1.0)
input int                    InpChopLookbackBars  = 24;                   // Anti-Sideways: Jendela Hitung Whipsaw EMA 50 (Bar)
input int                    InpMaxEma50Crosses   = 3;                    // Anti-Sideways: Maks Cross EMA 50 Sebelum Blokir (0=Off)
input int                    InpAtrPeriod         = 14;                   // ATR Period
input double                 InpMaxChaseAtr       = 2.4;                  // Maksimal Jarak Harga dari EMA Mid (x ATR)
input bool                   InpUseSpikeGuard     = true;                 // Anti-Spike: Blokir Entry di Pucuk Candle Lonjakan Ekstrem
input double                 InpMaxSpikeBodyAtr   = 2.2;                  // Anti-Spike: Maks Badan Candle Sinyal (x ATR, 0=Off)
input double                 InpMaxSpikeRangeAtr  = 3.0;                  // Anti-Spike: Maks Rentang High-Low Candle (x ATR, 0=Off)
input bool                   InpUseTickConfirm    = false;                // Konfirmasi Momentum Tick Sebelum Entry
input int                    InpTickConfirmCount  = 2;                    // Jumlah Tick Searah (2-8)
input int                    InpTickConfirmWindowSec = 10;                // Batas Waktu Tunggu Konfirmasi Tick (Detik)

//--- Group 3: Manajemen Risiko, Lot & Proteksi
input group "=== 3. Manajemen Risiko, Lot & Auto-Compounding ==="
input ENUM_LOT_MODE          InpLotMode           = LOT_AUTO_COMPOUND;    // Mode Ukuran Lot (Risk % = Auto Compound Semua Akun)
input double                 InpFixedLot          = 0.01;                 // Fixed Lot (jika Mode = Fixed)
input double                 InpLotStepClick      = 0.01;                 // Tombol Chart: Langkah +/- Lot per Klik
input double                 InpMaxManualLot      = 0.10;                 // Tombol Chart: Batas Maksimal Lot Manual (0 = Batas Broker)
input double                 InpBalancePerStep    = 500.0;                // Compound: Modal per Step Lot (Mode Compound)
input bool                   InpAutoConvertStepCurr = true;               // Compound: Konversi Otomatis Modal/Step (USD -> Mata Uang Akun)
input bool                   InpAutoScaleLotMargin  = true;               // Margin Guard: Turunkan Lot Otomatis Jika Margin Kurang
input double                 InpLotPerStep        = 0.01;                 // Compound: Tambahan Lot per Step
input bool                   InpCapLotByRisk      = true;                 // Compound: Batasi Lot Maks oleh % Risiko SL
input double                 InpRiskPercent       = 1.5;                  // Risiko per Trade (% Balance)
input double                 InpMaxSlBalancePct   = 0.0;                  // Batas Maksimal Kerugian SL (% Balance, 0 = Off)
input double                 InpMaxEntrySlRiskPct = 15.0;                 // Anti-MC: Tolak Entry Jika Risiko 1x SL > % Saldo (0=Off)
input int                    InpMaxOpenPositions  = 1;                    // Maks Posisi per Pair
input bool                   InpAutoPairSlots     = true;                 // Otomatis Tambah Slot Pair Seiring Modal
input double                 InpBalancePerPairSlot= 0.0;                  // Modal per 1 Slot Pair (0 = Auto dari Saldo Awal)
input int                    InpMaxAccountPositions = 5;                  // Maks Total Posisi Aktif Lintas Semua Pair
input double                 InpMinMarginLevelPct = 500.0;                // Minimal Margin Level (%) Sebelum Entry Baru
input bool                   InpUseHardSL         = true;                 // Pasang Hard Stop Loss
input bool                   InpUseHardTP         = false;                // Pasang Hard Take Profit (false = Fast Close)
input bool                   InpUseEma50SL        = true;                 // Pasang SL di Balik Garis Biru EMA 50 (Sniper Mode)
input bool                   InpUseAtrSlTp        = true;                 // SL/TP Berbasis ATR
input double                 InpAtrSlMult         = 1.4;                  // ATR Multiplier SL (M1 Optimal)
input double                 InpAtrTpMult         = 2.5;                  // ATR Multiplier TP
input int                    InpMinSlPoints       = 100;                  // Batas Bawah SL M1 (Points, 0 = Off)
input int                    InpMaxSlPoints       = 240;                  // Batas Atas SL M1 (Points, 0 = Off)
input int                    InpSlPoints          = 120;                  // Fixed SL (Points, jika ATR = false)
input int                    InpTpPoints          = 200;                  // Fixed TP (Points, jika ATR = false)
input bool                   InpUseBreakEven      = true;                 // Auto Break-Even Cepat
input double                 InpAtrBeTriggerMult  = 1.6;                  // Auto-ATR: Pemicu Break-Even (x ATR)
input double                 InpAtrBeLockMult     = 0.30;                 // Auto-ATR: Kunci Profit Break-Even (x ATR)
input int                    InpBeTriggerPts      = 120;                  // Fixed: Pemicu Break-Even (Points, jika AutoATR=false)
input int                    InpBeLockPts         = 25;                   // Fixed: Lock Profit Break-Even (Points, jika AutoATR=false)
input int                    InpCooldownSec       = 3;                    // Jeda Setelah Close Sebelum Entry Baru (Detik)
input int                    InpLossLockBars      = 8;                    // Kunci Arah Sama Setelah Kena SL (Bar, 0=Off)
input bool                   InpResetWaveOnSL     = true;                 // Reset Kunci Gelombang EMA50 Jika Trade Kena SL (Tetap Ikut Jeda LossLock)
input bool                   InpResetWaveOnOppRibbon = true;              // Reset Kunci Gelombang Jika Harga & Awan Sempat Balik di Seberang EMA50
input bool                   InpUseLossStreakBrake= false;                // Rem Otomatis Saat Kena Loss Beruntun (Anti-Sideways)
input int                    InpLossStreakTrigger = 2;                    // Rem: Jumlah SL Beruntun Pemicu Jeda
input int                    InpLossStreakBars    = 12;                   // Rem: Jeda Dasar Semua Arah (Bar, naik 2x-3x jika lanjut)
input double                 InpLossStreakMinAdx  = 22.0;                 // Rem: Minimal ADX Lebih Ketat Selama Mode Rem
input int                    InpMaxSpreadPts      = 45;                   // Maksimal Spread Entry (Points, 0 = Off)
input double                 InpMaxSpreadAtrPct   = 0.0;                  // Maksimal Spread (% dari ATR, 0 = Off)
input bool                   InpAccountWideDailyLimit = true;             // Batas Harian Lintas Semua Pair EA
input double                 InpDailyMaxLossPct   = 15.0;                 // Batas Rugi Harian (% Balance, 0 = Off)
input double                 InpDailyProfitGoalPct = 0.0;                 // Target Profit Harian (% Balance, 0 = Off)
input ulong                  InpMagicNumber       = 202688;               // Magic Number EA
input string                 InpTradeComment      = "RobotTradet";        // Komentar Order

//--- Group 4: Filter Jam & Hari Trading (Anti-Gross Loss Jam Sepi)
input group "=== 4. Filter Jam & Hari Trading ==="
input bool                   InpUseTimeFilter     = false;                // Aktifkan Filter Jam Entry (2 Sesi Terbaik)
input ENUM_TIME_REF          InpTimeReference     = TIME_REF_SERVER;      // Acuan Waktu (Server = Sama di Tester & Live)
input int                    InpStartHour         = 1;                    // Sesi 1: Jam Mulai Entry (0-23)
input int                    InpStartMinute       = 0;                    // Sesi 1: Menit Mulai (0-59)
input int                    InpEndHour           = 6;                    // Sesi 1: Jam Selesai Entry (0-23)
input int                    InpEndMinute         = 30;                   // Sesi 1: Menit Selesai (0-59)
input bool                   InpUseSession2       = true;                 // Aktifkan Sesi 2 (Overlap / New York)
input int                    InpStartHour2        = 15;                   // Sesi 2: Jam Mulai Entry (0-23)
input int                    InpStartMinute2      = 30;                   // Sesi 2: Menit Mulai (0-59)
input int                    InpEndHour2          = 19;                   // Sesi 2: Jam Selesai Entry (0-23)
input int                    InpEndMinute2        = 30;                   // Sesi 2: Menit Selesai (0-59)
input bool                   InpSkipMonday        = false;                // Lewati Entry Hari Senin (Opsional)
input bool                   InpSkipFridayLate    = false;                // Hindari Entry Jumat Malam >= 18:00 (Opsional)
input bool                   InpAllowSessionRetest= false;                // Izinkan Entry Retest EMA50 Jika Flip Awal di Luar Jam Sesi

//--- Group 5: Visual Indikator & Dashboard (TradingView)
input group "=== 5. Visual Indikator & Dashboard (TradingView) ==="
input ENUM_TV_THEME          InpChartTheme        = TV_THEME_DARK;        // Tema Chart ala TradingView
input bool                   InpShowVisuals       = true;                 // Tampilkan EMA Ribbon, VWAP, Watermark & Sinyal
input bool                   InpShowSignalLabels  = false;                // Tampilkan Label Teks BUY/SELL di Chart
input int                    InpRibbonOpacity     = 35;                   // Transparansi EMA 8-21 Ribbon Cloud (0-100)
input bool                   InpShowWatermark     = true;                 // Tampilkan Watermark Simbol & TF ala TradingView
input bool                   InpShowDashboard     = true;                 // Tampilkan Dashboard HUD
input bool                   InpShowLotButtons    = true;                 // Tampilkan Tombol +/- Lot & AUTO/MANUAL di Dashboard
input ENUM_DASH_POS          InpDashPos           = DASH_TOP_LEFT;        // Posisi Dashboard (Kiri Atas)

//--- Constants
const string BG_CANVAS_NAME   = "RobotTradet_BG";
const string DASH_CANVAS_NAME = "RobotTradet_Dash";
const string BTN_LOT_MODE     = "RobotTradet_Btn_Mode";
const string BTN_LOT_MINUS    = "RobotTradet_Btn_Minus";
const string BTN_LOT_PLUS     = "RobotTradet_Btn_Plus";
#define MAX_TICK_RING 8

//--- Structures
struct PosTrack
{
   ulong  ticket;
   long   posId;
   double estCommRT;
   double peakMoney;
   double peakPts;
   bool   snapArmed;
   bool   closePending;
   ulong  closeSentMs;
   uint   closeReqId;
   ulong  triggerUs;
   ulong  beSentMs;
   ulong  slInitSentMs;
};

struct SignalEval
{
   bool   valid;
   int    buyScore;
   int    sellScore;
   bool   buyPatternOk;
   bool   sellPatternOk;
   bool   buyGatesOk;
   bool   sellGatesOk;
   int    triggerDir; // 1 = BUY, -1 = SELL, 0 = NONE
   double atr;
   double ema50;
   double adx;
   double rsi;
   int    htfTrend;   // 1 = BULL, -1 = BEAR, 0 = NEUTRAL
   int    vwapBias;   // 1 = ABOVE, -1 = BELOW
   int    waveSyncDir;// 1 / -1 jika harga sudah jauh melewati EMA 50
   bool   oppRibbonReset; // true jika harga & awan sempat balik di seberang EMA 50
   double erVal;      // Kaufman Efficiency Ratio (0..1)
   int    e50Crosses; // Jumlah whipsaw cross EMA 50
   string patternName;
   string waitReason;
};

//--- Cached Symbol & Environment State
double               gPoint       = 0.00001;
double               gInvPoint    = 100000.0;
int                  gDigits      = 5;
double               gMinLot      = 0.01;
double               gMaxLot      = 100.0;
double               gStepLot     = 0.01;
int                  gLotDigits   = 2;
bool                 gIsTester    = false;
string               gAccCurrency = "USD";
double               gInitAccountBalance = 0.0;
ENUM_ORDER_TYPE_FILLING gFillingMode = ORDER_FILLING_IOC;
ENUM_TIMEFRAMES      gEffHtf      = PERIOD_M15;

//--- Indicator Handles
int hEmaFast = INVALID_HANDLE;
int hEmaMid  = INVALID_HANDLE;
int hEmaSlow = INVALID_HANDLE;
int hAtr     = INVALID_HANDLE;
int hRsi     = INVALID_HANDLE;
int hMacd    = INVALID_HANDLE;
int hAdx     = INVALID_HANDLE;
int hHtfFast = INVALID_HANDLE;
int hHtfSlow = INVALID_HANDLE;

//--- Fast Execution & Tracking State
PosTrack gTracks[];
double   gTickBids[MAX_TICK_RING];
int      gTickCount          = 0;

bool     gEntryInFlight      = false;
ulong    gEntrySentMs        = 0;
uint     gEntryReqId         = 0;
ulong    gEntryTriggerUs     = 0;

int      gArmedDir           = 0;
int      gArmedScore         = 0;
double   gArmedAtr           = 0.0;
double   gArmedEma50         = 0.0;
string   gArmedReason        = "";
datetime gArmedExpireTime    = 0;

int      gEma50WaveState     = 0; // 1 = Gelombang Bull EMA50, -1 = Gelombang Bear EMA50
bool     gWaveSynced         = false;

datetime gLastBarTime        = 0;
datetime gLastSignalBarTime  = 0;
datetime gLastEntryBarTime   = 0;
datetime gLastCloseTime      = 0;
uint     gLastLogThrottleMs  = 0;
string   gLastBlockReason    = "";
datetime gLastBlockTime      = 0;
int      gLastLossDir        = 0;
datetime gLastLossBarTime    = 0;
int      gConsecLossCount    = 0;
datetime gLastLossAnyBarTime = 0;

//--- Cached Live ATR & EMA untuk Runner / Auto-ATR (Zero Tick CopyBuffer)
double   gLiveAtr            = 0.0;
double   gLiveEma8           = 0.0;
double   gLiveEma21          = 0.0;
double   gLiveEma50          = 0.0;
double   gLiveClose1         = 0.0;

//--- O(1) VWAP Cache
datetime gVwapCacheDay       = 0;
datetime gVwapCacheBar1Time  = 0;
double   gVwapCacheSumPV1    = 0.0;
double   gVwapCacheSumV1     = 0.0;

//--- Latency & Daily Stats
double   gLastCloseDispMs    = 0.0;
double   gLastCloseFillMs    = 0.0;
double   gAvgCloseFillMs     = 0.0;
int      gCloseFillCount     = 0;
double   gLastEntryDispMs    = 0.0;

datetime gStatsDay           = 0;
int      gTodayTrades        = 0;
int      gTodayWins          = 0;
int      gTodayLosses        = 0;
double   gTodayNetPL         = 0.0;
double   gDayStartBalance    = 0.0;

//--- Live HUD Snapshot
SignalEval gLastEval;
double     gHudPosNetMoney   = 0.0;
double     gHudPosNetPts     = 0.0;
double     gHudPosPeakMoney  = 0.0;
double     gHudPosTargetMoney= 1.20;
bool       gHudPosSnapArmed  = false;
bool       gHudHasPos        = false;
int        gHudPosDir        = 0;
int        gHudSpreadPts     = 0;

//--- Visual Canvas State
CCanvas gBgCanvas;
CCanvas gDashCanvas;
bool    gBgCreated           = false;
bool    gDashCreated         = false;
bool    gVisualReady         = false;
int     gLastChartW          = 0;
int     gLastChartH          = 0;
int     gLastDashW           = 0;
int     gLastDashH           = 0;
uint    gLastVisualDrawMs    = 0;
uint    gLastChartEventMs    = 0;
bool    gScrollDirty         = false;
bool    gTimerFast           = false;
bool    gNeedOverlayRedraw   = true;

//--- Interactive Chart Lot Control State
bool    gManualLotOverride   = false;
double  gManualLotValue      = 0.01;
double  gLastDisplayedLot    = 0.01;
bool    gLotButtonsCreated   = false;

//--- Forward Declarations
void RenderAllVisuals(bool forceRedraw);
void RenderOnChartChange();
void RenderDashboard();
void DestroyLotButtons();
void HandleLotButtonClick(const string btnName);
string FormatAccMoney(double val, bool showSign = false);

//+------------------------------------------------------------------+
//| Helper: Cek apakah visual chart diaktifkan                       |
//+------------------------------------------------------------------+
bool IsVisualEnabled()
{
   return (!gIsTester || (bool)MQLInfoInteger(MQL_VISUAL_MODE));
}

//+------------------------------------------------------------------+
//| Helper: Timestamp aktif                                          |
//+------------------------------------------------------------------+
datetime NowTimestamp()
{
   return gIsTester ? TimeCurrent() : TimeLocal();
}

//+------------------------------------------------------------------+
//| Helper: Throttle log agar tidak spam                             |
//+------------------------------------------------------------------+
void LogThrottled(const string msg)
{
   uint now = GetTickCount();
   if(gLastLogThrottleMs == 0 || (now - gLastLogThrottleMs) >= 10000)
   {
      Print(msg);
      gLastLogThrottleMs = now;
   }
}

//+------------------------------------------------------------------+
//| Helper: Deteksi Filling Mode Broker Otomatis                     |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING DetectFillingMode(const string sym)
{
   long fillingFlags = SymbolInfoInteger(sym, SYMBOL_FILLING_MODE);
   ENUM_SYMBOL_TRADE_EXECUTION execMode = (ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(sym, SYMBOL_TRADE_EXEMODE);

   bool hasFok = ((fillingFlags & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK);
   bool hasIoc = ((fillingFlags & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC);

   if(execMode == SYMBOL_TRADE_EXECUTION_MARKET)
   {
      if(hasIoc) return ORDER_FILLING_IOC;
      if(hasFok) return ORDER_FILLING_FOK;
      return ORDER_FILLING_RETURN;
   }

   if(hasFok) return ORDER_FILLING_FOK;
   if(hasIoc) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| Helper: Rotasi Filling Mode Saat Terjadi INVALID_FILL            |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING RotateFillingMode(ENUM_ORDER_TYPE_FILLING cur)
{
   if(cur == ORDER_FILLING_IOC) return ORDER_FILLING_FOK;
   if(cur == ORDER_FILLING_FOK) return ORDER_FILLING_RETURN;
   return ORDER_FILLING_IOC;
}

//+------------------------------------------------------------------+
//| Helper: Resolve Higher Timeframe Otomatis > Chart Timeframe      |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES ResolveHigherTimeframe(ENUM_TIMEFRAMES chartTf, ENUM_TIMEFRAMES reqHtf)
{
   if(PeriodSeconds(reqHtf) > PeriodSeconds(chartTf))
      return reqHtf;

   switch(chartTf)
   {
      case PERIOD_M1:  return PERIOD_M5;
      case PERIOD_M2:  return PERIOD_M10;
      case PERIOD_M3:  return PERIOD_M15;
      case PERIOD_M4:  return PERIOD_M15;
      case PERIOD_M5:  return PERIOD_M15;
      case PERIOD_M6:  return PERIOD_M30;
      case PERIOD_M10: return PERIOD_M30;
      case PERIOD_M12: return PERIOD_H1;
      case PERIOD_M15: return PERIOD_H1;
      case PERIOD_M20: return PERIOD_H1;
      case PERIOD_M30: return PERIOD_H4;
      case PERIOD_H1:  return PERIOD_H4;
      case PERIOD_H2:  return PERIOD_H8;
      case PERIOD_H3:  return PERIOD_H12;
      case PERIOD_H4:  return PERIOD_D1;
      case PERIOD_H6:  return PERIOD_D1;
      case PERIOD_H8:  return PERIOD_D1;
      case PERIOD_H12: return PERIOD_D1;
      case PERIOD_D1:  return PERIOD_W1;
      default:         return PERIOD_D1;
   }
}

//+------------------------------------------------------------------+
//| Helper: Cek Magic Number yang Dikelola                           |
//+------------------------------------------------------------------+
bool IsManagedMagic(ulong magic, bool includeManual)
{
   if(magic == InpMagicNumber) return true;
   if(includeManual && magic == 0) return true;
   return false;
}

//+------------------------------------------------------------------+
//| Helper: Hitung Posisi Terbuka EA pada Simbol Ini                 |
//+------------------------------------------------------------------+
int CountOpenPositions(int dirFilter = 0, bool includeManual = false)
{
   int count = 0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(!IsManagedMagic((ulong)PositionGetInteger(POSITION_MAGIC), includeManual)) continue;

      ENUM_POSITION_TYPE pType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(dirFilter == 1 && pType != POSITION_TYPE_BUY)  continue;
      if(dirFilter == -1 && pType != POSITION_TYPE_SELL) continue;
      count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Helper: Hitung Total Posisi EA di Akun (Semua Pair)              |
//+------------------------------------------------------------------+
int CountAccountManagedPositions()
{
   int count = 0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!IsManagedMagic((ulong)PositionGetInteger(POSITION_MAGIC), InpCloseManualPos)) continue;
      count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| Helper: Slot Pair Aktif yang Diizinkan Berdasarkan Modal         |
//+------------------------------------------------------------------+
int GetAllowedAccountSlots()
{
   int maxCap = MathMax(1, InpMaxAccountPositions);
   if(!InpAutoPairSlots) return maxCap;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double baseSlot = (InpBalancePerPairSlot > 0.0)
                     ? InpBalancePerPairSlot
                     : MathMax(10.0, (gInitAccountBalance > 0.0 ? gInitAccountBalance : bal));
   int slots = (int)MathFloor(bal / MathMax(10.0, baseSlot));
   return MathMax(1, MathMin(maxCap, slots));
}

//+------------------------------------------------------------------+
//| Helper: Floating P/L Posisi EA (Sesuai Scope Batas Harian)       |
//+------------------------------------------------------------------+
double GetAccountManagedFloatingPL()
{
   double sum = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!InpAccountWideDailyLimit && PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(!IsManagedMagic((ulong)PositionGetInteger(POSITION_MAGIC), InpCloseManualPos)) continue;

      sum += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return sum;
}

//+------------------------------------------------------------------+
//| Helper: Muat Statistik Trade Hari Ini dari History               |
//+------------------------------------------------------------------+
void LoadDailyStats()
{
   datetime nowSrv = TimeCurrent();
   datetime dayStart = nowSrv - (nowSrv % 86400);

   gStatsDay        = dayStart;
   gTodayTrades     = 0;
   gTodayWins       = 0;
   gTodayLosses     = 0;
   gTodayNetPL      = 0.0;
   gDayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);

   if(!HistorySelect(dayStart, nowSrv + 60)) return;

   int totalDeals = HistoryDealsTotal();
   for(int i = 0; i < totalDeals; i++)
   {
      ulong dealTicket = HistoryDealGetTicket(i);
      if(dealTicket == 0) continue;

      if(!InpAccountWideDailyLimit && HistoryDealGetString(dealTicket, DEAL_SYMBOL) != _Symbol) continue;
      ulong dMagic = (ulong)HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
      if(!IsManagedMagic(dMagic, InpCloseManualPos)) continue;

      ENUM_DEAL_ENTRY dEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
      if(dEntry != DEAL_ENTRY_OUT && dEntry != DEAL_ENTRY_INOUT) continue;

      double net = HistoryDealGetDouble(dealTicket, DEAL_PROFIT)
                 + HistoryDealGetDouble(dealTicket, DEAL_SWAP)
                 + HistoryDealGetDouble(dealTicket, DEAL_COMMISSION)
                 + HistoryDealGetDouble(dealTicket, DEAL_FEE);

      gTodayTrades++;
      gTodayNetPL += net;
      if(net >= 0.0) gTodayWins++;
      else           gTodayLosses++;
   }

   // Adjust opening balance estimate for daily limit checks
   if(gDayStartBalance > gTodayNetPL)
      gDayStartBalance -= gTodayNetPL;
}

//+------------------------------------------------------------------+
//| Helper: Pastikan Hari Statistik Tersinkron                       |
//+------------------------------------------------------------------+
void CheckNewStatsDay()
{
   datetime nowSrv = TimeCurrent();
   datetime dayStart = nowSrv - (nowSrv % 86400);
   if(dayStart != gStatsDay && nowSrv > 0)
   {
      LoadDailyStats();
      gConsecLossCount    = 0;
      gLastLossAnyBarTime = 0;
   }
}

//+------------------------------------------------------------------+
//| Helper: Cek Batas Rugi / Target Profit Harian                    |
//+------------------------------------------------------------------+
bool IsDailyCircuitTripped(string &reasonOut)
{
   CheckNewStatsDay();
   double refBal = (gDayStartBalance > 0.0) ? gDayStartBalance : AccountInfoDouble(ACCOUNT_BALANCE);
   if(refBal <= 0.0) return false;

   double totalDayPL = gTodayNetPL + GetAccountManagedFloatingPL();

   if(InpDailyMaxLossPct > 0.0)
   {
      double maxLoss = refBal * (InpDailyMaxLossPct / 100.0);
      if(totalDayPL <= -maxLoss)
      {
         reasonOut = StringFormat("Batas Rugi Harian Tercapai (%.2f / -%.2f)", totalDayPL, maxLoss);
         return true;
      }
   }

   if(InpDailyProfitGoalPct > 0.0)
   {
      double goalProfit = refBal * (InpDailyProfitGoalPct / 100.0);
      if(gTodayNetPL >= goalProfit)
      {
         reasonOut = StringFormat("Target Profit Harian Tercapai (+%.2f / +%.2f)", gTodayNetPL, goalProfit);
         return true;
      }
   }

   return false;
}

//+------------------------------------------------------------------+
//| Helper: Cek Jam Trading Aktif                                    |
//+------------------------------------------------------------------+
bool IsTimeInWindow(int curMin, int sH, int sM, int eH, int eM)
{
   int startMin = MathMax(0, MathMin(23, sH)) * 60 + MathMax(0, MathMin(59, sM));
   int endMin   = MathMax(0, MathMin(23, eH)) * 60 + MathMax(0, MathMin(59, eM));
   if(startMin == endMin) return true;
   if(startMin < endMin)
      return (curMin >= startMin && curMin < endMin);
   return (curMin >= startMin || curMin < endMin);
}

bool IsWithinTradingHours()
{
   datetime refTime = (InpTimeReference == TIME_REF_WIB && !gIsTester)
                      ? (TimeGMT() + 7 * 3600)
                      : TimeCurrent();

   MqlDateTime dt;
   TimeToStruct(refTime, dt);

   if(InpSkipMonday && dt.day_of_week == 1)
      return false;
   if(InpSkipFridayLate && dt.day_of_week == 5 && dt.hour >= 18)
      return false;

   if(!InpUseTimeFilter) return true;

   int  curMin = dt.hour * 60 + dt.min;
   bool inS1   = IsTimeInWindow(curMin, InpStartHour, InpStartMinute, InpEndHour, InpEndMinute);
   bool inS2   = InpUseSession2 && IsTimeInWindow(curMin, InpStartHour2, InpStartMinute2, InpEndHour2, InpEndMinute2);
   return (inS1 || inS2);
}

//+------------------------------------------------------------------+
//| Helper: Cek Kesiapan Koneksi & Izin Trading                      |
//+------------------------------------------------------------------+
bool IsTradeReady(bool forCloseOnly, bool isBuyEntry = true)
{
   if(!gIsTester)
   {
      if(!TerminalInfoInteger(TERMINAL_CONNECTED))     return false;
      if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;

   ENUM_SYMBOL_TRADE_MODE mode = (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(mode == SYMBOL_TRADE_MODE_DISABLED) return false;
   if(forCloseOnly) return true;

   if(mode == SYMBOL_TRADE_MODE_FULL) return true;
   if(mode == SYMBOL_TRADE_MODE_LONGONLY  && isBuyEntry)  return true;
   if(mode == SYMBOL_TRADE_MODE_SHORTONLY && !isBuyEntry) return true;
   return false;
}

//+------------------------------------------------------------------+
//| Helper: Ring Buffer Tick Untuk Konfirmasi Momentum               |
//+------------------------------------------------------------------+
void PushTickBid(double bid)
{
   if(bid <= 0.0) return;
   if(gTickCount > 0 && MathAbs(bid - gTickBids[0]) < (gPoint * 0.25))
      return;

   for(int i = MAX_TICK_RING - 1; i > 0; i--)
      gTickBids[i] = gTickBids[i - 1];
   gTickBids[0] = bid;
   if(gTickCount < MAX_TICK_RING)
      gTickCount++;
}

bool CheckTickMomentum(bool isBuy)
{
   int need = MathMax(2, MathMin(MAX_TICK_RING, InpTickConfirmCount));
   if(gTickCount < need) return false;

   bool netAlign = isBuy ? (gTickBids[0] > gTickBids[need - 1]) : (gTickBids[0] < gTickBids[need - 1]);
   bool stepOk   = isBuy ? (gTickBids[0] >= gTickBids[1])       : (gTickBids[0] <= gTickBids[1]);
   return (netAlign && stepOk);
}

//+------------------------------------------------------------------+
//| Helper: Cari atau Buat Track Posisi                              |
//+------------------------------------------------------------------+
int FindTrackIndex(ulong ticket)
{
   int n = ArraySize(gTracks);
   for(int i = 0; i < n; i++)
   {
      if(gTracks[i].ticket == ticket)
         return i;
   }
   return -1;
}

double EstimateRoundTurnCommission(long posId, double volume)
{
   if(InpEstCommPerLot > 0.0)
      return InpEstCommPerLot * volume;

   double entryComm = 0.0;
   if(posId > 0 && HistorySelectByPosition(posId))
   {
      int deals = HistoryDealsTotal();
      for(int d = 0; d < deals; d++)
      {
         ulong dTicket = HistoryDealGetTicket(d);
         if(dTicket == 0) continue;
         entryComm += MathAbs(HistoryDealGetDouble(dTicket, DEAL_COMMISSION));
      }
   }
   // Asumsikan exit commission sama dengan entry commission
   return entryComm * 2.0;
}

int EnsureTrackForPosition(ulong ticket, long posId, double volume)
{
   int idx = FindTrackIndex(ticket);
   if(idx >= 0) return idx;

   int n = ArraySize(gTracks);
   ArrayResize(gTracks, n + 1);
   gTracks[n].ticket       = ticket;
   gTracks[n].posId        = posId;
   gTracks[n].estCommRT    = EstimateRoundTurnCommission(posId, volume);
   gTracks[n].peakMoney    = 0.0;
   gTracks[n].peakPts      = 0.0;
   gTracks[n].snapArmed    = false;
   gTracks[n].closePending = false;
   gTracks[n].closeSentMs  = 0;
   gTracks[n].closeReqId   = 0;
   gTracks[n].triggerUs    = 0;
   gTracks[n].beSentMs     = 0;
   gTracks[n].slInitSentMs = 0;
   return n;
}

void PruneClosedTracks()
{
   int n = ArraySize(gTracks);
   for(int i = n - 1; i >= 0; i--)
   {
      if(!PositionSelectByTicket(gTracks[i].ticket))
      {
         int last = ArraySize(gTracks) - 1;
         if(i < last)
            gTracks[i] = gTracks[last];
         ArrayResize(gTracks, last);
      }
   }
}

//+------------------------------------------------------------------+
//| Eksekusi Close Super Cepat (Async / Sync Direct MqlTradeRequest) |
//+------------------------------------------------------------------+
bool SendUltraFastClose(ulong ticket,
                        ENUM_POSITION_TYPE posType,
                        double volume,
                        const MqlTick &tick,
                        int trackIdx,
                        const string reasonTag)
{
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.position     = ticket;
   req.symbol       = _Symbol;
   req.volume       = volume;
   req.type         = (posType == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price        = (posType == POSITION_TYPE_BUY) ? tick.bid : tick.ask;
   req.deviation    = (ulong)MathMax(0, InpSlippagePts);
   req.magic        = InpMagicNumber;
   req.type_filling = gFillingMode;
   req.comment      = "FastClose:" + reasonTag;

   if(req.price <= 0.0) return false;

   ulong tStartUs = GetMicrosecondCount();
   if(trackIdx >= 0)
      gTracks[trackIdx].triggerUs = tStartUs;

   if(InpUseAsyncExec && !gIsTester)
   {
      if(OrderSendAsync(req, res))
      {
         gLastCloseDispMs = (double)(GetMicrosecondCount() - tStartUs) / 1000.0;
         if(trackIdx >= 0)
         {
            gTracks[trackIdx].closePending = true;
            gTracks[trackIdx].closeReqId   = res.request_id;
            gTracks[trackIdx].closeSentMs  = GetTickCount64();
         }
         PrintFormat("FAST ASYNC CLOSE #%I64u (%s) | ReqID=%u | Dispatch=%.3f ms",
                     ticket, reasonTag, res.request_id, gLastCloseDispMs);
         return true;
      }
      PrintFormat("OrderSendAsync close gagal #%I64u (err=%d), fallback sync...", ticket, GetLastError());
   }

   // Synchronous ultra-fast fallback (atau mode Tester)
   for(int attempt = 0; attempt < 2; attempt++)
   {
      ZeroMemory(res);
      if(attempt > 0)
      {
         MqlTick freshTick;
         if(SymbolInfoTick(_Symbol, freshTick))
            req.price = (posType == POSITION_TYPE_BUY) ? freshTick.bid : freshTick.ask;
      }

      if(OrderSend(req, res))
      {
         if(res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL || res.retcode == TRADE_RETCODE_PLACED)
         {
            double elapsedMs = (double)(GetMicrosecondCount() - tStartUs) / 1000.0;
            gLastCloseDispMs = elapsedMs;
            gLastCloseFillMs = elapsedMs;
            PrintFormat("FAST SYNC CLOSE #%I64u (%s) | Exec=%.3f ms", ticket, reasonTag, elapsedMs);
            return true;
         }
      }

      if(res.retcode == TRADE_RETCODE_INVALID_FILL)
      {
         gFillingMode = RotateFillingMode(gFillingMode);
         req.type_filling = gFillingMode;
         continue;
      }
      if(res.retcode == TRADE_RETCODE_REQUOTE || res.retcode == TRADE_RETCODE_PRICE_CHANGED || res.retcode == TRADE_RETCODE_PRICE_OFF)
         continue;

      break;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Monitor Profit Tercepat (Dijalankan di Baris Pertama OnTick)     |
//+------------------------------------------------------------------+
void FastProfitMonitor(const MqlTick &tick)
{
   gHudHasPos       = false;
   gHudPosNetMoney  = 0.0;
   gHudPosNetPts    = 0.0;
   gHudPosPeakMoney = 0.0;
   gHudPosSnapArmed = false;
   gHudPosDir       = 0;

   int total = PositionsTotal();
   if(total <= 0)
   {
      if(ArraySize(gTracks) > 0) ArrayResize(gTracks, 0);
      return;
   }

   bool tradeReady = IsTradeReady(true);
   ulong nowMs = GetTickCount64();
   double accBal = AccountInfoDouble(ACCOUNT_BALANCE);

   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      ulong posMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(!IsManagedMagic(posMagic, InpCloseManualPos)) continue;

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      long   posId     = PositionGetInteger(POSITION_IDENTIFIER);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double volume    = PositionGetDouble(POSITION_VOLUME);
      double grossPL   = PositionGetDouble(POSITION_PROFIT);
      double swap      = PositionGetDouble(POSITION_SWAP);

      int idx = EnsureTrackForPosition(ticket, posId, volume);

      double closePrice = (posType == POSITION_TYPE_BUY) ? tick.bid : tick.ask;
      double profitPts  = (posType == POSITION_TYPE_BUY)
                          ? ((closePrice - openPrice) * gInvPoint)
                          : ((openPrice - closePrice) * gInvPoint);
      double netMoney   = grossPL + swap - gTracks[idx].estCommRT;

      if(profitPts > gTracks[idx].peakPts)
         gTracks[idx].peakPts = profitPts;
      if(netMoney > gTracks[idx].peakMoney)
         gTracks[idx].peakMoney = netMoney;

      double lotScale       = InpScaleTargetWithLot ? MathMax(1.0, volume / 0.01) : 1.0;
      double pctTargetMoney = (InpQuickProfitPct > 0.0 && accBal > 0.0) ? (accBal * InpQuickProfitPct / 100.0) : 0.0;
      double nomTargetMoney = (InpQuickProfitMoney > 0.0) ? (InpQuickProfitMoney * lotScale) : 0.0;
      double effQuickMoney  = (InpProfitCloseMode == PROFIT_TREND_RUNNER) ? 0.0 : ((nomTargetMoney > 0.0) ? nomTargetMoney : pctTargetMoney);
      double effMinNetMoney = (InpMinNetProfitMoney > 0.0) ? (InpMinNetProfitMoney * lotScale) : 0.0;

      double effMinPts   = GetEffMinNetPts();
      double effArmPts   = GetEffSnapArmPts();
      double effDropPts  = GetEffSnapDropPts();

      // Update HUD snapshot from the latest managed position
      if(!gHudHasPos)
      {
         gHudHasPos         = true;
         gHudPosNetMoney    = netMoney;
         gHudPosNetPts      = profitPts;
         gHudPosPeakMoney   = gTracks[idx].peakMoney;
         gHudPosTargetMoney = effQuickMoney;
         gHudPosSnapArmed   = gTracks[idx].snapArmed;
         gHudPosDir         = (posType == POSITION_TYPE_BUY) ? 1 : -1;
      }

      if(!InpAutoTrade || !tradeReady) continue;

      // Guard anti double-close saat async close masih diproses server (retry cepat 800ms)
      if(gTracks[idx].closePending)
      {
         if((nowMs - gTracks[idx].closeSentMs) < 800)
            continue;
         gTracks[idx].closePending = false;
      }

      bool aboveFloor = (netMoney > 0.0) &&
                        (profitPts >= effMinPts) &&
                        (effMinNetMoney <= 0.0 || netMoney >= effMinNetMoney);

      // 1. Cek Arm Peak-Snap Close
      if(InpProfitCloseMode == PROFIT_INSTANT_SCALP ||
         InpProfitCloseMode == PROFIT_PEAK_SNAP_ONLY ||
         InpProfitCloseMode == PROFIT_TREND_RUNNER)
      {
         if(!gTracks[idx].snapArmed && aboveFloor &&
            (effArmPts <= 0.0 || profitPts >= effArmPts))
         {
            gTracks[idx].snapArmed = true;
            if(gHudHasPos && gTracks[idx].ticket == ticket)
               gHudPosSnapArmed = true;
         }
      }

      bool   shouldClose = false;
      string closeReason = "";

      // 2. Cek Instant Target Profit (Hanya mode Scalp / Target)
      if(InpProfitCloseMode == PROFIT_INSTANT_SCALP || InpProfitCloseMode == PROFIT_TARGET_ONLY)
      {
         if(effQuickMoney > 0.0 && netMoney >= effQuickMoney && aboveFloor)
         {
            shouldClose = true;
            closeReason = StringFormat("Target%.0f", netMoney);
         }
         else if(InpQuickProfitPts > 0 && profitPts >= InpQuickProfitPts && aboveFloor)
         {
            shouldClose = true;
            closeReason = StringFormat("Target%.0fpts", profitPts);
         }
      }

      // 3. Cek Peak-Snap Close (Amankan Profit Begitu Mulai Retrace Tajam)
      if(!shouldClose && (InpProfitCloseMode == PROFIT_INSTANT_SCALP ||
                          InpProfitCloseMode == PROFIT_PEAK_SNAP_ONLY ||
                          InpProfitCloseMode == PROFIT_TREND_RUNNER))
      {
         if(gTracks[idx].snapArmed && aboveFloor)
         {
            double dropPts = gTracks[idx].peakPts - profitPts;
            double dropPct = (gTracks[idx].peakMoney > 0.0)
                             ? ((gTracks[idx].peakMoney - netMoney) / gTracks[idx].peakMoney * 100.0)
                             : 0.0;

            if(effDropPts > 0.0 && dropPts >= effDropPts)
            {
               shouldClose = true;
               closeReason = StringFormat("SnapDrop%.0fp", dropPts);
            }
            else if(InpSnapDropPct > 0.0 && dropPct >= InpSnapDropPct)
            {
               shouldClose = true;
               closeReason = StringFormat("SnapDrop%.0f%%", dropPct);
            }
         }
      }

      if(shouldClose)
         SendUltraFastClose(ticket, posType, volume, tick, idx, closeReason);
   }

   PruneClosedTracks();
}

//+------------------------------------------------------------------+
//| Refresh Cache ATR & EMA8/21 (Sekali per Bar Baru)                |
//+------------------------------------------------------------------+
void RefreshLiveMarketCache()
{
   double a[], e8[], e21[], e50[];
   ArraySetAsSeries(a,   true);
   ArraySetAsSeries(e8,  true);
   ArraySetAsSeries(e21, true);
   ArraySetAsSeries(e50, true);

   if(CopyBuffer(hAtr,     0, 1, 1, a)   >= 1 && a[0] > 0.0)   gLiveAtr   = a[0];
   if(CopyBuffer(hEmaFast, 0, 1, 1, e8)  >= 1 && e8[0] > 0.0)  gLiveEma8  = e8[0];
   if(CopyBuffer(hEmaMid,  0, 1, 1, e21) >= 1 && e21[0] > 0.0) gLiveEma21 = e21[0];
   if(CopyBuffer(hEmaSlow, 0, 1, 1, e50) >= 1 && e50[0] > 0.0) gLiveEma50 = e50[0];
   double c1 = iClose(_Symbol, _Period, 1);
   if(c1 > 0.0) gLiveClose1 = c1;
}

double GetEffMinNetPts()
{
   if(InpAutoAtrScale && gLiveAtr > 0.0)
      return MathMax(10.0, (gLiveAtr * 0.35) * gInvPoint);
   return (double)InpMinNetProfitPts;
}

double GetEffSnapArmPts()
{
   if(InpAutoAtrScale && gLiveAtr > 0.0)
      return MathMax(25.0, (gLiveAtr * InpAtrSnapArmMult) * gInvPoint);
   return (double)InpSnapArmPts;
}

double GetEffSnapDropPts()
{
   if(InpAutoAtrScale && gLiveAtr > 0.0)
      return MathMax(15.0, (gLiveAtr * InpAtrSnapDropMult) * gInvPoint);
   return (double)InpSnapDropPts;
}

double GetEffBeTriggerPts()
{
   if(InpAutoAtrScale && gLiveAtr > 0.0)
      return MathMax(20.0, (gLiveAtr * InpAtrBeTriggerMult) * gInvPoint);
   return (double)InpBeTriggerPts;
}

double GetEffBeLockPts()
{
   if(InpAutoAtrScale && gLiveAtr > 0.0)
      return MathMax(5.0, (gLiveAtr * InpAtrBeLockMult) * gInvPoint);
   return (double)InpBeLockPts;
}

//+------------------------------------------------------------------+
//| Runner: Auto-Close Profit Saat Awan EMA 8-21 Berbalik Warna      |
//+------------------------------------------------------------------+
void CheckRibbonFlipProfitExit(const MqlTick &tick)
{
   if(!InpAutoTrade || InpProfitCloseMode != PROFIT_TREND_RUNNER || !InpExitOnRibbonFlip) return;
   if(gLiveEma8 <= 0.0 || gLiveEma21 <= 0.0 || gLiveClose1 <= 0.0) return;
   if(PositionsTotal() <= 0 || !IsTradeReady(true)) return;

   double minNetPts = GetEffMinNetPts();
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      ulong posMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(!IsManagedMagic(posMagic, InpCloseManualPos)) continue;

      int idx = FindTrackIndex(ticket);
      if(idx >= 0 && gTracks[idx].closePending) continue;

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double volume    = PositionGetDouble(POSITION_VOLUME);
      double netMoney  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP)
                         - (idx >= 0 ? gTracks[idx].estCommRT : 0.0);

      double closePrice = (posType == POSITION_TYPE_BUY) ? tick.bid : tick.ask;
      double profitPts  = (posType == POSITION_TYPE_BUY)
                          ? ((closePrice - openPrice) * gInvPoint)
                          : ((openPrice - closePrice) * gInvPoint);

      if(netMoney <= 0.0 || profitPts < minNetPts) continue;

      bool exitBuy  = (posType == POSITION_TYPE_BUY)  && (gLiveEma8 < gLiveEma21) && (gLiveClose1 < gLiveEma21);
      bool exitSell = (posType == POSITION_TYPE_SELL) && (gLiveEma8 > gLiveEma21) && (gLiveClose1 > gLiveEma21);

      if(exitBuy || exitSell)
         SendUltraFastClose(ticket, posType, volume, tick, idx, "RibbonExit");
   }
}

//+------------------------------------------------------------------+
//| Auto Pasang Hard SL Awal pada Posisi Manual (Magic=0, SL=0)      |
//+------------------------------------------------------------------+
void EnsureManualHardSL(const MqlTick &tick)
{
   if(!InpCloseManualPos || !InpAutoSlManualPos || !InpUseHardSL) return;
   if(PositionsTotal() <= 0 || !IsTradeReady(true)) return;

   if((InpUseAtrSlTp || InpUseEma50SL) && (gLiveAtr <= 0.0 || gLiveEma50 <= 0.0))
      RefreshLiveMarketCache();

   double stopsDist  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * gPoint;
   double freezeDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * gPoint;
   double minGap     = MathMax(stopsDist + 10.0 * gPoint, gPoint * 10.0);
   double effBeTrig  = InpUseBreakEven ? GetEffBeTriggerPts() : 0.0;
   ulong  nowMs      = GetTickCount64();

   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != 0) continue;

      double curSL = PositionGetDouble(POSITION_SL);
      if(curSL > 0.0) continue;

      long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
      double volume = PositionGetDouble(POSITION_VOLUME);
      int    idx    = EnsureTrackForPosition(ticket, posId, volume);
      if(idx >= 0 && gTracks[idx].closePending) continue;
      if(!gIsTester && idx >= 0 && gTracks[idx].slInitSentMs > 0 && (nowMs - gTracks[idx].slInitSentMs) < 1500) continue;

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool   isBuy     = (posType == POSITION_TYPE_BUY);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curTP     = PositionGetDouble(POSITION_TP);
      if(openPrice <= 0.0) continue;

      if(freezeDist > 0.0 && curTP > 0.0 &&
         ((isBuy && (curTP - tick.bid) <= freezeDist) ||
          (!isBuy && (tick.ask - curTP) <= freezeDist)))
         continue;

      // Jika sudah mencapai area Break-Even, biarkan ManageBreakEven langsung mengunci profit
      if(effBeTrig > 0.0)
      {
         double profitPts = isBuy ? ((tick.bid - openPrice) * gInvPoint)
                                  : ((openPrice - tick.ask) * gInvPoint);
         if(profitPts >= effBeTrig) continue;
      }

      double slDist = (InpUseAtrSlTp && gLiveAtr > 0.0) ? (gLiveAtr * InpAtrSlMult) : (InpSlPoints * gPoint);
      if(InpUseEma50SL && gLiveEma50 > 0.0 && gLiveAtr > 0.0)
      {
         double structSlDist = isBuy ? (openPrice - (gLiveEma50 - 0.55 * gLiveAtr))
                                     : ((gLiveEma50 + 0.55 * gLiveAtr) - openPrice);
         if(structSlDist > (20.0 * gPoint))
            slDist = structSlDist;
      }

      if(InpAutoAtrScale && gLiveAtr > 0.0)
      {
         slDist = MathMax(slDist, gLiveAtr * 0.80);
         slDist = MathMin(slDist, gLiveAtr * 3.00);
      }
      else
      {
         if(InpMinSlPoints > 0) slDist = MathMax(slDist, InpMinSlPoints * gPoint);
         if(InpMaxSlPoints > 0) slDist = MathMin(slDist, InpMaxSlPoints * gPoint);
      }

      // Hard Risk-Cap SL: selaras dengan SendUltraFastEntry
      if(InpMaxSlBalancePct > 0.0)
      {
         double bal       = AccountInfoDouble(ACCOUNT_BALANCE);
         double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
         double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
         if(bal > 0.0 && tickSize > 0.0 && tickValue > 0.0 && volume > 0.0)
         {
            double maxMoneyRisk  = bal * (InpMaxSlBalancePct / 100.0);
            double moneyPerPrice = (tickValue / tickSize) * volume;
            if(moneyPerPrice > 0.0)
            {
               double maxSlDistByRisk = maxMoneyRisk / moneyPerPrice;
               if(slDist > maxSlDistByRisk)
                  slDist = maxSlDistByRisk;
            }
         }
      }

      if(slDist <= 0.0) continue;

      double candSL = isBuy ? (openPrice - slDist) : (openPrice + slDist);
      if(isBuy)
      {
         double maxAllowedSL = tick.bid - minGap;
         if(candSL > maxAllowedSL) candSL = maxAllowedSL;
      }
      else
      {
         double minAllowedSL = tick.ask + minGap;
         if(candSL < minAllowedSL) candSL = minAllowedSL;
      }

      double newSL = NormalizeDouble(candSL, gDigits);
      if(newSL <= 0.0) continue;

      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);
      req.action   = TRADE_ACTION_SLTP;
      req.symbol   = _Symbol;
      req.position = ticket;
      req.sl       = newSL;
      req.tp       = curTP;

      bool sent = (InpUseAsyncExec && !gIsTester) ? OrderSendAsync(req, res) : OrderSend(req, res);
      if(sent)
      {
         if(idx >= 0) gTracks[idx].slInitSentMs = nowMs;
         PrintFormat("AUTO HARD SL MANUAL %s #%I64u | Lot=%.2f | Open=%.*f | SL=%.*f",
                     isBuy ? "BUY" : "SELL", ticket, volume, gDigits, openPrice, gDigits, newSL);
      }
   }
}

//+------------------------------------------------------------------+
//| Auto Break-Even & Dynamic EMA 21 Trend Trailing                  |
//+------------------------------------------------------------------+
void ManageBreakEven(const MqlTick &tick)
{
   double effBeTrig = GetEffBeTriggerPts();
   double effBeLock = GetEffBeLockPts();
   if(!InpUseBreakEven || effBeTrig <= 0.0) return;
   if(PositionsTotal() <= 0 || !IsTradeReady(true)) return;

   double stopsDist  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * gPoint;
   double freezeDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * gPoint;
   double minGap     = MathMax(stopsDist, gPoint * 2.0);
   double halfPt     = gPoint * 0.5;
   ulong  nowMs      = GetTickCount64();

   bool useE21Trail = (InpProfitCloseMode == PROFIT_TREND_RUNNER && InpUseEma21Trail && gLiveEma21 > 0.0 && gLiveAtr > 0.0);
   double minTrailStep = MathMax(5.0 * gPoint, 0.25 * gLiveAtr);

   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      ulong posMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(!IsManagedMagic(posMagic, InpCloseManualPos)) continue;

      int idx = FindTrackIndex(ticket);
      if(idx >= 0 && gTracks[idx].closePending) continue;
      if(!gIsTester && idx >= 0 && gTracks[idx].beSentMs > 0 && (nowMs - gTracks[idx].beSentMs) < 1000) continue;

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL     = PositionGetDouble(POSITION_SL);
      double curTP     = PositionGetDouble(POSITION_TP);
      double targetSL  = 0.0;

      if(posType == POSITION_TYPE_BUY)
      {
         if(freezeDist > 0.0 && ((curSL > 0.0 && (tick.bid - curSL) <= freezeDist) ||
                                 (curTP > 0.0 && (curTP - tick.bid) <= freezeDist)))
            continue;

         double profitPts = (tick.bid - openPrice) * gInvPoint;
         if(profitPts < effBeTrig) continue;

         double beSL  = NormalizeDouble(openPrice + MathMax(0.0, effBeLock) * gPoint, gDigits);
         double maxSL = NormalizeDouble(tick.bid - minGap, gDigits);
         if(beSL <= maxSL && (curSL <= 0.0 || beSL > curSL + halfPt))
            targetSL = beSL;

         if(useE21Trail)
         {
            double trailSL = NormalizeDouble(gLiveEma21 - (0.50 * gLiveAtr), gDigits);
            if(trailSL <= maxSL &&
               trailSL > (openPrice + MathMax(0.0, effBeLock) * gPoint) &&
               (curSL <= 0.0 || trailSL >= (curSL + minTrailStep)) &&
               (targetSL <= 0.0 || trailSL > targetSL + halfPt))
            {
               targetSL = trailSL;
            }
         }
      }
      else
      {
         if(freezeDist > 0.0 && ((curSL > 0.0 && (curSL - tick.ask) <= freezeDist) ||
                                 (curTP > 0.0 && (tick.ask - curTP) <= freezeDist)))
            continue;

         double profitPts = (openPrice - tick.ask) * gInvPoint;
         if(profitPts < effBeTrig) continue;

         double beSL  = NormalizeDouble(openPrice - MathMax(0.0, effBeLock) * gPoint, gDigits);
         double minSL = NormalizeDouble(tick.ask + minGap, gDigits);
         if(beSL >= minSL && (curSL <= 0.0 || beSL < curSL - halfPt))
            targetSL = beSL;

         if(useE21Trail)
         {
            double trailSL = NormalizeDouble(gLiveEma21 + (0.50 * gLiveAtr), gDigits);
            if(trailSL >= minSL &&
               trailSL < (openPrice - MathMax(0.0, effBeLock) * gPoint) &&
               (curSL <= 0.0 || trailSL <= (curSL - minTrailStep)) &&
               (targetSL <= 0.0 || trailSL < targetSL - halfPt))
            {
               targetSL = trailSL;
            }
         }
      }

      if(targetSL > 0.0 && MathAbs(targetSL - curSL) >= halfPt)
      {
         MqlTradeRequest req;
         MqlTradeResult  res;
         ZeroMemory(req);
         ZeroMemory(res);
         req.action   = TRADE_ACTION_SLTP;
         req.symbol   = _Symbol;
         req.position = ticket;
         req.sl       = targetSL;
         req.tp       = curTP;

         if(InpUseAsyncExec && !gIsTester)
         {
            if(OrderSendAsync(req, res) && idx >= 0)
               gTracks[idx].beSentMs = nowMs;
         }
         else
         {
            if(OrderSend(req, res) && idx >= 0)
               gTracks[idx].beSentMs = nowMs;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Auto-Close Semua Posisi Berlawanan Saat Sinyal Balik             |
//+------------------------------------------------------------------+
bool CloseOppositePositions(int newDir, const MqlTick &tick)
{
   ENUM_POSITION_TYPE oppType = (newDir == 1) ? POSITION_TYPE_SELL : POSITION_TYPE_BUY;
   int oppFilter = (newDir == 1) ? -1 : 1;
   if(CountOpenPositions(oppFilter, InpCloseManualPos) == 0) return true;
   if(!IsTradeReady(true)) return false;

   bool allDispatched = true;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(!IsManagedMagic((ulong)PositionGetInteger(POSITION_MAGIC), InpCloseManualPos)) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != oppType) continue;

      long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
      double volume = PositionGetDouble(POSITION_VOLUME);
      int idx = EnsureTrackForPosition(ticket, posId, volume);

      if(gTracks[idx].closePending) continue;
      if(!SendUltraFastClose(ticket, oppType, volume, tick, idx, "OppSignal"))
         allDispatched = false;
   }
   return allDispatched;
}

//+------------------------------------------------------------------+
//| Helper: Kunci GlobalVariable & Kontrol Lot Manual via Chart      |
//+------------------------------------------------------------------+
string GetGvKeyLotMode()
{
   return StringFormat("RT_LM_%I64u_%s", InpMagicNumber, _Symbol);
}

string GetGvKeyLotVal()
{
   return StringFormat("RT_LV_%I64u_%s", InpMagicNumber, _Symbol);
}

double GetMaxManualLotCap()
{
   double cap = (InpMaxManualLot > 0.0) ? MathMin(gMaxLot, InpMaxManualLot) : gMaxLot;
   return MathMax(gMinLot, cap);
}

double NormalizeLotStep(double rawLot, double maxCap)
{
   double upper = MathMax(gMinLot, maxCap);
   double lot   = MathRound(rawLot / gStepLot) * gStepLot;
   lot = MathMax(gMinLot, MathMin(upper, lot));
   return NormalizeDouble(lot, gLotDigits);
}

void SaveLotControlState()
{
   if(gIsTester) return;
   GlobalVariableSet(GetGvKeyLotMode(), gManualLotOverride ? 1.0 : 0.0);
   GlobalVariableSet(GetGvKeyLotVal(),  gManualLotValue);
}

void ClearLotControlState()
{
   if(gIsTester) return;
   string kMode = GetGvKeyLotMode();
   string kVal  = GetGvKeyLotVal();
   if(GlobalVariableCheck(kMode)) GlobalVariableDel(kMode);
   if(GlobalVariableCheck(kVal))  GlobalVariableDel(kVal);
}

void InitLotControlState()
{
   gManualLotOverride = (InpLotMode == LOT_FIXED);
   gManualLotValue    = NormalizeLotStep(InpFixedLot, gMaxLot);

   if(!gIsTester && GlobalVariableCheck(GetGvKeyLotMode()) && GlobalVariableCheck(GetGvKeyLotVal()))
   {
      gManualLotOverride = (GlobalVariableGet(GetGvKeyLotMode()) > 0.5);
      gManualLotValue    = NormalizeLotStep(GlobalVariableGet(GetGvKeyLotVal()), gMaxLot);
   }
   gLastDisplayedLot = gManualLotValue;
}

void HandleLotButtonClick(const string btnName)
{
   ObjectSetInteger(0, btnName, OBJPROP_STATE, false);

   if(btnName == BTN_LOT_MODE)
   {
      gManualLotOverride = !gManualLotOverride;
      if(gManualLotOverride && gManualLotValue < gMinLot)
         gManualLotValue = NormalizeLotStep(gLastDisplayedLot, GetMaxManualLotCap());
      SaveLotControlState();
      PrintFormat("Robot Tradet: Mode Lot diubah ke %s | Lot Aktif: %.*f",
                  (gManualLotOverride ? "MANUAL" : "AUTO"),
                  gLotDigits,
                  (gManualLotOverride ? gManualLotValue : gLastDisplayedLot));
   }
   else if(btnName == BTN_LOT_PLUS || btnName == BTN_LOT_MINUS)
   {
      double clickStep = (InpLotStepClick > 0.0) ? InpLotStepClick : gStepLot;
      clickStep = MathMax(gStepLot, MathRound(clickStep / gStepLot) * gStepLot);
      double baseLot = gManualLotOverride ? gManualLotValue : ((gLastDisplayedLot >= gMinLot) ? gLastDisplayedLot : gManualLotValue);
      gManualLotOverride = true;
      double cap = GetMaxManualLotCap();

      if(btnName == BTN_LOT_PLUS)
      {
         if(baseLot >= cap)
         {
            gManualLotValue = NormalizeLotStep(baseLot, gMaxLot);
            PrintFormat("Robot Tradet: Batas maksimal tombol lot (InpMaxManualLot = %.*f) tercapai.", gLotDigits, cap);
         }
         else
         {
            gManualLotValue = NormalizeLotStep(baseLot + clickStep, cap);
         }
      }
      else
      {
         gManualLotValue = NormalizeLotStep(baseLot - clickStep, gMaxLot);
      }
      SaveLotControlState();
      PrintFormat("Robot Tradet: Lot MANUAL diatur ke %.*f (Batas Tombol: %.*f)",
                  gLotDigits, gManualLotValue, gLotDigits, cap);
   }

   RenderDashboard();
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Helper: Konversi Otomatis USD -> Mata Uang Akun & Guard Margin   |
//+------------------------------------------------------------------+
double GetUsdToAccCurrencyRate()
{
   string acc = gAccCurrency;
   StringTrimLeft(acc);
   StringTrimRight(acc);
   StringToUpper(acc);

   string profitCurr = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT);
   StringTrimLeft(profitCurr);
   StringTrimRight(profitCurr);
   StringToUpper(profitCurr);

   if(acc == "USD" || acc == "USDT" || acc == "USDC" || acc == "")
      return 1.0;

   double contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   double tickSize     = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue    = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

   // Akun Cent: umumnya 500.0 = 500 USC; konversi hanya jika nilai tick masih berskala standar (>= 50x)
   if(acc == "USC" || acc == "CENT" || acc == "USX" || acc == "EUC" || acc == "GBC")
   {
      if(profitCurr == "USD" && contractSize >= 50.0 && tickSize > 0.0 && tickValue > 0.0)
      {
         double ratio = tickValue / (contractSize * tickSize);
         if(ratio >= 50.0)
            return ratio;
      }
      return 1.0;
   }

   // 1. Prioritas utama: kurs live langsung dari spesifikasi tick broker (bila profit currency = USD)
   if(profitCurr == "USD" && contractSize > 0.0 && tickSize > 0.0 && tickValue > 0.0)
   {
      double rate = tickValue / (contractSize * tickSize);
      if(rate > 0.001 && rate < 1000000.0)
         return rate;
   }

   // 2. Fallback: cari pair kurs FX live di broker (mis. USDIDR.m / USDIDR atau EURUSD.m / EURUSD)
   string suffix = "";
   int dotPos = StringFind(_Symbol, ".");
   if(dotPos >= 0)
      suffix = StringSubstr(_Symbol, dotPos);

   string directPairs[2];
   directPairs[0] = "USD" + acc + suffix;
   directPairs[1] = "USD" + acc;
   for(int i = 0; i < 2; i++)
   {
      if(SymbolSelect(directPairs[i], true))
      {
         double bid = SymbolInfoDouble(directPairs[i], SYMBOL_BID);
         if(bid > 0.0) return bid;
      }
   }

   string invPairs[2];
   invPairs[0] = acc + "USD" + suffix;
   invPairs[1] = acc + "USD";
   for(int i = 0; i < 2; i++)
   {
      if(SymbolSelect(invPairs[i], true))
      {
         double bid = SymbolInfoDouble(invPairs[i], SYMBOL_BID);
         if(bid > 0.0) return (1.0 / bid);
      }
   }

   // 3. Fallback statis bila broker tidak menyediakan pair konversi
   if(acc == "IDR") return 16000.0;
   if(acc == "VND") return 25000.0;
   if(acc == "KRW") return 1350.0;
   if(acc == "JPY") return 150.0;
   if(acc == "THB") return 35.0;
   if(acc == "PHP") return 56.0;
   if(acc == "INR") return 84.0;
   if(acc == "MYR") return 4.5;
   if(acc == "CNY" || acc == "CNH") return 7.2;
   if(acc == "SGD") return 1.35;
   if(acc == "AUD") return 1.55;
   if(acc == "NZD") return 1.65;
   if(acc == "CAD") return 1.38;
   if(acc == "CHF") return 0.88;
   if(acc == "EUR") return 0.92;
   if(acc == "GBP") return 0.79;
   return 1.0;
}

double GetEffectiveBalancePerStep()
{
   double baseStep = MathMax(10.0, InpBalancePerStep);
   if(!InpAutoConvertStepCurr)
      return baseStep;
   return MathMax(10.0, baseStep * GetUsdToAccCurrencyRate());
}

double AdjustLotForMargin(ENUM_ORDER_TYPE orderType, double price, double desiredLot, string &marginNote)
{
   marginNote = "";
   if(desiredLot <= 0.0 || price <= 0.0) return 0.0;

   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double usedMargin = AccountInfoDouble(ACCOUNT_MARGIN);

   double maxAllowed = MathMax(0.0, freeMargin * 0.95);
   if(InpMinMarginLevelPct > 0.0)
   {
      double maxByLevel = MathMax(0.0, (equity * 100.0 / InpMinMarginLevelPct) - usedMargin);
      maxAllowed = MathMin(maxAllowed, maxByLevel);
   }

   double reqMargin = 0.0;
   if(!OrderCalcMargin(orderType, _Symbol, desiredLot, price, reqMargin) || reqMargin < 0.0)
      return desiredLot;

   if(reqMargin <= maxAllowed)
      return desiredLot;

   if(!InpAutoScaleLotMargin)
   {
      marginNote = StringFormat("Margin kurang (%s)", FormatAccMoney(reqMargin, false));
      return 0.0;
   }

   double minMargin = 0.0;
   if(!OrderCalcMargin(orderType, _Symbol, gMinLot, price, minMargin) || minMargin < 0.0)
      minMargin = reqMargin * (gMinLot / desiredLot);

   if(minMargin > maxAllowed)
   {
      marginNote = StringFormat("Margin kurang (%s)", FormatAccMoney(minMargin, false));
      return 0.0;
   }

   double marginPerLot = reqMargin / desiredLot;
   double safeLot = (marginPerLot > 0.0) ? (maxAllowed / marginPerLot) : gMinLot;
   safeLot = MathFloor(safeLot / gStepLot) * gStepLot;
   safeLot = NormalizeDouble(MathMax(gMinLot, MathMin(desiredLot, safeLot)), gLotDigits);

   for(int stepTry = 0; stepTry < 6; stepTry++)
   {
      double checkMargin = 0.0;
      if(!OrderCalcMargin(orderType, _Symbol, safeLot, price, checkMargin) || checkMargin <= maxAllowed)
         break;

      if(safeLot <= gMinLot)
      {
         marginNote = StringFormat("Margin kurang (%s)", FormatAccMoney(checkMargin, false));
         return 0.0;
      }
      safeLot = NormalizeDouble(MathMax(gMinLot, safeLot - gStepLot), gLotDigits);
   }

   marginNote = StringFormat("Lot %.2f->%.2f (Margin)", desiredLot, safeLot);
   return safeLot;
}

//+------------------------------------------------------------------+
//| Hitung Lot Size                                                  |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistPrice)
{
   if(gManualLotOverride)
      return NormalizeLotStep(gManualLotValue, gMaxLot);

   double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = balance * (InpRiskPercent / 100.0);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

   double riskLot = gMinLot;
   if(tickSize > 0.0 && tickValue > 0.0 && slDistPrice > 0.0)
   {
      double riskPerLot = (slDistPrice / tickSize) * tickValue;
      if(riskPerLot > 0.0)
         riskLot = riskMoney / riskPerLot;
   }

   double rawLot = riskLot;
   if(InpLotMode == LOT_AUTO_COMPOUND)
   {
      double effStep = GetEffectiveBalancePerStep();
      double steps   = MathMax(1.0, MathFloor(balance / effStep));
      rawLot = steps * MathMax(gMinLot, InpLotPerStep);
      if(InpCapLotByRisk && slDistPrice > 0.0)
         rawLot = MathMin(rawLot, MathMax(gMinLot, riskLot));
   }

   double lot = MathFloor(rawLot / gStepLot) * gStepLot;
   lot = MathMax(gMinLot, MathMin(gMaxLot, lot));
   return NormalizeDouble(lot, gLotDigits);
}

//+------------------------------------------------------------------+
//| Eksekusi Entry Super Cepat (Async / Sync Direct MqlTradeRequest) |
//+------------------------------------------------------------------+
bool SendUltraFastEntry(bool isBuy, double atr, double ema50, const MqlTick &tick, const string reasonTag)
{
   if(!IsTradeReady(false, isBuy)) return false;

   double slDist = InpUseAtrSlTp ? (atr * InpAtrSlMult) : (InpSlPoints * gPoint);
   double tpDist = InpUseAtrSlTp ? (atr * InpAtrTpMult) : (InpTpPoints * gPoint);

   double price = isBuy ? tick.ask : tick.bid;
   if(price <= 0.0) return false;

   if(InpUseEma50SL && ema50 > 0.0 && atr > 0.0)
   {
      double structSlDist = isBuy ? (price - (ema50 - 0.55 * atr)) : ((ema50 + 0.55 * atr) - price);
      if(structSlDist > (20.0 * gPoint))
         slDist = structSlDist;
   }

   if(InpAutoAtrScale && atr > 0.0)
   {
      slDist = MathMax(slDist, atr * 0.80);
      slDist = MathMin(slDist, atr * 3.00);
   }
   else
   {
      if(InpMinSlPoints > 0) slDist = MathMax(slDist, InpMinSlPoints * gPoint);
      if(InpMaxSlPoints > 0) slDist = MathMin(slDist, InpMaxSlPoints * gPoint);
   }

   double minStopDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * gPoint;
   if(slDist < minStopDist) slDist = minStopDist + (10.0 * gPoint);
   if(tpDist < minStopDist) tpDist = minStopDist + (10.0 * gPoint);

   double lot = CalculateLotSize(slDist);

   string marginNote = "";
   double adjLot = AdjustLotForMargin(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, price, lot, marginNote);
   if(adjLot <= 0.0)
   {
      gLastBlockReason = (marginNote != "") ? marginNote : "Margin tidak mencukupi";
      gLastBlockTime   = NowTimestamp();
      LogThrottled("Entry diblokir: " + gLastBlockReason);
      return false;
   }
   if(adjLot < lot)
   {
      PrintFormat("MARGIN GUARD: %s", marginNote);
      lot = adjLot;
   }

   // Hard Risk-Cap SL: pastikan pada lot minimum (0.01) kerugian SL tetap <= InpMaxSlBalancePct % saldo
   if(InpMaxSlBalancePct > 0.0)
   {
      double bal       = AccountInfoDouble(ACCOUNT_BALANCE);
      double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      if(bal > 0.0 && tickSize > 0.0 && tickValue > 0.0 && lot > 0.0)
      {
         double maxMoneyRisk  = bal * (InpMaxSlBalancePct / 100.0);
         double moneyPerPrice = (tickValue / tickSize) * lot;
         if(moneyPerPrice > 0.0)
         {
            double maxSlDistByRisk = maxMoneyRisk / moneyPerPrice;
            if(slDist > maxSlDistByRisk)
               slDist = maxSlDistByRisk;
         }
      }
   }

   // Pre-Entry Anti-MC Guard: cegah 1x SL melebihi InpMaxEntrySlRiskPct % saldo
   if(InpUseHardSL && InpMaxEntrySlRiskPct > 0.0)
   {
      double balMc     = AccountInfoDouble(ACCOUNT_BALANCE);
      double tickSzMc  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickValMc = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tickValMc <= 0.0) tickValMc = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

      if(balMc > 0.0 && tickSzMc > 0.0 && tickValMc > 0.0 && lot > 0.0 && slDist > 0.0)
      {
         double lossPerLotMc = (slDist / tickSzMc) * tickValMc;
         double estSlMoney   = lossPerLotMc * lot;
         double estSlPct     = (estSlMoney / balMc) * 100.0;

         if(estSlPct > InpMaxEntrySlRiskPct)
         {
            double maxMoneySafe = balMc * (InpMaxEntrySlRiskPct / 100.0);
            double safeRawLot   = (lossPerLotMc > 0.0) ? (maxMoneySafe / lossPerLotMc) : 0.0;
            double safeLot      = (gStepLot > 0.0)
                                  ? NormalizeDouble(MathFloor((safeRawLot + 1e-12) / gStepLot) * gStepLot, gLotDigits)
                                  : 0.0;

            if(safeLot >= gMinLot && safeLot < lot)
            {
               PrintFormat("ANTI-MC GUARD: Lot diturunkan %.2f -> %.2f agar risiko 1x SL <= %.1f%% saldo",
                           lot, safeLot, InpMaxEntrySlRiskPct);
               lot = safeLot;
            }
            else
            {
               gLastBlockReason = StringFormat("Anti-MC: SL %.0f%%>%.0f%%", estSlPct, InpMaxEntrySlRiskPct);
               gLastBlockTime   = NowTimestamp();
               LogThrottled(StringFormat("Entry diblokir %s (Est SL=%.2f %s, Bal=%.2f %s, Lot=%.2f)",
                            gLastBlockReason, estSlMoney, gAccCurrency, balMc, gAccCurrency, lot));
               return false;
            }
         }
      }
   }

   if(slDist < minStopDist) slDist = minStopDist + (10.0 * gPoint);
   if(tpDist < minStopDist) tpDist = minStopDist + (10.0 * gPoint);

   double sl = 0.0;
   double tp = 0.0;
   if(InpUseHardSL)
      sl = NormalizeDouble(isBuy ? (price - slDist) : (price + slDist), gDigits);
   if(InpUseHardTP)
      tp = NormalizeDouble(isBuy ? (price + tpDist) : (price - tpDist), gDigits);

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = lot;
   req.type         = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   req.price        = price;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = (ulong)MathMax(0, InpSlippagePts);
   req.magic        = InpMagicNumber;
   req.type_filling = gFillingMode;
   req.comment      = InpTradeComment + "|" + reasonTag;

   ulong tStartUs = GetMicrosecondCount();
   gEntryTriggerUs = tStartUs;

   if(InpUseAsyncExec && !gIsTester)
   {
      if(OrderSendAsync(req, res))
      {
         gLastEntryDispMs = (double)(GetMicrosecondCount() - tStartUs) / 1000.0;
         gEntryInFlight   = true;
         gEntrySentMs     = GetTickCount64();
         gEntryReqId      = res.request_id;
         PrintFormat("FAST ASYNC ENTRY %s | Lot=%.2f | Price=%.*f | SL=%.*f | %s | Disp=%.3f ms",
                     isBuy ? "BUY" : "SELL", lot, gDigits, price, gDigits, sl, reasonTag, gLastEntryDispMs);
         return true;
      }
      PrintFormat("OrderSendAsync entry gagal (err=%d), fallback sync...", GetLastError());
   }

   for(int attempt = 0; attempt < 2; attempt++)
   {
      ZeroMemory(res);
      if(attempt > 0)
      {
         MqlTick freshTick;
         if(SymbolInfoTick(_Symbol, freshTick))
         {
            price = isBuy ? freshTick.ask : freshTick.bid;
            req.price = price;
            if(InpUseHardSL) req.sl = NormalizeDouble(isBuy ? (price - slDist) : (price + slDist), gDigits);
            if(InpUseHardTP) req.tp = NormalizeDouble(isBuy ? (price + tpDist) : (price - tpDist), gDigits);
         }
      }

      if(OrderSend(req, res))
      {
         if(res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL || res.retcode == TRADE_RETCODE_PLACED)
         {
            gLastEntryDispMs = (double)(GetMicrosecondCount() - tStartUs) / 1000.0;
            PrintFormat("FAST SYNC ENTRY %s | Lot=%.2f | Price=%.*f | SL=%.*f | %s | Exec=%.3f ms",
                        isBuy ? "BUY" : "SELL", lot, gDigits, price, gDigits, req.sl, reasonTag, gLastEntryDispMs);
            return true;
         }
      }

      if(res.retcode == TRADE_RETCODE_INVALID_FILL)
      {
         gFillingMode = RotateFillingMode(gFillingMode);
         req.type_filling = gFillingMode;
         continue;
      }
      if(res.retcode == TRADE_RETCODE_REQUOTE || res.retcode == TRADE_RETCODE_PRICE_CHANGED || res.retcode == TRADE_RETCODE_PRICE_OFF)
         continue;

      if(res.retcode == TRADE_RETCODE_NO_MONEY)
      {
         gLastBlockReason = "Margin kurang (No Money)";
         gLastBlockTime   = NowTimestamp();
      }
      PrintFormat("Entry %s gagal (%u): %s", isBuy ? "BUY" : "SELL", res.retcode, res.comment);
      break;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Hitung Session Intraday VWAP (HLC3) pada Shift                   |
//+------------------------------------------------------------------+
double CalculateSessionVWAP(int shift)
{
   datetime refTime = iTime(_Symbol, _Period, shift);
   if(refTime == 0) return 0.0;

   datetime targetDay = refTime - (refTime % 86400);
   datetime bar1Time  = iTime(_Symbol, _Period, 1);

   // O(1) fast path untuk shift 1 & shift 0 saat cache bar tertutup masih valid
   if(bar1Time != 0 && bar1Time == gVwapCacheBar1Time && targetDay == gVwapCacheDay && gVwapCacheSumV1 > 0.0)
   {
      if(shift == 1)
         return gVwapCacheSumPV1 / gVwapCacheSumV1;

      if(shift == 0)
      {
         double h0 = iHigh(_Symbol, _Period, 0);
         double l0 = iLow(_Symbol, _Period, 0);
         double c0 = iClose(_Symbol, _Period, 0);
         long   v0 = iVolume(_Symbol, _Period, 0);
         double w0 = (double)(v0 > 0 ? v0 : 1);
         return (gVwapCacheSumPV1 + ((h0 + l0 + c0) / 3.0) * w0) / (gVwapCacheSumV1 + w0);
      }
   }

   int totalBars = iBars(_Symbol, _Period);
   if(totalBars <= shift) return 0.0;

   double sumPV = 0.0;
   double sumV  = 0.0;

   for(int i = shift; i < totalBars; i++)
   {
      datetime barTime = iTime(_Symbol, _Period, i);
      if(barTime == 0) break;
      datetime barDay = barTime - (barTime % 86400);
      if(barDay < targetDay) break;

      double h = iHigh(_Symbol, _Period, i);
      double l = iLow(_Symbol, _Period, i);
      double c = iClose(_Symbol, _Period, i);
      long   vol = iVolume(_Symbol, _Period, i);

      double hlc3 = (h + l + c) / 3.0;
      double v    = (double)(vol > 0 ? vol : 1);

      sumPV += hlc3 * v;
      sumV  += v;
   }

   if(shift == 1 && bar1Time != 0 && sumV > 0.0)
   {
      gVwapCacheDay      = targetDay;
      gVwapCacheBar1Time = bar1Time;
      gVwapCacheSumPV1   = sumPV;
      gVwapCacheSumV1    = sumV;
   }

   if(sumV <= 0.0) return iClose(_Symbol, _Period, shift);
   return sumPV / sumV;
}

//+------------------------------------------------------------------+
//| Mesin Evaluasi Sinyal Multi-Konfluensi (8 Faktor, Skor 0-100%)   |
//+------------------------------------------------------------------+
bool EvaluateMarketSignal(int shift, SignalEval &out)
{
   out.valid         = false;
   out.buyScore      = 0;
   out.sellScore     = 0;
   out.buyPatternOk  = false;
   out.sellPatternOk = false;
   out.buyGatesOk    = false;
   out.sellGatesOk   = false;
   out.triggerDir    = 0;
   out.atr           = 0.0;
   out.ema50         = 0.0;
   out.adx           = 0.0;
   out.rsi           = 50.0;
   out.htfTrend      = 0;
   out.vwapBias      = 0;
   out.waveSyncDir   = 0;
   out.oppRibbonReset= false;
   out.erVal         = 1.0;
   out.e50Crosses    = 0;
   out.patternName   = "";
   out.waitReason    = "";

   double eFast[], eMid[], eSlow[], atrBuf[], rsiBuf[];
   double macdMain[], macdSig[], adxMain[], adxPlus[], adxMinus[];
   double htfFast[], htfSlow[];

   ArraySetAsSeries(eFast,    true);
   ArraySetAsSeries(eMid,     true);
   ArraySetAsSeries(eSlow,    true);
   ArraySetAsSeries(atrBuf,   true);
   ArraySetAsSeries(rsiBuf,   true);
   ArraySetAsSeries(macdMain, true);
   ArraySetAsSeries(macdSig,  true);
   ArraySetAsSeries(adxMain,  true);
   ArraySetAsSeries(adxPlus,  true);
   ArraySetAsSeries(adxMinus, true);
   ArraySetAsSeries(htfFast,  true);
   ArraySetAsSeries(htfSlow,  true);

   int e50Count  = MathMax(2, InpEma50LookbackBars + 1);
   int erPeriod  = MathMax(4, InpChopErPeriod);
   int chopBars  = MathMax(4, InpChopLookbackBars);
   int eSlowNeed = InpUseChopGuard ? MathMax(e50Count, chopBars + 1) : e50Count;
   int closeNeed = InpUseChopGuard ? MathMax(MathMax(erPeriod + 1, chopBars + 1), e50Count) : 2;

   if(CopyBuffer(hEmaFast, 0, shift, 2, eFast)           < 2) return false;
   if(CopyBuffer(hEmaMid,  0, shift, 2, eMid)            < 2) return false;
   if(CopyBuffer(hEmaSlow, 0, shift, eSlowNeed, eSlow)   < eSlowNeed) return false;
   if(CopyBuffer(hAtr,     0, shift, 1, atrBuf)   < 1) return false;
   if(CopyBuffer(hRsi,     0, shift, 2, rsiBuf)   < 2) return false;
   if(CopyBuffer(hMacd,    0, shift, 2, macdMain) < 2) return false;
   if(CopyBuffer(hMacd,    1, shift, 2, macdSig)  < 2) return false;
   if(CopyBuffer(hAdx,     0, shift, 1, adxMain)  < 1) return false;
   if(CopyBuffer(hAdx,     1, shift, 1, adxPlus)  < 1) return false;
   if(CopyBuffer(hAdx,     2, shift, 1, adxMinus) < 1) return false;

   int htfShift = (shift == 0) ? 0 : 1;
   if(CopyBuffer(hHtfFast, 0, htfShift, 1, htfFast) < 1) return false;
   if(CopyBuffer(hHtfSlow, 0, htfShift, 1, htfSlow) < 1) return false;

   long volBuf[];
   ArraySetAsSeries(volBuf, true);
   if(CopyTickVolume(_Symbol, _Period, shift, 20, volBuf) < 20) return false;

   double closeBuf[];
   if(InpUseChopGuard)
   {
      ArraySetAsSeries(closeBuf, true);
      if(CopyClose(_Symbol, _Period, shift, closeNeed, closeBuf) < closeNeed) return false;
   }

   double volSum = 0.0;
   for(int i = 0; i < 20; i++) volSum += (double)volBuf[i];
   double volAvg  = volSum / 20.0;
   double currVol = (double)volBuf[0];

   double o0 = iOpen(_Symbol, _Period, shift);
   double h0 = iHigh(_Symbol, _Period, shift);
   double l0 = iLow(_Symbol, _Period, shift);
   double c0 = iClose(_Symbol, _Period, shift);
   double l1 = iLow(_Symbol, _Period, shift + 1);
   double h1 = iHigh(_Symbol, _Period, shift + 1);
   double c1 = iClose(_Symbol, _Period, shift + 1);

   double atr = atrBuf[0];
   if(atr <= 0.0) return false;

   double vwapVal = CalculateSessionVWAP(shift);
   double rsi0    = rsiBuf[0];
   double rsi1    = rsiBuf[1];
   double hist0   = macdMain[0] - macdSig[0];
   double hist1   = macdMain[1] - macdSig[1];
   double adx     = adxMain[0];
   double pDI     = adxPlus[0];
   double mDI     = adxMinus[0];

   int htfTrend = (htfFast[0] > htfSlow[0]) ? 1 : ((htfFast[0] < htfSlow[0]) ? -1 : 0);
   int vwapBias = (c0 >= vwapVal) ? 1 : -1;

   double candleRange = MathMax(gPoint, h0 - l0);
   double candleBody  = MathAbs(c0 - o0);
   double midDistAtr  = MathAbs(c0 - eMid[0]) / atr;

   //--- 8 Komponen Skor Akurasi (Total = 100 Poin)
   int bScore = 0;
   int sScore = 0;

   // 1. EMA Ribbon Alignment & Slope (20 pts)
   if(eFast[0] > eMid[0] && eMid[0] > eSlow[0]) bScore += 12;
   else if(eFast[0] > eMid[0])                  bScore += 6;
   if(eFast[0] > eFast[1] && eMid[0] > eMid[1]) bScore += 8;

   if(eFast[0] < eMid[0] && eMid[0] < eSlow[0]) sScore += 12;
   else if(eFast[0] < eMid[0])                  sScore += 6;
   if(eFast[0] < eFast[1] && eMid[0] < eMid[1]) sScore += 8;

   // 2. HTF Macro Trend Alignment (15 pts)
   if(htfTrend == 1)  bScore += 15;
   if(htfTrend == -1) sScore += 15;

   // 3. Session VWAP Bias (15 pts)
   if(c0 > vwapVal) bScore += 15;
   if(c0 < vwapVal) sScore += 15;

   // 4. RSI Sweet-Spot & Slope (15 pts)
   if(rsi0 >= InpRsiBuyMin && rsi0 <= InpRsiBuyMax)   bScore += 10;
   if(rsi0 > rsi1 && rsi0 <= (InpRsiBuyMax + 5.0))    bScore += 5;

   if(rsi0 >= InpRsiSellMin && rsi0 <= InpRsiSellMax) sScore += 10;
   if(rsi0 < rsi1 && rsi0 >= (InpRsiSellMin - 5.0))   sScore += 5;

   // 5. MACD Histogram Direction & Expansion (10 pts)
   if(hist0 > 0.0)         bScore += 5;
   if(hist0 > hist1)       bScore += 5;
   if(hist0 < 0.0)         sScore += 5;
   if(hist0 < hist1)       sScore += 5;

   // 6. ADX Trend Strength & DI Alignment (10 pts)
   if(adx >= InpMinAdx)
   {
      bScore += 5;
      sScore += 5;
   }
   if(pDI > mDI) bScore += 5;
   if(mDI > pDI) sScore += 5;

   // 7. Volume & Candle Body Strength (10 pts)
   bool bullCandle = (c0 > o0);
   bool bearCandle = (c0 < o0);
   if(currVol >= volAvg && bullCandle)              bScore += 5;
   if(bullCandle && candleBody >= (0.35 * atr))     bScore += 5;

   if(currVol >= volAvg && bearCandle)              sScore += 5;
   if(bearCandle && candleBody >= (0.35 * atr))     sScore += 5;

   // 8. Anti-Chasing Mean Distance (5 pts)
   if(midDistAtr <= InpMaxChaseAtr)
   {
      bScore += 5;
      sScore += 5;
   }

   //--- Pola Trigger Entry + Anti-Konsolidasi Datar + Breakout EMA 50
   bool allowPullback = (InpEntryPattern == PATTERN_BOTH || InpEntryPattern == PATTERN_PULLBACK_ONLY);
   bool allowCross    = (InpEntryPattern == PATTERN_BOTH || InpEntryPattern == PATTERN_CROSS_ONLY);
   bool emaSpreadOk   = (MathAbs(eFast[0] - eMid[0]) >= (0.08 * atr));

   bool buyPullback = allowPullback
                      && emaSpreadOk
                      && (eFast[0] > eMid[0] && eMid[0] > eSlow[0])
                      && (l0 <= (eFast[0] + 0.25 * atr) || l1 <= (eFast[1] + 0.25 * atr))
                      && bullCandle
                      && (c0 > eFast[0])
                      && ((candleBody / candleRange) >= 0.38)
                      && (((c0 - l0) / candleRange) >= 0.60);

   bool sellPullback = allowPullback
                       && emaSpreadOk
                       && (eFast[0] < eMid[0] && eMid[0] < eSlow[0])
                       && (h0 >= (eFast[0] - 0.25 * atr) || h1 >= (eFast[1] - 0.25 * atr))
                       && bearCandle
                       && (c0 < eFast[0])
                       && ((candleBody / candleRange) >= 0.38)
                       && (((h0 - c0) / candleRange) >= 0.60);

   bool buyCross  = allowCross && (eFast[0] > eMid[0]) && (eFast[1] <= eMid[1]) && bullCandle && (c0 > eFast[0]);
   bool sellCross = allowCross && (eFast[0] < eMid[0]) && (eFast[1] >= eMid[1]) && bearCandle && (c0 < eFast[0]);

   bool buyMomentum = allowPullback
                      && emaSpreadOk
                      && (eFast[0] > eMid[0])
                      && (eFast[0] > eFast[1])
                      && (eMid[0] >= eMid[1])
                      && bullCandle
                      && (c0 > c1)
                      && (c0 > eFast[0])
                      && ((candleBody / candleRange) >= 0.40)
                      && (((h0 - c0) / candleRange) <= 0.35)
                      && (hist0 > hist1);

   bool sellMomentum = allowPullback
                       && emaSpreadOk
                       && (eFast[0] < eMid[0])
                       && (eFast[0] < eFast[1])
                       && (eMid[0] <= eMid[1])
                       && bearCandle
                       && (c0 < c1)
                       && (c0 < eFast[0])
                       && ((candleBody / candleRange) >= 0.40)
                       && (((c0 - l0) / candleRange) <= 0.35)
                       && (hist0 < hist1);

   bool buyEma50Break = bullCandle
                        && (c0 > eSlow[0])
                        && (o0 <= (eSlow[0] + 0.35 * atr) || c1 <= eSlow[1])
                        && (c0 > eFast[0])
                        && (eFast[0] > eFast[1])
                        && ((candleBody / candleRange) >= 0.42)
                        && (((h0 - c0) / candleRange) <= 0.35);

   bool sellEma50Break = bearCandle
                         && (c0 < eSlow[0])
                         && (o0 >= (eSlow[0] - 0.35 * atr) || c1 >= eSlow[1])
                         && (c0 < eFast[0])
                         && (eFast[0] < eFast[1])
                         && ((candleBody / candleRange) >= 0.42)
                         && (((c0 - l0) / candleRange) <= 0.35);

   out.buyPatternOk  = (buyPullback || buyCross || buyMomentum || buyEma50Break);
   out.sellPatternOk = (sellPullback || sellCross || sellMomentum || sellEma50Break);

   //--- Breakout Override jika M1 tembus kuat EMA 50 sebelum HTF sempat berbalik
   bool buyHtfOverride  = buyEma50Break || (eFast[0] > eMid[0] && eMid[0] > eSlow[0] && c0 > eFast[0] && eFast[0] > eFast[1] && adx >= 22.0);
   bool sellHtfOverride = sellEma50Break || (eFast[0] < eMid[0] && eMid[0] < eSlow[0] && c0 < eFast[0] && eFast[0] < eFast[1] && adx >= 22.0);
   if(htfTrend != 1 && buyHtfOverride)   bScore = MathMin(100, bScore + 10);
   if(htfTrend != -1 && sellHtfOverride) sScore = MathMin(100, sScore + 10);

   //--- Hard Quality Gates (Adaptif pada Tren Kuat ADX >= 35)
   double effMaxChase = (adx >= 35.0) ? MathMax(InpMaxChaseAtr, 3.2) : InpMaxChaseAtr;
   double effRsiMax   = (adx >= 35.0) ? (InpRsiBuyMax + 12.0) : (InpRsiBuyMax + 5.0);
   double effRsiMin   = (adx >= 35.0) ? (InpRsiSellMin - 12.0) : (InpRsiSellMin - 5.0);

   double effMinAdx = InpMinAdx;
   if(InpUseLossStreakBrake && InpLossStreakTrigger > 0 && gConsecLossCount >= InpLossStreakTrigger)
      effMinAdx = MathMax(InpMinAdx, InpLossStreakMinAdx);

   double erFull     = 1.0;
   double erFast     = 1.0;
   int    e50Crosses = 0;
   bool   erOk       = true;
   bool   whipsawOk  = true;

   if(InpUseChopGuard)
   {
      double netFull  = MathAbs(closeBuf[0] - closeBuf[erPeriod]);
      double pathFull = 0.0;
      for(int j = 0; j < erPeriod; j++)
         pathFull += MathAbs(closeBuf[j] - closeBuf[j + 1]);
      erFull = (pathFull > 0.0) ? (netFull / pathFull) : 0.0;

      int    fastPeriod = MathMax(5, erPeriod / 2);
      double netFast    = MathAbs(closeBuf[0] - closeBuf[fastPeriod]);
      double pathFast   = 0.0;
      for(int j = 0; j < fastPeriod; j++)
         pathFast += MathAbs(closeBuf[j] - closeBuf[j + 1]);
      erFast = (pathFast > 0.0) ? (netFast / pathFast) : 0.0;

      int    prevSide = 0;
      double deadBand = 0.06 * atr;
      for(int j = chopBars; j >= 0; j--)
      {
         double diff = closeBuf[j] - eSlow[j];
         int    side = (diff > deadBand) ? 1 : ((diff < -deadBand) ? -1 : 0);
         if(side != 0)
         {
            if(prevSide != 0 && side != prevSide)
               e50Crosses++;
            prevSide = side;
         }
      }

      bool cleanVReversal = (erFast >= MathMin(0.85, InpMinEfficiencyRatio + 0.25)) && (e50Crosses <= 2);
      erOk = (InpMinEfficiencyRatio <= 0.0) || (erFull >= InpMinEfficiencyRatio) || cleanVReversal;

      bool escapeBreak = (MathAbs(c0 - eSlow[0]) >= (0.85 * atr)) && (adx >= 26.0) && (MathMax(erFull, erFast) >= 0.40);
      whipsawOk = (InpMaxEma50Crosses <= 0) || (e50Crosses < InpMaxEma50Crosses) || escapeBreak;
   }

   bool chopOk       = erOk && whipsawOk;
   bool spikeBodyOk  = (!InpUseSpikeGuard || InpMaxSpikeBodyAtr  <= 0.0 || candleBody  <= (InpMaxSpikeBodyAtr  * atr));
   bool spikeRangeOk = (!InpUseSpikeGuard || InpMaxSpikeRangeAtr <= 0.0 || candleRange <= (InpMaxSpikeRangeAtr * atr));
   bool spikeGuardOk = spikeBodyOk && spikeRangeOk;
   bool noSpike      = spikeGuardOk && (midDistAtr <= effMaxChase);
   bool adxOk    = (adx >= effMinAdx);
   bool htfBuyOk = (!InpUseHtfFilter || htfTrend == 1  || buyHtfOverride);
   bool htfSellOk= (!InpUseHtfFilter || htfTrend == -1 || sellHtfOverride);
   bool vwBuyOk  = (!InpUseVwapFilter || c0 > vwapVal);
   bool vwSellOk = (!InpUseVwapFilter || c0 < vwapVal);
   bool rsiBuyOk = (rsi0 <= effRsiMax);
   bool rsiSellOk= (rsi0 >= effRsiMin);

   out.buyGatesOk  = noSpike && adxOk && chopOk && htfBuyOk  && vwBuyOk  && rsiBuyOk;
   out.sellGatesOk = noSpike && adxOk && chopOk && htfSellOk && vwSellOk && rsiSellOk;

   out.valid     = true;
   out.buyScore  = bScore;
   out.sellScore = sScore;
   out.atr       = atr;
   out.ema50     = eSlow[0];
   out.adx       = adx;
   out.rsi       = rsi0;
   out.htfTrend  = htfTrend;
   out.vwapBias  = vwapBias;
   out.erVal     = erFull;
   out.e50Crosses= e50Crosses;

   // Sinkronisasi gelombang jika harga sudah lari jauh melewati EMA 50
   if(c0 > (eSlow[0] + InpMaxBreakDistAtr * atr) && eFast[0] > eMid[0] && eMid[0] > eSlow[0])
      out.waveSyncDir = 1;
   else if(c0 < (eSlow[0] - InpMaxBreakDistAtr * atr) && eFast[0] < eMid[0] && eMid[0] < eSlow[0])
      out.waveSyncDir = -1;

   if(InpResetWaveOnOppRibbon)
   {
      if(gEma50WaveState == 1 && c0 < (eSlow[0] - 0.15 * atr) && eFast[0] < eMid[0] && eFast[0] < eSlow[0])
         out.oppRibbonReset = true;
      else if(gEma50WaveState == -1 && c0 > (eSlow[0] + 0.15 * atr) && eFast[0] > eMid[0] && eFast[0] > eSlow[0])
         out.oppRibbonReset = true;
   }

   if(InpEntryPattern == PATTERN_EMA50_FLIP)
   {
      bool recentBelowE50 = false;
      bool recentAboveE50 = false;
      for(int j = 0; j < e50Count; j++)
      {
         double cj = iClose(_Symbol, _Period, shift + j);
         double lj = iLow(_Symbol, _Period, shift + j);
         double hj = iHigh(_Symbol, _Period, shift + j);
         if(lj <= eSlow[j] || cj <= eSlow[j]) recentBelowE50 = true;
         if(hj >= eSlow[j] || cj >= eSlow[j]) recentAboveE50 = true;
      }

      double distFromE50 = c0 - eSlow[0];
      bool buyMomentumOk  = (hist0 > hist1 || rsi0 > rsi1);
      bool sellMomentumOk = (hist0 < hist1 || rsi0 < rsi1);

      bool buySniper = (gEma50WaveState <= 0)
                       && recentBelowE50
                       && (distFromE50 >= (0.12 * atr))
                       && (distFromE50 <= (InpMaxBreakDistAtr * atr))
                       && (eFast[0] > eMid[0])
                       && (eFast[0] > eFast[1])
                       && bullCandle
                       && (c0 > eFast[0])
                       && ((candleBody / candleRange) >= 0.35)
                       && (candleBody >= (0.30 * atr))
                       && (((h0 - c0) / candleRange) <= 0.40)
                       && buyMomentumOk
                       && spikeGuardOk
                       && adxOk
                       && chopOk
                       && htfBuyOk
                       && vwBuyOk;

      bool sellSniper = (gEma50WaveState >= 0)
                        && recentAboveE50
                        && ((-distFromE50) >= (0.12 * atr))
                        && ((-distFromE50) <= (InpMaxBreakDistAtr * atr))
                        && (eFast[0] < eMid[0])
                        && (eFast[0] < eFast[1])
                        && bearCandle
                        && (c0 < eFast[0])
                        && ((candleBody / candleRange) >= 0.35)
                        && (candleBody >= (0.30 * atr))
                        && (((c0 - l0) / candleRange) <= 0.40)
                        && sellMomentumOk
                        && spikeGuardOk
                        && adxOk
                        && chopOk
                        && htfSellOk
                        && vwSellOk;

      out.buyPatternOk  = buySniper;
      out.sellPatternOk = sellSniper;

      if(buySniper)
      {
         out.triggerDir  = 1;
         out.patternName = "E50Flip";
         out.buyScore    = MathMax(bScore, 85);
      }
      else if(sellSniper)
      {
         out.triggerDir  = -1;
         out.patternName = "E50Flip";
         out.sellScore   = MathMax(sScore, 85);
      }
      else
      {
         if(!whipsawOk)
            out.waitReason = StringFormat("CHOP EMA50 (%dx/%d)", e50Crosses, InpMaxEma50Crosses);
         else if(!erOk)
            out.waitReason = StringFormat("SIDEWAYS ER %.2f<%.2f", erFull, InpMinEfficiencyRatio);
         else if(!spikeGuardOk)
            out.waitReason = StringFormat("SPIKE GUARD (B:%.1f R:%.1f)", candleBody / atr, candleRange / atr);
         else if(gEma50WaveState == 1)
         {
            if(c0 < eSlow[0] && eFast[0] < eMid[0] && !adxOk)
               out.waitReason = StringFormat("FLIP SELL: ADX %.0f<%.0f", adx, effMinAdx);
            else if(c0 < eSlow[0] && eFast[0] < eMid[0])
               out.waitReason = "FLIP SELL: TUNGGU CANDLE";
            else
               out.waitReason = "WAVE BULL -> Tunggu Flip SELL";
         }
         else if(gEma50WaveState == -1)
         {
            if(c0 > eSlow[0] && eFast[0] > eMid[0] && !adxOk)
               out.waitReason = StringFormat("FLIP BUY: ADX %.0f<%.0f", adx, effMinAdx);
            else if(c0 > eSlow[0] && eFast[0] > eMid[0])
               out.waitReason = "FLIP BUY: TUNGGU CANDLE";
            else
               out.waitReason = "WAVE BEAR -> Tunggu Flip BUY";
         }
         else
         {
            out.waitReason = "WAIT: FLIP EMA50 + AWAN";
         }
      }
      return true;
   }

   if(out.buyPatternOk && out.buyGatesOk && bScore >= InpMinAccuracyScore)
   {
      out.triggerDir  = 1;
      out.patternName = buyCross ? "Cross+Conf" : (buyEma50Break ? "E50Break" : (buyPullback ? "Pullback" : "Momentum"));
   }
   else if(out.sellPatternOk && out.sellGatesOk && sScore >= InpMinAccuracyScore)
   {
      out.triggerDir  = -1;
      out.patternName = sellCross ? "Cross+Conf" : (sellEma50Break ? "E50Break" : (sellPullback ? "Pullback" : "Momentum"));
   }
   else
   {
      bool domBuy    = (bScore >= sScore);
      int  domScore  = domBuy ? bScore : sScore;
      bool domPat    = domBuy ? out.buyPatternOk : out.sellPatternOk;
      bool domHtf    = domBuy ? htfBuyOk : htfSellOk;
      bool domVw     = domBuy ? vwBuyOk : vwSellOk;
      bool domRsi    = domBuy ? rsiBuyOk : rsiSellOk;

      if(!whipsawOk)       out.waitReason = StringFormat("CHOP EMA50 (%dx/%d)", e50Crosses, InpMaxEma50Crosses);
      else if(!erOk)       out.waitReason = StringFormat("SIDEWAYS ER %.2f<%.2f", erFull, InpMinEfficiencyRatio);
      else if(!adxOk)      out.waitReason = StringFormat("WAIT: ADX %.0f<%.0f", adx, effMinAdx);
      else if(!noSpike)    out.waitReason = "WAIT: SPIKE/JAUH";
      else if(!domHtf)     out.waitReason = "WAIT: HTF OPP";
      else if(!domVw)      out.waitReason = "WAIT: VWAP OPP";
      else if(!domRsi)     out.waitReason = "WAIT: RSI EXTRM";
      else if(domScore < InpMinAccuracyScore)
                           out.waitReason = StringFormat("WAIT: SKOR %d<%d%%", domScore, InpMinAccuracyScore);
      else if(!domPat)     out.waitReason = "WAIT: CANDLE POLA";
      else                 out.waitReason = "WAIT: KONFLUENSI";
   }

   return true;
}

//+------------------------------------------------------------------+
//| Cek Guard Spread, Cooldown, Jam Trading & Daily Limit            |
//+------------------------------------------------------------------+
bool CanOpenNewPosition(int dir, double atr, const MqlTick &tick, string &blockReason)
{
   if(!IsWithinTradingHours())
   {
      blockReason = "Di luar jam trading";
      return false;
   }

   string dailyReason = "";
   if(IsDailyCircuitTripped(dailyReason))
   {
      blockReason = dailyReason;
      return false;
   }

   if(InpCooldownSec > 0 && gLastCloseTime > 0 && (NowTimestamp() - gLastCloseTime) < InpCooldownSec)
   {
      blockReason = "Cooldown pasca close";
      return false;
   }

   if(InpLossLockBars > 0 && gLastLossDir == dir && gLastLossBarTime > 0)
   {
      int barsAgo = iBarShift(_Symbol, _Period, gLastLossBarTime, false);
      if(barsAgo >= 0 && barsAgo < InpLossLockBars)
      {
         blockReason = StringFormat("Lock %s SL (%d/%d bar)", (dir == 1 ? "BUY" : "SELL"), barsAgo, InpLossLockBars);
         return false;
      }
   }

   if(InpUseLossStreakBrake && InpLossStreakTrigger > 0 && InpLossStreakBars > 0
      && gConsecLossCount >= InpLossStreakTrigger && gLastLossAnyBarTime > 0)
   {
      int streakMult = MathMin(3, (gConsecLossCount - InpLossStreakTrigger) + 1);
      int needBars   = InpLossStreakBars * streakMult;
      int barsAgo    = iBarShift(_Symbol, _Period, gLastLossAnyBarTime, false);
      if(barsAgo >= 0 && barsAgo < needBars)
      {
         blockReason = StringFormat("Rem %dx SL (%d/%d bar)", gConsecLossCount, barsAgo, needBars);
         return false;
      }
   }

   int spreadPts = (int)MathRound((tick.ask - tick.bid) * gInvPoint);
   if(InpMaxSpreadPts > 0 && spreadPts > InpMaxSpreadPts)
   {
      blockReason = StringFormat("Spread %d > Max %d pts", spreadPts, InpMaxSpreadPts);
      return false;
   }

   if(InpMaxSpreadAtrPct > 0.0 && atr > 0.0)
   {
      double spreadAtrPct = ((tick.ask - tick.bid) / atr) * 100.0;
      if(spreadAtrPct > InpMaxSpreadAtrPct)
      {
         blockReason = StringFormat("Spread %.1f%% > %.1f%% ATR", spreadAtrPct, InpMaxSpreadAtrPct);
         return false;
      }
   }

   int sameCount = CountOpenPositions(dir, false);
   if(sameCount >= InpMaxOpenPositions)
   {
      blockReason = "Maksimal posisi searah tercapai";
      return false;
   }

   if(!InpCloseOnOpposite && CountOpenPositions(-dir, false) > 0)
   {
      blockReason = "Ada posisi berlawanan terbuka";
      return false;
   }

   int accPos   = CountAccountManagedPositions();
   int maxSlots = GetAllowedAccountSlots();
   if(accPos >= maxSlots)
   {
      blockReason = StringFormat("Slot pair penuh (%d/%d | Modal %.0f %s)",
                                 accPos, maxSlots, AccountInfoDouble(ACCOUNT_BALANCE), gAccCurrency);
      return false;
   }

   double usedMargin = AccountInfoDouble(ACCOUNT_MARGIN);
   double marginLvl  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(InpMinMarginLevelPct > 0.0 && usedMargin > 0.0 && marginLvl < InpMinMarginLevelPct)
   {
      blockReason = StringFormat("Margin Level rendah (%.0f%% < %.0f%%)", marginLvl, InpMinMarginLevelPct);
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Eksekusi Entry Lengkap (Tahan Antrean Jika Opposite Closing)     |
//+------------------------------------------------------------------+
bool ExecuteArmedEntry(int dir, int score, double atr, double ema50, const string reasonTag, const MqlTick &tick, bool &waitRetry)
{
   waitRetry = false;
   if(!InpAutoTrade) return false;
   if(gEntryInFlight)
   {
      waitRetry = true;
      return false;
   }

   if(InpCloseOnOpposite)
   {
      if(CountOpenPositions(-dir, InpCloseManualPos) > 0)
      {
         CloseOppositePositions(dir, tick);
         if(CountOpenPositions(-dir, InpCloseManualPos) > 0)
         {
            waitRetry = true;
            LogThrottled("Menunggu posisi berlawanan selesai ditutup (async)...");
            return false;
         }
      }
   }

   string blockReason = "";
   if(!CanOpenNewPosition(dir, atr, tick, blockReason))
   {
      gLastBlockReason = blockReason;
      gLastBlockTime   = NowTimestamp();
      if(InpCooldownSec > 0 && gLastCloseTime > 0 && (NowTimestamp() - gLastCloseTime) < InpCooldownSec)
         waitRetry = true;
      LogThrottled("Entry diblokir: " + blockReason);
      return false;
   }

   string tag = StringFormat("%s(%d%%)", reasonTag, score);
   if(SendUltraFastEntry(dir == 1, atr, ema50, tick, tag))
   {
      gLastBlockReason  = "";
      gLastEntryBarTime = iTime(_Symbol, _Period, 0);
      gArmedDir = 0;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Sinkronisasi Gelombang EMA 50 Awal dari Histori                  |
//+------------------------------------------------------------------+
bool SyncInitialWaveState()
{
   int totalBars = iBars(_Symbol, _Period);
   int lookback  = MathMin(totalBars - 2, 200);
   if(lookback < 3) return false;

   double closes[], e8[], e21[], e50[];
   ArraySetAsSeries(closes, true);
   ArraySetAsSeries(e8,     true);
   ArraySetAsSeries(e21,    true);
   ArraySetAsSeries(e50,    true);

   // Panggil CopyBuffer langsung agar MT5 Strategy Tester langsung menghitung indikator
   int gotSlow = CopyBuffer(hEmaSlow, 0, 1, lookback, e50);
   if(gotSlow < 3) return false;
   int gotMid  = CopyBuffer(hEmaMid,  0, 1, gotSlow, e21);
   int gotFast = CopyBuffer(hEmaFast, 0, 1, gotSlow, e8);
   int gotCls  = CopyClose(_Symbol, _Period, 1, gotSlow, closes);
   int useBars = MathMin(MathMin(gotSlow, gotMid), MathMin(gotFast, gotCls));
   if(useBars < 3) return false;

   if(e8[0] <= 0.0 || e8[0] == EMPTY_VALUE ||
      e21[0] <= 0.0 || e21[0] == EMPTY_VALUE ||
      e50[0] <= 0.0 || e50[0] == EMPTY_VALUE)
      return false;

   int state = 0;
   for(int k = useBars - 1; k >= 0; k--)
   {
      if(e8[k] <= 0.0 || e21[k] <= 0.0 || e50[k] <= 0.0 ||
         e8[k] == EMPTY_VALUE || e21[k] == EMPTY_VALUE || e50[k] == EMPTY_VALUE)
         continue;
      if(closes[k] > e50[k] && e8[k] > e21[k])      state = 1;
      else if(closes[k] < e50[k] && e8[k] < e21[k]) state = -1;
   }

   if(CountOpenPositions(1, false) > 0)       state = 1;
   else if(CountOpenPositions(-1, false) > 0) state = -1;

   gEma50WaveState = state;
   return true;
}

//+------------------------------------------------------------------+
//| Cek Apakah Bar Baru Sudah Terbentuk                              |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime curBar = iTime(_Symbol, _Period, 0);
   if(curBar == 0) return false;
   if(curBar != gLastBarTime)
   {
      gLastBarTime = curBar;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   gIsTester  = (bool)MQLInfoInteger(MQL_TESTER);
   gAccCurrency = AccountInfoString(ACCOUNT_CURRENCY);
   if(gAccCurrency == "") gAccCurrency = "USD";
   gInitAccountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   gPoint     = _Point;
   gInvPoint  = (gPoint > 0.0) ? (1.0 / gPoint) : 100000.0;
   gDigits    = _Digits;
   gMinLot    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   gMaxLot    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   gStepLot   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(gStepLot <= 0.0) gStepLot = 0.01;

   if(gStepLot >= 1.0)       gLotDigits = 0;
   else if(gStepLot >= 0.1)  gLotDigits = 1;
   else if(gStepLot >= 0.01) gLotDigits = 2;
   else                      gLotDigits = 3;

   InitLotControlState();
   gFillingMode = DetectFillingMode(_Symbol);
   gEffHtf      = ResolveHigherTimeframe(_Period, InpHtfTimeframe);

   hEmaFast = iMA(_Symbol, _Period, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaMid  = iMA(_Symbol, _Period, InpEmaMid,  0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow = iMA(_Symbol, _Period, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   hAtr     = iATR(_Symbol, _Period, InpAtrPeriod);
   hRsi     = iRSI(_Symbol, _Period, InpRsiPeriod, PRICE_CLOSE);
   hMacd    = iMACD(_Symbol, _Period, 12, 26, 9, PRICE_CLOSE);
   hAdx     = iADX(_Symbol, _Period, InpAdxPeriod);
   hHtfFast = iMA(_Symbol, gEffHtf, 8,  0, MODE_EMA, PRICE_CLOSE);
   hHtfSlow = iMA(_Symbol, gEffHtf, 21, 0, MODE_EMA, PRICE_CLOSE);

   if(hEmaFast == INVALID_HANDLE || hEmaMid == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE ||
      hAtr == INVALID_HANDLE || hRsi == INVALID_HANDLE || hMacd == INVALID_HANDLE ||
      hAdx == INVALID_HANDLE || hHtfFast == INVALID_HANDLE || hHtfSlow == INVALID_HANDLE)
   {
      Print("Gagal membuat handle indikator! Error: ", GetLastError());
      return INIT_FAILED;
   }

   ArrayResize(gTracks, 0);
   ArrayInitialize(gTickBids, 0.0);
   gTickCount         = 0;
   gEntryInFlight     = false;
   gEntrySentMs       = 0;
   gEntryReqId        = 0;
   gArmedDir          = 0;
   gArmedEma50        = 0.0;
   gEma50WaveState    = 0;
   gWaveSynced        = false;
   gLastBarTime       = iTime(_Symbol, _Period, 0);
   gLastSignalBarTime = 0;
   gLastEntryBarTime  = 0;
   gLastCloseTime     = 0;
   gLastBlockReason   = "";
   gLastBlockTime     = 0;
   gLastLossDir        = 0;
   gLastLossBarTime    = 0;
   gConsecLossCount    = 0;
   gLastLossAnyBarTime = 0;
   gLiveAtr           = 0.0;
   gLiveEma8          = 0.0;
   gLiveEma21         = 0.0;
   gLiveEma50         = 0.0;
   gLiveClose1        = 0.0;
   gLastCloseDispMs   = 0.0;
   gLastCloseFillMs   = 0.0;
   gAvgCloseFillMs    = 0.0;
   gCloseFillCount    = 0;
   gLastEntryDispMs   = 0.0;

   gVwapCacheDay      = 0;
   gVwapCacheBar1Time = 0;
   gVwapCacheSumPV1   = 0.0;
   gVwapCacheSumV1    = 0.0;

   ZeroMemory(gLastEval);
   RefreshLiveMarketCache();
   gWaveSynced = SyncInitialWaveState();
   LoadDailyStats();

   ObjectDelete(0, BG_CANVAS_NAME);
   ObjectDelete(0, DASH_CANVAS_NAME);
   DestroyLotButtons();
   gBgCreated         = false;
   gDashCreated       = false;
   gVisualReady       = false;
   gScrollDirty       = false;
   gTimerFast         = false;
   gNeedOverlayRedraw = true;

   if(IsVisualEnabled())
   {
      ApplyTradingViewChartTheme();
      EventSetMillisecondTimer(500);
      gTimerFast = true;
      RenderAllVisuals(true);
   }

   PrintFormat("Robot Tradet v2.36 aktif pada %s (%s) | Wave:%d | AutoATR:%s | Chop:%s | Mode:%d | Step:%.0f %s (x%.2f) | Akun: %.2f %s",
               _Symbol, EnumToString(_Period), gEma50WaveState, (InpAutoAtrScale ? "ON" : "OFF"),
               (InpUseChopGuard ? "ON" : "OFF"), (int)InpProfitCloseMode,
               GetEffectiveBalancePerStep(), gAccCurrency, GetUsdToAccCurrencyRate(),
               gInitAccountBalance, gAccCurrency);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   gTimerFast = false;

   IndicatorRelease(hEmaFast);
   IndicatorRelease(hEmaMid);
   IndicatorRelease(hEmaSlow);
   IndicatorRelease(hAtr);
   IndicatorRelease(hRsi);
   IndicatorRelease(hMacd);
   IndicatorRelease(hAdx);
   IndicatorRelease(hHtfFast);
   IndicatorRelease(hHtfSlow);

   if(gBgCreated)
   {
      gBgCanvas.Destroy();
      gBgCreated = false;
   }
   if(gDashCreated)
   {
      gDashCanvas.Destroy();
      gDashCreated = false;
   }

   DestroyLotButtons();
   if(reason == REASON_REMOVE || reason == REASON_PARAMETERS)
      ClearLotControlState();

   ObjectDelete(0, BG_CANVAS_NAME);
   ObjectDelete(0, DASH_CANVAS_NAME);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Timer function (jamin visual langsung tampil & smooth scroll)    |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(!IsVisualEnabled()) return;

   if(gScrollDirty)
   {
      gScrollDirty = false;
      gLastChartEventMs = GetTickCount();
      RenderOnChartChange();
   }

   if(!gVisualReady)
      RenderAllVisuals(true);
   else if(gTimerFast && !gScrollDirty)
   {
      EventKillTimer();
      gTimerFast = false;
   }
}

//+------------------------------------------------------------------+
//| ChartEvent function (redraw cepat saat zoom/scroll/resize)       |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(!IsVisualEnabled()) return;
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == BTN_LOT_MODE || sparam == BTN_LOT_MINUS || sparam == BTN_LOT_PLUS)
      {
         HandleLotButtonClick(sparam);
         return;
      }
   }
   if(id == CHARTEVENT_CHART_CHANGE)
   {
      gNeedOverlayRedraw = true;
      uint nowMs = GetTickCount();
      if(gLastChartEventMs != 0 && (nowMs - gLastChartEventMs) < 50)
      {
         gScrollDirty = true;
         if(!gTimerFast)
         {
            EventSetMillisecondTimer(60);
            gTimerFast = true;
         }
         return;
      }
      gScrollDirty = false;
      gLastChartEventMs = nowMs;
      RenderOnChartChange();
   }
}

//+------------------------------------------------------------------+
//| OnTradeTransaction: Ukur Latency Fill Asli & Bersihkan Status    |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   // 1. Tangani respon request async dari broker
   if(trans.type == TRADE_TRANSACTION_REQUEST)
   {
      bool ok = (result.retcode == TRADE_RETCODE_DONE ||
                 result.retcode == TRADE_RETCODE_PLACED ||
                 result.retcode == TRADE_RETCODE_DONE_PARTIAL);

      if(gEntryInFlight && result.request_id == gEntryReqId && !ok)
      {
         gEntryInFlight = false;
         if(result.retcode == TRADE_RETCODE_INVALID_FILL)
            gFillingMode = RotateFillingMode(gFillingMode);
         PrintFormat("Async Entry ditolak (%u): %s", result.retcode, result.comment);
      }

      int n = ArraySize(gTracks);
      for(int i = 0; i < n; i++)
      {
         if(gTracks[i].closePending && gTracks[i].closeReqId == result.request_id)
         {
            if(!ok)
            {
               gTracks[i].closePending = false;
               if(result.retcode == TRADE_RETCODE_INVALID_FILL)
                  gFillingMode = RotateFillingMode(gFillingMode);
               PrintFormat("Async Close #%I64u ditolak (%u): %s (akan retry otomatis)",
                           gTracks[i].ticket, result.retcode, result.comment);
            }
            break;
         }
      }
   }

   // 2. Tangani eksekusi deal masuk/keluar
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD && trans.deal > 0)
   {
      if(!HistoryDealSelect(trans.deal)) return;
      string dealSym = HistoryDealGetString(trans.deal, DEAL_SYMBOL);
      bool   sameSym = (dealSym == _Symbol);
      if(!sameSym && !InpAccountWideDailyLimit) return;

      ulong dMagic = (ulong)HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
      if(!IsManagedMagic(dMagic, InpCloseManualPos)) return;

      ENUM_DEAL_ENTRY dEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
      long posId = HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);

      if(dEntry == DEAL_ENTRY_IN)
      {
         if(sameSym) gEntryInFlight = false;
      }
      else if(dEntry == DEAL_ENTRY_OUT || dEntry == DEAL_ENTRY_INOUT)
      {
         if(sameSym)
         {
            // Hitung latency aktual dari trigger sampai deal masuk
            int n = ArraySize(gTracks);
            for(int i = 0; i < n; i++)
            {
               if(gTracks[i].posId == posId && gTracks[i].triggerUs > 0)
               {
                  double fillMs = (double)(GetMicrosecondCount() - gTracks[i].triggerUs) / 1000.0;
                  gLastCloseFillMs = fillMs;
                  gCloseFillCount++;
                  gAvgCloseFillMs = ((gAvgCloseFillMs * (gCloseFillCount - 1)) + fillMs) / gCloseFillCount;
                  break;
               }
            }
         }

         double net = HistoryDealGetDouble(trans.deal, DEAL_PROFIT)
                    + HistoryDealGetDouble(trans.deal, DEAL_SWAP)
                    + HistoryDealGetDouble(trans.deal, DEAL_COMMISSION)
                    + HistoryDealGetDouble(trans.deal, DEAL_FEE);

         CheckNewStatsDay();
         gTodayTrades++;
         gTodayNetPL += net;
         if(net >= 0.0) gTodayWins++;
         else           gTodayLosses++;

         if(sameSym)
         {
            gLastCloseTime = NowTimestamp();
            if(net < 0.0)
            {
               ENUM_DEAL_TYPE dType = (ENUM_DEAL_TYPE)HistoryDealGetInteger(trans.deal, DEAL_TYPE);
               // Deal keluar BUY adalah SELL; deal keluar SELL adalah BUY
               gLastLossDir        = (dType == DEAL_TYPE_SELL) ? 1 : ((dType == DEAL_TYPE_BUY) ? -1 : 0);
               gLastLossBarTime    = iTime(_Symbol, _Period, 0);
               gLastLossAnyBarTime = gLastLossBarTime;
               gConsecLossCount++;
               if(InpResetWaveOnSL && gLastLossDir != 0 && gEma50WaveState == gLastLossDir)
               {
                  gEma50WaveState = 0;
                  PrintFormat("WAVE RESET ON LOSS: Gelombang %s dibuka kembali (jeda %d bar berlaku).",
                              (gLastLossDir == 1 ? "BULL" : "BEAR"), InpLossLockBars);
               }
            }
            else if(net > 0.0)
            {
               gLastLossDir        = 0;
               gLastLossBarTime    = 0;
               gLastLossAnyBarTime = 0;
               gConsecLossCount    = 0;
            }
            PrintFormat("DEAL CLOSED | PosID=%I64d | Net=%.2f %s | FillLatency=%.2f ms",
                        posId, net, gAccCurrency, gLastCloseFillMs);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Expert tick function (Hot-Path Profit Close Pertama!)            |
//+------------------------------------------------------------------+
void OnTick()
{
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return;

   gHudSpreadPts = (int)MathRound((tick.ask - tick.bid) * gInvPoint);
   PushTickBid(tick.bid);

   //--- PRIORITAS #1: Monitor & Close Profit Secepat Kilat (Zero Indicator Overhead)
   FastProfitMonitor(tick);

   //--- PRIORITAS #1.5: Auto Pasang Hard SL Awal pada Posisi Manual (SL = 0)
   EnsureManualHardSL(tick);

   //--- PRIORITAS #2: Auto Break-Even Proteksi Profit
   ManageBreakEven(tick);

   //--- Timeout guard entry in-flight (cepat 1000ms)
   if(gEntryInFlight && (GetTickCount64() - gEntrySentMs) >= 1000)
      gEntryInFlight = false;

   bool isNewBar = IsNewBar();
   if(isNewBar || gLiveAtr <= 0.0)
      RefreshLiveMarketCache();
   if(!gWaveSynced)
      gWaveSynced = SyncInitialWaveState();
   if(isNewBar)
   {
      gNeedOverlayRedraw = true;
      CheckRibbonFlipProfitExit(tick);
   }
   datetime curBar = iTime(_Symbol, _Period, 0);

   //--- PRIORITAS #3: Evaluasi Sinyal & Eksekusi Auto-Entry Akurasi Tinggi
   if(InpAutoTrade && curBar != 0)
   {
      // Cek apakah ada sinyal ter-arm yang menunggu close posisi berlawanan / tick confirm
      if(gArmedDir != 0)
      {
         if(NowTimestamp() > gArmedExpireTime)
         {
            gArmedDir = 0;
         }
         else if(!InpUseTickConfirm || CheckTickMomentum(gArmedDir == 1))
         {
            bool waitRetry = false;
            ExecuteArmedEntry(gArmedDir, gArmedScore, gArmedAtr, gArmedEma50, gArmedReason, tick, waitRetry);
         }
      }

      bool shouldEval = false;
      int  evalShift  = 1;

      if(InpExecTiming == TIMING_BAR_CLOSE)
      {
         if(isNewBar && curBar != gLastSignalBarTime)
         {
            shouldEval = true;
            evalShift  = 1;
         }
      }
      else
      {
         if(curBar != gLastEntryBarTime && curBar != gLastSignalBarTime)
         {
            shouldEval = true;
            evalShift  = 0;
         }
      }

      if(shouldEval && gWaveSynced)
      {
         SignalEval ev;
         if(EvaluateMarketSignal(evalShift, ev))
         {
            gLastEval = ev;
            bool inSess = IsWithinTradingHours();
            if(ev.triggerDir != 0)
            {
               if(InpAllowSessionRetest && !inSess)
               {
                  // Jangan kunci gelombang jika flip awal terjadi di luar jam sesi;
                  // biarkan siap menangkap retest EMA 50 saat sesi aktif dibuka.
                  if(InpExecTiming == TIMING_BAR_CLOSE)
                     gLastSignalBarTime = curBar;
                  gLastBlockReason = "Luar jam sesi (tunggu retest)";
                  gLastBlockTime   = NowTimestamp();
               }
               else
               {
                  gEma50WaveState = ev.triggerDir;
                  if(InpExecTiming == TIMING_BAR_CLOSE)
                     gLastSignalBarTime = curBar;

                  int score = (ev.triggerDir == 1) ? ev.buyScore : ev.sellScore;
                  bool waitRetry = false;
                  bool tickReady = (!InpUseTickConfirm || CheckTickMomentum(ev.triggerDir == 1));
                  if(tickReady && ExecuteArmedEntry(ev.triggerDir, score, ev.atr, ev.ema50, ev.patternName, tick, waitRetry))
                  {
                     if(InpExecTiming == TIMING_FAST_INTRABAR)
                        gLastSignalBarTime = curBar;
                  }
                  else if(!tickReady || waitRetry)
                  {
                     gArmedDir        = ev.triggerDir;
                     gArmedScore      = score;
                     gArmedAtr        = ev.atr;
                     gArmedEma50      = ev.ema50;
                     gArmedReason     = ev.patternName;
                     gArmedExpireTime = NowTimestamp() + MathMax(5, InpTickConfirmWindowSec);
                     gLastSignalBarTime = curBar;
                  }
               }
            }
            else if(ev.waveSyncDir != 0 && (!InpAllowSessionRetest || inSess))
            {
               gEma50WaveState = ev.waveSyncDir;
            }
            else if(ev.oppRibbonReset && (!InpAllowSessionRetest || inSess) && CountOpenPositions(gEma50WaveState, false) == 0)
            {
               PrintFormat("WAVE RESET ON OPP RIBBON: Gelombang %s di-reset ke netral (siap BUY/SELL baru).",
                           (gEma50WaveState == 1 ? "BULL" : "BEAR"));
               gEma50WaveState = 0;
            }
         }
      }
   }

   //--- PRIORITAS #4: Update Visual & Dashboard (Selalu Terakhir & Di-Throttle)
   if(IsVisualEnabled())
      RenderAllVisuals(isNewBar);
}

//+------------------------------------------------------------------+
//| Helper Visual: Format Singkat Timeframe ala TradingView          |
//+------------------------------------------------------------------+
string FormatShortTimeframe(ENUM_TIMEFRAMES tf)
{
   switch(tf)
   {
      case PERIOD_M1:  return "M1";
      case PERIOD_M2:  return "M2";
      case PERIOD_M3:  return "M3";
      case PERIOD_M4:  return "M4";
      case PERIOD_M5:  return "M5";
      case PERIOD_M6:  return "M6";
      case PERIOD_M10: return "M10";
      case PERIOD_M12: return "M12";
      case PERIOD_M15: return "M15";
      case PERIOD_M20: return "M20";
      case PERIOD_M30: return "M30";
      case PERIOD_H1:  return "1H";
      case PERIOD_H2:  return "2H";
      case PERIOD_H3:  return "3H";
      case PERIOD_H4:  return "4H";
      case PERIOD_H6:  return "6H";
      case PERIOD_H8:  return "8H";
      case PERIOD_H12: return "12H";
      case PERIOD_D1:  return "1D";
      case PERIOD_W1:  return "1W";
      case PERIOD_MN1: return "1M";
   }
   return EnumToString(tf);
}

//+------------------------------------------------------------------+
//| Helper Visual: Terapkan Tema Chart ala TradingView               |
//+------------------------------------------------------------------+
void ApplyTradingViewChartTheme()
{
   if(InpChartTheme == TV_THEME_NONE)
   {
      ChartSetInteger(0, CHART_FOREGROUND, false);
      return;
   }

   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_FOREGROUND, false);
   ChartSetInteger(0, CHART_SHOW_GRID, true);
   ChartSetInteger(0, CHART_SHIFT, true);
   ChartSetDouble(0, CHART_SHIFT_SIZE, 18.0);
   ChartSetInteger(0, CHART_SHOW_ASK_LINE, true);
   ChartSetInteger(0, CHART_SHOW_BID_LINE, true);
   ChartSetInteger(0, CHART_SHOW_PERIOD_SEP, false);
   ChartSetInteger(0, CHART_SHOW_VOLUMES, CHART_VOLUME_HIDE);

   if(InpChartTheme == TV_THEME_DARK)
   {
      ChartSetInteger(0, CHART_COLOR_BACKGROUND,  C'19,23,34');
      ChartSetInteger(0, CHART_COLOR_FOREGROUND,  C'178,181,190');
      ChartSetInteger(0, CHART_COLOR_GRID,        C'30,34,45');
   }
   else
   {
      ChartSetInteger(0, CHART_COLOR_BACKGROUND,  clrWhite);
      ChartSetInteger(0, CHART_COLOR_FOREGROUND,  C'54,58,69');
      ChartSetInteger(0, CHART_COLOR_GRID,        C'238,241,247');
   }

   ChartSetInteger(0, CHART_COLOR_CHART_UP,    C'38,166,154');
   ChartSetInteger(0, CHART_COLOR_CHART_DOWN,  C'239,83,80');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'38,166,154');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'239,83,80');
   ChartSetInteger(0, CHART_COLOR_CHART_LINE,  C'41,98,255');
   ChartSetInteger(0, CHART_COLOR_BID,         C'120,123,134');
   ChartSetInteger(0, CHART_COLOR_ASK,         C'239,83,80');
   ChartSetInteger(0, CHART_COLOR_STOP_LEVEL,  C'245,158,11');
}

//+------------------------------------------------------------------+
//| Helper Visual: Gambar Garis Anti-Aliased                         |
//+------------------------------------------------------------------+
void DrawThickLine(CCanvas &c, int x1, int y1, int x2, int y2, uint clr, int width)
{
   c.LineAA(x1, y1, x2, y2, clr);
   if(width >= 2)
   {
      c.LineAA(x1, y1 + 1, x2, y2 + 1, clr);
      c.LineAA(x1 + 1, y1, x2 + 1, y2, clr);
   }
}

//+------------------------------------------------------------------+
//| Helper Visual: Gambar Badge Sinyal BUY / SELL ala TradingView    |
//+------------------------------------------------------------------+
void DrawSignalBadge(CCanvas &c, int x, int anchorY, bool isBuy)
{
   string label = isBuy ? "BUY" : "SELL";
   c.FontSet("Arial", -66, FW_BOLD);

   int tw = 0, th = 0;
   c.TextSize(label, tw, th);

   int boxW = tw + 12;
   int boxH = th + 5;
   int triH = 5;
   int gap  = 7;

   uint bgClr     = isBuy ? ColorToARGB(C'8,153,129', 248) : ColorToARGB(C'242,54,69', 248);
   uint borderClr = isBuy ? ColorToARGB(C'38,200,175', 255) : ColorToARGB(C'255,115,125', 255);
   uint txtClr    = ColorToARGB(clrWhite, 255);

   if(isBuy)
   {
      int topY = anchorY + gap + triH;
      c.FillTriangle(x, topY - triH, x - 4, topY, x + 4, topY, bgClr);
      c.FillRectangle(x - boxW / 2, topY, x + boxW / 2, topY + boxH, bgClr);
      c.Rectangle(x - boxW / 2, topY, x + boxW / 2, topY + boxH, borderClr);
      c.TextOut(x, topY + boxH / 2, label, txtClr, TA_CENTER | TA_VCENTER);
   }
   else
   {
      int botY = anchorY - gap - triH;
      c.FillTriangle(x, botY + triH, x - 4, botY, x + 4, botY, bgClr);
      c.FillRectangle(x - boxW / 2, botY - boxH, x + boxW / 2, botY, bgClr);
      c.Rectangle(x - boxW / 2, botY - boxH, x + boxW / 2, botY, borderClr);
      c.TextOut(x, botY - boxH / 2, label, txtClr, TA_CENTER | TA_VCENTER);
   }
}

//+------------------------------------------------------------------+
//| Render Overlay Chart: EMA 8/21/50, Session VWAP & Signal Badges  |
//+------------------------------------------------------------------+
bool RenderChartOverlay()
{
   if(!InpShowVisuals)
   {
      if(gBgCreated)
      {
         gBgCanvas.Destroy();
         gBgCreated = false;
      }
      return true;
   }

   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(chartW <= 20 || chartH <= 20) return false;

   if(gBgCreated && ObjectFind(0, BG_CANVAS_NAME) < 0)
   {
      gBgCanvas.Destroy();
      gBgCreated = false;
   }

   if(!gBgCreated)
   {
      if(ObjectFind(0, BG_CANVAS_NAME) >= 0) ObjectDelete(0, BG_CANVAS_NAME);
      if(!gBgCanvas.CreateBitmapLabel(0, 0, BG_CANVAS_NAME, 0, 0, chartW, chartH, COLOR_FORMAT_ARGB_NORMALIZE))
      {
         gBgCanvas.Destroy();
         return false;
      }
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_BACK, true);
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_HIDDEN, true);
      gBgCreated  = true;
      gLastChartW = chartW;
      gLastChartH = chartH;
      if(gDashCreated)
      {
         gDashCanvas.Destroy();
         gDashCreated = false;
      }
      DestroyLotButtons();
   }
   else if(chartW != gLastChartW || chartH != gLastChartH)
   {
      gBgCanvas.Resize(chartW, chartH);
      gLastChartW = chartW;
      gLastChartH = chartH;
   }

   gBgCanvas.Erase(0);

   int firstVisible = (int)ChartGetInteger(0, CHART_FIRST_VISIBLE_BAR);
   int visibleBars  = (int)ChartGetInteger(0, CHART_VISIBLE_BARS);
   int totalBars    = iBars(_Symbol, _Period);
   int cFast = BarsCalculated(hEmaFast);
   int cMid  = BarsCalculated(hEmaMid);
   int cSlow = BarsCalculated(hEmaSlow);
   int maxBars = totalBars;
   if(cFast > 0) maxBars = MathMin(maxBars, cFast);
   if(cMid  > 0) maxBars = MathMin(maxBars, cMid);
   if(cSlow > 0) maxBars = MathMin(maxBars, cSlow);
   if(maxBars < 10 || visibleBars <= 0) return false;

   int chartScale = (int)ChartGetInteger(0, CHART_SCALE);
   int barPx      = 1 << MathMax(0, MathMin(5, chartScale));
   int fullWBars  = (chartW / MathMax(1, barPx)) + 6;
   int effVisBars = MathMax(visibleBars, fullWBars);

   int visOldest = MathMin(maxBars - 2, firstVisible + 2);
   int visNewest = MathMax(0, firstVisible - effVisBars);
   if(visOldest <= visNewest) return false;

   int dayBars    = (86400 / MathMax(60, PeriodSeconds(_Period))) + 20;
   int copyOldest = MathMin(maxBars - 1, visOldest + MathMax(200, MathMin(1500, dayBars)));
   int copyStart  = visNewest;
   int avail      = copyOldest - copyStart + 1;
   if(avail < 5) return false;

   datetime times[];
   double opens[], highs[], lows[], closes[], e8[], e21[], e50[], rsi[], atr[];
   long vols[];

   ArraySetAsSeries(times,  true);
   ArraySetAsSeries(opens,  true);
   ArraySetAsSeries(highs,  true);
   ArraySetAsSeries(lows,   true);
   ArraySetAsSeries(closes, true);
   ArraySetAsSeries(vols,   true);
   ArraySetAsSeries(e8,     true);
   ArraySetAsSeries(e21,    true);
   ArraySetAsSeries(e50,    true);
   ArraySetAsSeries(rsi,    true);
   ArraySetAsSeries(atr,    true);

   if(CopyTime(_Symbol, _Period, copyStart, avail, times)      < avail) return false;
   if(CopyOpen(_Symbol, _Period, copyStart, avail, opens)      < avail) return false;
   if(CopyHigh(_Symbol, _Period, copyStart, avail, highs)      < avail) return false;
   if(CopyLow(_Symbol, _Period, copyStart, avail, lows)        < avail) return false;
   if(CopyClose(_Symbol, _Period, copyStart, avail, closes)    < avail) return false;
   if(CopyTickVolume(_Symbol, _Period, copyStart, avail, vols) < avail) return false;
   if(CopyBuffer(hEmaFast, 0, copyStart, avail, e8)            < avail) return false;
   if(CopyBuffer(hEmaMid,  0, copyStart, avail, e21)           < avail) return false;
   if(CopyBuffer(hEmaSlow, 0, copyStart, avail, e50)           < avail) return false;
   if(CopyBuffer(hRsi,     0, copyStart, avail, rsi)           < avail) return false;
   if(CopyBuffer(hAtr,     0, copyStart, avail, atr)           < avail) return false;

   double vwapArr[];
   bool   isNewDay[], sigBuy[], sigSell[];
   ArrayResize(vwapArr,  avail);
   ArrayResize(isNewDay, avail);
   ArrayResize(sigBuy,   avail);
   ArrayResize(sigSell,  avail);
   ArrayInitialize(sigBuy,  false);
   ArrayInitialize(sigSell, false);

   int oldest = avail - 1;
   datetime prevDay = times[oldest] - (times[oldest] % 86400);
   double hlc3Old = (highs[oldest] + lows[oldest] + closes[oldest]) / 3.0;
   double vOld    = (double)(vols[oldest] > 0 ? vols[oldest] : 1);
   double sumPV   = hlc3Old * vOld;
   double sumV    = vOld;

   vwapArr[oldest]  = sumPV / sumV;
   isNewDay[oldest] = true;

   int lastVisSig = 0;
   for(int k = avail - 2; k >= 0; k--)
   {
      datetime barDay = times[k] - (times[k] % 86400);
      bool newDay = (barDay != prevDay);
      isNewDay[k] = newDay;
      if(newDay)
      {
         sumPV = 0.0;
         sumV  = 0.0;
         prevDay = barDay;
      }

      double hlc3 = (highs[k] + lows[k] + closes[k]) / 3.0;
      double v    = (double)(vols[k] > 0 ? vols[k] : 1);
      sumPV += hlc3 * v;
      sumV  += v;
      vwapArr[k] = (sumV > 0.0) ? (sumPV / sumV) : closes[k];

      if(atr[k] <= 0.0) continue;
      double rng  = MathMax(gPoint, highs[k] - lows[k]);
      double body = MathAbs(closes[k] - opens[k]);

      if(InpEntryPattern == PATTERN_EMA50_FLIP)
      {
         bool bullFlip = (lastVisSig <= 0)
                         && (closes[k] >= e50[k] + 0.12 * atr[k])
                         && (e8[k] > e21[k]) && (e8[k] > e8[k + 1])
                         && (closes[k] > opens[k]) && (closes[k] > e8[k])
                         && ((body / rng) >= 0.35);

         bool bearFlip = (lastVisSig >= 0)
                         && (closes[k] <= e50[k] - 0.12 * atr[k])
                         && (e8[k] < e21[k]) && (e8[k] < e8[k + 1])
                         && (closes[k] < opens[k]) && (closes[k] < e8[k])
                         && ((body / rng) >= 0.35);

         if(bullFlip)      { sigBuy[k]  = true; lastVisSig = 1; }
         else if(bearFlip) { sigSell[k] = true; lastVisSig = -1; }
      }
      else
      {
         bool bullCross = (e8[k] > e21[k]) && (e8[k + 1] <= e21[k + 1]) && (closes[k] > opens[k]);
         bool bearCross = (e8[k] < e21[k]) && (e8[k + 1] >= e21[k + 1]) && (closes[k] < opens[k]);

         bool bullPb = (e8[k] > e21[k] && e21[k] > e50[k])
                       && (lows[k] <= e8[k] + 0.25 * atr[k])
                       && (closes[k] > opens[k]) && (closes[k] > e8[k])
                       && ((body / rng) >= 0.38)
                       && (rsi[k] >= InpRsiBuyMin && rsi[k] <= InpRsiBuyMax);

         bool bearPb = (e8[k] < e21[k] && e21[k] < e50[k])
                       && (highs[k] >= e8[k] - 0.25 * atr[k])
                       && (closes[k] < opens[k]) && (closes[k] < e8[k])
                       && ((body / rng) >= 0.38)
                       && (rsi[k] >= InpRsiSellMin && rsi[k] <= InpRsiSellMax);

         if((bullCross || (bullPb && lastVisSig != 1)) && closes[k] > vwapArr[k])
         {
            sigBuy[k]  = true;
            lastVisSig = 1;
         }
         else if((bearCross || (bearPb && lastVisSig != -1)) && closes[k] < vwapArr[k])
         {
            sigSell[k] = true;
            lastVisSig = -1;
         }
      }
   }

   int startVis = MathMin(avail - 2, visOldest - copyStart);
   int endVis   = 0;
   if(startVis <= endVis) return false;

   int xs[], y8[], y21[], y50[], yVw[], yHi[], yLo[];
   bool validXY[];
   ArrayResize(xs,      avail);
   ArrayResize(y8,      avail);
   ArrayResize(y21,     avail);
   ArrayResize(y50,     avail);
   ArrayResize(yVw,     avail);
   ArrayResize(yHi,     avail);
   ArrayResize(yLo,     avail);
   ArrayResize(validXY, avail);
   ArrayInitialize(validXY, false);

   for(int k = startVis; k >= endVis; k--)
   {
      int xTmp = 0, yTmp = 0;
      if(!ChartTimePriceToXY(0, 0, times[k], closes[k], xTmp, yTmp)) continue;
      xs[k] = xTmp;
      ChartTimePriceToXY(0, 0, times[k], e8[k],      xTmp, y8[k]);
      ChartTimePriceToXY(0, 0, times[k], e21[k],     xTmp, y21[k]);
      ChartTimePriceToXY(0, 0, times[k], e50[k],     xTmp, y50[k]);
      ChartTimePriceToXY(0, 0, times[k], vwapArr[k], xTmp, yVw[k]);
      ChartTimePriceToXY(0, 0, times[k], highs[k],   xTmp, yHi[k]);
      ChartTimePriceToXY(0, 0, times[k], lows[k],    xTmp, yLo[k]);
      validXY[k] = true;
   }

   //--- Watermark Simbol & Timeframe di Tengah Chart ala TradingView
   if(InpShowWatermark)
   {
      uchar wmAlpha = (InpChartTheme == TV_THEME_LIGHT) ? 24 : 28;
      uint  wmClr   = ColorToARGB(C'120,123,134', wmAlpha);
      string wmMain = StringFormat("%s  •  %s", _Symbol, FormatShortTimeframe(_Period));
      gBgCanvas.FontSet("Arial", -420, FW_BOLD);
      gBgCanvas.TextOut(chartW / 2, chartH / 2 - 14, wmMain, wmClr, TA_CENTER | TA_VCENTER);

      gBgCanvas.FontSet("Arial", -110, FW_BOLD);
      gBgCanvas.TextOut(chartW / 2, chartH / 2 + 26, "ROBOT TRADET  |  ULTRA-FAST SCALPER", wmClr, TA_CENTER | TA_VCENTER);
   }

   //--- EMA 8-21 Ribbon Cloud Fill ala TradingView
   int clampedOp     = MathMax(0, MathMin(100, InpRibbonOpacity));
   uchar ribbonAlpha = (uchar)MathMax(0, MathMin(255, (int)MathRound(255.0 * (clampedOp / 100.0) * 0.42)));
   uint bullCloudClr = ColorToARGB(C'38,166,154', ribbonAlpha);
   uint bearCloudClr = ColorToARGB(C'239,83,80', ribbonAlpha);

   if(ribbonAlpha > 0)
   {
      for(int k = startVis - 1; k >= endVis; k--)
      {
         int p = k + 1;
         if(!validXY[p] || !validXY[k]) continue;

         double diff1 = e8[p] - e21[p];
         double diff2 = e8[k] - e21[k];

         if((diff1 >= 0.0 && diff2 >= 0.0) || (diff1 <= 0.0 && diff2 <= 0.0))
         {
            uint fillClr = ((diff1 + diff2) >= 0.0) ? bullCloudClr : bearCloudClr;
            gBgCanvas.FillTriangle(xs[p], y8[p], xs[k], y8[k],  xs[k], y21[k], fillClr);
            gBgCanvas.FillTriangle(xs[p], y8[p], xs[k], y21[k], xs[p], y21[k], fillClr);
         }
         else
         {
            double denom = diff1 - diff2;
            double t = (MathAbs(denom) > 1e-12) ? (diff1 / denom) : 0.5;
            t = MathMax(0.0, MathMin(1.0, t));
            int xm = (int)MathRound(xs[p] + t * (xs[k] - xs[p]));
            int ym = (int)MathRound(y8[p] + t * (y8[k] - y8[p]));

            uint clr1 = (diff1 >= 0.0) ? bullCloudClr : bearCloudClr;
            uint clr2 = (diff2 >= 0.0) ? bullCloudClr : bearCloudClr;
            gBgCanvas.FillTriangle(xs[p], y8[p], xs[p], y21[p], xm, ym, clr1);
            gBgCanvas.FillTriangle(xm, ym, xs[k], y8[k], xs[k], y21[k], clr2);
         }
      }
   }

   //--- Garis EMA 8, EMA 21, EMA 50 (#2962FF) & Session VWAP Dinamis
   uint clrE8       = ColorToARGB(C'38,166,154', 220);
   uint clrE21      = ColorToARGB(C'239,83,80',  220);
   uint clrE50      = ColorToARGB(C'41,98,255',  255);
   uint clrVwapBull = ColorToARGB(C'8,153,129',  240);
   uint clrVwapBear = ColorToARGB(C'242,54,69',  240);

   for(int k = startVis - 1; k >= endVis; k--)
   {
      int p = k + 1;
      if(!validXY[p] || !validXY[k]) continue;

      DrawThickLine(gBgCanvas, xs[p], y8[p],  xs[k], y8[k],  clrE8,  1);
      DrawThickLine(gBgCanvas, xs[p], y21[p], xs[k], y21[k], clrE21, 1);
      DrawThickLine(gBgCanvas, xs[p], y50[p], xs[k], y50[k], clrE50, 2);
      if(!isNewDay[k])
      {
         uint vClr = (closes[k] >= vwapArr[k]) ? clrVwapBull : clrVwapBear;
         DrawThickLine(gBgCanvas, xs[p], yVw[p], xs[k], yVw[k], vClr, 2);
      }
   }

   if(InpShowSignalLabels)
   {
      int minIdx = (copyStart > 0) ? endVis : MathMax(1, endVis);
      for(int k = startVis; k >= minIdx; k--)
      {
         if(!validXY[k]) continue;
         if(sigBuy[k])       DrawSignalBadge(gBgCanvas, xs[k], yLo[k], true);
         else if(sigSell[k]) DrawSignalBadge(gBgCanvas, xs[k], yHi[k], false);
      }
   }

   gBgCanvas.Update(false);
   return true;
}

//+------------------------------------------------------------------+
//| Helper Visual: Format Nominal Sesuai Mata Uang Akun              |
//+------------------------------------------------------------------+
string FormatAccMoney(double val, bool showSign)
{
   int dec = (gAccCurrency == "IDR" || gAccCurrency == "JPY" || gAccCurrency == "VND") ? 0 : 2;
   string num = DoubleToString(MathAbs(val), dec);
   string sgn = (val < 0.0) ? "-" : ((showSign && val > 0.0) ? "+" : "");
   return sgn + num + " " + gAccCurrency;
}

//+------------------------------------------------------------------+
//| Helper Visual: Hapus & Render Tombol Kontrol Lot di Chart        |
//+------------------------------------------------------------------+
void DestroyLotButtons()
{
   if(ObjectFind(0, BTN_LOT_MODE)  >= 0) ObjectDelete(0, BTN_LOT_MODE);
   if(ObjectFind(0, BTN_LOT_MINUS) >= 0) ObjectDelete(0, BTN_LOT_MINUS);
   if(ObjectFind(0, BTN_LOT_PLUS)  >= 0) ObjectDelete(0, BTN_LOT_PLUS);
   gLotButtonsCreated = false;
}

void EnsureLotButton(const string name, int x, int y, int w, int h,
                     const string text, color bgClr, color txtClr, color brdClr, int fontSize)
{
   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0)) return;
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 20);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetString(0,  name, OBJPROP_FONT, "Arial Bold");
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgClr);
   ObjectSetInteger(0, name, OBJPROP_COLOR, txtClr);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, brdClr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0,  name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
}

//+------------------------------------------------------------------+
//| Render Dashboard HUD (Ukuran Ringkas di Kiri Atas)               |
//+------------------------------------------------------------------+
void RenderDashboard()
{
   if(!InpShowDashboard)
   {
      if(gDashCreated)
      {
         gDashCanvas.Destroy();
         gDashCreated = false;
      }
      DestroyLotButtons();
      return;
   }

   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(chartW <= 40 || chartH <= 40) return;

   if(gDashCreated && ObjectFind(0, DASH_CANVAS_NAME) < 0)
   {
      gDashCanvas.Destroy();
      gDashCreated = false;
   }

   if(!gDashCreated)
   {
      if(ObjectFind(0, DASH_CANVAS_NAME) >= 0) ObjectDelete(0, DASH_CANVAS_NAME);
      if(!gDashCanvas.CreateBitmapLabel(0, 0, DASH_CANVAS_NAME, 0, 0, 10, 10, COLOR_FORMAT_ARGB_NORMALIZE))
      {
         gDashCanvas.Destroy();
         return;
      }
      ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_BACK, false);
      ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_ZORDER, 10);
      ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_HIDDEN, true);
      gDashCreated = true;
   }

   bool showBtns = (InpShowLotButtons && IsVisualEnabled());
   int dashW = 224;
   int dashH = showBtns ? 182 : 150;
   int dashX = (InpDashPos == DASH_TOP_LEFT) ? 10 : MathMax(8, chartW - dashW - 12);
   int dashY = (InpDashPos == DASH_TOP_LEFT) ? 24 : 22;

   if(gDashCanvas.Width() != dashW || gDashCanvas.Height() != dashH)
      gDashCanvas.Resize(dashW, dashH);
   ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_XDISTANCE, dashX);
   ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_YDISTANCE, dashY);

   bool isLight = (InpChartTheme == TV_THEME_LIGHT);

   uint bgDark   = isLight ? ColorToARGB(C'255,255,255', 240) : ColorToARGB(C'24,28,38', 232);
   uint bgHead   = isLight ? ColorToARGB(C'240,243,250', 248) : ColorToARGB(C'34,39,52', 245);
   uint borderC  = isLight ? ColorToARGB(C'209,212,220', 240) : ColorToARGB(C'54,58,69', 230);
   uint cWht     = isLight ? ColorToARGB(C'19,23,34', 255)    : ColorToARGB(C'226,232,240', 255);
   uint cMute    = isLight ? ColorToARGB(C'100,116,139', 255) : ColorToARGB(C'148,163,184', 255);
   uint cGrn     = ColorToARGB(C'8,153,129', 255);
   uint cRed     = ColorToARGB(C'242,54,69', 255);
   uint cAmb     = isLight ? ColorToARGB(C'245,124,0', 255)   : ColorToARGB(C'255,152,0', 255);
   uint cCyn     = isLight ? ColorToARGB(C'41,98,255', 255)   : ColorToARGB(C'56,189,248', 255);
   uint barBg    = isLight ? ColorToARGB(C'224,227,235', 255) : ColorToARGB(C'42,46,57', 255);

   gDashCanvas.Erase(0);
   gDashCanvas.FillRectangle(0, 0, dashW - 1, dashH - 1, bgDark);
   gDashCanvas.FillRectangle(0, 0, dashW - 1, 20, bgHead);
   gDashCanvas.Rectangle(0, 0, dashW - 1, dashH - 1, borderC);

   // Header
   gDashCanvas.FontSet("Arial", -54, FW_BOLD);
   gDashCanvas.TextOut(7, 10, "ROBOT TRADET 2.36", cWht, TA_LEFT | TA_VCENTER);

   string modeTxt = (InpUseAsyncExec && !gIsTester) ? "ASYNC" : "SYNC";
   uint   modeClr = (InpUseAsyncExec && !gIsTester) ? cGrn : cAmb;
   gDashCanvas.FontSet("Arial", -50, FW_BOLD);
   gDashCanvas.TextOut(dashW - 7, 10, modeTxt, modeClr, TA_RIGHT | TA_VCENTER);

   // Row 1: Latency & Spread
   gDashCanvas.FontSet("Arial", -48, FW_NORMAL);
   gDashCanvas.TextOut(7, 30, StringFormat("D:%.1fms | F:%.1fms", gLastCloseDispMs, gLastCloseFillMs), cCyn, TA_LEFT | TA_VCENTER);
   gDashCanvas.TextOut(dashW - 7, 30, StringFormat("Spr:%dp", gHudSpreadPts), cMute, TA_RIGHT | TA_VCENTER);

   // Row 2: Accuracy Scores
   gDashCanvas.FontSet("Arial", -52, FW_BOLD);
   gDashCanvas.TextOut(7, 46, StringFormat("BUY: %d%%", gLastEval.buyScore), cGrn, TA_LEFT | TA_VCENTER);
   gDashCanvas.TextOut(dashW - 7, 46, StringFormat("SELL: %d%%", gLastEval.sellScore), cRed, TA_RIGHT | TA_VCENTER);

   // Row 3: Confluence Details
   string htfTxt = (gLastEval.htfTrend == 1) ? "BULL" : ((gLastEval.htfTrend == -1) ? "BEAR" : "FLAT");
   string vwTxt  = (gLastEval.vwapBias == 1) ? "ABV" : "BLW";
   gDashCanvas.FontSet("Arial", -46, FW_NORMAL);
   gDashCanvas.TextOut(7, 61, StringFormat("%s:%s | ADX:%.0f | RSI:%.0f | VW:%s",
                       FormatShortTimeframe(gEffHtf), htfTxt, gLastEval.adx, gLastEval.rsi, vwTxt), cMute, TA_LEFT | TA_VCENTER);

   gDashCanvas.Line(7, 71, dashW - 7, 71, borderC);

   // Row 4: Active Position / Scanner + Progress Bar
   double refSlDist = (gLastEval.atr > 0.0) ? (gLastEval.atr * InpAtrSlMult) : (100.0 * gPoint);
   if(InpAutoAtrScale && gLastEval.atr > 0.0)
   {
      refSlDist = MathMax(refSlDist, gLastEval.atr * 0.80);
      refSlDist = MathMin(refSlDist, gLastEval.atr * 3.00);
   }
   else
   {
      if(InpMinSlPoints > 0) refSlDist = MathMax(refSlDist, InpMinSlPoints * gPoint);
      if(InpMaxSlPoints > 0) refSlDist = MathMin(refSlDist, InpMaxSlPoints * gPoint);
   }
   double projLot = CalculateLotSize(refSlDist);
   double refAsk  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   string dashMarginNote = "";
   double effProjLot = (refAsk > 0.0) ? AdjustLotForMargin(ORDER_TYPE_BUY, refAsk, projLot, dashMarginNote) : projLot;
   bool   marginLow    = (effProjLot <= 0.0);
   bool   marginCapped = (!marginLow && effProjLot < projLot);
   double displayLot   = marginLow ? gMinLot : effProjLot;
   gLastDisplayedLot   = displayLot;
   int    accPos  = CountAccountManagedPositions();
   int    accMax  = GetAllowedAccountSlots();

   if(gHudHasPos)
   {
      uint plClr = (gHudPosNetMoney >= 0.0) ? cGrn : cRed;
      gDashCanvas.FontSet("Arial", -50, FW_BOLD);
      gDashCanvas.TextOut(7, 83, StringFormat("%s %s (%.0fp)",
                          (gHudPosDir == 1 ? "BUY" : "SELL"), FormatAccMoney(gHudPosNetMoney, true), gHudPosNetPts),
                          plClr, TA_LEFT | TA_VCENTER);

      gDashCanvas.FontSet("Arial", -46, FW_NORMAL);
      gDashCanvas.TextOut(7, 97, StringFormat("Peak:%s | Snap:%s",
                          FormatAccMoney(gHudPosPeakMoney, false), (gHudPosSnapArmed ? "ON" : "OFF")),
                          (gHudPosSnapArmed ? cAmb : cMute), TA_LEFT | TA_VCENTER);

      double ratio = 0.0;
      double armPts = GetEffSnapArmPts();
      if(gHudPosTargetMoney > 0.0)
         ratio = gHudPosNetMoney / gHudPosTargetMoney;
      else if(InpProfitCloseMode == PROFIT_TREND_RUNNER && armPts > 0.0)
         ratio = gHudPosNetPts / armPts;
      else if(InpQuickProfitPts > 0)
         ratio = gHudPosNetPts / (double)InpQuickProfitPts;
      ratio = MathMax(0.0, MathMin(1.0, ratio));

      gDashCanvas.FillRectangle(7, 106, dashW - 7, 111, barBg);
      int fillW = (int)MathRound((dashW - 14) * ratio);
      if(fillW > 0)
         gDashCanvas.FillRectangle(7, 106, 7 + fillW, 111, cGrn);
   }
   else
   {
      bool   algoOff         = (!gIsTester && (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)));
      string dailyTripReason = "";
      bool   dailyStopped    = IsDailyCircuitTripped(dailyTripReason);
      bool   dailyLossStop   = false;
      bool   hasBlk          = (gLastBlockReason != "" && (NowTimestamp() - gLastBlockTime) <= 120);

      string waitTxt = "";
      uint   waitClr = cWht;
      if(algoOff)
      {
         waitTxt = "ALGO TRADING OFF!";
         waitClr = cRed;
      }
      else if(dailyStopped)
      {
         double refBal     = (gDayStartBalance > 0.0) ? gDayStartBalance : AccountInfoDouble(ACCOUNT_BALANCE);
         double totalDayPL = gTodayNetPL + GetAccountManagedFloatingPL();
         double maxLoss    = (refBal > 0.0) ? (refBal * (InpDailyMaxLossPct / 100.0)) : 0.0;
         if(InpDailyMaxLossPct > 0.0 && maxLoss > 0.0 && totalDayPL <= -maxLoss)
         {
            dailyLossStop = true;
            waitTxt = StringFormat("STOP HARIAN (%.1f/-%.1f)", totalDayPL, maxLoss);
            waitClr = cRed;
         }
         else
         {
            waitTxt = "TARGET HARIAN TERCAPAI!";
            waitClr = cGrn;
         }
      }
      else if(!IsWithinTradingHours())
      {
         waitTxt = "LUAR JAM SESI (Tunggu)";
         waitClr = cAmb;
      }
      else if(gArmedDir != 0)
      {
         waitTxt = StringFormat("ARMED %s (%d%%)...", (gArmedDir == 1 ? "BUY" : "SELL"), gArmedScore);
         waitClr = cAmb;
      }
      else if(hasBlk)
      {
         waitTxt = "BLK: " + gLastBlockReason;
         waitClr = cAmb;
      }
      else if(marginLow)
      {
         waitTxt = (dashMarginNote != "") ? dashMarginNote : "MARGIN KURANG!";
         waitClr = cRed;
      }
      else if(gLastEval.waitReason != "")
      {
         waitTxt = gLastEval.waitReason;
         waitClr = cWht;
      }
      else
      {
         waitTxt = StringFormat("SCAN >=%d%% | Lot:%.2f", InpMinAccuracyScore, displayLot);
      }

      gDashCanvas.FontSet("Arial", -47, FW_BOLD);
      gDashCanvas.TextOut(7, 83, waitTxt, waitClr, TA_LEFT | TA_VCENTER);

      string lotTag = marginCapped ? " (MCap)" : "";
      string infoTxt = dailyStopped
                       ? "Reset otomatis 00:00 Server"
                       : ((InpProfitCloseMode == PROFIT_TREND_RUNNER)
                          ? StringFormat("Lot:%.2f%s | Slot:%d/%d | RUNNER", displayLot, lotTag, accPos, accMax)
                          : StringFormat("Lot:%.2f%s | Slot:%d/%d | Tgt:%dp", displayLot, lotTag, accPos, accMax, InpQuickProfitPts));
      gDashCanvas.FontSet("Arial", -46, FW_NORMAL);
      gDashCanvas.TextOut(7, 97, infoTxt, (dailyStopped ? cAmb : cCyn), TA_LEFT | TA_VCENTER);
      gDashCanvas.FillRectangle(7, 106, dashW - 7, 111, (dailyStopped ? (dailyLossStop ? cRed : cGrn) : barBg));
   }

   gDashCanvas.Line(7, 119, dashW - 7, 119, borderC);

   // Row 5: Daily Stats
   double wr = (gTodayTrades > 0) ? ((double)gTodayWins / (double)gTodayTrades * 100.0) : 0.0;
   uint dayClr = (gTodayNetPL >= 0.0) ? cGrn : cRed;
   gDashCanvas.FontSet("Arial", -48, FW_BOLD);
   gDashCanvas.TextOut(7, 134, StringFormat("%d Trd | WR:%.0f%%", gTodayTrades, wr), cWht, TA_LEFT | TA_VCENTER);
   gDashCanvas.TextOut(dashW - 7, 134, FormatAccMoney(gTodayNetPL, true), dayClr, TA_RIGHT | TA_VCENTER);

   // Row 6: Interactive Lot Controls
   if(showBtns)
   {
      gDashCanvas.Line(7, 146, dashW - 7, 146, borderC);

      uint lotBoxBg  = isLight ? ColorToARGB(C'240,243,250', 255) : ColorToARGB(C'34,39,52', 255);
      uint lotBoxBrd = marginLow ? cRed : (gManualLotOverride ? cAmb : borderC);
      gDashCanvas.FillRectangle(126, 152, 191, 174, lotBoxBg);
      gDashCanvas.Rectangle(126, 152, 191, 174, lotBoxBrd);
      gDashCanvas.FontSet("Arial", -50, FW_BOLD);
      gDashCanvas.TextOut(158, 163, DoubleToString(displayLot, gLotDigits),
                          (marginLow ? cRed : (gManualLotOverride ? cAmb : cCyn)), TA_CENTER | TA_VCENTER);

      color modeBg  = gManualLotOverride ? C'230,115,0' : C'8,153,129';
      color modeBrd = gManualLotOverride ? C'255,180,50' : C'45,212,191';
      string modeLabel = gManualLotOverride ? "MANUAL" : "AUTO LOT";

      color stepBg  = isLight ? C'226,232,240' : C'42,48,64';
      color stepTxt = isLight ? C'19,23,34'    : C'226,232,240';
      color stepBrd = isLight ? C'180,188,200' : C'71,85,105';

      EnsureLotButton(BTN_LOT_MODE,  dashX + 7,   dashY + 152, 88, 22, modeLabel, modeBg, clrWhite, modeBrd, 8);
      EnsureLotButton(BTN_LOT_MINUS, dashX + 100, dashY + 152, 24, 22, "-",       stepBg, stepTxt,  stepBrd, 10);
      EnsureLotButton(BTN_LOT_PLUS,  dashX + 193, dashY + 152, 24, 22, "+",       stepBg, stepTxt,  stepBrd, 10);
      gLotButtonsCreated = true;
   }
   else
   {
      DestroyLotButtons();
   }

   gLastDashW = chartW;
   gLastDashH = chartH;
   gDashCanvas.Update(false);
}

//+------------------------------------------------------------------+
//| Redraw Cepat saat Chart Berubah                                  |
//+------------------------------------------------------------------+
void RenderOnChartChange()
{
   if(!IsVisualEnabled()) return;
   bool okOv = RenderChartOverlay();
   gNeedOverlayRedraw = false;
   if(InpShowDashboard) RenderDashboard();
   if(okOv || !InpShowVisuals) gVisualReady = true;
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Master Render Visual (Overlay per Bar, HUD Throttled 400ms)     |
//+------------------------------------------------------------------+
void RenderAllVisuals(bool forceRedraw)
{
   if(!IsVisualEnabled()) return;

   uint nowMs = GetTickCount();
   if(!forceRedraw && !gNeedOverlayRedraw && (nowMs - gLastVisualDrawMs) < 400) return;

   // Update evaluasi HUD jika belum terisi (misal di mode tunggu bar)
   if(!gLastEval.valid)
      EvaluateMarketSignal(0, gLastEval);
   else if(InpExecTiming == TIMING_BAR_CLOSE && !forceRedraw)
   {
      SignalEval liveSnap;
      if(EvaluateMarketSignal(0, liveSnap))
         gLastEval = liveSnap;
   }

   bool okOv = true;
   if(forceRedraw || gNeedOverlayRedraw || !gVisualReady)
   {
      okOv = RenderChartOverlay();
      gNeedOverlayRedraw = false;
   }
   if(InpShowDashboard) RenderDashboard();
   if(okOv || !InpShowVisuals) gVisualReady = true;

   gLastVisualDrawMs = nowMs;
   ChartRedraw(0);
}
//+------------------------------------------------------------------+
