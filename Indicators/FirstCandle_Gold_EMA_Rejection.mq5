//+------------------------------------------------------------------+
//| FirstCandle_Gold_EMA_Rejection.mq5                               |
//| First Candle + EMA 50/200 + Rejection (v2.10)                    |
//| XAUUSD - M5 - Separate London/NY Sessions                        |
//| Spread/ATR/Wick/Delay Filters, Stats Dashboard & CSV Export      |
//+------------------------------------------------------------------+
#property copyright "Custom Trading Indicator"
#property version   "2.10"
#property strict

#property indicator_chart_window
#property indicator_buffers 4
#property indicator_plots   4

//--- EMA 50
#property indicator_label1  "EMA 50"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

//--- EMA 200
#property indicator_label2  "EMA 200"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange
#property indicator_width2  2

//--- BUY
#property indicator_label3  "BUY"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrLimeGreen
#property indicator_width3  2

//--- SELL
#property indicator_label4  "SELL"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrRed
#property indicator_width4  2

//+------------------------------------------------------------------+
//| INPUT SETTINGS                                                   |
//+------------------------------------------------------------------+
input group "=== SESSION SETTINGS (v2) ==="
input bool EnableLondonSession  = true;
input int  LondonHour           = 8;
input int  LondonMinute         = 0;
input int  LondonDurationHours  = 3;
input bool EnableNYSession      = true;
input int  NYHour               = 15;
input int  NYMinute             = 0;
input int  NYDurationHours      = 3;
input int  ZoneStartDelayMinutes = 15;

input group "=== EMA SETTINGS ==="
input int FastEMA = 50;
input int SlowEMA = 200;

input group "=== SPREAD FILTER (v2) ==="
input bool UseSpreadFilter  = true;
input int  MaxSpreadPoints  = 60;

input group "=== ATR VOLATILITY FILTER (v2) ==="
input bool   UseATRFilter  = true;
input int    ATRPeriod     = 14;
input double MinATRPoints  = 150.0;
input double MaxATRPoints  = 550.0;

input group "=== RISK MANAGEMENT ==="
input double RiskReward     = 2.0;
input double SLBufferPoints = 100.0;
input double MinSLPoints    = 300.0;
input double MaxSLPoints    = 3000.0;

input group "=== SIGNAL FILTER ==="
input bool   EnableBuy             = true;
input bool   EnableSell            = true;
input bool   OneSignalPerZone      = true;
input double MinRejectionWickRatio = 0.25;

input group "=== DISPLAY & DASHBOARD ==="
input bool ShowZones               = true;
input bool ShowTradeLevels         = true;
input bool ShowTradeLabels         = true;
input int  TradeLevelBars          = 12;
input bool ShowDashboard           = true;
input double DashboardRiskPct      = 1.0;
input ENUM_BASE_CORNER DashboardCorner = CORNER_LEFT_UPPER;
input bool EnableAlert             = true;
input bool EnablePushNotification  = false;

input group "=== CSV EXPORT ==="
input bool   ExportCSV   = true;
input string CSVFileName = "FirstCandle_Gold_Signals.csv";

//+------------------------------------------------------------------+
//| STRUCTS                                                          |
//+------------------------------------------------------------------+
struct SessionState
{
   bool     active;
   bool     buyZoneUsed;
   bool     sellZoneUsed;
   bool     upperValid;
   bool     floorValid;
   double   upperTop;
   double   upperBottom;
   double   floorTop;
   double   floorBottom;
   datetime zoneStart;
   datetime zoneEnd;
};

struct SignalRecord
{
   datetime signalTime;
   datetime entryTime;
   string   session;
   string   direction;
   double   entry;
   double   sl;
   double   tp;
   double   riskPoints;
   int      spreadPts;
   double   atrPts;
   string   outcome;    // WIN / LOSS / OPEN
   datetime exitTime;
   double   resultR;
   string   reason;
};

struct StatsSummary
{
   int    totalClosed;
   int    totalOpen;
   int    wins;
   int    losses;
   double grossWinR;
   double grossLossR;
   double netR;
   double maxDrawdownPct;

   int    buyClosed;
   int    buyWins;
   double buyNetR;

   int    sellClosed;
   int    sellWins;
   double sellNetR;

   int    ldnClosed;
   int    ldnWins;
   double ldnNetR;

   int    nyClosed;
   int    nyWins;
   double nyNetR;
};

//+------------------------------------------------------------------+
//| BUFFERS & HANDLES                                                |
//+------------------------------------------------------------------+
double EMA50Buffer[];
double EMA200Buffer[];
double BuyBuffer[];
double SellBuffer[];

