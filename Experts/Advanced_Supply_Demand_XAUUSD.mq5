
//+------------------------------------------------------------------+
//| Advanced Supply & Demand XAUUSD                                 |
//| MT5 Custom Indicator - Closed Candle / Non-Repaint Signals       |
//| Automatic Zones + Rejection + Entry / SL / TP + RR 1:2           |
//+------------------------------------------------------------------+
#property copyright "Custom Indicator"
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_plots 0

//========================= INPUT SETTINGS ==========================

input group "=== GENERAL SETTINGS ==="
input int    InpLookback       = 500;
input int    InpMaxZones       = 12;
input int    InpExtendBars     = 100;
input bool   InpShowZones      = true;
input bool   InpShowSignals    = true;

input group "=== SUPPLY DEMAND DETECTION ==="
input int    InpPivotLeft      = 3;
input int    InpPivotRight     = 3;
input int    InpATRPeriod      = 14;
input double InpImpulseATR     = 1.20;

input group "=== REJECTION SETTINGS ==="
input double InpMinBodyRatio  = 0.35;
input bool   InpRequireClose  = true;

input group "=== RISK MANAGEMENT ==="
input double InpRR             = 2.0;
input double InpSLBufferATR    = 0.20;

input group "=== DISPLAY SETTINGS ==="
input bool   InpShowPanel      = true;
input bool   InpShowEntryLine  = true;
input color  InpDemandColor    = clrDodgerBlue;
input color  InpSupplyColor    = clrRed;
input color  InpBuyColor       = clrLime;
input color  InpSellColor      = clrTomato;

input group "=== ALERT SETTINGS ==="
input bool   InpPopupAlert     = true;
input bool   InpSoundAlert     = true;
input string InpSoundFile      = "alert.wav";
input bool   InpPushAlert      = false;

//========================= GLOBAL VARIABLES ========================

string PREFIX = "ASD_XAU_";

struct ZoneData
{
   datetime zoneTime;
   double   top;
   double   bottom;
   bool     demand;
   int      shift;
};

ZoneData Zones[100];
int ZoneCount = 0;

datetime LastBarTime = 0;
bool FirstCalculation = true;

string LastSignal = "WAITING";
double LastEntry = 0;
double LastSL = 0;
double LastTP = 0;
double LastRR = 2.0;
datetime LastSignalTime = 0;

//========================= UTILITY FUNCTIONS =======================

void DeleteObjects()
{
   for(int i=ObjectsTotal(0,0,-1)-1; i>=0; i--)
   {
      string name=ObjectName(0,i,0,-1);

      if(StringFind(name,PREFIX)==0)
         ObjectDelete(0,name);
   }
}

void CreateLabel(string name,string text,int x,int y,
                 color clr,int fontSize=9)
{
   string obj=PREFIX+name;

   if(ObjectFind(0,obj)<0)
      ObjectCreate(0,obj,OBJ_LABEL,0,0,0);

   ObjectSetInteger(0,obj,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,obj,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,obj,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,obj,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,obj,OBJPROP_FONTSIZE,fontSize);
   ObjectSetString(0,obj,OBJPROP_FONT,"Arial");
   ObjectSetString(0,obj,OBJPROP_TEXT,text);
   ObjectSetInteger(0,obj,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,obj,OBJPROP_HIDDEN,true);
}

void CreatePanelBackground()
{
   string obj=PREFIX+"PANEL_BG";

   if(ObjectFind(0,obj)<0)
      ObjectCreate(0,obj,OBJ_RECTANGLE_LABEL,0,0,0);

   ObjectSetInteger(0,obj,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,obj,OBJPROP_XDISTANCE,15);
   ObjectSetInteger(0,obj,OBJPROP_YDISTANCE,25);
   ObjectSetInteger(0,obj,OBJPROP_XSIZE,245);
   ObjectSetInteger(0,obj,OBJPROP_YSIZE,155);
   ObjectSetInteger(0,obj,OBJPROP_BGCOLOR,clrBlack);
   ObjectSetInteger(0,obj,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,obj,OBJPROP_COLOR,clrDimGray);
   ObjectSetInteger(0,obj,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,obj,OBJPROP_HIDDEN,true);
}

