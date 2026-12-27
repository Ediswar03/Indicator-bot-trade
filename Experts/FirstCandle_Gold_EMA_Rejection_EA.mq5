//+------------------------------------------------------------------+
//| FirstCandle_Gold_EMA_Rejection_EA.mq5                            |
//| Companion Backtesting & Auto-Trade EA (v2.10)                    |
//| Matches FirstCandle_Gold_EMA_Rejection v2.10 rules identically   |
//+------------------------------------------------------------------+
#property copyright "Custom Trading EA"
#property version   "2.10"
#property strict

#include <Trade\Trade.mqh>

//+------------------------------------------------------------------+
//| ENUMS                                                            |
//+------------------------------------------------------------------+
enum ENUM_LOT_MODE
{
   LOT_FIXED        = 0,  // Fixed Lot
   LOT_RISK_PERCENT = 1   // Risk % of Balance
};

//+------------------------------------------------------------------+
//| INPUT SETTINGS                                                   |
//+------------------------------------------------------------------+
input group "=== SESSION SETTINGS (v2) ==="
input bool EnableLondonSession   = true;
input int  LondonHour            = 8;
input int  LondonMinute          = 0;
input int  LondonDurationHours   = 3;
input bool EnableNYSession       = true;
input int  NYHour                = 15;
input int  NYMinute              = 0;
input int  NYDurationHours       = 3;
input int  ZoneStartDelayMinutes = 15;

input group "=== EMA SETTINGS ==="
input int FastEMA = 50;
input int SlowEMA = 200;

input group "=== SPREAD FILTER (v2) ==="
input bool UseSpreadFilter = true;
input int  MaxSpreadPoints = 60;

input group "=== ATR VOLATILITY FILTER (v2) ==="
input bool   UseATRFilter = true;
input int    ATRPeriod    = 14;
input double MinATRPoints = 150.0;
input double MaxATRPoints = 550.0;

input group "=== RISK & SIGNAL RULES ==="
input double RiskReward            = 2.0;
input double SLBufferPoints        = 100.0;
input double MinSLPoints           = 300.0;
input double MaxSLPoints           = 3000.0;
input bool   EnableBuy             = true;
input bool   EnableSell            = true;
input bool   OneSignalPerZone      = true;
input double MinRejectionWickRatio = 0.25;

input group "=== MONEY MANAGEMENT ==="
input ENUM_LOT_MODE LotMode          = LOT_RISK_PERCENT;
input double        RiskPercent      = 1.0;
input double        FixedLot         = 0.01;
input double        MaxLot           = 5.0;
input int           MaxOpenPositions = 1;
input bool          UseBreakEven     = false;
input double        BETriggerR       = 1.2;
input double        BEOffsetPoints   = 10.0;
input ulong         MagicNumber      = 20260501;
input int           SlippagePoints   = 30;

input group "=== DISPLAY & CSV JOURNAL ==="
input bool             ShowZones       = true;
input bool             ShowDashboard   = true;
input ENUM_BASE_CORNER DashboardCorner = CORNER_LEFT_UPPER;
input bool             ExportCSV       = true;
input string           CSVFileName     = "FirstCandle_Gold_EA_Journal.csv";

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

struct TradeMeta
{
   long     posId;
   datetime openTime;
   string   session;
   string   direction;
   double   lots;
   double   intendedEntry;
   double   actualEntry;
   double   sl;
   double   tp;
   int      spreadPts;
   double   slippagePts;
   string   reason;
};

struct JournalRecord
{
   datetime openTime;
   datetime closeTime;
   string   session;
   string   direction;
   double   lots;
   double   entryPrice;
   double   sl;
   double   tp;
   double   closePrice;
   int      spreadPts;
   double   slippagePts;
   double   profit;
   string   outcome;
   string   reason;
};

struct EAStats
{
   int    totalClosed;
   int    wins;
   int    losses;
   double grossWin;
   double grossLoss;
   double netProfit;
   double peakBalance;
   double maxBalDDPct;
   double peakEquity;
   double maxEqDDPct;

   int    buyClosed;
   int    buyWins;
   double buyProfit;

   int    sellClosed;
   int    sellWins;
   double sellProfit;

   int    ldnClosed;
   int    ldnWins;
   double ldnProfit;

   int    nyClosed;
   int    nyWins;
   double nyProfit;
};

//+------------------------------------------------------------------+
//| GLOBALS                                                          |
//+------------------------------------------------------------------+
CTrade trade;

const string Prefix     = "FCGEA_";
const string ZonePrefix = "FCGEA_Z_";
const string DashPrefix = "FCGEA_D_";

int FastHandle = INVALID_HANDLE;
int SlowHandle = INVALID_HANDLE;
int AtrHandle  = INVALID_HANDLE;

SessionState gLondonState;
SessionState gNYState;

datetime gLastBarTime = 0;
bool     gVisual      = false;
bool     gIsOptim     = false;

TradeMeta     gOpenMeta[];
int           gOpenMetaCount = 0;

JournalRecord gJournal[];
int           gJournalCount  = 0;

EAStats       gStats;

