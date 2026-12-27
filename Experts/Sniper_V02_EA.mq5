//+------------------------------------------------------------------+
//|                                                  Sniper_V02_EA.mq5|
//|                        Converted from Sniper V.02 by KhanSaab    |
//|            TradingView Visuals + Auto-Entry & Auto-Reverse EA    |
//+------------------------------------------------------------------+
#property copyright "KhanSaab - Sniper V.02 (MQL5 EA Port)"
#property version   "2.06"
#property strict

#include <Trade\Trade.mqh>
#include <Canvas\Canvas.mqh>

//--- Enums
enum ENUM_LOT_MODE
{
   LOT_FIXED = 0,         // Fixed Lot
   LOT_RISK_PERCENT = 1   // Auto Lot (% Balance)
};

enum ENUM_FILTER_MODE
{
   FILTER_NONE = 0,       // No Filter (Pure EMA 9/21 Cross - Original)
   FILTER_MILD = 1,       // Mild Bias (BullPct > BearPct / Vice Versa)
   FILTER_STRONG = 2      // Strong Bias Only (Selisih Skor >= 40%)
};

enum ENUM_EXEC_MODE
{
   EXEC_BAR_CLOSE = 0,    // Pada Bar Close (Non-Repainting / Akurat)
   EXEC_INTRABAR  = 1     // Segera Saat Sinyal Muncul (Intrabar)
};

enum ENUM_TIME_REF
{
   TIME_REF_WIB    = 0,   // WIB (UTC+7 Otomatis via GMT | Backtest: Server)
   TIME_REF_SERVER = 1    // Waktu Server Broker
};

enum ENUM_DASH_POS
{
   DASH_TOP_LEFT = 0,     // Top Left
   DASH_TOP_RIGHT = 1,    // Top Right
   DASH_MIDDLE_LEFT = 2,  // Middle Left
   DASH_MIDDLE_RIGHT = 3, // Middle Right
   DASH_BOTTOM_LEFT = 4,  // Bottom Left
   DASH_BOTTOM_RIGHT = 5  // Bottom Right
};

enum ENUM_TEXT_SIZE
{
   TXT_TINY = 0,          // tiny
   TXT_SMALL = 1,         // small
   TXT_NORMAL = 2,        // normal
   TXT_LARGE = 3,         // large
   TXT_HUGE = 4           // huge
};

//--- Inputs: Strategy & Indicators
input group "=== 1. Indikator & Sinyal (Sniper V.02) ==="
input int              InpEmaFast       = 9;               // Fast EMA Period
input int              InpEmaMid        = 21;              // Mid EMA Period
input int              InpEmaSlow       = 50;              // Slow EMA Period (Blue Line)
input int              InpAtrPeriod     = 14;              // ATR Period
input int              InpRsiPeriod     = 14;              // RSI Period (Chart & M5)
input int              InpMacdFast      = 12;              // MACD Fast EMA
input int              InpMacdSlow      = 26;              // MACD Slow EMA
input int              InpMacdSignal    = 9;               // MACD Signal SMA
input int              InpAdxPeriod     = 14;              // ADX Period
input int              InpVolAvgPeriod  = 20;              // Volume SMA Period
input ENUM_FILTER_MODE InpFilterMode    = FILTER_NONE;     // Filter Sinyal Dual Score
input bool             InpUseEma50Trend = false;           // Filter Searah EMA 50

//--- Inputs: Auto-Entry & Auto-Close / Risk Management
input group "=== 2. Eksekusi Otomatis & Manajemen Risiko ==="
input bool             InpAutoTrade       = true;          // Aktifkan Auto Entry & Auto Close
input ENUM_EXEC_MODE   InpExecMode        = EXEC_BAR_CLOSE;// Mode Waktu Eksekusi Sinyal
input bool             InpCloseOnOpposite = true;          // Auto-Close & Beralih saat Sinyal Berlawanan
input bool             InpCloseManualPos  = true;          // Ikut Auto-Close Posisi Manual (Magic = 0)
input ENUM_LOT_MODE    InpLotMode         = LOT_FIXED;     // Mode Ukuran Lot
input double           InpFixedLot        = 0.01;          // Fixed Lot (jika Mode = Fixed)
input double           InpRiskPercent     = 1.0;           // Risiko per Trade (% Saldo)
input bool             InpUseSL           = false;         // Pasang Hard Stop Loss (false = Close via Sinyal)
input bool             InpUseTP           = false;         // Pasang Hard Take Profit (false = Close via Sinyal)
input bool             InpUseAtrSlTp      = true;          // Gunakan SL/TP Berbasis ATR
input double           InpAtrSlMult       = 1.5;           // ATR Multiplier untuk SL
input double           InpAtrTpMult       = 2.5;           // ATR Multiplier untuk TP
input int              InpSlPoints        = 300;           // Fixed SL (Points, jika ATR = false)
input int              InpTpPoints        = 500;           // Fixed TP (Points, jika ATR = false)
input int              InpMaxSpreadPts    = 0;             // Maksimal Spread (Points, 0 = Nonaktif)
input int              InpEntryRetrySec   = 180;           // Batas Retry Entry Tertunda (Detik, 0 = Nonaktif)
input ulong            InpMagicNumber     = 202602;        // Magic Number EA
input string           InpTradeComment    = "SniperV02";   // Komentar Order

//--- Inputs: Trading Hours & Anti-Sideways Filter
input group "=== 2B. Filter Jam Trading & Anti-Sideways ==="
input bool             InpUseTimeFilter   = true;          // Aktifkan Filter Jam Entry (Auto-Close Tetap 24 Jam)
input ENUM_TIME_REF    InpTimeReference   = TIME_REF_WIB;  // Acuan Waktu Filter Jam
input int              InpStartHour       = 14;            // Jam Mulai Entry (0-23, default 14:00 WIB)
input int              InpStartMinute     = 0;             // Menit Mulai Entry (0-59)
input int              InpEndHour         = 23;            // Jam Selesai Entry (0-23, default 23:30 WIB)
input int              InpEndMinute       = 30;            // Menit Selesai Entry (0-59)
input bool             InpUseAdxFilter    = false;         // Aktifkan Filter ADX Anti-Sideways (Entry Baru)
input double           InpMinAdxValue     = 22.0;          // Minimal Nilai ADX untuk Entry (mis. 20-25)

//--- Inputs: Break-Even & Trailing Stop
input group "=== 2C. Proteksi Profit (Break-Even & Trailing Stop) ==="
input bool             InpUseBreakEven    = true;          // Aktifkan Auto Break-Even (Geser SL ke Entry)
input int              InpBeTriggerPts    = 200;           // Profit Pemicu Break-Even (Points, XAU 200 = $2.00)
input int              InpBeLockPts       = 20;            // Lock Profit dari Entry (Points, tutup spread)
input bool             InpUseTrailing     = false;         // Aktifkan Trailing Stop (Opsional)
input int              InpTrailStartPts   = 300;           // Profit Mulai Trailing (Points)
input int              InpTrailDistPts    = 150;           // Jarak Trailing SL dari Harga (Points)
input int              InpTrailStepPts    = 20;            // Minimal Pergeseran SL per Update (Points)
input bool             InpProtectManual   = true;          // Terapkan BE/Trailing ke Posisi Manual (Magic = 0)

//--- Inputs: Visuals & UI
input group "=== 3. Tampilan Visual & Dashboard ==="
input bool             InpApplyLightTheme = true;          // Terapkan Tema Chart Putih (TradingView)
input bool             InpShowVisuals     = true;          // Tampilkan EMA, Ribbon, VWAP, Barcolor & Label
input bool             InpShowDashboard   = true;          // Tampilkan Tabel Dashboard
input ENUM_DASH_POS    InpDashPos         = DASH_TOP_RIGHT;// Dashboard Position
input ENUM_TEXT_SIZE   InpDashTextSize    = TXT_NORMAL;    // Dashboard Font Size
input ENUM_TEXT_SIZE   InpTradeTextSize   = TXT_NORMAL;    // Trade Label Size
input int              InpRibbonOpacity   = 50;            // EMA Ribbon Opacity (0-100)
input int              InpMaxVisualBars   = 500;           // Maksimal Bar Visual Historis

//--- Constants
const string BG_CANVAS_NAME   = "SniperV02_BG";
const string DASH_CANVAS_NAME = "SniperV02_Dash";
const string BC_PREFIX        = "SniperV02_BC_";

//--- Global Objects & Handles
CTrade  trade;
CCanvas gBgCanvas;
CCanvas gDashCanvas;

int hEmaFast = INVALID_HANDLE;
int hEmaMid  = INVALID_HANDLE;
int hEmaSlow = INVALID_HANDLE;
int hAtr     = INVALID_HANDLE;
int hRsi     = INVALID_HANDLE;
int hRsi5m   = INVALID_HANDLE;
int hMacd    = INVALID_HANDLE;
int hAdx     = INVALID_HANDLE;