double CalculateATR(const double &high[],
                    const double &low[],
                    const double &close[],
                    int shift,
                    int rates_total)
{
   if(shift+InpATRPeriod>=rates_total)
      return 0;

   double sum=0;

   for(int i=shift; i<shift+InpATRPeriod; i++)
   {
      double tr1=high[i]-low[i];
      double tr2=MathAbs(high[i]-close[i+1]);
      double tr3=MathAbs(low[i]-close[i+1]);

      sum+=MathMax(tr1,MathMax(tr2,tr3));
   }

   return sum/InpATRPeriod;
}

//========================= PIVOT DETECTION =========================

bool IsPivotLow(const double &low[],int shift,int total)
{
   for(int k=1;k<=InpPivotLeft;k++)
   {
      if(low[shift]<=low[shift+k])
         continue;
      return false;
   }

   for(int k=1;k<=InpPivotRight;k++)
   {
      if(low[shift]<low[shift-k])
         continue;
      return false;
   }

   return true;
}

bool IsPivotHigh(const double &high[],int shift,int total)
{
   for(int k=1;k<=InpPivotLeft;k++)
   {
      if(high[shift]>=high[shift+k])
         continue;
      return false;
   }

   for(int k=1;k<=InpPivotRight;k++)
   {
      if(high[shift]>high[shift-k])
         continue;
      return false;
   }

   return true;
}

//========================= ZONE DETECTION ==========================

void AddZone(datetime t,double top,double bottom,
             bool demand,int shift)
{
   if(ZoneCount>=InpMaxZones || ZoneCount>=100)
      return;

   Zones[ZoneCount].zoneTime=t;
   Zones[ZoneCount].top=top;
   Zones[ZoneCount].bottom=bottom;
   Zones[ZoneCount].demand=demand;
   Zones[ZoneCount].shift=shift;

   ZoneCount++;
}

void DrawZone(ZoneData &z)
{
   if(!InpShowZones)
      return;

   string name=PREFIX+
      (z.demand ? "DEMAND_" : "SUPPLY_")+
      IntegerToString((long)z.zoneTime);

   datetime endTime=TimeCurrent()+
                    PeriodSeconds(_Period)*InpExtendBars;

   if(ObjectFind(0,name)<0)
   {
      ObjectCreate(0,name,OBJ_RECTANGLE,0,
                   z.zoneTime,z.top,endTime,z.bottom);
   }
   else
   {
      ObjectMove(0,name,0,z.zoneTime,z.top);
      ObjectMove(0,name,1,endTime,z.bottom);
   }

   ObjectSetInteger(0,name,OBJPROP_COLOR,
                    z.demand ? InpDemandColor : InpSupplyColor);

   ObjectSetInteger(0,name,OBJPROP_FILL,true);
   ObjectSetInteger(0,name,OBJPROP_BACK,true);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,name,OBJPROP_STYLE,STYLE_SOLID);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}

void BuildZones(const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                int total)
{
   ZoneCount=0;

   int maxShift=MathMin(InpLookback,
                  total-InpATRPeriod-InpPivotLeft-3);

   // Scan from newest confirmed pivots to older pivots.
   for(int s=InpPivotRight+1;
       s<=maxShift && ZoneCount<InpMaxZones;
       s++)
   {
      double atr=CalculateATR(high,low,close,s,total);

      if(atr<=0)
         continue;

      // DEMAND ZONE
      if(IsPivotLow(low,s,total))
      {
         double highestClose=MathMax(close[s-1],
                              MathMax(close[s-2],close[s-3]));

         double impulse=highestClose-low[s];

         if(impulse>=atr*InpImpulseATR)
         {
            AddZone(time[s],high[s],low[s],true,s);
            DrawZone(Zones[ZoneCount-1]);
            continue;
         }
      }

      // SUPPLY ZONE
      if(IsPivotHigh(high,s,total))
      {
         double lowestClose=MathMin(close[s-1],
                             MathMin(close[s-2],close[s-3]));

         double impulse=high[s]-lowestClose;

         if(impulse>=atr*InpImpulseATR)
         {
            AddZone(time[s],high[s],low[s],false,s);
            DrawZone(Zones[ZoneCount-1]);
         }
      }
   }
}

