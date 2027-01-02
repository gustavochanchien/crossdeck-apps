-- SkyCast Weather: CrossDeck-native offline-first e-ink weather dashboard.
local CF,WF,W,H="config.json","weather.json",480,800
local fl,mn,mx,tn,ts,sf=math.floor,math.min,math.max,tonumber,tostring,string.format
local S,M,L,C,RT="small","medium","large","center","right"
local cfg,ca,scr,bS,dO,sS,cts,sLn,bsy,G,FG,BG=nil,nil,"m",1,0,1,{},"",false,nil,1,0
local O,R={},{}
local WD={"Sun","Mon","Tue","Wed","Thu","Fri","Sat"}

local function rd(v) return fl((tn(v) or 0)+.5) end
local function tx(x,y,s,f,b,a,w,iv) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,a,iv and BG or FG,w; G:text(x,y,s,O) end
local function mw(s,f,b) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,nil,nil,nil; return G:measure(s,O) end
local function rr(x,y,w,h,r,f,t,iv) R.fill,R.thickness,R.color=f==1,t or 1,iv and BG or FG; G:round_rect(x,y,w,h,r,R) end
local function ln(a,b,c,d,t) R.fill,R.thickness,R.color=nil,t or 1,FG; G:line(a,b,c,d,R) end
local function ci(x,y,r,f,t,iv) R.fill,R.thickness,R.color=f==1,t or 1,iv and BG or FG; G:circle(x,y,r,R) end
local function dk(n) return n and n.valid and sf("%04d-%02d-%02d",n.year or 2026,n.month or 1,n.day or 1) or nil end
local function rJ(x,f) local s=x.storage:read(f); if not s or #s==0 then return nil end; local ok,d=pcall(x.json.decode,s); return ok and type(d)=="table" and d or nil end
local function wJ(x,f,t) local ok,s=pcall(x.json.encode,t); if ok and s then x.storage:write(f,s) end end
local function isLk(x) local ok,v=pcall(function() return x.lockscreen and x.lockscreen:is_default() end); return ok and v==true end
local function cL(c)
 c=rd(c); return c==0 and"Clear"or c==1 and"Mostly Clear"or c==2 and"Partly Cloudy"or c==3 and"Overcast"
  or c<50 and"Fog"or c<60 and"Drizzle"or c<70 and"Rain"or(c<80 or c==85 or c==86) and"Snow"or c<95 and"Showers"or"Storm"