int      tradeSignalState     = 0;     // 1 = Buy, -1 = Sell, 0 = Netral
datetime lastBarTime          = 0;
datetime lastIntrabarExecTime = 0;
uint     lastVisualDrawMs     = 0;
int      lastChartW           = 0;
int      lastChartH           = 0;
bool     gBgCreated           = false;
bool     gDashCreated         = false;
bool     gVisualReady         = false;
uint     lastChartEventDrawMs = 0;
bool     gScrollDirty         = false;
int      lastDashChartW       = 0;
int      lastDashChartH       = 0;
int      pendingCloseDir      = 0;     // 1 = tutup BUY, -1 = tutup SELL, 0 = tidak ada
int      pendingEntryDir      = 0;     // 1 = entry BUY, -1 = entry SELL, 0 = tidak ada
datetime pendingEntryTime     = 0;     // timestamp saat entry masuk antrean
double   pendingEntryAtr      = 0.0;
string   pendingEntryBias     = "";
uint     lastRetryLogMs       = 0;     // throttle log retry agar tidak spam
bool     gTimerFast           = false; // true = timer 500ms (tunggu visual), false = timer 1s (retry)

void ProcessPendingOrders();
void RenderOnChartChange();

//+------------------------------------------------------------------+
//| Helper: Cek apakah mode visual aktif                             |
//+------------------------------------------------------------------+
bool IsVisualEnabled()
{
   return (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
}

//+------------------------------------------------------------------+
//| Helper: Konversi ukuran font enum ke 1/10 point (negatif)        |
//+------------------------------------------------------------------+
int GetDashFontTenths(ENUM_TEXT_SIZE sz)
{
   switch(sz)
   {
      case TXT_TINY:   return -45;
      case TXT_SMALL:  return -52;
      case TXT_NORMAL: return -60;
      case TXT_LARGE:  return -72;
      case TXT_HUGE:   return -88;
   }
   return -60;
}

int GetTradeFontTenths(ENUM_TEXT_SIZE sz)
{
   switch(sz)
   {
      case TXT_TINY:   return -55;
      case TXT_SMALL:  return -65;
      case TXT_NORMAL: return -75;
      case TXT_LARGE:  return -90;
      case TXT_HUGE:   return -110;
   }
   return -75;
}

//+------------------------------------------------------------------+
//| Helper: Terapkan Tema Chart Putih ala TradingView                |
//+------------------------------------------------------------------+
void ApplyTradingViewLightTheme()
{
   ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
   ChartSetInteger(0, CHART_FOREGROUND, false);
   ChartSetInteger(0, CHART_SHOW_GRID, true);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrWhite);
   ChartSetInteger(0, CHART_COLOR_FOREGROUND, C'60,60,60');
   ChartSetInteger(0, CHART_COLOR_GRID, C'235,235,235');
   ChartSetInteger(0, CHART_COLOR_CHART_UP, C'38,166,154');
   ChartSetInteger(0, CHART_COLOR_CHART_DOWN, C'239,83,80');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, C'38,166,154');
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, C'239,83,80');
   ChartSetInteger(0, CHART_COLOR_CHART_LINE, C'38,166,154');
}

