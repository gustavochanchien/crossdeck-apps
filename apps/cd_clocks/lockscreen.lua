-- TypoClock Lockscreen (standalone, <6KB for ESP32-C3 deep sleep)
local W,H,style,dark,h24,iv = 480,800,1,0,0,60
local WG = "ITLISASAMPMACQUARTERDCTWENTYFIVEXHALFSTENFTOPASTERUNINEONESIXTHREEFOURFIVETWOEIGHTELEVENSEVENTWELVETENSEOCLOCK"
local WH = "61379B67B71475864691581558BA1386B96B"
local MW = {[0]="A6B","37A514","468514","211239514","316514","31637A514","414514","31637A4AB","3164AB","2112394AB","4684AB","37A4AB"}
local SG = {[0]=63,6,91,79,102,109,125,7,127,111}
local DY,MO = "SUNMONTUEWEDTHUFRISAT","JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
local MD = {31,28,31,30,31,30,31,31,30,31,30,31}
local FL,FS,FM,AC,AR = "large","small","medium","center","right"

local function tx(g,x,y,s,f,b,al,c) g:text(x,y,s,{font=f or FS,bold=b,align=al,color=c}) end
local function ln(g,x1,y1,x2,y2,t,c) g:line(x1,y1,x2,y2,{thickness=t,color=c}) end
local function rr(g,x,y,w,h,r,f,c) g:round_rect(x,y,w,h,r,f and {fill=true,color=c} or {thickness=2,color=c}) end
local function ci(g,x,y,r,t,c) g:circle(x,y,r,t<0 and {fill=true,color=c} or {thickness=t,color=c}) end
local function ray(g,cx,cy,a,r0,r1,t,c)
  local ca,sa = math.cos(a),math.sin(a)
  ln(g,cx+math.floor(ca*r0+.5),cy+math.floor(sa*r0+.5),cx+math.floor(ca*r1+.5),cy+math.floor(sa*r1+.5),t,c)
end
local function fmt(hr,mn)
  if h24==1 then return string.format("%02d:%02d 24H",hr,mn) end
  local h=hr%12; return string.format("%d:%02d %s",h==0 and 12 or h,mn,hr>=12 and "PM" or "AM")
end
local function seg(g,d,x,y,w,h,fg)
  local m,t,hh = SG[d] or 0, 22, (h-22)//2
  local s = { {x+2,y,w-4,t},{x+w-t,y+2,t,hh},{x+w-t,y+hh+t-2,t,hh},{x+2,y+h-t,w-4,t},{x,y+hh+t-2,t,hh},{x,y+2,t,hh},{x+2,y+hh,w-4,t} }
  for k=1,7 do if (m&(1<<(k-1)))~=0 then local v=s[k]; rr(g,v[1],v[2],v[3],v[4],7,true,fg) end end
end

function on_load(ctx)
  local d=ctx.device:display(); if d and d.w and d.h then W,H=d.w,d.h end
  local raw=ctx.storage:read("cfg.txt")
  if raw then
    local a,b,c,v=raw:match("^(%d+),(%d+),(%d+),(%d+)")
    if a then
      style=math.max(1,math.min(3,tonumber(a) or 1))
      dark,h24=tonumber(b)==1 and 1 or 0, tonumber(c)==1 and 1 or 0
      local n=tonumber(v) or 60; iv=(n==300 or n==900) and n or 60
    end
  end
  if ctx.lock and ctx.lock.set_interval then ctx.lock:set_interval(iv) end
end