//+------------------------------------------------------------------+
//| RESET HELPERS                                                    |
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

void ResetStats(EAStats &st)
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);

   st.totalClosed = 0;
   st.wins        = 0;
   st.losses      = 0;
   st.grossWin    = 0.0;
   st.grossLoss   = 0.0;
   st.netProfit   = 0.0;
   st.peakBalance = bal;
   st.maxBalDDPct = 0.0;
   st.peakEquity  = eq;
   st.maxEqDDPct  = 0.0;

   st.buyClosed   = 0;
   st.buyWins     = 0;
   st.buyProfit   = 0.0;

   st.sellClosed  = 0;
   st.sellWins    = 0;
   st.sellProfit  = 0.0;

   st.ldnClosed   = 0;
   st.ldnWins     = 0;
   st.ldnProfit   = 0.0;

   st.nyClosed    = 0;
   st.nyWins      = 0;
   st.nyProfit    = 0.0;
}

//+------------------------------------------------------------------+
//| TIME MATCH HELPER                                                |
//+------------------------------------------------------------------+
bool IsTimeMatch(datetime t, int targetHour, int targetMinute)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return (dt.hour == targetHour && dt.min == targetMinute);
}

//+------------------------------------------------------------------+
//| DETECT BROKER FILLING MODE                                       |
//+------------------------------------------------------------------+
void ConfigureFillingMode()
{
   uint filling = (uint)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      trade.SetTypeFilling(ORDER_FILLING_FOK);
   else if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      trade.SetTypeFilling(ORDER_FILLING_IOC);
   else
      trade.SetTypeFilling(ORDER_FILLING_RETURN);
}

//+------------------------------------------------------------------+
//| DRAW ZONE RECTANGLE                                              |
//+------------------------------------------------------------------+
void DrawZone(string name, datetime startTime, datetime endTime,
              double top, double bottom, color zoneColor)
{
   if(!gVisual || !ShowZones || top <= bottom)
      return;

   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, startTime, top, endTime, bottom);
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
//| ACTIVATE SESSION FROM FIRST CANDLE                               |
//+------------------------------------------------------------------+
void ActivateSession(SessionState &s, string tag, const MqlRates &bar,
                     int durationHours, color upperColor, color floorColor)
{
   s.active       = true;
   s.buyZoneUsed  = false;
   s.sellZoneUsed = false;
   s.zoneStart    = bar.time;
   s.zoneEnd      = bar.time + (datetime)(durationHours * 3600);

   double bodyTop    = MathMax(bar.open, bar.close);
   double bodyBottom = MathMin(bar.open, bar.close);

   s.upperTop    = bar.high;
   s.upperBottom = bodyTop;
   s.floorTop    = bodyBottom;
   s.floorBottom = bar.low;

   s.upperValid  = (s.upperTop > s.upperBottom);
   s.floorValid  = (s.floorTop > s.floorBottom);

   string zoneID = ZonePrefix + tag + "_" + IntegerToString((long)bar.time);
   DrawZone(zoneID + "_UPPER", s.zoneStart, s.zoneEnd, s.upperTop, s.upperBottom, upperColor);
   DrawZone(zoneID + "_FLOOR", s.zoneStart, s.zoneEnd, s.floorTop, s.floorBottom, floorColor);
}

//+------------------------------------------------------------------+
//| REBUILD ACTIVE ZONES ON STARTUP                                  |
//+------------------------------------------------------------------+
void RebuildActiveZones()
{
   ResetSessionState(gLondonState);
   ResetSessionState(gNYState);

   int maxDur = MathMax(LondonDurationHours, NYDurationHours);
   int lookback = maxDur * 12 + 30;

   MqlRates rates[];
   ArraySetAsSeries(rates, false); // chronological: oldest -> newest
   int copied = CopyRates(_Symbol, PERIOD_M5, 1, lookback, rates);
   if(copied <= 0)
      return;

   for(int i = 0; i < copied; i++)
   {
      if(EnableLondonSession &&
         IsTimeMatch(rates[i].time, LondonHour, LondonMinute) &&
         rates[i].time != gLondonState.zoneStart)
      {
         ActivateSession(gLondonState, "LDN", rates[i],
                         LondonDurationHours, clrMistyRose, clrHoneydew);
      }

      if(EnableNYSession &&
         IsTimeMatch(rates[i].time, NYHour, NYMinute) &&
         rates[i].time != gNYState.zoneStart)
      {
         ActivateSession(gNYState, "NY", rates[i],
                         NYDurationHours, clrLavenderBlush, clrAliceBlue);
      }
   }
}

//+------------------------------------------------------------------+
//| COUNT OPEN POSITIONS FOR THIS EA                                 |
//+------------------------------------------------------------------+
int CountMyPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
//| NORMALIZE LOT DOWN TO BROKER STEP                                |
//+------------------------------------------------------------------+
double NormalizeLotDown(double lot)
{
   double volMin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double volMax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double volStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double capMax  = MathMin(volMax, MaxLot);

   if(volStep <= 0.0)
      volStep = 0.01;

   double steps = MathFloor((lot + 1e-12) / volStep);
   double res   = steps * volStep;

   if(res > capMax)
      res = MathFloor((capMax + 1e-12) / volStep) * volStep;
   if(res < volMin)
      return 0.0;

   int lotDigits = 2;
   double tmp = volStep;
   lotDigits = 0;
   while(tmp < 1.0 && lotDigits < 8)
   {
      tmp *= 10.0;
      lotDigits++;
   }

   return NormalizeDouble(res, lotDigits);
}