//+------------------------------------------------------------------+
//| Helper: Sinkronisasi state sinyal awal dari histori terbaru      |
//+------------------------------------------------------------------+
void SyncInitialSignalState()
{
   int totalBars = iBars(_Symbol, _Period);
   int lookback = MathMin(totalBars - 2, 500);
   if(lookback < 3) return;

   double e9[], e21[];
   ArraySetAsSeries(e9, true);
   ArraySetAsSeries(e21, true);

   if(CopyBuffer(hEmaFast, 0, 1, lookback, e9) < lookback) return;
   if(CopyBuffer(hEmaMid,  0, 1, lookback, e21) < lookback) return;

   int state = (e9[lookback - 1] > e21[lookback - 1]) ? 1 :
               (e9[lookback - 1] < e21[lookback - 1] ? -1 : 0);

   for(int k = lookback - 2; k >= 0; k--)
   {
      bool buyCond  = (e9[k] > e21[k]) && (e9[k + 1] <= e21[k + 1]);
      bool sellCond = (e9[k] < e21[k]) && (e9[k + 1] >= e21[k + 1]);

      if(buyCond && state <= 0)       state = 1;
      else if(sellCond && state >= 0) state = -1;
   }

   tradeSignalState = state;
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(20);
   trade.SetTypeFillingBySymbol(_Symbol);

   hEmaFast = iMA(_Symbol, _Period, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaMid  = iMA(_Symbol, _Period, InpEmaMid, 0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow = iMA(_Symbol, _Period, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   hAtr     = iATR(_Symbol, _Period, InpAtrPeriod);
   hRsi     = iRSI(_Symbol, _Period, InpRsiPeriod, PRICE_CLOSE);
   hRsi5m   = iRSI(_Symbol, PERIOD_M5, InpRsiPeriod, PRICE_CLOSE);
   hMacd    = iMACD(_Symbol, _Period, InpMacdFast, InpMacdSlow, InpMacdSignal, PRICE_CLOSE);
   hAdx     = iADX(_Symbol, _Period, InpAdxPeriod);

   if(hEmaFast == INVALID_HANDLE || hEmaMid == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE ||
      hAtr == INVALID_HANDLE || hRsi == INVALID_HANDLE || hRsi5m == INVALID_HANDLE ||
      hMacd == INVALID_HANDLE || hAdx == INVALID_HANDLE)
   {
      Print("Error membuat handle indikator! Kode: ", GetLastError());
      return INIT_FAILED;
   }

   Comment("");
   lastBarTime          = iTime(_Symbol, _Period, 0);
   lastIntrabarExecTime = 0;
   lastVisualDrawMs     = 0;
   lastChartEventDrawMs = 0;
   gScrollDirty         = false;
   lastChartW           = 0;
   lastChartH           = 0;
   lastDashChartW       = 0;
   lastDashChartH       = 0;
   gBgCreated           = false;
   gDashCreated         = false;
   gVisualReady         = false;
   pendingCloseDir      = 0;
   pendingEntryDir      = 0;
   pendingEntryTime     = 0;
   pendingEntryAtr      = 0.0;
   pendingEntryBias     = "";
   lastRetryLogMs       = 0;
   gTimerFast           = false;
   SyncInitialSignalState();

   ObjectDelete(0, BG_CANVAS_NAME);
   ObjectDelete(0, DASH_CANVAS_NAME);
   ObjectsDeleteAll(0, BC_PREFIX);

   if(IsVisualEnabled())
   {
      if(InpApplyLightTheme)
         ApplyTradingViewLightTheme();
      else
         ChartSetInteger(0, CHART_FOREGROUND, false);

      EventSetMillisecondTimer(500);
      gTimerFast = true;
      RenderAllVisuals(true);
   }
   else if(!MQLInfoInteger(MQL_TESTER))
   {
      EventSetTimer(1);
      gTimerFast = false;
   }

   string timeInfo = InpUseTimeFilter
                     ? StringFormat("ON (%02d:%02d-%02d:%02d %s)",
                                    MathMax(0, MathMin(23, InpStartHour)),
                                    MathMax(0, MathMin(59, InpStartMinute)),
                                    MathMax(0, MathMin(23, InpEndHour)),
                                    MathMax(0, MathMin(59, InpEndMinute)),
                                    (InpTimeReference == TIME_REF_WIB && !MQLInfoInteger(MQL_TESTER)) ? "WIB" : "Server")
                     : "OFF";
   string adxInfo  = InpUseAdxFilter ? StringFormat("ON (>=%.1f)", InpMinAdxValue) : "OFF";
   string beInfo   = InpUseBreakEven ? StringFormat("ON (%d/+%d pts)", InpBeTriggerPts, InpBeLockPts) : "OFF";
   string trInfo   = InpUseTrailing  ? StringFormat("ON (%d/%d pts)", InpTrailStartPts, InpTrailDistPts) : "OFF";
   Print("Sniper V.02 EA v2.06 berhasil diinisialisasi pada ", _Symbol,
         " | InitialState: ", tradeSignalState,
         " | TimeFilter: ", timeInfo,
         " | ADXFilter: ", adxInfo,
         " | BE: ", beInfo,
         " | Trail: ", trInfo);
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
   IndicatorRelease(hRsi5m);
   IndicatorRelease(hMacd);
   IndicatorRelease(hAdx);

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

   ObjectDelete(0, BG_CANVAS_NAME);
   ObjectDelete(0, DASH_CANVAS_NAME);
   ObjectsDeleteAll(0, BC_PREFIX);
   Comment("");
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Timer function (memastikan visual langsung tampil meski sepi)   |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(IsVisualEnabled() && gScrollDirty)
   {
      gScrollDirty = false;
      lastChartEventDrawMs = GetTickCount();
      RenderOnChartChange();
   }

   if(IsVisualEnabled() && !gVisualReady)
   {
      RenderAllVisuals(true);
   }
   else if(gTimerFast && !gScrollDirty)
   {
      EventKillTimer();
      gTimerFast = false;
      if(!MQLInfoInteger(MQL_TESTER))
         EventSetTimer(1);
   }

   if(!MQLInfoInteger(MQL_TESTER) && (pendingCloseDir != 0 || pendingEntryDir != 0))
      ProcessPendingOrders();
}

//+------------------------------------------------------------------+
//| ChartEvent function (redraw saat scroll / zoom / resize)         |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(!IsVisualEnabled()) return;

   if(id == CHARTEVENT_CHART_CHANGE)
   {
      uint nowMs = GetTickCount();
      if(lastChartEventDrawMs != 0 && (nowMs - lastChartEventDrawMs) < 35)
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
      lastChartEventDrawMs = nowMs;
      RenderOnChartChange();
   }
}

//+------------------------------------------------------------------+
//| Cek apakah bar baru sudah terbentuk                              |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime currentBar = iTime(_Symbol, _Period, 0);
   if(currentBar == 0) return false;

   if(currentBar != lastBarTime)
   {
      lastBarTime = currentBar;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Hitung Intraday Session VWAP (HLC3) sampai bar target shift      |
//+------------------------------------------------------------------+
double CalculateSessionVWAP(int shift)
{
   datetime refTime = iTime(_Symbol, _Period, shift);
   if(refTime == 0) return 0.0;

   datetime targetDay = refTime - (refTime % 86400);
   int totalBars = iBars(_Symbol, _Period);
   if(totalBars <= shift) return 0.0;

   double sumPV = 0.0;
   double sumV  = 0.0;

   for(int i = shift; i < totalBars; i++)
   {
      datetime barTime = iTime(_Symbol, _Period, i);
      if(barTime == 0) break;
      datetime barDay = barTime - (barTime % 86400);
      if(barDay < targetDay)
         break;

      double h   = iHigh(_Symbol, _Period, i);
      double l   = iLow(_Symbol, _Period, i);
      double c   = iClose(_Symbol, _Period, i);
      long   vol = iVolume(_Symbol, _Period, i);

      double hlc3 = (h + l + c) / 3.0;
      double v    = (double)(vol > 0 ? vol : 1);

      sumPV += hlc3 * v;
      sumV  += v;
   }

   if(sumV <= 0.0) return iClose(_Symbol, _Period, shift);
   return sumPV / sumV;
}

//+------------------------------------------------------------------+
//| Hitung Dual Score & Market Bias pada shift tertentu              |
//+------------------------------------------------------------------+
bool CalculateDualScore(int shift,
                        double &bullPct,
                        double &bearPct,
                        string &biasText,
                        double &outE50,
                        double &outAtr,
                        double &outAdx)
{
   double e9[], e21[], e50[], atrBuf[], rsiBuf[], rsi5mBuf[], macdMain[], macdSig[], adxBuf[];
   ArraySetAsSeries(e9,       true);
   ArraySetAsSeries(e21,      true);
   ArraySetAsSeries(e50,      true);
   ArraySetAsSeries(atrBuf,   true);
   ArraySetAsSeries(rsiBuf,   true);
   ArraySetAsSeries(rsi5mBuf, true);
   ArraySetAsSeries(macdMain, true);
   ArraySetAsSeries(macdSig,  true);
   ArraySetAsSeries(adxBuf,   true);

   if(CopyBuffer(hEmaFast, 0, shift, 1, e9)       < 1) return false;
   if(CopyBuffer(hEmaMid,  0, shift, 1, e21)      < 1) return false;
   if(CopyBuffer(hEmaSlow, 0, shift, 1, e50)      < 1) return false;
   if(CopyBuffer(hAtr,     0, shift, 1, atrBuf)   < 1) return false;
   if(CopyBuffer(hRsi,     0, shift, 1, rsiBuf)   < 1) return false;
   if(CopyBuffer(hRsi5m,   0, 1,     1, rsi5mBuf) < 1) return false;
   if(CopyBuffer(hMacd,    0, shift, 1, macdMain) < 1) return false;
   if(CopyBuffer(hMacd,    1, shift, 1, macdSig)  < 1) return false;
   if(CopyBuffer(hAdx,     0, shift, 1, adxBuf)   < 1) return false;

   long volBuf[];
   ArraySetAsSeries(volBuf, true);
   if(CopyTickVolume(_Symbol, _Period, shift, InpVolAvgPeriod, volBuf) < InpVolAvgPeriod) return false;

   double volSum = 0.0;
   for(int i = 0; i < InpVolAvgPeriod; i++)
      volSum += (double)volBuf[i];
   double volAvg  = volSum / InpVolAvgPeriod;
   double currVol = (double)volBuf[0];

   double cPrice = iClose(_Symbol, _Period, shift);
   double oPrice = iOpen(_Symbol, _Period, shift);
   double vwapV  = CalculateSessionVWAP(shift);

   double bScore = 0.0;
   if(cPrice > vwapV)                      bScore += 1.0;
   if(rsiBuf[0] > 50.0)                    bScore += 1.0;
   if(macdMain[0] > macdSig[0])            bScore += 1.0;
   if(e9[0] > e21[0])                      bScore += 1.0;
   if(adxBuf[0] > 25.0 && cPrice > e9[0])  bScore += 1.0;
   if(currVol > volAvg && cPrice > oPrice) bScore += 1.0;
   if(rsi5mBuf[0] > 50.0)                  bScore += 1.0;
   bullPct = (bScore / 7.0) * 100.0;

   double rScore = 0.0;
   if(cPrice < vwapV)                      rScore += 1.0;
   if(rsiBuf[0] < 50.0)                    rScore += 1.0;
   if(macdMain[0] < macdSig[0])            rScore += 1.0;
   if(e9[0] < e21[0])                      rScore += 1.0;
   if(adxBuf[0] > 25.0 && cPrice < e9[0])  rScore += 1.0;
   if(currVol > volAvg && cPrice < oPrice) rScore += 1.0;
   if(rsi5mBuf[0] < 50.0)                  rScore += 1.0;
   bearPct = (rScore / 7.0) * 100.0;

   biasText = (bullPct - bearPct) >= 40.0 ? "STRONG BULL" :
              (bearPct - bullPct) >= 40.0 ? "STRONG BEAR" :
              (bullPct > bearPct ? "MILD BULL" : "MILD BEAR");

   outE50 = e50[0];
   outAtr = atrBuf[0];
   outAdx = adxBuf[0];
   return true;
}

//+------------------------------------------------------------------+
//| Hitung Seri Historis Secara Kronologis (VWAP, Signal, Retest)    |
//+------------------------------------------------------------------+
bool ComputeHistoricalSeries(int copyStart,
                             int copyCount,
                             int &avail,
                             datetime &times[],
                             double &opens[],
                             double &highs[],
                             double &lows[],
                             double &closes[],
                             double &e9[],
                             double &e21[],
                             double &e50[],
                             double &vwapArr[],
                             bool &isNewDay[],
                             bool &sigBuy[],
                             bool &sigSell[],
                             bool &retest[])
{
   int totalBars = iBars(_Symbol, _Period);
   if(copyStart < 0 || copyCount < 3 || (copyStart + copyCount) > totalBars) return false;
   avail = copyCount;

   long vols[];
   ArraySetAsSeries(times,  true);
   ArraySetAsSeries(opens,  true);
   ArraySetAsSeries(highs,  true);
   ArraySetAsSeries(lows,   true);
   ArraySetAsSeries(closes, true);
   ArraySetAsSeries(vols,   true);
   ArraySetAsSeries(e9,     true);
   ArraySetAsSeries(e21,    true);
   ArraySetAsSeries(e50,    true);

   if(CopyTime(_Symbol, _Period, copyStart, avail, times)      < avail) return false;
   if(CopyOpen(_Symbol, _Period, copyStart, avail, opens)      < avail) return false;
   if(CopyHigh(_Symbol, _Period, copyStart, avail, highs)      < avail) return false;
   if(CopyLow(_Symbol, _Period, copyStart, avail, lows)        < avail) return false;
   if(CopyClose(_Symbol, _Period, copyStart, avail, closes)    < avail) return false;
   if(CopyTickVolume(_Symbol, _Period, copyStart, avail, vols) < avail) return false;
   if(CopyBuffer(hEmaFast, 0, copyStart, avail, e9)            < avail) return false;
   if(CopyBuffer(hEmaMid,  0, copyStart, avail, e21)           < avail) return false;
   if(CopyBuffer(hEmaSlow, 0, copyStart, avail, e50)           < avail) return false;

   ArrayResize(vwapArr,  avail);
   ArrayResize(isNewDay, avail);
   ArrayResize(sigBuy,   avail);
   ArrayResize(sigSell,  avail);
   ArrayResize(retest,   avail);

   // Inisialisasi bar paling tua (index = avail - 1)
   int oldest = avail - 1;
   datetime prevDay = times[oldest] - (times[oldest] % 86400);
   double hlc3Old = (highs[oldest] + lows[oldest] + closes[oldest]) / 3.0;
   double vOld    = (double)(vols[oldest] > 0 ? vols[oldest] : 1);
   double sumPV   = hlc3Old * vOld;
   double sumV    = vOld;

   vwapArr[oldest]  = sumPV / sumV;
   isNewDay[oldest] = true;
   sigBuy[oldest]   = false;
   sigSell[oldest]  = false;
   retest[oldest]   = false;

   int state = (e9[oldest] > e21[oldest]) ? 1 : (e9[oldest] < e21[oldest] ? -1 : 0);

   // Iterasi kronologis dari masa lalu (avail - 2) ke bar terbaru (0)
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

      bool buyCond  = (e9[k] > e21[k]) && (e9[k + 1] <= e21[k + 1]);
      bool sellCond = (e9[k] < e21[k]) && (e9[k + 1] >= e21[k + 1]);

      sigBuy[k]  = buyCond  && (state <= 0);
      sigSell[k] = sellCond && (state >= 0);

      if(sigBuy[k])       state = 1;
      else if(sigSell[k]) state = -1;

      retest[k] = ((state == 1 && lows[k] <= e9[k] && lows[k] > e21[k]) ||
                   (state == -1 && highs[k] >= e9[k] && highs[k] < e21[k]));
   }

   return true;
}

//+------------------------------------------------------------------+
//| Helper: Gambar garis anti-aliased dengan ketebalan 1 atau 2 px   |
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
//| Helper: Gambar badge sinyal BUY / SELL ala TradingView           |
//+------------------------------------------------------------------+
void DrawSignalBadge(CCanvas &c, int x, int anchorY, bool isBuy, int fontTenths)
{
   string label = isBuy ? "BUY" : "SELL";
   c.FontSet("Arial", fontTenths, FW_BOLD);

   int tw = 0, th = 0;
   c.TextSize(label, tw, th);

   int padX     = 5;
   int padY     = 2;
   int boxW     = tw + padX * 2;
   int boxH     = th + padY * 2;
   int triH     = 5;
   int triHalfW = 4;
   int gap      = 6;

   uint bgClr  = isBuy ? ColorToARGB(C'76,175,80', 255) : ColorToARGB(C'239,83,80', 255);
   uint txtClr = ColorToARGB(clrWhite, 255);

   if(isBuy)
   {
      int topY = anchorY + gap + triH;
      c.FillTriangle(x, topY - triH, x - triHalfW, topY, x + triHalfW, topY, bgClr);
      c.FillRectangle(x - boxW / 2, topY, x + boxW / 2, topY + boxH, bgClr);
      c.TextOut(x, topY + boxH / 2, label, txtClr, TA_CENTER | TA_VCENTER);
   }
   else
   {
      int botY = anchorY - gap - triH;
      c.FillTriangle(x, botY + triH, x - triHalfW, botY, x + triHalfW, botY, bgClr);
      c.FillRectangle(x - boxW / 2, botY - boxH, x + boxW / 2, botY, bgClr);
      c.TextOut(x, botY - boxH / 2, label, txtClr, TA_CENTER | TA_VCENTER);
   }
}

//+------------------------------------------------------------------+
//| Render Ribbon, Garis EMA/VWAP, Barcolor & Label BUY/SELL         |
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
      ObjectsDeleteAll(0, BC_PREFIX);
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
      if(ObjectFind(0, BG_CANVAS_NAME) >= 0)
         ObjectDelete(0, BG_CANVAS_NAME);
      if(!gBgCanvas.CreateBitmapLabel(0, 0, BG_CANVAS_NAME, 0, 0, chartW, chartH, COLOR_FORMAT_ARGB_NORMALIZE))
      {
         gBgCanvas.Destroy();
         return false;
      }
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_BACK, false);
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_ZORDER, 0);
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, BG_CANVAS_NAME, OBJPROP_HIDDEN, true);
      gBgCreated = true;
      lastChartW = chartW;
      lastChartH = chartH;
      if(gDashCreated)
      {
         gDashCanvas.Destroy();
         gDashCreated = false;
      }
   }
   else if(chartW != lastChartW || chartH != lastChartH)
   {
      gBgCanvas.Resize(chartW, chartH);
      lastChartW = chartW;
      lastChartH = chartH;
   }

   gBgCanvas.Erase(0);

   int firstVisible = (int)ChartGetInteger(0, CHART_FIRST_VISIBLE_BAR);
   int visibleBars  = (int)ChartGetInteger(0, CHART_VISIBLE_BARS);
   int totalBars    = iBars(_Symbol, _Period);
   int cFast        = BarsCalculated(hEmaFast);
   int cMid         = BarsCalculated(hEmaMid);
   int cSlow        = BarsCalculated(hEmaSlow);
   int maxBars      = totalBars;
   if(cFast > 0) maxBars = MathMin(maxBars, cFast);
   if(cMid  > 0) maxBars = MathMin(maxBars, cMid);
   if(cSlow > 0) maxBars = MathMin(maxBars, cSlow);
   if(maxBars < 5 || visibleBars <= 0) return false;

   // Hitung lebar penuh chart agar tidak terpotong di sebelah kanan saat scroll ke histori
   int chartScale = (int)ChartGetInteger(0, CHART_SCALE);
   int barPx      = 1 << MathMax(0, MathMin(5, chartScale));
   int fullWBars  = (chartW / MathMax(1, barPx)) + 6;
   int effVisBars = MathMax(visibleBars, fullWBars);

   int visOldest = MathMin(maxBars - 2, firstVisible + 2);
   int visNewest = MathMax(0, firstVisible - effVisBars);
   if(visOldest <= visNewest) return false;

   int dayBars     = (86400 / MathMax(60, PeriodSeconds(_Period))) + 20;
   int extraWarmup = MathMax(200, MathMin(1500, dayBars));
   int copyStart   = visNewest;
   int copyOldest  = MathMin(maxBars - 1, visOldest + extraWarmup);
   int copyCount   = copyOldest - copyStart + 1;
   if(copyCount < 3) return false;

   int avail = 0;
   datetime times[];
   double opens[], highs[], lows[], closes[], e9[], e21[], e50[], vwapArr[];
   bool isNewDay[], sigBuy[], sigSell[], retest[];

   if(!ComputeHistoricalSeries(copyStart, copyCount, avail, times, opens, highs, lows, closes, e9, e21, e50, vwapArr, isNewDay, sigBuy, sigSell, retest))
      return false;

   int startVis = MathMin(avail - 2, visOldest - copyStart);
   int endVis   = 0;
   if(startVis <= endVis) return false;

   int xs[], y9[], y21[], y50[], yVw[], yHi[], yLo[];
   bool validXY[];
   ArrayResize(xs,      avail);
   ArrayResize(y9,      avail);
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
      if(!ChartTimePriceToXY(0, 0, times[k], closes[k], xTmp, yTmp))
         continue;

      xs[k] = xTmp;
      ChartTimePriceToXY(0, 0, times[k], e9[k],      xTmp, y9[k]);
      ChartTimePriceToXY(0, 0, times[k], e21[k],     xTmp, y21[k]);
      ChartTimePriceToXY(0, 0, times[k], e50[k],     xTmp, y50[k]);
      ChartTimePriceToXY(0, 0, times[k], vwapArr[k], xTmp, yVw[k]);
      ChartTimePriceToXY(0, 0, times[k], highs[k],   xTmp, yHi[k]);
      ChartTimePriceToXY(0, 0, times[k], lows[k],    xTmp, yLo[k]);
      validXY[k] = true;
   }

   //--- 1. Gambar EMA 9-21 Ribbon Fill (pakai segitiga agar mulus tanpa celah)
   int clampedOpacity = MathMax(0, MathMin(100, InpRibbonOpacity));
   uchar ribbonAlpha  = (uchar)MathMax(0, MathMin(255, (int)MathRound(255.0 * (clampedOpacity / 100.0) * 0.45)));
   uint bullRibbonClr = ColorToARGB(C'76,175,80', ribbonAlpha);
   uint bearRibbonClr = ColorToARGB(C'239,83,80', ribbonAlpha);

   if(ribbonAlpha > 0)
   {
      for(int k = startVis - 1; k >= endVis; k--)
      {
         int p = k + 1;
         if(!validXY[p] || !validXY[k]) continue;

         double diff1 = e9[p] - e21[p];
         double diff2 = e9[k] - e21[k];

         if((diff1 >= 0.0 && diff2 >= 0.0) || (diff1 <= 0.0 && diff2 <= 0.0))
         {
            uint fillClr = (diff1 + diff2 >= 0.0) ? bullRibbonClr : bearRibbonClr;
            gBgCanvas.FillTriangle(xs[p], y9[p], xs[k], y9[k],  xs[k], y21[k], fillClr);
            gBgCanvas.FillTriangle(xs[p], y9[p], xs[k], y21[k], xs[p], y21[p], fillClr);
         }
         else
         {
            double denom = diff1 - diff2;
            double t = (MathAbs(denom) > 1e-12) ? (diff1 / denom) : 0.5;
            t = MathMax(0.0, MathMin(1.0, t));
            int xm = (int)MathRound(xs[p] + t * (xs[k] - xs[p]));
            int ym = (int)MathRound(y9[p] + t * (y9[k] - y9[p]));

            uint clr1 = (diff1 >= 0.0) ? bullRibbonClr : bearRibbonClr;
            uint clr2 = (diff2 >= 0.0) ? bullRibbonClr : bearRibbonClr;

            gBgCanvas.FillTriangle(xs[p], y9[p], xs[p], y21[p], xm, ym, clr1);
            gBgCanvas.FillTriangle(xm, ym, xs[k], y9[k], xs[k], y21[k], clr2);
         }
      }
   }

   //--- 2. Gambar Garis EMA 9, EMA 21, EMA 50, dan VWAP
   uint clrEma9     = ColorToARGB(C'76,175,80', 204);
   uint clrEma21    = ColorToARGB(C'239,83,80', 204);
   uint clrEma50    = ColorToARGB(C'33,150,243', 255);
   uint clrVwapBull = ColorToARGB(C'76,175,80', 255);
   uint clrVwapBear = ColorToARGB(C'239,83,80', 255);

   for(int k = startVis - 1; k >= endVis; k--)
   {
      int p = k + 1;
      if(!validXY[p] || !validXY[k]) continue;

      DrawThickLine(gBgCanvas, xs[p], y9[p],  xs[k], y9[k],  clrEma9,  1);
      DrawThickLine(gBgCanvas, xs[p], y21[p], xs[k], y21[k], clrEma21, 1);
      DrawThickLine(gBgCanvas, xs[p], y50[p], xs[k], y50[k], clrEma50, 2);

      if(!isNewDay[k])
      {
         uint vClr = (closes[k] > vwapArr[k]) ? clrVwapBull : clrVwapBear;
         DrawThickLine(gBgCanvas, xs[p], yVw[p], xs[k], yVw[k], vClr, 2);
      }
   }

   //--- 3. Gambar Pewarnaan Candle langsung di Canvas (Hitam Sinyal & Oranye Retest)
   int barSpacing = barPx;
   for(int k = startVis - 1; k >= endVis; k--)
   {
      if(validXY[k] && validXY[k + 1])
      {
         int dx = MathAbs(xs[k] - xs[k + 1]);
         if(dx > 0)
         {
            barSpacing = dx;
            break;
         }
      }
   }

   int halfW = (barSpacing <= 2) ? 0 : MathMax(1, (barSpacing * 3) / 8);
   uint clrSigBar = ColorToARGB(clrBlack, 255);
   uint clrRetBar = ColorToARGB(C'255,152,0', 255);

   for(int k = startVis; k >= endVis; k--)
   {
      if(!validXY[k]) continue;
      if(xs[k] < 1 || xs[k] > chartW - 1) continue;

      bool isSig = (sigBuy[k] || sigSell[k]);
      bool isRet = (!isSig && retest[k]);
      if(!isSig && !isRet) continue;

      int xTmp = 0, yOp = 0, yCl = 0;
      if(!ChartTimePriceToXY(0, 0, times[k], opens[k],  xTmp, yOp)) continue;
      if(!ChartTimePriceToXY(0, 0, times[k], closes[k], xTmp, yCl)) continue;

      uint barClr = isSig ? clrSigBar : clrRetBar;

      int wickTop = MathMax(0, MathMin(yHi[k], yLo[k]));
      int wickBot = MathMin(chartH - 1, MathMax(yHi[k], yLo[k]));
      if(wickBot >= wickTop)
         gBgCanvas.LineVertical(xs[k], wickTop, wickBot, barClr);

      int bodyTop = MathMax(0, MathMin(yOp, yCl));
      int bodyBot = MathMin(chartH - 1, MathMax(yOp, yCl));
      if(bodyBot - bodyTop < 1) bodyBot = MathMin(chartH - 1, bodyTop + 1);
      gBgCanvas.FillRectangle(xs[k] - halfW, bodyTop, xs[k] + halfW, bodyBot, barClr);
   }

   //--- 4. Gambar Label Sinyal BUY / SELL
   int tradeFontTenths = GetTradeFontTenths(InpTradeTextSize);
   int minLabelIdx = (InpExecMode == EXEC_INTRABAR || copyStart > 0) ? endVis : MathMax(1, endVis);
   for(int k = startVis; k >= minLabelIdx; k--)
   {
      if(!validXY[k]) continue;
      if(sigBuy[k])       DrawSignalBadge(gBgCanvas, xs[k], yLo[k], true,  tradeFontTenths);
      else if(sigSell[k]) DrawSignalBadge(gBgCanvas, xs[k], yHi[k], false, tradeFontTenths);
   }

   gBgCanvas.Update(false);
   return true;
}