end
local function wd(ds)
 local y,m,d=ts(ds or""):match("^(%d+)%-(%d+)%-(%d+)$"); y,m,d=tn(y),tn(m),tn(d); if not d then return"---"end
 local t={0,3,2,5,0,3,5,1,4,6,2,4}; if m<3 then y=y-1 end; return WD[(y+y//4-y//100+y//400+t[m]+d)%7+1] or"---"
end

local function getJ(x,u)
 if not x.net then return nil,"No net"end
 if x.net.keep_wifi then x.net:keep_wifi(180000) end
 local st=x.net:status()
 if not st or not st.connected then
  local okc,rsn=x.net:connect(15000)
  if not okc then return nil,rsn=="no_saved_wifi" and"No saved Wi-Fi" or(rsn=="low_memory" and"Low memory" or"Wi-Fi timeout") end
  if x.net.keep_wifi then x.net:keep_wifi(180000) end
 end
 x:gc(); local r; x.net:request({url=u,method="GET",timeout_ms=10000},function(_,rp) r=rp end)
 if not r or r.error=="no_network" then return nil,r and"No Wi-Fi"or"Fail"end
 if r.error=="low_memory" then return nil,"Low memory"end
 if not r.ok or tn(r.status)~=200 or not r.body or #r.body==0 then return nil,ts(r.error or"HTTP "..ts(r.status or 0)) end
 x:gc(); local ok,d=pcall(x.json.decode,r.body); r=nil; return ok and type(d)=="table" and d or nil,ok and type(d)=="table" and nil or"Bad JSON"
end

local function fetch(x)
 if not cfg.lat then return nil,"Set location"end
 local u,wu=cfg.unit=="C" and"celsius"or"fahrenheit",cfg.unit=="C" and"kmh"or"mph"
 local d,e=getJ(x,sf("http://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m&hourly=temperature_2m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&temperature_unit=%s&wind_speed_unit=%s&forecast_days=7&forecast_hours=6&timezone=auto",cfg.lat,cfg.lon,u,wu))
 if not d then return nil,e end
 local n,cu,dl,hl,ds,hs=x.clock and x.clock:now(),d.current or{},d.daily or{},d.hourly or{},{},{}
 for i=1,mn(7,#(dl.time or{})) do ds[i]={d=ts(dl.time[i]),k=rd((dl.weather_code or{})[i]),hi=rd((dl.temperature_2m_max or{})[i]),lo=rd((dl.temperature_2m_min or{})[i]),r=rd((dl.precipitation_probability_max or{})[i])} end
 for i=1,mn(6,#(hl.time or{})) do hs[i]={h=(ts(hl.time[i]):match("T(%d%d):") or ts(i)).."h",t=rd((hl.temperature_2m or{})[i])} end
 ca={c=cfg.city,u=cfg.unit,fd=dk(n) or(ds[1] and ds[1].d or""),fe=n and n.valid and(n.epoch_sec or 0) or 0,
  t=rd(cu.temperature_2m or(ds[1] and ds[1].hi)),k=rd(cu.weather_code or(ds[1] and ds[1].k)),rh=rd(cu.relative_humidity_2m),w=rd(cu.wind_speed_10m),h=hs,d=ds}
 d=nil; wJ(x,WF,ca); x:gc(); return ca
end

local function runNet(x,m,fn)
 if bsy then return end; bsy,sLn=true,m; x:invalidate()
 local function go() local ok,e=pcall(fn); x:gc(); bsy,sLn=false,""; if not ok then x.dialog:toast("Err: "..ts(e)) end; x:invalidate() end
 if x.after then x:after(40,go) else go() end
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

local function doAct(x,k)
 if k==6 then
  if not cfg.lat then scr,sS="s",1; x.dialog:toast("Set location"); x:invalidate(); return end
  runNet(x,"Syncing...",function() local c,e=fetch(x); x.dialog:toast(c and"Updated "..c.c or ts(e)); if c then scr="m"end end)
 elseif k==5 then
  wJ(x,CF,cfg)
  if isLk(x) then if x.lockscreen then x.lockscreen:clear_default() end; x.dialog:toast("Lock OFF")
  else if x.lockscreen then x.lockscreen:set_default(3600) end; x.dialog:toast("Lock ON!") end; x:invalidate()
 elseif k==4 then cfg.dark=not cfg.dark; wJ(x,CF,cfg); x:invalidate()
 elseif k==3 then
  local u=cfg.unit=="C" and"F"or"C"; cfg.unit=u; wJ(x,CF,cfg)
  if ca and ca.u~=u then
   local function cv(v) return rd(u=="C" and((tn(v) or 0)-32)*5/9 or(tn(v) or 0)*9/5+32) end
   ca.u,ca.t,ca.w=u,ca.t and cv(ca.t),ca.w and rd(u=="C" and ca.w*1.609 or ca.w/1.609)
   for _,h in ipairs(ca.h or{}) do h.t=cv(h.t) end; for _,d in ipairs(ca.d or{}) do d.hi,d.lo=cv(d.hi),cv(d.lo) end; wJ(x,WF,ca)
  end; x:invalidate()
 elseif k==1 then
  runNet(x,"Locating...",function()
   local d,e=getJ(x,"http://ip-api.com/json/?fields=status,lat,lon,city,region,countryCode"); local la,lo,ct,rg
   if e~="No saved Wi-Fi" and e~="Wi-Fi timeout" and e~="Low memory" and e~="No Wi-Fi" and e~="No net" then
    if d and d.status=="success" and tn(d.lat) then la,lo,ct,rg=tn(d.lat),tn(d.lon),d.city,d.region or d.countryCode
    else local d2,e2=getJ(x,"http://ipwho.is/"); e=e2 or e
     if d2 and d2.success~=false and tn(d2.latitude) then la,lo,ct,rg=tn(d2.latitude),tn(d2.longitude),d2.city,d2.region_code or d2.country_code end end
   end
   if la and lo then ct,rg=ts(ct or""),ts(rg or"")
    cfg.lat,cfg.lon,cfg.city=la,lo,#ct>0 and #rg>0 and ct..", "..rg or #ct>0 and ct or sf("%.2f,%.2f",la,lo)
    wJ(x,CF,cfg); fetch(x); x.dialog:toast("Saved "..cfg.city); scr="m"
   else x.dialog:toast(ts(e or"IP fail")) end
  end)
 elseif k==2 then
  x.input:text({title="Search City",text=cfg.city or"",max_bytes=64},function(c,s)
   s=type(s)=="string" and s:gsub("^%s+",""):gsub("%s+$","") or""; if #s<2 then return end
   runNet(c,"Searching...",function()
    local d,e=getJ(c,"http://geocoding-api.open-meteo.com/v1/search?name="..(c.url and c.url:encode(s) or s:gsub(" ","%%20")).."&count=3&language=en&format=json")
    local out={}
    for _,r in ipairs(d and type(d.results)=="table" and d.results or{}) do
     local a,o=tn(r.latitude),tn(r.longitude)
     if a and o then local n,ad,cc=ts(r.name or s),ts(r.admin1 or""),ts(r.country_code or"")
      out[#out+1]={lat=a,lon=o,city=#ad>0 and ad~=n and n..", "..ad or #cc>0 and n..", "..cc or n} end
    end
    if #out>0 then cts,scr,sS=out,"c",1 else c.dialog:toast(ts(e or"Not found")) end
   end)
  end)
 end
end

function on_load(x)
 local d=x.device:display(); if d and d.w and d.h then W,H=d.w,d.h end
 local c=rJ(x,CF) or{}
 cfg={lat=tn(c.lat),lon=tn(c.lon),city=ts(c.city or""),unit=c.unit=="C" and"C"or"F",dark=c.dark==true}
 ca=rJ(x,WF); x:gc()
end

function on_draw(x,g)
 G=g; W,H=g:size(); BG,FG=cfg.dark and 1 or 0,cfg.dark and 0 or 1; g:clear(BG)
 local lk=isLk(x)
 if scr~="m" then
  local n=scr=="s" and 6 or #cts; if n>0 then sS=mx(1,mn(n,sS)) end
  local bw=mw("< Back",S,1)+18; rr(W-bw-14,10,bw,28,7,0,1); tx(W-bw-5,14,"< Back",S,1)
  tx(16,10,scr=="s" and"Weather Setup"or"Select City",L,1,nil,W-bw-40); ln(14,46,W-14,46,2)
  local vis=mx(1,(H-98)//60); local st=sS>vis and(sS-vis+1) or 1
  for i=st,mn(n,st+vis-1) do
   local ry,on=58+(i-st)*60,i==sS
   if on then R.fill,R.thickness,R.color=true,1,"light_gray"; G:round_rect(14,ry,W-28,52,8,R)
   else rr(14,ry,W-28,52,8,0,1) end
   local t1,t2,pv,hi
   if scr=="s" then
    if i==1 then t1,t2,pv="Auto IP Locate",#cfg.city>0 and cfg.city or"Via Wi-Fi","LOCATE"
    elseif i==2 then t1,t2,pv="City Search","Search name","SEARCH"
    elseif i==3 then t1,t2,pv,hi="Temp Unit","°F / °C","°"..cfg.unit,true
    elseif i==4 then t1,t2,pv,hi="Dark Mode","Invert",cfg.dark and"DARK"or"LIGHT",cfg.dark
    elseif i==5 then t1,t2,pv,hi="Lockscreen",lk and"Active"or"Off",lk and"ON"or"OFF",lk
    else t1,t2,pv="Refresh Now","Sync 7d","SYNC"end
   else local c=cts[i]; t1,t2,pv=c.city,sf("%.2f,%.2f",c.lat,c.lon),"PICK"end
   local iv,hb=on and cfg.dark,hi==true
   local pw=mw(pv,S,1)+14; rr(W-24-pw,ry+15,pw,22,6,hb and 1 or 0,1,iv)
   tx(W-17-pw,ry+16,pv,S,1,nil,nil,hb~=iv); tx(24,ry+6,t1,M,1,nil,W-64-pw,iv); tx(24,ry+30,t2,S,0,nil,W-64-pw,iv)
  end
 else
  local td,deg=dk(x.clock and x.clock:now()),"°"..cfg.unit
  local hasD=ca and type(ca.d)=="table" and #ca.d>0; local live=hasD and td~=nil and ca.fd==td
  local bdg=not hasD and"SETUP"or deg..(live and"·LIVE"or"·CACHE")
  local pw=mw(bdg,S,1)+14; rr(W-14-pw,12,pw,22,6,live and 1 or 0,1); tx(W-7-pw,13,bdg,S,1,nil,nil,live)
  tx(16,10,#cfg.city>0 and cfg.city or"SkyCast Weather",L,1,nil,W-pw-38); ln(14,46,W-14,46,2)
  if not hasD then
   rr(14,68,W-28,196,12,0,2); icon(W//2-34,86,68,2); tx(W//2,166,"SkyCast Weather",L,1,C)
   tx(W//2,204,"Select Setup to locate or search a city.",S,0,C,W-64)
  else
   local ti=1; if td then for i,dd in ipairs(ca.d) do if dd.d==td then ti=i; break end end end
   local cd=ca.d[ti] or ca.d[1]; local cT,cC=live and ca.t or cd.hi,live and ca.k or cd.k
   rr(14,54,W-28,172,12,0,2); icon(28,68,76,cC); tx(120,68,cT..deg,L,1)
   tx(120,102,cL(cC),M,1,nil,W-144); tx(120,128,"H "..cd.hi.."° · L "..cd.lo.."°",S); ln(24,162,W-24,162,1)
   local mW=(W-48)//4
   for i=1,4 do
    local x0=24+(i-1)*mW; if i>1 then ln(x0,168,x0,218,1) end
    tx(x0+mW//2,170,i==1 and"HI/LO"or i==2 and"RAIN"or i==3 and"HUMID"or"WIND",S,0,C)
    tx(x0+mW//2,192,i==1 and cd.hi.."°/"..cd.lo.."°"or i==2 and(cd.r or 0).."%"or i==3 and(ca.rh or 0).."%"or(ca.w or 0)..(cfg.unit=="C" and"kmh"or"mph"),M,1,C,mW-6)
   end
   rr(14,234,W-28,102,10,0,1); tx(24,240,"NEXT 6 HOURS",S,1)
   local hs=type(ca.h)=="table" and ca.h or{}
   if #hs>0 then
    local nh=mn(6,#hs); local cw,t0,t1,px,py=(W-44)//nh,hs[1].t,hs[1].t,nil,nil
    for i=2,nh do t0,t1=mn(t0,hs[i].t),mx(t1,hs[i].t) end
    for i=1,nh do
     local hx=22+(i-1)*cw+cw//2; tx(hx,260,hs[i].h,S,0,C); tx(hx,280,hs[i].t.."°",M,1,C)
     local y=324-fl((t1>t0 and(hs[i].t-t0)/(t1-t0) or .5)*16); ci(hx,y,3,1,1)
     if px then ln(px,py,hx,y,2) end; px,py=hx,y
    end
   else tx(W//2,282,"Sync for hourly trend",S,0,C) end
   local ds,vis=ca.d,mx(1,mn(5,(H-456)//54)); local mxO=mx(0,#ds-vis); dO=mx(0,mn(mxO,dO))
   tx(16,346,"FORECAST",S,1); if mxO>0 then tx(W-16,346,(dO+1).."-"..mn(#ds,dO+vis).."/"..#ds,S,0,RT) end
   for i=1,vis do
    local idx=dO+i; local dd=ds[idx]; if not dd then break end
    local ry=368+(i-1)*54; rr(14,ry,W-28,48,8,0,idx==ti and 2 or 1)
    tx(24,ry+12,idx==ti and"Today"or wd(dd.d),M,1); icon(92,ry+9,30,dd.k)
    tx(132,ry+6,cL(dd.k),S,1,nil,190); tx(132,ry+25,(dd.r or 0).."% rain",S); tx(W-24,ry+12,dd.hi.."° / "..dd.lo.."°",M,1,RT)
   end
  end
  local abw=(W-52)//4
  for k=1,4 do
   local px,on=14+(k-1)*(abw+8),k==bS
   if on then R.fill,R.thickness,R.color=true,1,"light_gray"; G:round_rect(px,H-80,abw,40,8,R); rr(px,H-80,abw,40,8,0,2)
   else rr(px,H-80,abw,40,8,0,1) end
   tx(px+abw//2,H-70,k==1 and"Refresh"or k==2 and"Setup"or k==3 and(lk and"Lock:ON"or"Lock") or(cfg.dark and"Light"or"Dark"),S,1,C,abw-8,on and cfg.dark)
  end
 end
 ln(14,H-32,W-14,H-32,1)
 if #sLn>0 then rr(14,H-28,W-28,24,5,1,1); tx(22,H-26,sLn,S,1,nil,W-44,true)
 else tx(16,H-25,scr=="m" and"L/R: Action · OK: Run · U/D: Scroll · Back"or"U/D: Move · OK: Select · Back",S,0,nil,W-32) end
end

function on_input(x,ev)
 if type(ev)~="table" or bsy then return true end
 local tp,k=(ev.type=="pointer" or ev.type=="touch") and ev.gesture=="tap",ev.key
 if scr~="m" then
  local n=scr=="s" and 6 or #cts
  local function pk(i)
   if scr=="s" then doAct(x,i)
   elseif cts[i] then local p=cts[i]; runNet(x,"Fetching...",function() cfg.lat,cfg.lon,cfg.city=p.lat,p.lon,p.city; wJ(x,CF,cfg); fetch(x); x.dialog:toast("Saved "..p.city); scr,cts="m",{} end) end
  end
  if ev.type=="key" then
   if k=="back" then if ev.phase=="up" or not ev.phase then scr=scr=="c" and"s"or"m"; if scr=="m" then cts={} end; x:invalidate() end; return true end
   if ev.phase~="up" then
    if k=="up" or k=="left" then if n>0 then sS=((sS-2)%n)+1 end; x:invalidate()
    elseif k=="down" or k=="right" then if n>0 then sS=(sS%n)+1 end; x:invalidate()
    elseif k=="ok" and sS<=n then pk(sS) end
   end
  elseif tp then
   if ev.y<=46 and ev.x>=W-110 then scr=scr=="c" and"s"or"m"; x:invalidate()
   else local vis=mx(1,(H-98)//60); local i=(sS>vis and(sS-vis+1) or 1)+(ev.y-58)//60; if ev.y>=58 and i>=1 and i<=n then sS=i; pk(i) end end
  end; return true
 end
 local function bar(i) if i==1 then doAct(x,6) elseif i==2 then scr,sS="s",1; x:invalidate() elseif i==3 then doAct(x,5) else doAct(x,4) end end
 if ev.type=="key" then
  if k=="back" then if ev.phase=="up" or not ev.phase then x:quit() end; return true end
  if ev.phase~="up" then
   if k=="left" then bS=((bS-2)%4)+1; x:invalidate() elseif k=="right" then bS=(bS%4)+1; x:invalidate()
   elseif k=="up" then dO=mx(0,dO-1); x:invalidate()
   elseif k=="down" then dO=mn(mx(0,(ca and ca.d and #ca.d or 0)-5),dO+1); x:invalidate()
   elseif k=="ok" then bar(bS) end; return true
  end
 elseif tp then
  local abw=(W-52)//4
  if ev.y>=H-80 and ev.y<=H-40 then local i=(ev.x-14)//(abw+8)+1; if i>=1 and i<=4 then bS=i; bar(i); return true end
  elseif ev.y<=46 then scr,sS="s",1; x:invalidate(); return true elseif ev.y>=54 and ev.y<=226 then bar(1); return true end
 end; return false
end