function on_draw(ctx,g)
  local bg=dark==1 and 1 or 0; local fg=1-bg; g:clear(bg)
  local now=ctx.clock:now()
  if not now or not now.valid then now={year=2026,month=1,day=1,weekday=4,hour=10,minute=10,epoch_sec=0} end
  local bat=ctx.device:battery() or {percent=100,charging=false}
  local hr,mn=now.hour or 10,now.minute or 10
  local wi,mi=(now.weekday or 0)*3+1,((now.month or 1)-1)*3+1
  local wd,mo=DY:sub(wi,wi+2),MO:sub(mi,mi+2)
  tx(g,22,22,string.format("%s · %s %02d",wd,mo,now.day or 1),FS,true,nil,fg)
  tx(g,W-22,22,string.format("%d%%%s",bat.percent or 0,bat.charging and "+" or ""),FS,true,AR,fg)
  ln(g,22,50,W-22,50,2,fg)

  if style==1 then
    local m5,rem=mn//5,mn%5; local dh=m5>=7 and (hr+1)%24 or hr; local h12=dh%12; if h12==0 then h12=12 end
    local mask={0,0,0,0,0,0,0,0,0,0}
    local s="112145"..(h24==0 and (dh<12 and "189" or "1AB") or "")..MW[m5]..WH:sub(h12*3-2,h12*3)
    for i=1,#s,3 do
      local r,c1,c2=tonumber(s:sub(i,i),16),tonumber(s:sub(i+1,i+1),16),tonumber(s:sub(i+2,i+2),16)
      mask[r]=mask[r]|(((1<<(c2-c1+1))-1)<<(c1-1))
    end
    local cw,ch=(W-40)//11,56; local gx,gy=(W-cw*11)//2,102
    for r=1,10 do
      local rm,py=mask[r],gy+(r-1)*ch
      for c=1,11 do
        local i,px=(r-1)*11+c,gx+(c-1)*cw
        if (rm&(1<<(c-1)))~=0 then rr(g,px+2,py+5,cw-4,ch-10,6,true,fg); tx(g,px+cw//2,py+(ch-30)//2,WG:sub(i,i),FL,true,AC,bg)
        else tx(g,px+cw//2,py+(ch-20)//2,WG:sub(i,i),FS,false,AC,fg) end
      end
    end
    local py=gy+10*ch+34; tx(g,24,py-4,fmt(hr,mn),FM,true,nil,fg)
    for i=1,4 do ci(g,W-28-(4-i)*22,py+8,6,i<=rem and -1 or 2,fg) end
  elseif style==2 then
    local dh,tag=hr,"24H"
    if h24==0 then tag=hr>=12 and "PM" or "AM"; dh=hr%12; if dh==0 then dh=12 end end
    local dx,dw,dhi=28,118,198
    seg(g,dh//10,dx,108,dw,dhi,fg); seg(g,dh%10,dx+dw+24,108,dw,dhi,fg)
    ln(g,dx,330,dx+dw*2+24,330,3,fg)
    seg(g,mn//10,dx,356,dw,dhi,fg); seg(g,mn%10,dx+dw+24,356,dw,dhi,fg)
    local rx=dx+dw*2+46; local rw=W-rx-22
    ln(g,rx-14,108,rx-14,554,2,fg); rr(g,rx,108,rw,42,8,true,fg)
    tx(g,rx+rw//2,114,tag,FL,true,AC,bg)
    tx(g,rx,178,wd,FL,true,nil,fg); tx(g,rx,214,mo,FM,true,nil,fg)
    tx(g,rx,244,string.format("%02d",now.day or 1),FL,true,nil,fg); tx(g,rx,282,tostring(now.year or 2026),FS,false,nil,fg)
    local mcx,ep=rx+rw//2,now.epoch_sec or 0
    local ph=ep>0 and (((ep-947182440)%2551443)/2551443) or 0.25; if ph<0 then ph=ph+1 end
    ci(g,mcx,404,34,2,fg); g:moon(mcx,404,30,ph)
    local y,m,doy=now.year or 2026,now.month or 1,now.day or 1
    local leap=y%4==0 and (y%100~=0 or y%400==0)
    for i=1,m-1 do doy=doy+MD[i]+((i==2 and leap) and 1 or 0) end
    local tot=leap and 366 or 365
    ln(g,24,610,W-24,610,2,fg)
    tx(g,24,628,string.format("DAY %d / %d",doy,tot),FS,true,nil,fg); tx(g,W-24,628,((doy*100)//tot).."%",FS,true,AR,fg)
    rr(g,24,658,W-48,18,6,false,fg); rr(g,27,661,math.max(2,(W-54)*doy//tot),12,4,true,fg)
  else
    local cx,cy,R=W//2,376,math.min(W//2-42,192)
    ci(g,cx,cy,R,4,fg); ci(g,cx,cy,R-10,1,fg)
    for i=0,11 do local j=i%3==0; ray(g,cx,cy,math.rad(i*30-90),j and R-32 or R-22,R-12,j and 4 or 2,fg) end
    tx(g,cx,cy-R+38,"12",FL,true,AC,fg); tx(g,cx,cy+R-68,"6",FL,true,AC,fg)
    tx(g,cx+R-46,cy-15,"3",FL,true,AR,fg); tx(g,cx-R+46,cy-15,"9",FL,true,nil,fg)
    ray(g,cx,cy,math.rad(((hr%12)+mn/60)*30-90),-R*.14,R*.52,7,fg)
    ray(g,cx,cy,math.rad(mn*6-90),-R*.18,R*.76,4,fg)
    ci(g,cx,cy,10,-1,fg); ci(g,cx,cy,4,-1,bg)
    local fy=cy+R+42; ln(g,36,fy,W-36,fy,2,fg)
    tx(g,cx,fy+18,fmt(hr,mn),FL,true,AC,fg)
    tx(g,cx,fy+56,string.format("%s · %s %02d, %d",wd,mo,now.day or 1,now.year or 2026),FS,false,AC,fg)
  end
  if ctx.lock and ctx.lock.done then ctx.lock:done() end
end