//+------------------------------------------------------------------+
//| Render Dashboard Table 2x5 Persis seperti TradingView            |
//+------------------------------------------------------------------+
void RenderDashboard(double bullPct, double bearPct, string biasText)
{
   if(!InpShowDashboard)
   {
      if(gDashCreated)
      {
         gDashCanvas.Destroy();
         gDashCreated = false;
      }
      return;
   }

   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(chartW <= 20 || chartH <= 20) return;

   int fontTenths = GetDashFontTenths(InpDashTextSize);

   if(gDashCreated && ObjectFind(0, DASH_CANVAS_NAME) < 0)
   {
      gDashCanvas.Destroy();
      gDashCreated = false;
   }

   if(!gDashCreated)
   {
      if(ObjectFind(0, DASH_CANVAS_NAME) >= 0)
         ObjectDelete(0, DASH_CANVAS_NAME);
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

   gDashCanvas.FontSet("Arial", fontTenths, FW_BOLD);
   int wC0 = 0, hTxt = 0, wC1 = 0, hTxt2 = 0;
   gDashCanvas.TextSize("MARKET BIAS", wC0, hTxt);
   gDashCanvas.TextSize("STRONG BEAR", wC1, hTxt2);

   int padX  = MathMax(4, hTxt / 4);
   int col0W = MathMax(52, wC0 + padX * 2);
   int col1W = MathMax(62, wC1 + padX * 2);
   int rowH  = MathMax(14, hTxt + 3);
   int dashW = col0W + col1W + 1;
   int dashH = rowH * 3 + 1;

   int dashX = 12;
   int dashY = 26;

   switch(InpDashPos)
   {
      case DASH_TOP_LEFT:
         dashX = 12;
         dashY = 48;
         break;
      case DASH_TOP_RIGHT:
         dashX = MathMax(8, chartW - dashW - 14);
         dashY = 26;
         break;
      case DASH_MIDDLE_LEFT:
         dashX = 12;
         dashY = MathMax(8, (chartH - dashH) / 2);
         break;
      case DASH_MIDDLE_RIGHT:
         dashX = MathMax(8, chartW - dashW - 14);
         dashY = MathMax(8, (chartH - dashH) / 2);
         break;
      case DASH_BOTTOM_LEFT:
         dashX = 12;
         dashY = MathMax(8, chartH - dashH - 18);
         break;
      case DASH_BOTTOM_RIGHT:
         dashX = MathMax(8, chartW - dashW - 14);
         dashY = MathMax(8, chartH - dashH - 18);
         break;
   }

   if(gDashCanvas.Width() != dashW || gDashCanvas.Height() != dashH)
      gDashCanvas.Resize(dashW, dashH);
   ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_XDISTANCE, dashX);
   ObjectSetInteger(0, DASH_CANVAS_NAME, OBJPROP_YDISTANCE, dashY);

   uint bgGreen  = ColorToARGB(C'76,175,80', 255);
   uint bgRed    = ColorToARGB(C'239,83,80', 255);
   uint bgBlack  = ColorToARGB(C'24,24,24', 255);
   uint bgGray   = ColorToARGB(C'120,120,120', 255);
   uint clrWht   = ColorToARGB(clrWhite, 255);
   uint borderC  = ColorToARGB(C'180,180,180', 200);

   uint biasBg = (biasText == "STRONG BULL") ? bgGreen :
                 (biasText == "STRONG BEAR") ? bgRed : bgGray;

   gDashCanvas.Erase(0);

   // Row 0: BULL SCORE
   gDashCanvas.FillRectangle(0, 0, col0W, rowH, bgGreen);
   gDashCanvas.FillRectangle(col0W, 0, dashW - 1, rowH, bgGreen);
   // Row 1: BEAR SCORE
   gDashCanvas.FillRectangle(0, rowH, col0W, rowH * 2, bgRed);
   gDashCanvas.FillRectangle(col0W, rowH, dashW - 1, rowH * 2, bgRed);
   // Row 2: MARKET BIAS
   gDashCanvas.FillRectangle(0, rowH * 2, col0W, rowH * 3, bgBlack);
   gDashCanvas.FillRectangle(col0W, rowH * 2, dashW - 1, rowH * 3, biasBg);

   // Borders
   for(int r = 0; r <= 3; r++)
   {
      int yy = r * rowH;
      gDashCanvas.Line(0, yy, dashW - 1, yy, borderC);
   }
   gDashCanvas.Line(0, 0, 0, dashH - 1, borderC);
   gDashCanvas.Line(col0W, 0, col0W, dashH - 1, borderC);
   gDashCanvas.Line(dashW - 1, 0, dashW - 1, dashH - 1, borderC);

   int midC0 = col0W / 2;
   int midC1 = col0W + col1W / 2;

   gDashCanvas.FontSet("Arial", fontTenths, FW_BOLD);
   gDashCanvas.TextOut(midC0, rowH / 2,            "BULL SCORE",                   clrWht, TA_CENTER | TA_VCENTER);
   gDashCanvas.TextOut(midC1, rowH / 2,            StringFormat("%.0f%%", bullPct), clrWht, TA_CENTER | TA_VCENTER);

   gDashCanvas.TextOut(midC0, rowH + rowH / 2,     "BEAR SCORE",                   clrWht, TA_CENTER | TA_VCENTER);
   gDashCanvas.TextOut(midC1, rowH + rowH / 2,     StringFormat("%.0f%%", bearPct), clrWht, TA_CENTER | TA_VCENTER);

   gDashCanvas.TextOut(midC0, rowH * 2 + rowH / 2, "MARKET BIAS",                  clrWht, TA_CENTER | TA_VCENTER);
   gDashCanvas.TextOut(midC1, rowH * 2 + rowH / 2, biasText,                       clrWht, TA_CENTER | TA_VCENTER);

   lastDashChartW = chartW;
   lastDashChartH = chartH;
   gDashCanvas.Update(false);
}