//========================= REJECTION SIGNAL ========================

bool CheckBuyRejection(const double &open[],
                       const double &high[],
                       const double &low[],
                       const double &close[],
                       ZoneData &z)
{
   double range=high[1]-low[1];

   if(range<=0)
      return false;

   double body=MathAbs(close[1]-open[1]);
   double ratio=body/range;

   bool touched=(low[1]<=z.top && high[1]>=z.bottom);

   bool bullish=(close[1]>open[1]);

   bool strongClose=(close[1]>(low[1]+high[1])/2.0);

   if(InpRequireClose)
      return touched && bullish &&
             ratio>=InpMinBodyRatio && strongClose;

   return touched && bullish;
}

bool CheckSellRejection(const double &open[],
                        const double &high[],
                        const double &low[],
                        const double &close[],
                        ZoneData &z)
{
   double range=high[1]-low[1];

   if(range<=0)
      return false;

   double body=MathAbs(close[1]-open[1]);
   double ratio=body/range;

   bool touched=(high[1]>=z.bottom && low[1]<=z.top);

   bool bearish=(close[1]<open[1]);

   bool strongClose=(close[1]<(low[1]+high[1])/2.0);

   if(InpRequireClose)
      return touched && bearish &&
             ratio>=InpMinBodyRatio && strongClose;

   return touched && bearish;
}

//========================= DRAW SIGNAL =============================