//+------------------------------------------------------------------+
//| CALCULATE LOT SIZE + ORDERCALCMARGIN GUARD                       |
//+------------------------------------------------------------------+
double CalculateLot(ENUM_ORDER_TYPE orderType, double entryPrice, double slDistance)
{
   double rawLot = FixedLot;

   if(LotMode == LOT_RISK_PERCENT)
   {
      double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskMoney = balance * (RiskPercent / 100.0);
      double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickVal   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tickVal <= 0.0)
         tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

      if(tickSize <= 0.0 || tickVal <= 0.0 || slDistance <= 0.0)
      {
         Print("FCG EA: Invalid tick/SL specification for lot calculation.");
         return 0.0;
      }

      double lossPerLot = (slDistance / tickSize) * tickVal;
      if(lossPerLot <= 0.0)
         return 0.0;

      rawLot = riskMoney / lossPerLot;
   }

   double lot = NormalizeLotDown(rawLot);
   double volMin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double volStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(volStep <= 0.0)
      volStep = 0.01;

   if(lot < volMin)
   {
      // Fallback to min lot only if FixedLot mode requested >= volMin;
      // for risk mode clamp up only if margin & risk allow, otherwise skip cleanly
      Print("FCG EA: Calculated lot below minimum (", DoubleToString(rawLot, 4),
            " < ", DoubleToString(volMin, 2), "). Skipping trade.");
      return 0.0;
   }

   // Pre-entry margin check
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double usableMargin = freeMargin * 0.95;
   double reqMargin = 0.0;

   if(!OrderCalcMargin(orderType, _Symbol, lot, entryPrice, reqMargin))
   {
      Print("FCG EA: OrderCalcMargin failed. Error=", GetLastError());
      return 0.0;
   }

   if(reqMargin > usableMargin)
   {
      double scaled = (usableMargin > 0.0 && reqMargin > 0.0)
                      ? lot * (usableMargin / reqMargin)
                      : 0.0;
      double adjLot = NormalizeLotDown(scaled);

      while(adjLot >= volMin)
      {
         if(OrderCalcMargin(orderType, _Symbol, adjLot, entryPrice, reqMargin) &&
            reqMargin <= usableMargin)
         {
            Print("FCG EA: Margin guard lowered lot from ",
                  DoubleToString(lot, 2), " to ", DoubleToString(adjLot, 2));
            return adjLot;
         }
         adjLot = NormalizeLotDown(adjLot - volStep);
      }

      Print("FCG EA: Insufficient free margin (", DoubleToString(freeMargin, 2),
            ") even for minimum lot ", DoubleToString(volMin, 2));
      return 0.0;
   }

   return lot;
}

//+------------------------------------------------------------------+
//| STORE OPEN TRADE METADATA                                        |
//+------------------------------------------------------------------+
void SaveOpenMeta(long posId, datetime openTime, string sessTag, string dirStr,
                  double lots, double intendedEntry, double actualEntry,
                  double sl, double tp, int spreadPts, double slippagePts, string reason)
{
   int idx = gOpenMetaCount;
   ArrayResize(gOpenMeta, idx + 1, 64);
   gOpenMeta[idx].posId         = posId;
   gOpenMeta[idx].openTime      = openTime;
   gOpenMeta[idx].session       = sessTag;
   gOpenMeta[idx].direction     = dirStr;
   gOpenMeta[idx].lots          = lots;
   gOpenMeta[idx].intendedEntry = intendedEntry;
   gOpenMeta[idx].actualEntry   = actualEntry;
   gOpenMeta[idx].sl            = sl;
   gOpenMeta[idx].tp            = tp;
   gOpenMeta[idx].spreadPts     = spreadPts;
   gOpenMeta[idx].slippagePts   = slippagePts;
   gOpenMeta[idx].reason        = reason;
   gOpenMetaCount++;
}

int FindOpenMeta(long posId)
{
   for(int i = gOpenMetaCount - 1; i >= 0; i--)
   {
      if(gOpenMeta[i].posId == posId)
         return i;
   }
   return -1;
}

void RemoveOpenMeta(int index)
{
   if(index < 0 || index >= gOpenMetaCount)
      return;
   for(int i = index; i < gOpenMetaCount - 1; i++)
      gOpenMeta[i] = gOpenMeta[i + 1];
   gOpenMetaCount--;
   ArrayResize(gOpenMeta, gOpenMetaCount, 64);
}