//+------------------------------------------------------------------+
//| Redraw Cepat saat Scroll / Zoom / Resize Chart                   |
//+------------------------------------------------------------------+
void RenderOnChartChange()
{
   if(!IsVisualEnabled()) return;

   bool okOverlay = RenderChartOverlay();
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int ch = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);

   bool okScore = true;
   if(InpShowDashboard && (!gDashCreated || cw != lastDashChartW || ch != lastDashChartH))
   {
      double bullPct = 0.0, bearPct = 0.0, e50 = 0.0, atr = 0.0, adx = 0.0;
      string biasText = "MILD BEAR";
      okScore = CalculateDualScore(0, bullPct, bearPct, biasText, e50, atr, adx);
      if(okScore)
         RenderDashboard(bullPct, bearPct, biasText);
   }

   if((okOverlay || !InpShowVisuals) && (okScore || !InpShowDashboard))
      gVisualReady = true;

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Master Render Semua Visual                                       |
//+------------------------------------------------------------------+
void RenderAllVisuals(bool forceRedraw)
{
   if(!IsVisualEnabled()) return;

   uint nowMs = GetTickCount();
   if(!forceRedraw && (nowMs - lastVisualDrawMs) < 250) return;

   bool okOverlay = RenderChartOverlay();

   double bullPct = 0.0, bearPct = 0.0, e50 = 0.0, atr = 0.0, adx = 0.0;
   string biasText = "MILD BEAR";
   bool okScore = CalculateDualScore(0, bullPct, bearPct, biasText, e50, atr, adx);
   if(okScore)
      RenderDashboard(bullPct, bearPct, biasText);

   if((okOverlay || !InpShowVisuals) && (okScore || !InpShowDashboard))
      gVisualReady = true;

   lastVisualDrawMs = nowMs;
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Hitung Lot Size                                                  |
//+------------------------------------------------------------------+
double CalculateLotSize(double slDistancePrice)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;

   int lotDigits = 2;
   if(stepLot >= 1.0)       lotDigits = 0;
   else if(stepLot >= 0.1)  lotDigits = 1;
   else if(stepLot >= 0.01) lotDigits = 2;
   else                     lotDigits = 3;

   if(InpLotMode == LOT_FIXED)
   {
      double lot = MathFloor(InpFixedLot / stepLot) * stepLot;
      lot = MathMax(minLot, MathMin(maxLot, lot));
      return NormalizeDouble(lot, lotDigits);
   }

   double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskMoney = balance * (InpRiskPercent / 100.0);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

   if(tickSize <= 0.0 || tickValue <= 0.0 || slDistancePrice <= 0.0)
      return NormalizeDouble(minLot, lotDigits);

   double slTicks    = slDistancePrice / tickSize;
   double riskPerLot = slTicks * tickValue;
   if(riskPerLot <= 0.0) return NormalizeDouble(minLot, lotDigits);

   double rawLot = riskMoney / riskPerLot;
   double lot    = MathFloor(rawLot / stepLot) * stepLot;
   lot = MathMax(minLot, MathMin(maxLot, lot));
   return NormalizeDouble(lot, lotDigits);
}