int FastHandle = INVALID_HANDLE;
int SlowHandle = INVALID_HANDLE;
int AtrHandle  = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+
const string Prefix       = "FCG2_";
const string TradePrefix  = "FCG2_T_";
const string ZonePrefix   = "FCG2_Z_";
const string DashPrefix   = "FCG2_D_";

datetime gLastCalcBarTime = 0;
datetime gLastBuyAlert    = 0;
datetime gLastSellAlert   = 0;
int      gLastCsvCount    = -1;
ulong    gLastLiveTickMs  = 0;

double   gLastAtrPts      = 0.0;
int      gLastSpreadPts   = 0;
StatsSummary gStats;

//+------------------------------------------------------------------+
//| RESET SESSION STATE                                              |
//+------------------------------------------------------------------+
void ResetSessionState(SessionState &s)
{
   s.active       = false;
   s.buyZoneUsed  = false;
   s.sellZoneUsed = false;
   s.upperValid   = false;
   s.floorValid   = false;
   s.upperTop     = 0.0;
   s.upperBottom  = 0.0;
   s.floorTop     = 0.0;
   s.floorBottom  = 0.0;
   s.zoneStart    = 0;
   s.zoneEnd      = 0;
}

//+------------------------------------------------------------------+
//| RESET STATS                                                      |
//+------------------------------------------------------------------+
void ResetStats(StatsSummary &st)
{
   st.totalClosed    = 0;
   st.totalOpen      = 0;
   st.wins           = 0;
   st.losses         = 0;
   st.grossWinR      = 0.0;
   st.grossLossR     = 0.0;
   st.netR           = 0.0;
   st.maxDrawdownPct = 0.0;

   st.buyClosed  = 0;
   st.buyWins    = 0;
   st.buyNetR    = 0.0;

   st.sellClosed = 0;
   st.sellWins   = 0;
   st.sellNetR   = 0.0;

   st.ldnClosed  = 0;
   st.ldnWins    = 0;
   st.ldnNetR    = 0.0;

   st.nyClosed   = 0;
   st.nyWins     = 0;
   st.nyNetR     = 0.0;
}

//+------------------------------------------------------------------+
//| INITIALIZATION                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(FastEMA <= 0 || SlowEMA <= FastEMA ||
      RiskReward <= 0.0 ||
      LondonHour < 0 || LondonHour > 23 ||
      LondonMinute < 0 || LondonMinute > 59 ||
      LondonDurationHours <= 0 ||
      NYHour < 0 || NYHour > 23 ||
      NYMinute < 0 || NYMinute > 59 ||
      NYDurationHours <= 0 ||
      ZoneStartDelayMinutes < 0 ||
      ATRPeriod <= 0 ||
      MinATRPoints < 0.0 ||
      MaxATRPoints < MinATRPoints ||
      MaxSpreadPoints < 0 ||
      SLBufferPoints < 0.0 ||
      MinSLPoints <= 0.0 ||
      MaxSLPoints < MinSLPoints ||
      MinRejectionWickRatio < 0.0 ||
      MinRejectionWickRatio > 0.9 ||
      TradeLevelBars <= 0 ||
      DashboardRiskPct <= 0.0)
   {
      Print("FCG v2: Invalid indicator parameters.");
      return INIT_PARAMETERS_INCORRECT;
   }

   SetIndexBuffer(0, EMA50Buffer, INDICATOR_DATA);
   SetIndexBuffer(1, EMA200Buffer, INDICATOR_DATA);
   SetIndexBuffer(2, BuyBuffer, INDICATOR_DATA);
   SetIndexBuffer(3, SellBuffer, INDICATOR_DATA);

   ArraySetAsSeries(EMA50Buffer, true);
   ArraySetAsSeries(EMA200Buffer, true);
   ArraySetAsSeries(BuyBuffer, true);
   ArraySetAsSeries(SellBuffer, true);

   PlotIndexSetInteger(2, PLOT_ARROW, 233);
   PlotIndexSetInteger(3, PLOT_ARROW, 234);

   for(int p = 0; p < 4; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   FastHandle = iMA(_Symbol, PERIOD_M5, FastEMA, 0, MODE_EMA, PRICE_CLOSE);
   SlowHandle = iMA(_Symbol, PERIOD_M5, SlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   AtrHandle  = iATR(_Symbol, PERIOD_M5, ATRPeriod);

   if(FastHandle == INVALID_HANDLE ||
      SlowHandle == INVALID_HANDLE ||
      AtrHandle  == INVALID_HANDLE)
   {
      Print("FCG v2: Failed to create indicator handles.");
      return INIT_FAILED;
   }

   IndicatorSetString(INDICATOR_SHORTNAME, "First Candle Gold EMA Rejection v2.10");

   gLastCalcBarTime = 0;
   gLastBuyAlert    = 0;
   gLastSellAlert   = 0;
   gLastCsvCount    = -1;
   gLastLiveTickMs  = 0;
   gLastAtrPts      = 0.0;
   gLastSpreadPts   = 0;
   ResetStats(gStats);

   if(_Period != PERIOD_M5)
      Print("FCG v2 WARNING: Attach this indicator to M5 timeframe.");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| DEINITIALIZATION                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(FastHandle != INVALID_HANDLE)
      IndicatorRelease(FastHandle);
   if(SlowHandle != INVALID_HANDLE)
      IndicatorRelease(SlowHandle);
   if(AtrHandle != INVALID_HANDLE)
      IndicatorRelease(AtrHandle);

   ObjectsDeleteAll(0, Prefix);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| CHECK SESSION START                                              |
//+------------------------------------------------------------------+
bool IsTimeMatch(datetime t, int targetHour, int targetMinute)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return (dt.hour == targetHour && dt.min == targetMinute);
}

//+------------------------------------------------------------------+
//| DRAW RECTANGLE ZONE                                              |
//+------------------------------------------------------------------+
void DrawZone(
   string name,
   datetime startTime,
   datetime endTime,
   double top,
   double bottom,
   color zoneColor
)
{
   if(!ShowZones || top <= bottom)
      return;

   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, startTime, top, endTime, bottom);
   }
   else
   {
      ObjectMove(0, name, 0, startTime, top);
      ObjectMove(0, name, 1, endTime, bottom);
   }

   ObjectSetInteger(0, name, OBJPROP_COLOR, zoneColor);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