//+------------------------------------------------------------------+
//| EXECUTE ENTRY ORDER                                              |
//+------------------------------------------------------------------+
bool ExecuteSignal(string sessTag, bool isBuy, double barExtreme, int spreadPts, double atrPts)
{
   if(CountMyPositions() >= MaxOpenPositions)
      return false;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entryIntended = isBuy ? ask : bid;

   double sl = isBuy
               ? (barExtreme - SLBufferPoints * _Point)
               : (barExtreme + SLBufferPoints * _Point);

   double risk       = isBuy ? (entryIntended - sl) : (sl - entryIntended);
   double riskPoints = risk / _Point;

   if(risk <= 0.0 || riskPoints < MinSLPoints || riskPoints > MaxSLPoints)
      return false;

   // Enforce broker stops level
   long stopsLevelPts = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)stopsLevelPts * _Point;
   double tp = isBuy
               ? (entryIntended + risk * RiskReward)
               : (entryIntended - risk * RiskReward);

   if(minStopDist > 0.0)
   {
      double slDist = MathAbs(entryIntended - sl);
      double tpDist = MathAbs(tp - entryIntended);
      if(slDist < minStopDist || tpDist < minStopDist)
      {
         Print("FCG EA: SL/TP closer than broker STOPS_LEVEL (", stopsLevelPts, " pts). Skipped.");
         return false;
      }
   }

   entryIntended = NormalizeDouble(entryIntended, _Digits);
   sl            = NormalizeDouble(sl, _Digits);
   tp            = NormalizeDouble(tp, _Digits);

   ENUM_ORDER_TYPE orderType = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double lots = CalculateLot(orderType, entryIntended, risk);
   if(lots <= 0.0)
      return false;

   string dirStr  = isBuy ? "BUY" : "SELL";
   string comment = "FCG_" + sessTag + "_" + dirStr;
   string reason  = sessTag + "_" + (isBuy ? "FLOOR_REJ" : "UPPER_REJ") +
                    "_EMA_ATR" + DoubleToString(atrPts, 0);

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints((ulong)SlippagePoints);

   bool ok = false;
   if(isBuy)
      ok = trade.Buy(lots, _Symbol, entryIntended, sl, tp, comment);
   else
      ok = trade.Sell(lots, _Symbol, entryIntended, sl, tp, comment);

   if(!ok)
   {
      Print("FCG EA: Order failed [", comment, "] retcode=",
            trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
      return false;
   }

   double actualEntry = trade.ResultPrice();
   if(actualEntry <= 0.0)
      actualEntry = entryIntended;

   double slippagePts = isBuy
                        ? (actualEntry - entryIntended) / _Point
                        : (entryIntended - actualEntry) / _Point;

   // Resolve position ID from deal or order ticket
   long posId = 0;
   ulong dealTicket = trade.ResultDeal();
   if(dealTicket > 0 && HistoryDealSelect(dealTicket))
      posId = HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);
   if(posId == 0)
      posId = (long)trade.ResultOrder();

   SaveOpenMeta(posId, TimeCurrent(), sessTag, dirStr, lots,
                entryIntended, actualEntry, sl, tp, spreadPts, slippagePts, reason);

   Print("FCG EA: Opened ", comment, " lot=", DoubleToString(lots, 2),
         " entry=", DoubleToString(actualEntry, _Digits),
         " sl=", DoubleToString(sl, _Digits),
         " tp=", DoubleToString(tp, _Digits),
         " spr=", spreadPts, " slip=", DoubleToString(slippagePts, 1));

   return true;
}