//+------------------------------------------------------------------+
//| Helper: Timestamp aktif (TimeLocal di live agar jalan saat tutup)|
//+------------------------------------------------------------------+
datetime NowTimestamp()
{
   return MQLInfoInteger(MQL_TESTER) ? TimeCurrent() : TimeLocal();
}

//+------------------------------------------------------------------+
//| Helper: Throttle log retry maksimal tiap 15 detik                |
//+------------------------------------------------------------------+
void LogRetryThrottled(const string msg)
{
   uint now = GetTickCount();
   if(lastRetryLogMs == 0 || (now - lastRetryLogMs) >= 15000)
   {
      Print(msg);
      lastRetryLogMs = now;
   }
}

//+------------------------------------------------------------------+
//| Helper: Cek apakah waktu saat ini berada dalam jam aktif entry   |
//+------------------------------------------------------------------+
bool IsWithinTradingHours()
{
   if(!InpUseTimeFilter) return true;

   datetime refTime = (InpTimeReference == TIME_REF_WIB && !MQLInfoInteger(MQL_TESTER))
                      ? (TimeGMT() + 7 * 3600)
                      : TimeCurrent();

   MqlDateTime dt;
   TimeToStruct(refTime, dt);

   int curMin   = dt.hour * 60 + dt.min;
   int startMin = MathMax(0, MathMin(23, InpStartHour)) * 60 + MathMax(0, MathMin(59, InpStartMinute));
   int endMin   = MathMax(0, MathMin(23, InpEndHour))   * 60 + MathMax(0, MathMin(59, InpEndMinute));

   if(startMin == endMin) return true;
   if(startMin < endMin)
      return (curMin >= startMin && curMin < endMin);
   else
      return (curMin >= startMin || curMin < endMin);
}