//+------------------------------------------------------------------+
//| DRAW HORIZONTAL LEVEL                                            |
//+------------------------------------------------------------------+
void DrawLevel(
   string name,
   datetime startTime,
   datetime endTime,
   double price,
   color lineColor,
   ENUM_LINE_STYLE style
)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_TREND, 0, startTime, price, endTime, price);
   }
   else
   {
      ObjectMove(0, name, 0, startTime, price);
      ObjectMove(0, name, 1, endTime, price);
   }

   ObjectSetInteger(0, name, OBJPROP_COLOR, lineColor);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

//+------------------------------------------------------------------+
//| DRAW SINGLE-LINE TEXT LABEL                                      |
//+------------------------------------------------------------------+
void DrawSingleText(
   string name,
   datetime t,
   double price,
   string text,
   color textColor
)
{
   if(!ShowTradeLabels)
      return;

   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);

   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

//+------------------------------------------------------------------+
//| DRAW TRADE LEVELS & 3 CLEAN SINGLE-LINE LABELS                   |
//+------------------------------------------------------------------+
void DrawTrade(
   datetime signalTime,
   string sessTag,
   bool isBuy,
   double entry,
   double sl,
   double tp
)
{
   if(!ShowTradeLevels && !ShowTradeLabels)
      return;

   int barSec = PeriodSeconds(PERIOD_M5);
   if(barSec <= 0)
      barSec = 300;

   datetime endTime = signalTime + (datetime)(TradeLevelBars * barSec);
   string side = isBuy ? "BUY_" : "SELL_";
   string id   = TradePrefix + side + IntegerToString((long)signalTime);

   if(ShowTradeLevels)
   {
      DrawLevel(id + "_ENTRY", signalTime, endTime, entry, clrDodgerBlue, STYLE_SOLID);
      DrawLevel(id + "_SL",    signalTime, endTime, sl,    clrRed,        STYLE_DASH);
      DrawLevel(id + "_TP",    signalTime, endTime, tp,    clrLimeGreen,  STYLE_DASH);
   }

   if(ShowTradeLabels)
   {
      int d = _Digits;
      string entryTxt = (isBuy ? "BUY " : "SELL ") + DoubleToString(entry, d) + " (" + sessTag + ")";
      string slTxt    = "SL " + DoubleToString(sl, d);
      string tpTxt    = "TP " + DoubleToString(tp, d) + " [1:" + DoubleToString(RiskReward, 1) + "]";

      DrawSingleText(id + "_LBL_E", endTime, entry, entryTxt, isBuy ? clrLimeGreen : clrTomato);
      DrawSingleText(id + "_LBL_S", endTime, sl,    slTxt,    clrRed);
      DrawSingleText(id + "_LBL_T", endTime, tp,    tpTxt,    clrLimeGreen);
   }
}