void DrawSignal(bool buy,datetime t,double price)
{
   if(!InpShowSignals)
      return;

   string name=PREFIX+
      (buy ? "BUY_" : "SELL_")+
      IntegerToString((long)t);

   if(ObjectFind(0,name)>=0)
      return;

   ObjectCreate(0,name,OBJ_ARROW,0,t,price);

   ObjectSetInteger(0,name,OBJPROP_ARROWCODE,
                    buy ? 233 : 234);

   ObjectSetInteger(0,name,OBJPROP_COLOR,
                    buy ? InpBuyColor : InpSellColor);

   ObjectSetInteger(0,name,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}

void DrawTradeLines()
{
   if(!InpShowEntryLine || LastEntry<=0)
      return;

   string names[3]={"ENTRY","SL","TP"};
   double prices[3]={LastEntry,LastSL,LastTP};
   color colors[3]={clrWhite,clrTomato,clrLime};

   for(int i=0;i<3;i++)
   {
      string obj=PREFIX+names[i];

      if(ObjectFind(0,obj)<0)
         ObjectCreate(0,obj,OBJ_HLINE,0,0,prices[i]);

      ObjectSetDouble(0,obj,OBJPROP_PRICE,prices[i]);
      ObjectSetInteger(0,obj,OBJPROP_COLOR,colors[i]);
      ObjectSetInteger(0,obj,OBJPROP_STYLE,STYLE_DASH);
      ObjectSetInteger(0,obj,OBJPROP_WIDTH,1);
      ObjectSetInteger(0,obj,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,obj,OBJPROP_HIDDEN,true);
   }
}

//========================= ALERT SYSTEM ============================

void SendSignalAlert()
{
   string message=StringFormat(
      "%s %s | Entry: %s | SL: %s | TP: %s | RR: 1:%.1f",
      _Symbol,
      LastSignal,
      DoubleToString(LastEntry,_Digits),
      DoubleToString(LastSL,_Digits),
      DoubleToString(LastTP,_Digits),
      LastRR
   );

   if(InpPopupAlert)
      Alert(message);

   if(InpSoundAlert)
      PlaySound(InpSoundFile);

   if(InpPushAlert)
      SendNotification(message);
}

//========================= PANEL ===================================

void UpdatePanel()
{
   if(!InpShowPanel)
      return;

   CreatePanelBackground();

   color signalColor=clrWhite;

   if(LastSignal=="BUY")
      signalColor=clrLime;
   else if(LastSignal=="SELL")
      signalColor=clrTomato;

   CreateLabel("TITLE",
      "ADVANCED SUPPLY & DEMAND",25,32,clrWhite,10);

   CreateLabel("STATUS",
      "SIGNAL : "+LastSignal,25,57,signalColor,10);

   CreateLabel("ENTRY",
      "ENTRY  : "+DoubleToString(LastEntry,_Digits),
      25,80,clrWhite,9);

   CreateLabel("STOP",
      "STOP   : "+DoubleToString(LastSL,_Digits),
      25,100,clrTomato,9);

   CreateLabel("TARGET",
      "TARGET : "+DoubleToString(LastTP,_Digits),
      25,120,clrLime,9);

   CreateLabel("RR",
      "RISK REWARD : 1:"+DoubleToString(LastRR,1),
      25,140,clrGold,9);
}

//========================= SIGNAL PROCESSING =======================

void ProcessSignal(const datetime &time[],
                   const double &open[],
                   const double &high[],
                   const double &low[],
                   const double &close[],
                   int total)
{
   double atr=CalculateATR(high,low,close,1,total);

   if(atr<=0)
      return;

   for(int i=0;i<ZoneCount;i++)
   {
      ZoneData z=Zones[i];

      if(z.demand)
      {
         if(CheckBuyRejection(open,high,low,close,z))
         {
            LastSignal="BUY";
            LastEntry=close[1];
            LastSL=z.bottom-atr*InpSLBufferATR;

            double risk=LastEntry-LastSL;

            if(risk<=0)
               return;

            LastTP=LastEntry+risk*InpRR;
            LastRR=InpRR;
            LastSignalTime=time[1];

            DrawSignal(true,time[1],low[1]-atr*0.15);
            DrawTradeLines();
            SendSignalAlert();

            return;
         }
      }
      else
      {
         if(CheckSellRejection(open,high,low,close,z))
         {
            LastSignal="SELL";
            LastEntry=close[1];
            LastSL=z.top+atr*InpSLBufferATR;

            double risk=LastSL-LastEntry;

            if(risk<=0)
               return;

            LastTP=LastEntry-risk*InpRR;
            LastRR=InpRR;
            LastSignalTime=time[1];

            DrawSignal(false,time[1],high[1]+atr*0.15);
            DrawTradeLines();
            SendSignalAlert();

            return;
         }
      }
   }
}

//========================= INITIALIZATION ==========================

int OnInit()
{
   if(InpATRPeriod<2 || InpPivotLeft<1 ||
      InpPivotRight<1 || InpMaxZones<1 ||
      InpMaxZones>100 || InpRR<=0 ||
      InpImpulseATR<=0 || InpExtendBars<1 ||
      InpMinBodyRatio<0 || InpMinBodyRatio>1 ||
      InpSLBufferATR<0)
      return INIT_PARAMETERS_INCORRECT;

   IndicatorSetString(INDICATOR_SHORTNAME,
                      "Advanced Supply Demand XAUUSD");

   DeleteObjects();

   return INIT_SUCCEEDED;
}

//========================= DEINITIALIZATION ========================

void OnDeinit(const int reason)
{
   DeleteObjects();
   Comment("");
}

//========================= MAIN CALCULATION ========================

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
   if(rates_total<InpATRPeriod+InpPivotLeft+
                  InpPivotRight+10)
      return 0;

   ArraySetAsSeries(time,true);
   ArraySetAsSeries(open,true);
   ArraySetAsSeries(high,true);
   ArraySetAsSeries(low,true);
   ArraySetAsSeries(close,true);

   // Process only once when a new candle appears.
   if(time[0]==LastBarTime)
      return rates_total;

   bool first=FirstCalculation;

   LastBarTime=time[0];

   // Refresh zones on every new candle.
   BuildZones(time,open,high,low,close,rates_total);

   // Never alert for historical signals during initialization.
   if(!first)
      ProcessSignal(time,open,high,low,close,rates_total);

   UpdatePanel();

   FirstCalculation=false;

   ChartRedraw(0);

   return rates_total;
}
//+------------------------------------------------------------------+