//+------------------------------------------------------------------+
//| Helper: Cek kesiapan koneksi, izin trading, dan status market    |
//+------------------------------------------------------------------+
bool IsTradeReady(bool forCloseOnly, bool isBuyEntry = true)
{
   if(!MQLInfoInteger(MQL_TESTER))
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
//| Helper: Cek apakah retcode kegagalan order layak di-retry        |
//+------------------------------------------------------------------+
bool IsRetryableRetcode(uint retcode)
{
   switch(retcode)
   {
      case TRADE_RETCODE_NO_MONEY:
      case TRADE_RETCODE_INVALID_VOLUME:
      case TRADE_RETCODE_INVALID_STOPS:
      case TRADE_RETCODE_INVALID_EXPIRATION:
      case TRADE_RETCODE_INVALID_FILL:
      case TRADE_RETCODE_LIMIT_ORDERS:
      case TRADE_RETCODE_LIMIT_VOLUME:
      case TRADE_RETCODE_INVALID:
      case TRADE_RETCODE_INVALID_PRICE:
         return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Helper: Cek apakah Magic Number dikelola EA (termasuk manual=0)  |
//+------------------------------------------------------------------+
bool IsManagedMagic(ulong magic, bool includeManual)
{
   if(magic == InpMagicNumber) return true;
   if(includeManual && magic == 0) return true;
   return false;
}

//+------------------------------------------------------------------+
//| Cek apakah sudah ada posisi terbuka dengan tipe tertentu         |
//+------------------------------------------------------------------+
bool HasOpenPosition(ENUM_POSITION_TYPE posType, bool includeManual = false)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;

      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         IsManagedMagic((ulong)PositionGetInteger(POSITION_MAGIC), includeManual) &&
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == posType)
      {
         return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Tutup semua posisi terbuka berdasarkan tipe (kembalikan status)  |
//+------------------------------------------------------------------+
bool ClosePositionsByType(ENUM_POSITION_TYPE posType)
{
   if(!HasOpenPosition(posType, InpCloseManualPos)) return true;
   if(!IsTradeReady(true))                          return false;

   bool isTester = (bool)MQLInfoInteger(MQL_TESTER);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong posMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(!IsManagedMagic(posMagic, InpCloseManualPos)) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != posType) continue;

      bool closed = false;
      for(int attempt = 1; attempt <= 3; attempt++)
      {
         if(trade.PositionClose(ticket))
         {
            Print("Auto-Close posisi #", ticket, (posMagic == 0 ? " [Manual]" : ""),
                  " berhasil (attempt ", attempt, ").");
            closed = true;
            break;
         }

         uint ret = trade.ResultRetcode();
         Print("Attempt ", attempt, " gagal close posisi #", ticket, " | ", trade.ResultRetcodeDescription());

         if(ret == TRADE_RETCODE_MARKET_CLOSED || ret == TRADE_RETCODE_CONNECTION ||
            ret == TRADE_RETCODE_TRADE_DISABLED || ret == TRADE_RETCODE_TIMEOUT)
            break;

         if(!isTester) Sleep(100);
      }
      if(!closed)
         Print("Posisi #", ticket, " masih gagal ditutup, akan dicoba ulang otomatis.");
   }

   return !HasOpenPosition(posType, InpCloseManualPos);
}

//+------------------------------------------------------------------+
//| Coba buka posisi baru sesuai arah sinyal                         |
//+------------------------------------------------------------------+
bool TryOpenPosition(bool isBuy, double atr, string biasText, bool &retryableFail)
{
   retryableFail = false;
   ENUM_POSITION_TYPE targetType = isBuy ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   if(HasOpenPosition(targetType)) return true;

   if(!IsWithinTradingHours())
   {
      retryableFail = false;
      return false;
   }

   if(!IsTradeReady(false, isBuy))
   {
      retryableFail = true;
      return false;
   }

   int currentSpread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(InpMaxSpreadPts > 0 && currentSpread > InpMaxSpreadPts)
   {
      retryableFail = true;
      LogRetryThrottled(StringFormat("Entry %s ditunda karena spread tinggi: %d pts (Max: %d)",
                                     isBuy ? "BUY" : "SELL", currentSpread, InpMaxSpreadPts));
      return false;
   }

   double slDist = InpUseAtrSlTp ? (atr * InpAtrSlMult) : (InpSlPoints * _Point);
   double tpDist = InpUseAtrSlTp ? (atr * InpAtrTpMult) : (InpTpPoints * _Point);

   double minStopDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(slDist < minStopDist) slDist = minStopDist + (10 * _Point);
   if(tpDist < minStopDist) tpDist = minStopDist + (10 * _Point);

   double lot = CalculateLotSize(slDist);

   if(isBuy)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(ask <= 0.0)
      {
         retryableFail = true;
         return false;
      }
      double sl = InpUseSL ? NormalizeDouble(ask - slDist, _Digits) : 0.0;
      double tp = InpUseTP ? NormalizeDouble(ask + tpDist, _Digits) : 0.0;

      if(trade.Buy(lot, _Symbol, ask, sl, tp, InpTradeComment))
      {
         Print("BUY dieksekusi | Lot: ", lot, " | Harga: ", ask, " | SL: ", sl, " | TP: ", tp, " | Bias: ", biasText);
         return true;
      }

      uint ret = trade.ResultRetcode();
      Print("Gagal BUY (", ret, ") | Error: ", trade.ResultRetcodeDescription());
      retryableFail = IsRetryableRetcode(ret);
      return false;
   }
   else
   {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bid <= 0.0)
      {
         retryableFail = true;
         return false;
      }
      double sl = InpUseSL ? NormalizeDouble(bid + slDist, _Digits) : 0.0;
      double tp = InpUseTP ? NormalizeDouble(bid - tpDist, _Digits) : 0.0;

      if(trade.Sell(lot, _Symbol, bid, sl, tp, InpTradeComment))
      {
         Print("SELL dieksekusi | Lot: ", lot, " | Harga: ", bid, " | SL: ", sl, " | TP: ", tp, " | Bias: ", biasText);
         return true;
      }

      uint ret = trade.ResultRetcode();
      Print("Gagal SELL (", ret, ") | Error: ", trade.ResultRetcodeDescription());
      retryableFail = IsRetryableRetcode(ret);
      return false;
   }
}

//+------------------------------------------------------------------+
//| Proses antrean Pending Close (tanpa expired) & Pending Entry     |
//+------------------------------------------------------------------+
void ProcessPendingOrders()
{
   if(!InpAutoTrade)
   {
      pendingCloseDir = 0;
      pendingEntryDir = 0;
      return;
   }

   // Step 1: Pending Close wajib dicoba terus sampai posisi berlawanan benar-benar tutup
   if(pendingCloseDir != 0)
   {
      ENUM_POSITION_TYPE closeType = (pendingCloseDir == 1) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      if(!HasOpenPosition(closeType, InpCloseManualPos))
      {
         pendingCloseDir = 0;
      }
      else if(IsTradeReady(true))
      {
         if(ClosePositionsByType(closeType))
         {
            Print("Pending Auto-Close (", (pendingCloseDir == 1 ? "BUY" : "SELL"), ") berhasil diselesaikan.");
            pendingCloseDir = 0;
         }
         else
         {
            LogRetryThrottled("Pending Auto-Close masih menunggu eksekusi sukses...");
         }
      }
      else
      {
         LogRetryThrottled("Pending Auto-Close menunggu koneksi / market buka kembali...");
      }
   }

   // Step 2: Pending Entry punya batas waktu (InpEntryRetrySec) agar tidak mengejar harga telat
   if(pendingEntryDir != 0)
   {
      if(!IsWithinTradingHours())
      {
         Print("Pending Entry (", (pendingEntryDir == 1 ? "BUY" : "SELL"),
               ") dibatalkan karena sudah di luar jam trading aktif.");
         pendingEntryDir = 0;
         return;
      }

      if(InpEntryRetrySec <= 0 || (NowTimestamp() - pendingEntryTime) > InpEntryRetrySec)
      {
         Print("Pending Entry (", (pendingEntryDir == 1 ? "BUY" : "SELL"),
               ") dibatalkan karena melewati batas waktu ", InpEntryRetrySec, " detik.");
         pendingEntryDir = 0;
         return;
      }

      if(pendingCloseDir != 0) return;

      bool isBuy = (pendingEntryDir == 1);
      if(IsTradeReady(false, isBuy))
      {
         bool retryable = false;
         if(TryOpenPosition(isBuy, pendingEntryAtr, pendingEntryBias, retryable))
         {
            Print("Pending Entry (", (isBuy ? "BUY" : "SELL"), ") berhasil dieksekusi ulang!");
            pendingEntryDir = 0;
         }
         else if(!retryable)
         {
            Print("Pending Entry (", (isBuy ? "BUY" : "SELL"), ") dibatalkan karena error permanen.");
            pendingEntryDir = 0;
         }
         else
         {
            LogRetryThrottled("Pending Entry masih dalam antrean retry...");
         }
      }
      else
      {
         LogRetryThrottled("Pending Entry menunggu koneksi / market buka kembali...");
      }
   }
}

