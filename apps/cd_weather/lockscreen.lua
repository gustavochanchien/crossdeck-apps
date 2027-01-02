-- SkyCast Weather lockscreen: offline-first e-ink card with stale auto-refresh.
local CF,WF,cfg,ca,G,FG,BG="config.json","weather.json",nil,nil,nil,1,0
local fl,mn,mx,tn,ts,sf=math.floor,math.min,math.max,tonumber,tostring,string.format
local S,M,L,C,RT,O,R="small","medium","large","center","right",{},{}
local WD={"Sun","Mon","Tue","Wed","Thu","Fri","Sat"}
local MO={"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
local function rd(v) return fl((tn(v) or 0)+.5) end
local function tx(x,y,s,f,b,a,w) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,a,FG,w; G:text(x,y,s,O) end
local function rr(x,y,w,h,r,f,t,iv) R.fill,R.thickness,R.color=f==1,t or 1,iv and BG or FG; G:round_rect(x,y,w,h,r,R) end
local function ln(a,b,c,d,t) R.fill,R.thickness,R.color=nil,t or 1,FG; G:line(a,b,c,d,R) end
local function ci(x,y,r,f,t,iv) R.fill,R.thickness,R.color=f==1,t or 1,iv and BG or FG; G:circle(x,y,r,R) end
local function dk(n) return n and n.valid and sf("%04d-%02d-%02d",n.year or 2026,n.month or 1,n.day or 1) or nil end
local function rJ(x,f) local s=x.storage:read(f); if not s or #s==0 then return nil end; local ok,d=pcall(x.json.decode,s); return ok and type(d)=="table" and d or nil end
local function cL(c)
 c=rd(c); return c==0 and"Clear"or c==1 and"Mostly Clear"or c==2 and"Partly Cloudy"or c==3 and"Overcast"
  or c<50 and"Fog"or c<60 and"Drizzle"or c<70 and"Rain"or(c<80 or c==85 or c==86) and"Snow"or c<95 and"Showers"or"Storm"
end
local function icon(x,y,s,c)
 c=rd(c); local cx,cy,r,th=x+s//2,y+s//2,mx(4,s//5),s>=50 and 3 or 2
 if c<=2 then
  local sx,sy,sr=c==2 and cx-s//7 or cx,c==2 and cy-s//7 or cy,c==2 and mx(4,r-2) or r
  local r2=sr+mx(4,s//6); local d=r2*7//10
  ln(sx-r2,sy,sx+r2,sy,th); ln(sx,sy-r2,sx,sy+r2,th); ln(sx-d,sy-d,sx+d,sy+d,th); ln(sx-d,sy+d,sx+d,sy-d,th)
  ci(sx,sy,sr+2,1,1,1); ci(sx,sy,sr,0,th); if c<=1 then return end
 end
 if c==45 or c==48 then for i=0,2 do ln(x+4,y+s//3+i*(s//5),x+s-4,y+s//3+i*(s//5),th) end; return end
 local bx,bw,bh,py=x+s//8,s*3//4,s*42//100,(c==2 and y+s//2 or c==3 and y+s*2//5 or y+s//4)
 local cr=mx(4,bh*2//5)
 rr(bx,py,bw,bh*2//3,cr,1,1,1); ci(bx+bw*2//5,py,cr,1,1,1); ci(bx+bw*2//5,py,cr,0,th); rr(bx,py,bw,bh*2//3,cr,0,th)
 R.fill,R.thickness,R.color=true,1,BG; G:rect(bx+3,py+2,bw-6,bh//2,R); if c<=3 then return end
 if(c>=71 and c<=77) or c==85 or c==86 then for i=0,2 do ci(x+s//4+i*(s//4),y+s*4//5,2,1,1) end
 elseif c>=95 then ln(cx+2,y+s//2,cx-4,y+s*3//4,th); ln(cx-4,y+s*3//4,cx+3,y+s*3//4,th); ln(cx+3,y+s*3//4,cx-3,y+s-2,th)
 else for i=0,2 do local rx=x+s//4+i*(s//4); ln(rx,y+s*3//5,rx-3,y+s*5//6,2) end end
end

function on_load(x)
 cfg,ca=rJ(x,CF) or{unit="F",dark=false,city=""},rJ(x,WF)
 if x.lock and x.lock.set_interval then x.lock:set_interval(3600) end
 local b,n=x.device and x.device:battery(),x.clock and x.clock:now()
 local ep=n and n.valid and(tn(n.epoch_sec) or 0) or 0
 if cfg.lat and x.net and(not b or b.charging or(tn(b.percent) or 0)>25)
  and(not ca or type(ca.d)~="table" or #ca.d==0 or(ep>0 and ep-(tn(ca.fe) or 0)>=10800)) then
  local st=x.net:status()
  if(st and st.connected) or x.net:connect(12000) then
   local u,wu=cfg.unit=="C" and"celsius"or"fahrenheit",cfg.unit=="C" and"kmh"or"mph"
   local r; x.net:request({url=sf("https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m&hourly=temperature_2m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&temperature_unit=%s&wind_speed_unit=%s&forecast_days=7&forecast_hours=6&timezone=auto",cfg.lat,cfg.lon,u,wu),method="GET",timeout_ms=10000},function(_,rp) r=rp end)
   if r and r.ok and tn(r.status)==200 and r.body then
    x:gc(); local ok,d=pcall(x.json.decode,r.body); r=nil
    if ok and type(d)=="table" then
     local cu,dl,hl,ds,hs=d.current or{},d.daily or{},d.hourly or{},{},{}
     for i=1,mn(7,#(dl.time or{})) do ds[i]={d=ts(dl.time[i]),k=rd((dl.weather_code or{})[i]),hi=rd((dl.temperature_2m_max or{})[i]),lo=rd((dl.temperature_2m_min or{})[i]),r=rd((dl.precipitation_probability_max or{})[i])} end
     for i=1,mn(6,#(hl.time or{})) do hs[i]={h=(ts(hl.time[i]):match("T(%d%d):") or ts(i)).."h",t=rd((hl.temperature_2m or{})[i])} end
     ca={c=cfg.city or"",u=cfg.unit or"F",fd=dk(n) or(ds[1] and ds[1].d or""),fe=ep,t=rd(cu.temperature_2m or(ds[1] and ds[1].hi)),k=rd(cu.weather_code or(ds[1] and ds[1].k)),rh=rd(cu.relative_humidity_2m),w=rd(cu.wind_speed_10m),h=hs,d=ds}
     d=nil; local eo,raw=pcall(x.json.encode,ca); if eo and raw then x.storage:write(WF,raw) end
    end
   end
  end
 end; x:gc()
end

function on_draw(x,g)
 G=g; local W,H=g:size(); cfg=cfg or{unit="F",dark=false,city=""}
 BG,FG=cfg.dark and 1 or 0,cfg.dark and 0 or 1; g:clear(BG)
 local n,bat=x.clock and x.clock:now(),x.device and x.device:battery() or{percent=0}
 local w0=n and n.valid and(n.weekday or 0) or 0
 tx(W-22,22,(bat.percent or 0).."%",S,1,RT)
 tx(22,18,n and n.valid and sf("%s, %s %d",WD[w0+1] or"",MO[n.month or 1] or"",n.day or 1) or"SkyCast",L,1,nil,W-100)
 tx(22,52,(#(cfg.city or"")>0 and cfg.city or(ca and ca.c or"SkyCast")):upper(),S,1,nil,W-44); ln(22,78,W-22,78,2)
 if not ca or type(ca.d)~="table" or #ca.d==0 then
  rr(22,140,W-44,150,12,0,2); tx(W//2,186,"SkyCast Weather",L,1,C); tx(W//2,228,"Open SkyCast to set city.",S,0,C,W-76)
 else
  local td,ti=dk(n),1; if td then for i,dd in ipairs(ca.d) do if dd.d==td then ti=i; break end end end
  local cd,live=ca.d[ti] or ca.d[1],td~=nil and ca.fd==td
  local deg,cT,cC="°"..(ca.u or cfg.unit or"F"),live and ca.t or cd.hi,live and ca.k or cd.k
  rr(22,92,W-44,176,12,0,2); icon(36,106,78,cC)
  tx(130,106,cT..deg,L,1); tx(130,142,cL(cC),M,1,nil,W-160); tx(130,172,"H "..cd.hi.."° · L "..cd.lo.."°",S); ln(32,202,W-32,202,1)
  local mW=(W-64)//3
  for i=1,3 do
   local x0=32+(i-1)*mW; if i>1 then ln(x0,208,x0,258,1) end
   tx(x0+mW//2,210,i==1 and"RAIN"or i==2 and"HUMID"or"WIND",S,0,C)
   tx(x0+mW//2,234,i==1 and(cd.r or 0).."%"or i==2 and(ca.rh or 0).."%"or(ca.w or 0)..((ca.u or"F")=="C" and"kmh"or"mph"),M,1,C)
  end
  local hs,fy=type(ca.h)=="table" and ca.h or{},282
  if #hs>0 then
   rr(22,fy,W-44,82,10,0,1); tx(32,fy+6,"NEXT 6 HOURS",S,1); local nh=mn(6,#hs); local cw=(W-60)//nh
   for i=1,nh do local hx=30+(i-1)*cw+cw//2; tx(hx,fy+28,hs[i].h,S,0,C); tx(hx,fy+48,hs[i].t.."°",M,1,C) end; fy=fy+94
  end
  tx(22,fy,"FORECAST",S,1); local rT,mR=fy+24,mx(1,(H-fy-68)//58)
  for i=0,mn(mR-1,#ca.d-ti) do
   local dd,ry=ca.d[ti+i],rT+i*58; rr(22,ry,W-44,50,8,0,i==0 and 2 or 1)
   tx(34,ry+13,i==0 and"Today"or WD[(w0+i)%7+1],M,1); icon(108,ry+10,30,dd.k)
   tx(148,ry+13,cL(dd.k),S,1,nil,140); tx(W-34,ry+13,dd.hi.."°/"..dd.lo.."°",M,1,RT)
  end
 end
 ln(22,H-36,W-22,H-36,1); tx(22,H-26,ca and ca.fd and"Forecast: "..ca.fd or"SkyCast",S); tx(W-22,H-26,"SkyCast",S,1,RT)
 if x.lock and x.lock.done then x.lock:done() end
end