//+------------------------------------------------------------------+
//| ALERT                                                            |
//+------------------------------------------------------------------+
void SendSignalAlert(
   datetime signalTime,
   string sessTag,
   bool isBuy,
   double entry,
   double sl,
   double tp
)
{
   if(!EnableAlert && !EnablePushNotification)
      return;

   if(isBuy)
   {
      if(gLastBuyAlert == signalTime)
         return;
      gLastBuyAlert = signalTime;
   }
   else
   {
      if(gLastSellAlert == signalTime)
         return;
      gLastSellAlert = signalTime;
   }

   string message =
      _Symbol + " M5 [" + sessTag + "] " +
      (isBuy ? "BUY" : "SELL") +
      " | Entry: " + DoubleToString(entry, _Digits) +
      " | SL: " + DoubleToString(sl, _Digits) +
      " | TP: " + DoubleToString(tp, _Digits);

   if(EnableAlert)
      Alert(message);

   if(EnablePushNotification)
      SendNotification(message);
}

//+------------------------------------------------------------------+
//| DASHBOARD HELPERS                                                |
//+------------------------------------------------------------------+
void CreateDashRect(string name, int x, int y, int w, int h, color bg, color border)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);

   ObjectSetInteger(0, name, OBJPROP_CORNER, DashboardCorner);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void CreateDashLabel(string name, int x, int y, string text, color clr, int fontSize = 8)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);

   ObjectSetInteger(0, name, OBJPROP_CORNER, DashboardCorner);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

string FormatWinRate(int wins, int total)
{
   if(total <= 0)
      return "0.0%";
   return DoubleToString((double)wins * 100.0 / (double)total, 1) + "%";
}

//+------------------------------------------------------------------+
//| UPDATE DASHBOARD                                                 |
//+------------------------------------------------------------------+
void UpdateDashboard(const StatsSummary &st, int spreadPts, double atrPts)
{
   if(!ShowDashboard)
   {
      ObjectsDeleteAll(0, DashPrefix);
      return;
   }

   int x = 12;
   int y = 22;
   int w = 290;
   int h = 198;

   CreateDashRect(DashPrefix + "BG", x, y, w, h, C'18,22,28', C'55,70,88');
   CreateDashRect(DashPrefix + "HDR", x, y, w, 24, C'28,44,64', C'55,70,88');

   CreateDashLabel(DashPrefix + "TITLE", x + 10, y + 6,
                   "FIRST CANDLE GOLD v2.10 (" + _Symbol + ")", clrWhite, 8);

   string pfStr = (st.grossLossR > 0.0)
                  ? DoubleToString(st.grossWinR / st.grossLossR, 2)
                  : (st.grossWinR > 0.0 ? "INF" : "0.00");

   color netClr = (st.netR >= 0.0) ? clrLimeGreen : clrTomato;

   int rowY = y + 32;
   int step = 15;

   CreateDashLabel(DashPrefix + "R0", x + 10, rowY,
                   StringFormat("Closed: %d  Open: %d  W/L: %d/%d",
                                st.totalClosed, st.totalOpen, st.wins, st.losses),
                   clrGainsboro);
   rowY += step;

   CreateDashLabel(DashPrefix + "R1", x + 10, rowY,
                   StringFormat("WinRate: %s   PF: %s",
                                FormatWinRate(st.wins, st.totalClosed), pfStr),
                   (st.totalClosed > 0 && (double)st.wins * 100.0 / st.totalClosed >= 40.0)
                   ? clrLimeGreen : clrGold);
   rowY += step;

   CreateDashLabel(DashPrefix + "R2", x + 10, rowY,
                   StringFormat("Net R: %+.2fR  MaxDD: %.2f%% (%.1f%%R)",
                                st.netR, st.maxDrawdownPct, DashboardRiskPct),
                   netClr);
   rowY += step + 4;

   CreateDashLabel(DashPrefix + "SEP1", x + 10, rowY,
                   "-----------------------------------", C'65,80,95');
   rowY += 12;

   CreateDashLabel(DashPrefix + "R3", x + 10, rowY,
                   StringFormat("BUY : %3d trd | WR %5s | %+.2fR",
                                st.buyClosed, FormatWinRate(st.buyWins, st.buyClosed), st.buyNetR),
                   clrLightGreen);
   rowY += step;

   CreateDashLabel(DashPrefix + "R4", x + 10, rowY,
                   StringFormat("SELL: %3d trd | WR %5s | %+.2fR",
                                st.sellClosed, FormatWinRate(st.sellWins, st.sellClosed), st.sellNetR),
                   clrLightSalmon);
   rowY += step;

   CreateDashLabel(DashPrefix + "R5", x + 10, rowY,
                   StringFormat("LDN : %3d trd | WR %5s | %+.2fR",
                                st.ldnClosed, FormatWinRate(st.ldnWins, st.ldnClosed), st.ldnNetR),
                   clrAqua);
   rowY += step;

   CreateDashLabel(DashPrefix + "R6", x + 10, rowY,
                   StringFormat("NY  : %3d trd | WR %5s | %+.2fR",
                                st.nyClosed, FormatWinRate(st.nyWins, st.nyClosed), st.nyNetR),
                   clrPlum);
   rowY += step + 4;

   CreateDashLabel(DashPrefix + "SEP2", x + 10, rowY,
                   "-----------------------------------", C'65,80,95');
   rowY += 12;

   bool spreadOK = (!UseSpreadFilter || spreadPts <= MaxSpreadPoints);
   bool atrOK    = (!UseATRFilter || (atrPts >= MinATRPoints && atrPts <= MaxATRPoints));

   string sprTxt = StringFormat("Spread: %d pts [%s]", spreadPts,
                                !UseSpreadFilter ? "OFF" : (spreadOK ? "OK" : "HIGH"));
   string atrTxt = StringFormat("ATR(%d): %.1f pts [%s]", ATRPeriod, atrPts,
                                !UseATRFilter ? "OFF" : (atrOK ? "OK" : "BLOCK"));

   CreateDashLabel(DashPrefix + "R7", x + 10, rowY, sprTxt,
                   spreadOK ? clrLimeGreen : clrTomato);
   rowY += step;

   CreateDashLabel(DashPrefix + "R8", x + 10, rowY, atrTxt,
                   atrOK ? clrLimeGreen : clrTomato);
}