//+------------------------------------------------------------------+
//| Kelola Auto Break-Even & Trailing Stop untuk posisi terbuka      |
//+------------------------------------------------------------------+
void ManageBreakEvenAndTrailing()
{
   if(!InpUseBreakEven && !InpUseTrailing) return;
   if(PositionsTotal() <= 0)               return;
   if(!IsTradeReady(true))                 return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;

   double stopsDist  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freezeDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   double minGap     = MathMax(stopsDist, _Point * 2.0);
   double halfPt     = _Point * 0.5;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong posMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(!IsManagedMagic(posMagic, InpProtectManual)) continue;

      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL     = PositionGetDouble(POSITION_SL);
      double curTP     = PositionGetDouble(POSITION_TP);

      double targetSL = 0.0;
      string reason   = "";

      if(posType == POSITION_TYPE_BUY)
      {
         if(freezeDist > 0.0)
         {
            if((curSL > 0.0 && (bid - curSL) <= freezeDist) ||
               (curTP > 0.0 && (curTP - bid) <= freezeDist))
               continue;
         }

         double profitPts = (bid - openPrice) / _Point;
         double maxAllowedSL = NormalizeDouble(bid - minGap, _Digits);

         if(InpUseBreakEven && InpBeTriggerPts > 0 && profitPts >= InpBeTriggerPts)
         {
            double beSL = NormalizeDouble(openPrice + MathMax(0, InpBeLockPts) * _Point, _Digits);
            if(beSL <= maxAllowedSL && (curSL <= 0.0 || beSL > curSL + halfPt))
            {
               targetSL = beSL;
               reason   = "Break-Even";
            }
         }

         if(InpUseTrailing && InpTrailStartPts > 0 && InpTrailDistPts > 0 && profitPts >= InpTrailStartPts)
         {
            double trailDist = MathMax(InpTrailDistPts * _Point, minGap);
            double trailSL   = NormalizeDouble(bid - trailDist, _Digits);
            double minStep   = MathMax(1, InpTrailStepPts) * _Point;

            if(trailSL <= maxAllowedSL &&
               (curSL <= 0.0 || trailSL >= curSL + minStep) &&
               (targetSL <= 0.0 || trailSL > targetSL + halfPt))
            {
               targetSL = trailSL;
               reason   = "Trailing Stop";
            }
         }
      }
      else if(posType == POSITION_TYPE_SELL)
      {
         if(freezeDist > 0.0)
         {
            if((curSL > 0.0 && (curSL - ask) <= freezeDist) ||
               (curTP > 0.0 && (ask - curTP) <= freezeDist))
               continue;
         }

         double profitPts = (openPrice - ask) / _Point;
         double minAllowedSL = NormalizeDouble(ask + minGap, _Digits);

         if(InpUseBreakEven && InpBeTriggerPts > 0 && profitPts >= InpBeTriggerPts)
         {
            double beSL = NormalizeDouble(openPrice - MathMax(0, InpBeLockPts) * _Point, _Digits);
            if(beSL >= minAllowedSL && (curSL <= 0.0 || beSL < curSL - halfPt))
            {
               targetSL = beSL;
               reason   = "Break-Even";
            }
         }

         if(InpUseTrailing && InpTrailStartPts > 0 && InpTrailDistPts > 0 && profitPts >= InpTrailStartPts)
         {
            double trailDist = MathMax(InpTrailDistPts * _Point, minGap);
            double trailSL   = NormalizeDouble(ask + trailDist, _Digits);
            double minStep   = MathMax(1, InpTrailStepPts) * _Point;

            if(trailSL >= minAllowedSL &&
               (curSL <= 0.0 || trailSL <= curSL - minStep) &&
               (targetSL <= 0.0 || trailSL < targetSL - halfPt))
            {
               targetSL = trailSL;
               reason   = "Trailing Stop";
            }
         }
      }

      if(targetSL > 0.0 && MathAbs(targetSL - curSL) >= halfPt)
      {
         if(trade.PositionModify(ticket, targetSL, curTP))
         {
            Print(reason, " aktif untuk posisi #", ticket, (posMagic == 0 ? " [Manual]" : ""),
                  " | SL baru: ", DoubleToString(targetSL, _Digits));
         }
         else if(trade.ResultRetcode() != TRADE_RETCODE_NO_CHANGES)
         {
            LogRetryThrottled(StringFormat("Gagal update SL (%s) #%I64u: %s",
                                           reason, ticket, trade.ResultRetcodeDescription()));
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Eksekusi Entry & Auto-Reverse sesuai Sinyal                      |
//+------------------------------------------------------------------+
void ExecuteSignalTrade(bool triggerBuy, bool triggerSell, double atr, string biasText)
{
   if(!InpAutoTrade) return;
   if(!triggerBuy && !triggerSell) return;

   int newDir = triggerBuy ? 1 : -1;

   // Batalkan antrean entry berlawanan jika sinyal baru muncul
   if(pendingEntryDir != 0 && pendingEntryDir != newDir)
      pendingEntryDir = 0;

   // Step A: Auto-Close posisi berlawanan terlebih dahulu (tanpa diblokir spread)
   if(InpCloseOnOpposite)
   {
      ENUM_POSITION_TYPE oppType = (newDir == 1) ? POSITION_TYPE_SELL : POSITION_TYPE_BUY;
      if(HasOpenPosition(oppType, InpCloseManualPos))
      {
         pendingCloseDir = -newDir;
         if(ClosePositionsByType(oppType))
            pendingCloseDir = 0;
         else
            Print("Auto-Close ", (oppType == POSITION_TYPE_BUY ? "BUY" : "SELL"),
                  " masuk antrean retry otomatis.");
      }
      else if(pendingCloseDir == newDir)
      {
         pendingCloseDir = 0;
      }
   }

   // Step B: Eksekusi entry baru (atau antrekan jika close belum selesai / market tutup)
   if(pendingCloseDir == 0)
   {
      bool retryable = false;
      if(TryOpenPosition(newDir == 1, atr, biasText, retryable))
      {
         pendingEntryDir = 0;
      }
      else if(retryable && InpEntryRetrySec > 0)
      {
         pendingEntryDir  = newDir;
         pendingEntryTime = NowTimestamp();
         pendingEntryAtr  = atr;
         pendingEntryBias = biasText;
         Print("Entry ", (newDir == 1 ? "BUY" : "SELL"),
               " tertunda, masuk antrean retry (maks ", InpEntryRetrySec, " detik).");
      }
      else
      {
         pendingEntryDir = 0;
      }
   }
   else
   {
      if(InpEntryRetrySec > 0)
      {
         pendingEntryDir  = newDir;
         pendingEntryTime = NowTimestamp();
         pendingEntryAtr  = atr;
         pendingEntryBias = biasText;
         Print("Entry ", (newDir == 1 ? "BUY" : "SELL"),
               " menunggu Auto-Close selesai (maks ", InpEntryRetrySec, " detik).");
      }
      else
      {
         pendingEntryDir = 0;
      }
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if(pendingCloseDir != 0 || pendingEntryDir != 0)
      ProcessPendingOrders();

   ManageBreakEvenAndTrailing();

   bool isNewBar = IsNewBar();
   bool evalTrade = false;
   int  evalShift = 1;

   if(InpExecMode == EXEC_BAR_CLOSE)
   {
      if(isNewBar)
      {
         evalTrade = true;
         evalShift = 1;
      }
   }
   else
   {
      datetime curBar = iTime(_Symbol, _Period, 0);
      if(curBar != 0 && curBar != lastIntrabarExecTime)
      {
         evalTrade = true;
         evalShift = 0;
      }
   }

   if(evalTrade)
   {
      double emaFast[], emaMid[];
      ArraySetAsSeries(emaFast, true);
      ArraySetAsSeries(emaMid,  true);

      if(CopyBuffer(hEmaFast, 0, evalShift, 2, emaFast) >= 2 &&
         CopyBuffer(hEmaMid,  0, evalShift, 2, emaMid)  >= 2)
      {
         bool buyCond  = (emaFast[0] > emaMid[0]) && (emaFast[1] <= emaMid[1]);
         bool sellCond = (emaFast[0] < emaMid[0]) && (emaFast[1] >= emaMid[1]);

         bool triggerBuy  = buyCond  && (tradeSignalState <= 0);
         bool triggerSell = sellCond && (tradeSignalState >= 0);

         if(triggerBuy || triggerSell)
         {
            int rawDir = triggerBuy ? 1 : -1;
            tradeSignalState = rawDir;

            if(InpExecMode == EXEC_INTRABAR)
               lastIntrabarExecTime = iTime(_Symbol, _Period, 0);

            // Auto-Close posisi berlawanan segera saat crossover (tidak diblokir filter entry)
            if(InpAutoTrade && InpCloseOnOpposite)
            {
               if(pendingEntryDir != 0 && pendingEntryDir != rawDir)
                  pendingEntryDir = 0;

               ENUM_POSITION_TYPE oppType = (rawDir == 1) ? POSITION_TYPE_SELL : POSITION_TYPE_BUY;
               if(HasOpenPosition(oppType, InpCloseManualPos))
               {
                  pendingCloseDir = -rawDir;
                  if(ClosePositionsByType(oppType))
                     pendingCloseDir = 0;
                  else
                     Print("Auto-Close ", (oppType == POSITION_TYPE_BUY ? "BUY" : "SELL"),
                           " masuk antrean retry otomatis.");
               }
               else if(pendingCloseDir == rawDir)
               {
                  pendingCloseDir = 0;
               }
            }

            double bullPct = 0.0, bearPct = 0.0, e50 = 0.0, atr = 0.0, adxVal = 0.0;
            string biasText = "MILD BEAR";
            if(CalculateDualScore(evalShift, bullPct, bearPct, biasText, e50, atr, adxVal))
            {
               if(!IsWithinTradingHours())
               {
                  Print("Sinyal ", (triggerBuy ? "BUY" : "SELL"),
                        " dilewati: di luar jam trading aktif (Auto-Close tetap 24 jam).");
                  triggerBuy  = false;
                  triggerSell = false;
               }
               else if(InpUseAdxFilter && adxVal < InpMinAdxValue)
               {
                  Print("Sinyal ", (triggerBuy ? "BUY" : "SELL"),
                        " dilewati: ADX ", DoubleToString(adxVal, 1),
                        " < ", DoubleToString(InpMinAdxValue, 1), " (sideways).");
                  triggerBuy  = false;
                  triggerSell = false;
               }
               else
               {
                  double refClose = iClose(_Symbol, _Period, evalShift);

                  if(triggerBuy)
                  {
                     if(InpFilterMode == FILTER_MILD   && bullPct <= bearPct)         triggerBuy = false;
                     if(InpFilterMode == FILTER_STRONG && (bullPct - bearPct) < 40.0) triggerBuy = false;
                     if(InpUseEma50Trend && refClose <= e50)                          triggerBuy = false;
                  }
                  if(triggerSell)
                  {
                     if(InpFilterMode == FILTER_MILD   && bearPct <= bullPct)         triggerSell = false;
                     if(InpFilterMode == FILTER_STRONG && (bearPct - bullPct) < 40.0) triggerSell = false;
                     if(InpUseEma50Trend && refClose >= e50)                          triggerSell = false;
                  }
               }

               if(triggerBuy || triggerSell)
               {
                  ExecuteSignalTrade(triggerBuy, triggerSell, atr, biasText);
               }
            }
         }
      }
   }

   // Update visual chart & dashboard
   if(IsVisualEnabled())
   {
      RenderAllVisuals(isNewBar);
   }
}
//+------------------------------------------------------------------+