//+------------------------------------------------------------------+
//| EVALUATE SESSION ON CLOSED BAR 1                                 |
//+------------------------------------------------------------------+
void EvaluateSessionBar1(
   SessionState &s,
   string sessTag,
   const MqlRates &bar1,
   bool &buyEmitted,
   bool &sellEmitted,
   bool bullishTrend,
   bool bearishTrend,
   bool filtersOK,
   int spreadPts,
   double atrPts
)
{
   if(!s.active ||
      bar1.time < s.zoneStart + (datetime)(ZoneStartDelayMinutes * 60) ||
      bar1.time >= s.zoneEnd)
      return;

   if(!filtersOK)
      return;

   double barRange  = bar1.high - bar1.low;
   double lowerWick = MathMin(bar1.open, bar1.close) - bar1.low;
   double upperWick = bar1.high - MathMax(bar1.open, bar1.close);

   bool buyWickOK  = (MinRejectionWickRatio <= 0.0) ||
                     (barRange > 0.0 && (lowerWick / barRange) >= MinRejectionWickRatio);
   bool sellWickOK = (MinRejectionWickRatio <= 0.0) ||
                     (barRange > 0.0 && (upperWick / barRange) >= MinRejectionWickRatio);

   // BUY REJECTION
   if(!buyEmitted && EnableBuy && bullishTrend && s.floorValid &&
      bar1.low <= s.floorTop && bar1.high >= s.floorBottom &&
      bar1.close > bar1.open && bar1.close > s.floorTop && buyWickOK &&
      (!OneSignalPerZone || !s.buyZoneUsed))
   {
      if(ExecuteSignal(sessTag, true, bar1.low, spreadPts, atrPts))
      {
         s.buyZoneUsed = true;
         buyEmitted    = true;
      }
   }

   // SELL REJECTION
   if(!sellEmitted && EnableSell && bearishTrend && s.upperValid &&
      bar1.high >= s.upperBottom && bar1.low <= s.upperTop &&
      bar1.close < bar1.open && bar1.close < s.upperBottom && sellWickOK &&
      (!OneSignalPerZone || !s.sellZoneUsed))
   {
      if(ExecuteSignal(sessTag, false, bar1.high, spreadPts, atrPts))
      {
         s.sellZoneUsed = true;
         sellEmitted    = true;
      }
   }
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

void UpdateDashboard()
{
   if(!gVisual || !ShowDashboard)
      return;

   int x = 12;
   int y = 22;
   int w = 300;
   int h = 198;

   CreateDashRect(DashPrefix + "BG", x, y, w, h, C'18,22,28', C'55,70,88');
   CreateDashRect(DashPrefix + "HDR", x, y, w, 24, C'28,44,64', C'55,70,88');
   CreateDashLabel(DashPrefix + "TITLE", x + 10, y + 6,
                   "FIRST CANDLE GOLD EA v2.10 (" + _Symbol + ")", clrWhite, 8);

   string pfStr = (gStats.grossLoss > 0.0)
                  ? DoubleToString(gStats.grossWin / gStats.grossLoss, 2)
                  : (gStats.grossWin > 0.0 ? "INF" : "0.00");

   color netClr = (gStats.netProfit >= 0.0) ? clrLimeGreen : clrTomato;
   int rowY = y + 32;
   int step = 15;

   CreateDashLabel(DashPrefix + "R0", x + 10, rowY,
                   StringFormat("Closed: %d  Open: %d  W/L: %d/%d",
                                gStats.totalClosed, CountMyPositions(), gStats.wins, gStats.losses),
                   clrGainsboro);
   rowY += step;

   CreateDashLabel(DashPrefix + "R1", x + 10, rowY,
                   StringFormat("WinRate: %s   PF: %s",
                                FormatWinRate(gStats.wins, gStats.totalClosed), pfStr),
                   (gStats.totalClosed > 0 && (double)gStats.wins * 100.0 / gStats.totalClosed >= 40.0)
                   ? clrLimeGreen : clrGold);
   rowY += step;

   CreateDashLabel(DashPrefix + "R2", x + 10, rowY,
                   StringFormat("Net: %+.2f  EqDD: %.2f%%", gStats.netProfit, gStats.maxEqDDPct),
                   netClr);
   rowY += step + 4;

   CreateDashLabel(DashPrefix + "SEP1", x + 10, rowY,
                   "-------------------------------------", C'65,80,95');
   rowY += 12;

   CreateDashLabel(DashPrefix + "R3", x + 10, rowY,
                   StringFormat("BUY : %3d | WR %5s | %+.2f",
                                gStats.buyClosed, FormatWinRate(gStats.buyWins, gStats.buyClosed), gStats.buyProfit),
                   clrLightGreen);
   rowY += step;

   CreateDashLabel(DashPrefix + "R4", x + 10, rowY,
                   StringFormat("SELL: %3d | WR %5s | %+.2f",
                                gStats.sellClosed, FormatWinRate(gStats.sellWins, gStats.sellClosed), gStats.sellProfit),
                   clrLightSalmon);
   rowY += step;

   CreateDashLabel(DashPrefix + "R5", x + 10, rowY,
                   StringFormat("LDN : %3d | WR %5s | %+.2f",
                                gStats.ldnClosed, FormatWinRate(gStats.ldnWins, gStats.ldnClosed), gStats.ldnProfit),
                   clrAqua);
   rowY += step;

   CreateDashLabel(DashPrefix + "R6", x + 10, rowY,
                   StringFormat("NY  : %3d | WR %5s | %+.2f",
                                gStats.nyClosed, FormatWinRate(gStats.nyWins, gStats.nyClosed), gStats.nyProfit),
                   clrPlum);
   rowY += step + 4;

   CreateDashLabel(DashPrefix + "SEP2", x + 10, rowY,
                   "-------------------------------------", C'65,80,95');
   rowY += 12;

   int curSpread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   bool spreadOK = (!UseSpreadFilter || curSpread <= MaxSpreadPoints);

   double atrBuf[1];
   double curAtrPts = 0.0;
   if(CopyBuffer(AtrHandle, 0, 1, 1, atrBuf) == 1)
      curAtrPts = atrBuf[0] / _Point;
   bool atrOK = (!UseATRFilter || (curAtrPts >= MinATRPoints && curAtrPts <= MaxATRPoints));

   CreateDashLabel(DashPrefix + "R7", x + 10, rowY,
                   StringFormat("Spread: %d pts [%s]  Magic: %I64u",
                                curSpread, !UseSpreadFilter ? "OFF" : (spreadOK ? "OK" : "HIGH"), MagicNumber),
                   spreadOK ? clrLimeGreen : clrTomato);
   rowY += step;

   CreateDashLabel(DashPrefix + "R8", x + 10, rowY,
                   StringFormat("ATR(%d): %.1f pts [%s]  Bal: %.2f",
                                ATRPeriod, curAtrPts, !UseATRFilter ? "OFF" : (atrOK ? "OK" : "BLOCK"),
                                AccountInfoDouble(ACCOUNT_BALANCE)),
                   atrOK ? clrLimeGreen : clrTomato);
}

//+------------------------------------------------------------------+
//| EXPORT CSV JOURNAL                                               |
//+------------------------------------------------------------------+
void ExportJournalCSV()
{
   if(!ExportCSV || gIsOptim || StringLen(CSVFileName) == 0)
      return;

   int handle = FileOpen(CSVFileName, FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(handle == INVALID_HANDLE)
   {
      Print("FCG EA: Failed to open CSV file: ", CSVFileName, " Error=", GetLastError());
      return;
   }

   FileWrite(handle,
             "No", "OpenTime", "CloseTime", "Session", "Direction",
             "Lots", "EntryPrice", "SL", "TP", "ClosePrice",
             "SpreadPts", "SlippagePts", "Profit", "Outcome", "Reason");

   int d = _Digits;
   for(int i = 0; i < gJournalCount; i++)
   {
      FileWrite(handle,
                i + 1,
                TimeToString(gJournal[i].openTime, TIME_DATE | TIME_MINUTES),
                TimeToString(gJournal[i].closeTime, TIME_DATE | TIME_MINUTES),
                gJournal[i].session,
                gJournal[i].direction,
                DoubleToString(gJournal[i].lots, 2),
                DoubleToString(gJournal[i].entryPrice, d),
                DoubleToString(gJournal[i].sl, d),
                DoubleToString(gJournal[i].tp, d),
                DoubleToString(gJournal[i].closePrice, d),
                gJournal[i].spreadPts,
                DoubleToString(gJournal[i].slippagePts, 1),
                DoubleToString(gJournal[i].profit, 2),
                gJournal[i].outcome,
                gJournal[i].reason);
   }

   FileClose(handle);
}

//+------------------------------------------------------------------+
//| PARSE FALLBACK METADATA FROM POSITION HISTORY                    |
//+------------------------------------------------------------------+
void ParseFallbackMeta(long posId, datetime &openTime, string &sessTag, string &dirStr,
                       double &entryPrice, double &sl, double &tp, string &reason)
{
   openTime   = 0;
   sessTag    = "UNK";
   dirStr     = "UNK";
   entryPrice = 0.0;
   sl         = 0.0;
   tp         = 0.0;
   reason     = "HISTORY";

   if(!HistorySelectByPosition((ulong)posId))
      return;

   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0)
         continue;
      long entryType = HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      if(entryType == DEAL_ENTRY_IN)
      {
         openTime   = (datetime)HistoryDealGetInteger(dTicket, DEAL_TIME);
         entryPrice = HistoryDealGetDouble(dTicket, DEAL_PRICE);
         sl         = HistoryDealGetDouble(dTicket, DEAL_SL);
         tp         = HistoryDealGetDouble(dTicket, DEAL_TP);
         string cmt = HistoryDealGetString(dTicket, DEAL_COMMENT);

         if(StringFind(cmt, "LDN") >= 0) sessTag = "LDN";
         else if(StringFind(cmt, "NY") >= 0) sessTag = "NY";

         long dealType = HistoryDealGetInteger(dTicket, DEAL_TYPE);
         dirStr = (dealType == DEAL_TYPE_BUY) ? "BUY" : "SELL";
         reason = cmt;
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| TRACK DRAWDOWN                                                   |
//+------------------------------------------------------------------+
void UpdateDrawdown()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);

   if(bal > gStats.peakBalance)
      gStats.peakBalance = bal;
   if(gStats.peakBalance > 0.0)
   {
      double balDD = (gStats.peakBalance - bal) * 100.0 / gStats.peakBalance;
      if(balDD > gStats.maxBalDDPct)
         gStats.maxBalDDPct = balDD;
   }

   if(eq > gStats.peakEquity)
      gStats.peakEquity = eq;
   if(gStats.peakEquity > 0.0)
   {
      double eqDD = (gStats.peakEquity - eq) * 100.0 / gStats.peakEquity;
      if(eqDD > gStats.maxEqDDPct)
         gStats.maxEqDDPct = eqDD;
   }
}

//+------------------------------------------------------------------+
//| TRADE TRANSACTION HANDLER                                        |
//+------------------------------------------------------------------+
void OnTradeTransaction(
   const MqlTradeTransaction &trans,
   const MqlTradeRequest &request,
   const MqlTradeResult &result
)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
      return;

   if(!HistoryDealSelect(trans.deal))
      return;

   if(HistoryDealGetString(trans.deal, DEAL_SYMBOL) != _Symbol)
      return;

   if(HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != (long)MagicNumber)
      return;

   long entryType = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   if(entryType != DEAL_ENTRY_OUT && entryType != DEAL_ENTRY_OUT_BY)
      return;

   long     posId      = HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);
   datetime closeTime  = (datetime)HistoryDealGetInteger(trans.deal, DEAL_TIME);
   double   closePrice = HistoryDealGetDouble(trans.deal, DEAL_PRICE);
   double   lots       = HistoryDealGetDouble(trans.deal, DEAL_VOLUME);
   double   netProfit  = HistoryDealGetDouble(trans.deal, DEAL_PROFIT) +
                         HistoryDealGetDouble(trans.deal, DEAL_SWAP) +
                         HistoryDealGetDouble(trans.deal, DEAL_COMMISSION);

   datetime openTime    = 0;
   string   sessTag     = "UNK";
   string   dirStr      = "UNK";
   double   entryPrice  = 0.0;
   double   sl          = 0.0;
   double   tp          = 0.0;
   int      spreadPts   = 0;
   double   slippagePts = 0.0;
   string   reason      = "";

   int metaIdx = FindOpenMeta(posId);
   if(metaIdx >= 0)
   {
      openTime    = gOpenMeta[metaIdx].openTime;
      sessTag     = gOpenMeta[metaIdx].session;
      dirStr      = gOpenMeta[metaIdx].direction;
      entryPrice  = gOpenMeta[metaIdx].actualEntry;
      sl          = gOpenMeta[metaIdx].sl;
      tp          = gOpenMeta[metaIdx].tp;
      spreadPts   = gOpenMeta[metaIdx].spreadPts;
      slippagePts = gOpenMeta[metaIdx].slippagePts;
      reason      = gOpenMeta[metaIdx].reason;
      RemoveOpenMeta(metaIdx);
   }
   else
   {
      ParseFallbackMeta(posId, openTime, sessTag, dirStr, entryPrice, sl, tp, reason);
   }

   bool isWin = (netProfit > 0.0);
   string outcome = isWin ? "WIN" : (netProfit < 0.0 ? "LOSS" : "BE");

   gStats.totalClosed++;
   gStats.netProfit += netProfit;
   if(netProfit > 0.0)
   {
      gStats.wins++;
      gStats.grossWin += netProfit;
   }
   else
   {
      gStats.losses++;
      gStats.grossLoss += MathAbs(netProfit);
   }

   if(dirStr == "BUY")
   {
      gStats.buyClosed++;
      if(isWin) gStats.buyWins++;
      gStats.buyProfit += netProfit;
   }
   else if(dirStr == "SELL")
   {
      gStats.sellClosed++;
      if(isWin) gStats.sellWins++;
      gStats.sellProfit += netProfit;
   }

   if(sessTag == "LDN")
   {
      gStats.ldnClosed++;
      if(isWin) gStats.ldnWins++;
      gStats.ldnProfit += netProfit;
   }
   else if(sessTag == "NY")
   {
      gStats.nyClosed++;
      if(isWin) gStats.nyWins++;
      gStats.nyProfit += netProfit;
   }

   UpdateDrawdown();

   int jIdx = gJournalCount;
   ArrayResize(gJournal, jIdx + 1, 64);
   gJournal[jIdx].openTime    = openTime;
   gJournal[jIdx].closeTime   = closeTime;
   gJournal[jIdx].session     = sessTag;
   gJournal[jIdx].direction   = dirStr;
   gJournal[jIdx].lots        = lots;
   gJournal[jIdx].entryPrice  = entryPrice;
   gJournal[jIdx].sl          = sl;
   gJournal[jIdx].tp          = tp;
   gJournal[jIdx].closePrice  = closePrice;
   gJournal[jIdx].spreadPts   = spreadPts;
   gJournal[jIdx].slippagePts = slippagePts;
   gJournal[jIdx].profit      = netProfit;
   gJournal[jIdx].outcome     = outcome;
   gJournal[jIdx].reason      = reason;
   gJournalCount++;

   if(!gIsOptim)
      ExportJournalCSV();

   UpdateDashboard();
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
      RiskPercent <= 0.0 ||
      FixedLot <= 0.0 ||
      MaxLot <= 0.0 ||
      MaxOpenPositions <= 0 ||
      BETriggerR <= 0.0 ||
      BEOffsetPoints < 0.0)
   {
      Print("FCG EA: Invalid parameters.");
      return INIT_PARAMETERS_INCORRECT;
   }

   gIsOptim = (bool)MQLInfoInteger(MQL_OPTIMIZATION);
   gVisual  = (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));

   FastHandle = iMA(_Symbol, PERIOD_M5, FastEMA, 0, MODE_EMA, PRICE_CLOSE);
   SlowHandle = iMA(_Symbol, PERIOD_M5, SlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   AtrHandle  = iATR(_Symbol, PERIOD_M5, ATRPeriod);

   if(FastHandle == INVALID_HANDLE ||
      SlowHandle == INVALID_HANDLE ||
      AtrHandle  == INVALID_HANDLE)
   {
      Print("FCG EA: Failed to create indicator handles.");
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints((ulong)SlippagePoints);
   ConfigureFillingMode();

   ResetStats(gStats);
   gOpenMetaCount = 0;
   gJournalCount  = 0;
   ArrayFree(gOpenMeta);
   ArrayFree(gJournal);

   RebuildActiveZones();
   gLastBarTime = iTime(_Symbol, PERIOD_M5, 0);

   if(_Period != PERIOD_M5)
      Print("FCG EA WARNING: Attach this EA to M5 timeframe.");

   UpdateDashboard();
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| DEINITIALIZATION                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ExportJournalCSV();

   if(FastHandle != INVALID_HANDLE)
      IndicatorRelease(FastHandle);
   if(SlowHandle != INVALID_HANDLE)
      IndicatorRelease(SlowHandle);
   if(AtrHandle != INVALID_HANDLE)
      IndicatorRelease(AtrHandle);

   if(gVisual)
   {
      ObjectsDeleteAll(0, Prefix);
      ChartRedraw(0);
   }
}

//+------------------------------------------------------------------+
//| OPTIONAL BREAK-EVEN MANAGEMENT                                   |
//+------------------------------------------------------------------+
void ManageBreakEven()
{
   if(!UseBreakEven)
      return;

   long stopsLevelPts = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)stopsLevelPts * _Point;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;

      long   posType   = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL     = PositionGetDouble(POSITION_SL);
      double curTP     = PositionGetDouble(POSITION_TP);

      double initialRisk = 0.0;
      if(curTP > 0.0 && RiskReward > 0.0)
         initialRisk = MathAbs(curTP - openPrice) / RiskReward;
      else if(curSL > 0.0)
         initialRisk = MathAbs(openPrice - curSL);

      if(initialRisk <= 0.0)
         continue;

      if(posType == POSITION_TYPE_BUY)
      {
         double targetSL = NormalizeDouble(openPrice + BEOffsetPoints * _Point, _Digits);
         if(bid - openPrice >= initialRisk * BETriggerR &&
            (curSL == 0.0 || curSL < targetSL - _Point * 0.5) &&
            (minStopDist <= 0.0 || bid - targetSL >= minStopDist))
         {
            trade.PositionModify(ticket, targetSL, curTP);
         }
      }
      else if(posType == POSITION_TYPE_SELL)
      {
         double targetSL = NormalizeDouble(openPrice - BEOffsetPoints * _Point, _Digits);
         if(openPrice - ask >= initialRisk * BETriggerR &&
            (curSL == 0.0 || curSL > targetSL + _Point * 0.5) &&
            (minStopDist <= 0.0 || targetSL - ask >= minStopDist))
         {
            trade.PositionModify(ticket, targetSL, curTP);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| MAIN TICK HANDLER (NEW M5 BAR EXECUTION)                         |
//+------------------------------------------------------------------+
void OnTick()
{
   UpdateDrawdown();
   if(UseBreakEven)
      ManageBreakEven();

   if(_Period != PERIOD_M5)
      return;

   datetime currentBarTime = iTime(_Symbol, PERIOD_M5, 0);
   if(currentBarTime == 0 || currentBarTime == gLastBarTime)
      return;

   gLastBarTime = currentBarTime;

   MqlRates rates[1];
   if(CopyRates(_Symbol, PERIOD_M5, 1, 1, rates) != 1)
      return;

   MqlRates bar1 = rates[0];

   bool ldnStart = EnableLondonSession &&
                   IsTimeMatch(bar1.time, LondonHour, LondonMinute) &&
                   bar1.time != gLondonState.zoneStart;

   bool nyStart  = EnableNYSession &&
                   IsTimeMatch(bar1.time, NYHour, NYMinute) &&
                   bar1.time != gNYState.zoneStart;

   if(ldnStart)
   {
      ActivateSession(gLondonState, "LDN", bar1,
                      LondonDurationHours, clrMistyRose, clrHoneydew);
   }

   if(nyStart)
   {
      ActivateSession(gNYState, "NY", bar1,
                      NYDurationHours, clrLavenderBlush, clrAliceBlue);
   }

   double emaF[1], emaS[1], atrBuf[1];
   if(CopyBuffer(FastHandle, 0, 1, 1, emaF) != 1 ||
      CopyBuffer(SlowHandle, 0, 1, 1, emaS) != 1 ||
      CopyBuffer(AtrHandle,  0, 1, 1, atrBuf) != 1)
   {
      UpdateDashboard();
      return;
   }

   double emaFast = emaF[0];
   double emaSlow = emaS[0];
   double atrPts  = atrBuf[0] / _Point;
   int spreadPts  = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

   bool spreadOK  = (!UseSpreadFilter || spreadPts <= MaxSpreadPoints);
   bool atrOK     = (!UseATRFilter || (atrPts >= MinATRPoints && atrPts <= MaxATRPoints));
   bool filtersOK = (spreadOK && atrOK);

   bool bullishTrend = (emaFast > emaSlow && bar1.close > emaFast);
   bool bearishTrend = (emaFast < emaSlow && bar1.close < emaFast);

   bool buyEmitted  = false;
   bool sellEmitted = false;

   if(!ldnStart)
   {
      EvaluateSessionBar1(gLondonState, "LDN", bar1, buyEmitted, sellEmitted,
                          bullishTrend, bearishTrend, filtersOK, spreadPts, atrPts);
   }

   if(!nyStart)
   {
      EvaluateSessionBar1(gNYState, "NY", bar1, buyEmitted, sellEmitted,
                          bullishTrend, bearishTrend, filtersOK, spreadPts, atrPts);
   }

   UpdateDashboard();
}
//+------------------------------------------------------------------+