//+------------------------------------------------------------------+
//| EXPORT SIGNALS TO CSV                                            |
//+------------------------------------------------------------------+
void ExportSignalsCSV(const SignalRecord &records[], int count)
{
   if(!ExportCSV || StringLen(CSVFileName) == 0)
      return;

   int handle = FileOpen(CSVFileName, FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(handle == INVALID_HANDLE)
   {
      Print("FCG v2: Failed to open CSV file: ", CSVFileName, " Error=", GetLastError());
      return;
   }

   FileWrite(handle,
             "No", "SignalTime", "EntryTime", "Session", "Direction",
             "Entry", "SL", "TP", "RiskPoints", "SpreadPts", "ATRPoints",
             "Outcome", "ExitTime", "ResultR", "Reason");

   int d = _Digits;
   for(int idx = 0; idx < count; idx++)
   {
      string exitTimeStr = (records[idx].exitTime > 0)
                           ? TimeToString(records[idx].exitTime, TIME_DATE | TIME_MINUTES)
                           : "";

      FileWrite(handle,
                idx + 1,
                TimeToString(records[idx].signalTime, TIME_DATE | TIME_MINUTES),
                TimeToString(records[idx].entryTime, TIME_DATE | TIME_MINUTES),
                records[idx].session,
                records[idx].direction,
                DoubleToString(records[idx].entry, d),
                DoubleToString(records[idx].sl, d),
                DoubleToString(records[idx].tp, d),
                DoubleToString(records[idx].riskPoints, 1),
                records[idx].spreadPts,
                DoubleToString(records[idx].atrPts, 1),
                records[idx].outcome,
                exitTimeStr,
                DoubleToString(records[idx].resultR, 2),
                records[idx].reason);
   }

   FileClose(handle);
   Print("FCG v2: Exported ", count, " signals to MQL5\\Files\\", CSVFileName);
}

//+------------------------------------------------------------------+
//| ACTIVATE / RESET A SESSION FROM FIRST CANDLE                     |
//+------------------------------------------------------------------+
void ActivateSession(
   SessionState &s,
   string tag,
   datetime barTime,
   double barOpen,
   double barHigh,
   double barLow,
   double barClose,
   int durationHours,
   color upperColor,
   color floorColor
)
{
   s.active       = true;
   s.buyZoneUsed  = false;
   s.sellZoneUsed = false;
   s.zoneStart    = barTime;
   s.zoneEnd      = barTime + (datetime)(durationHours * 3600);

   double bodyTop    = MathMax(barOpen, barClose);
   double bodyBottom = MathMin(barOpen, barClose);

   s.upperTop    = barHigh;
   s.upperBottom = bodyTop;
   s.floorTop    = bodyBottom;
   s.floorBottom = barLow;

   s.upperValid  = (s.upperTop > s.upperBottom);
   s.floorValid  = (s.floorTop > s.floorBottom);

   string zoneID = ZonePrefix + tag + "_" + IntegerToString((long)barTime);
   DrawZone(zoneID + "_UPPER", s.zoneStart, s.zoneEnd, s.upperTop, s.upperBottom, upperColor);
   DrawZone(zoneID + "_FLOOR", s.zoneStart, s.zoneEnd, s.floorTop, s.floorBottom, floorColor);
}

//+------------------------------------------------------------------+
//| APPEND SIGNAL RECORD                                             |
//+------------------------------------------------------------------+
void AddSignalRecord(
   SignalRecord &records[],
   int &count,
   datetime signalTime,
   datetime entryTime,
   string sessTag,
   bool isBuy,
   double entry,
   double sl,
   double tp,
   double riskPoints,
   int spreadPts,
   double atrPts,
   int startScanIndex,
   const datetime &time[],
   const double &high[],
   const double &low[]
)
{
   string outcome    = "OPEN";
   datetime exitTime = 0;
   double resultR    = 0.0;

   // Forward scan from entry bar (i-1) down to last closed bar (1)
   for(int k = startScanIndex; k >= 1; k--)
   {
      if(isBuy)
      {
         if(low[k] <= sl)
         {
            outcome  = "LOSS";
            exitTime = time[k];
            resultR  = -1.0;
            break;
         }
         if(high[k] >= tp)
         {
            outcome  = "WIN";
            exitTime = time[k];
            resultR  = RiskReward;
            break;
         }
      }
      else
      {
         if(high[k] >= sl)
         {
            outcome  = "LOSS";
            exitTime = time[k];
            resultR  = -1.0;
            break;
         }
         if(low[k] <= tp)
         {
            outcome  = "WIN";
            exitTime = time[k];
            resultR  = RiskReward;
            break;
         }
      }
   }

   int newSize = count + 1;
   ArrayResize(records, newSize, 128);

   records[count].signalTime = signalTime;
   records[count].entryTime  = entryTime;
   records[count].session    = sessTag;
   records[count].direction  = isBuy ? "BUY" : "SELL";
   records[count].entry      = entry;
   records[count].sl         = sl;
   records[count].tp         = tp;
   records[count].riskPoints = riskPoints;
   records[count].spreadPts  = spreadPts;
   records[count].atrPts     = atrPts;
   records[count].outcome    = outcome;
   records[count].exitTime   = exitTime;
   records[count].resultR    = resultR;
   records[count].reason     = sessTag + "_" + (isBuy ? "FLOOR_REJ" : "UPPER_REJ") + "_EMA";
   count = newSize;
}

//+------------------------------------------------------------------+
//| EVALUATE SINGLE SESSION FOR BAR i                                |
//+------------------------------------------------------------------+
void CheckSessionSignal(
   SessionState &s,
   string sessTag,
   int i,
   bool &buyEmitted,
   bool &sellEmitted,
   const datetime &time[],
   const double &open[],
   const double &high[],
   const double &low[],
   const double &close[],
   int entrySpread,
   double atrPts,
   bool bullishTrend,
   bool bearishTrend,
   bool filtersOK,
   SignalRecord &records[],
   int &recCount
)
{
   if(!s.active ||
      time[i] < s.zoneStart + (datetime)(ZoneStartDelayMinutes * 60) ||
      time[i] >= s.zoneEnd)
      return;

   if(!filtersOK)
      return;

   double barRange  = high[i] - low[i];
   double lowerWick = MathMin(open[i], close[i]) - low[i];
   double upperWick = high[i] - MathMax(open[i], close[i]);

   bool buyWickOK  = (MinRejectionWickRatio <= 0.0) ||
                     (barRange > 0.0 && (lowerWick / barRange) >= MinRejectionWickRatio);
   bool sellWickOK = (MinRejectionWickRatio <= 0.0) ||
                     (barRange > 0.0 && (upperWick / barRange) >= MinRejectionWickRatio);

   // BUY REJECTION
   if(!buyEmitted && EnableBuy && bullishTrend && s.floorValid &&
      low[i] <= s.floorTop && high[i] >= s.floorBottom &&
      close[i] > open[i] && close[i] > s.floorTop && buyWickOK &&
      (!OneSignalPerZone || !s.buyZoneUsed))
   {
      double entry      = open[i - 1];
      double sl         = low[i] - SLBufferPoints * _Point;
      double risk       = entry - sl;
      double riskPoints = risk / _Point;

      if(risk > 0.0 && riskPoints >= MinSLPoints && riskPoints <= MaxSLPoints)
      {
         double tp = entry + risk * RiskReward;
         BuyBuffer[i] = low[i] - 30.0 * _Point;
         DrawTrade(time[i], sessTag, true, entry, sl, tp);
         AddSignalRecord(records, recCount, time[i], time[i - 1], sessTag, true,
                         entry, sl, tp, riskPoints, entrySpread, atrPts, i - 1,
                         time, high, low);

         if(i == 1)
            SendSignalAlert(time[i], sessTag, true, entry, sl, tp);

         s.buyZoneUsed = true;
         buyEmitted    = true;
      }
   }

   // SELL REJECTION
   if(!sellEmitted && EnableSell && bearishTrend && s.upperValid &&
      high[i] >= s.upperBottom && low[i] <= s.upperTop &&
      close[i] < open[i] && close[i] < s.upperBottom && sellWickOK &&
      (!OneSignalPerZone || !s.sellZoneUsed))
   {
      double entry      = open[i - 1];
      double sl         = high[i] + SLBufferPoints * _Point;
      double risk       = sl - entry;
      double riskPoints = risk / _Point;

      if(risk > 0.0 && riskPoints >= MinSLPoints && riskPoints <= MaxSLPoints)
      {
         double tp = entry - risk * RiskReward;
         SellBuffer[i] = high[i] + 30.0 * _Point;
         DrawTrade(time[i], sessTag, false, entry, sl, tp);
         AddSignalRecord(records, recCount, time[i], time[i - 1], sessTag, false,
                         entry, sl, tp, riskPoints, entrySpread, atrPts, i - 1,
                         time, high, low);

         if(i == 1)
            SendSignalAlert(time[i], sessTag, false, entry, sl, tp);

         s.sellZoneUsed = true;
         sellEmitted    = true;
      }
   }
}

//+------------------------------------------------------------------+
//| COMPUTE STATS SUMMARY                                            |
//+------------------------------------------------------------------+
void ComputeStats(const SignalRecord &records[], int count, StatsSummary &st)
{
   ResetStats(st);

   double equity    = 100.0;
   double peakEq    = 100.0;
   double maxDDPct  = 0.0;

   for(int idx = 0; idx < count; idx++)
   {
      if(records[idx].outcome == "OPEN")
      {
         st.totalOpen++;
         continue;
      }

      bool isWin  = (records[idx].outcome == "WIN");
      double rVal = records[idx].resultR;

      st.totalClosed++;
      st.netR += rVal;

      if(isWin)
      {
         st.wins++;
         st.grossWinR += rVal;
      }
      else
      {
         st.losses++;
         st.grossLossR += MathAbs(rVal);
      }

      // Compounded equity curve for Drawdown %
      equity *= (1.0 + (rVal * DashboardRiskPct) / 100.0);
      if(equity > peakEq)
         peakEq = equity;
      if(peakEq > 0.0)
      {
         double dd = (peakEq - equity) * 100.0 / peakEq;
         if(dd > maxDDPct)
            maxDDPct = dd;
      }

      if(records[idx].direction == "BUY")
      {
         st.buyClosed++;
         if(isWin) st.buyWins++;
         st.buyNetR += rVal;
      }
      else
      {
         st.sellClosed++;
         if(isWin) st.sellWins++;
         st.sellNetR += rVal;
      }

      if(records[idx].session == "LDN")
      {
         st.ldnClosed++;
         if(isWin) st.ldnWins++;
         st.ldnNetR += rVal;
      }
      else if(records[idx].session == "NY")
      {
         st.nyClosed++;
         if(isWin) st.nyWins++;
         st.nyNetR += rVal;
      }
   }

   st.maxDrawdownPct = maxDDPct;
}

//+------------------------------------------------------------------+
//| MAIN CALCULATION                                                 |
//+------------------------------------------------------------------+
int OnCalculate(
   const int rates_total,
   const int prev_calculated,
   const datetime &time[],
   const double &open[],
   const double &high[],
   const double &low[],
   const double &close[],
   const long &tick_volume[],
   const long &volume[],
   const int &spread[]
)
{
   if(_Period != PERIOD_M5)
      return 0;

   int minBars = MathMax(SlowEMA, ATRPeriod) + 10;
   if(rates_total < minBars)
      return 0;

   ArraySetAsSeries(time, true);
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(spread, true);

   if(BarsCalculated(FastHandle) < rates_total ||
      BarsCalculated(SlowHandle) < rates_total ||
      BarsCalculated(AtrHandle)  < rates_total)
      return prev_calculated;

   bool needFullRebuild = (prev_calculated == 0 || time[0] != gLastCalcBarTime);

   if(!needFullRebuild)
   {
      // Fast per-tick update: only bar 0 EMA values + throttled live dashboard status
      double emaF[1], emaS[1];
      if(CopyBuffer(FastHandle, 0, 0, 1, emaF) == 1)
         EMA50Buffer[0] = emaF[0];
      if(CopyBuffer(SlowHandle, 0, 0, 1, emaS) == 1)
         EMA200Buffer[0] = emaS[0];

      ulong nowMs = GetTickCount64();
      if(ShowDashboard && (nowMs - gLastLiveTickMs >= 1000))
      {
         gLastLiveTickMs = nowMs;
         gLastSpreadPts  = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

         double atr1[1];
         if(CopyBuffer(AtrHandle, 0, 1, 1, atr1) == 1)
            gLastAtrPts = atr1[0] / _Point;

         UpdateDashboard(gStats, gLastSpreadPts, gLastAtrPts);
         ChartRedraw(0);
      }

      return rates_total;
   }

   // Full deterministic rebuild once per new M5 bar
   if(CopyBuffer(FastHandle, 0, 0, rates_total, EMA50Buffer) != rates_total)
      return prev_calculated;
   if(CopyBuffer(SlowHandle, 0, 0, rates_total, EMA200Buffer) != rates_total)
      return prev_calculated;

   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(AtrHandle, 0, 0, rates_total, atrBuf) != rates_total)
      return prev_calculated;

   ArrayInitialize(BuyBuffer, EMPTY_VALUE);
   ArrayInitialize(SellBuffer, EMPTY_VALUE);

   ObjectsDeleteAll(0, TradePrefix);
   ObjectsDeleteAll(0, ZonePrefix);

   SessionState londonState;
   SessionState nyState;
   ResetSessionState(londonState);
   ResetSessionState(nyState);

   SignalRecord records[];
   int recCount = 0;

   // Chronological scan: oldest bar -> last closed bar (index 1)
   for(int i = rates_total - 1; i >= 1; i--)
   {
      bool ldnStart = EnableLondonSession &&
                      IsTimeMatch(time[i], LondonHour, LondonMinute) &&
                      time[i] != londonState.zoneStart;

      bool nyStart  = EnableNYSession &&
                      IsTimeMatch(time[i], NYHour, NYMinute) &&
                      time[i] != nyState.zoneStart;

      if(ldnStart)
      {
         ActivateSession(londonState, "LDN", time[i], open[i], high[i], low[i], close[i],
                         LondonDurationHours, clrMistyRose, clrHoneydew);
      }

      if(nyStart)
      {
         ActivateSession(nyState, "NY", time[i], open[i], high[i], low[i], close[i],
                         NYDurationHours, clrLavenderBlush, clrAliceBlue);
      }

      double emaFast = EMA50Buffer[i];
      double emaSlow = EMA200Buffer[i];
      double atrPts  = atrBuf[i] / _Point;

      int entrySpread = (i == 1)
                        ? (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)
                        : spread[i - 1];

      bool spreadOK  = (!UseSpreadFilter || entrySpread <= MaxSpreadPoints);
      bool atrOK     = (!UseATRFilter || (atrPts >= MinATRPoints && atrPts <= MaxATRPoints));
      bool filtersOK = (spreadOK && atrOK);

      bool bullishTrend = (emaFast > emaSlow && close[i] > emaFast);
      bool bearishTrend = (emaFast < emaSlow && close[i] < emaFast);

      bool buyEmitted  = false;
      bool sellEmitted = false;

      // Do not emit on the exact candle that opened a session itself
      if(!ldnStart)
      {
         CheckSessionSignal(londonState, "LDN", i, buyEmitted, sellEmitted,
                            time, open, high, low, close,
                            entrySpread, atrPts, bullishTrend, bearishTrend, filtersOK,
                            records, recCount);
      }

      if(!nyStart)
      {
         CheckSessionSignal(nyState, "NY", i, buyEmitted, sellEmitted,
                            time, open, high, low, close,
                            entrySpread, atrPts, bullishTrend, bearishTrend, filtersOK,
                            records, recCount);
      }
   }

   ComputeStats(records, recCount, gStats);
   gLastSpreadPts = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   gLastAtrPts    = atrBuf[1] / _Point;
   UpdateDashboard(gStats, gLastSpreadPts, gLastAtrPts);

   if(ExportCSV && recCount != gLastCsvCount)
   {
      ExportSignalsCSV(records, recCount);
      gLastCsvCount = recCount;
   }

   gLastCalcBarTime = time[0];
   gLastLiveTickMs  = GetTickCount64();
   ChartRedraw(0);

   return rates_total;
}
//+------------------------------------------------------------------+
