-- Neko-Lite: MangaDex browser, live reader & HD .xtc offline downloader for CrossDeck.
local W,H,fl,mn,mx,ts=480,800,math.floor,math.min,math.max,tostring
local scr,sel,sSel="home",1,1
local B={prevKind="popular",mList={},mTot=0,mOff=0,mQ="",lSel=1,curM=nil,cList={},cTot=0,cOff=0,cRsn=nil,cLoc={},cSel=1}
local O,R={},{}

-- Shared e-ink UI primitives passed to lazy-loaded lib/* modules
local ui={}
function ui.tx(g,x,y,s,fn,b,al,c,w)
  O.font,O.bold,O.align,O.color,O.max_w=fn or "small",b==1,al,c==nil and 1 or c,w
  g:text(x,y,ts(s or ""),O)
end
function ui.mw(g,s,fn,b)
  O.font,O.bold,O.align,O.color,O.max_w=fn or "small",b==1,nil,nil,nil
  return g:measure(ts(s or ""),O)
end
function ui.rr(g,x,y,w,h,r,f,th,c)
  R.fill,R.thickness,R.color=f==1,th or 1,c==nil and 1 or c
  g:round_rect(x,y,w,h,r,R)
end
function ui.pill(g,x,y,s,f,inv)
  local pw=ui.mw(g,s,"small",1)+14
  local fg,bg=inv and 0 or 1,inv and 1 or 0
  ui.rr(g,x,y,pw,22,6,f and 1 or 0,1,fg)
  ui.tx(g,x+7,y+1,s,"small",1,nil,f and bg or fg)
  return pw
end
function ui.hdr(g,w,title,badge,bl)
  bl=bl or "Back"
  local bw=ui.mw(g,bl,"small",1)+18; local bx=w-bw-14
  ui.rr(g,bx,10,bw,28,7,0,1); ui.tx(g,bx+9,14,bl,"small",1)
  local rl=bx-8
  if badge and #badge>0 then
    local pw=ui.mw(g,badge,"small",1)+14
    ui.pill(g,bx-pw-8,13,badge,false,false); rl=bx-pw-16
  end
  ui.tx(g,16,10,title,"large",1,nil,1,mx(80,rl-16))
  g:line(14,46,w-14,46,{thickness=2})
end
function ui.ftr(g,w,h,hint)
  g:line(14,h-32,w-14,h-32,{thickness=1}); ui.tx(g,16,h-25,hint,"small",0,nil,1,w-32)
end
function ui.scroll(g,w,top,vis,rh,rows,st)
  local shT=vis*rh-8; ui.rr(g,w-15,top,5,shT,2,0,1)
  local th=mx(18,fl((shT*vis)/rows))
  ui.rr(g,w-15,top+fl(((shT-th)*(st-1))/mx(1,rows-vis)),5,th,2,1)
end
function ui.empty(g,w,h,title,body)
  local bw,bh=w-48,134; local bx,by=24,fl((h-bh)/2)-20
  ui.rr(g,bx,by,bw,bh,10,0,1); ui.tx(g,w/2,by+24,title,"medium",1,"center",1,bw-28)
  local y=by+60
  for ln in (ts(body or "").."\n"):gmatch("([^\n]*)\n") do
    if #ln>0 then ui.tx(g,w/2,y,ln,"small",0,"center",1,bw-28); y=y+24 end
  end
end
function ui.busy(g,w,h,msg)
  local bw,bh=w-72,86; local bx,by=36,fl((h-bh)/2)
  ui.rr(g,bx,by,bw,bh,12,1,1,0); ui.rr(g,bx,by,bw,bh,12,0,2,1)
  ui.tx(g,w/2,by+30,msg,"medium",1,"center",1,bw-24)
end
function ui.drawList(g,w,h,rows,si,top,rh,fn)
  local vis=mx(1,fl((h-top-38)/rh)); si=mx(1,mn(#rows,si))
  local hasS=#rows>vis; local rw=w-(hasS and 36 or 28); local st=(si>vis) and (si-vis+1) or 1
  for i=st,mn(#rows,st+vis-1) do fn(rows[i],top+(i-st)*rh,rw,rh-8,i==si) end
  if hasS then ui.scroll(g,w,top,vis,rh,#rows,st) end
  return si
end
function ui.hitList(ev,h,rows,si,top,rh)
  local vis=mx(1,fl((h-top-38)/rh)); local st=(si>vis) and (si-vis+1) or 1
  if ev.y>=top and ev.y<top+vis*rh then
    local idx=st+fl((ev.y-top)/rh); if rows[idx] then return idx,rows[idx] end
  end
end
local function sGeom(w,h,n)
  local bh=mn(h-80,70+n*46)
  return 24,fl((h-bh)/2),w-48,bh,46,mx(1,fl((bh-66)/46))
end
function ui.sheetDraw(g,w,h,title,acts,ss)
  ss=mx(1,mn(#acts,ss))
  local bx,by,bw,bh,srh,sv=sGeom(w,h,#acts)
  ui.rr(g,bx,by,bw,bh,12,1,1,0); ui.rr(g,bx,by,bw,bh,12,0,2,1)
  ui.rr(g,bx,by,bw,46,12,1,1,1); g:rect(bx,by+34,bw,12,{fill=true,color=1})
  ui.tx(g,bx+14,by+11,title,"medium",1,nil,0,bw-68)
  ui.tx(g,bx+bw-14,by+13,ss.."/"..#acts,"small",0,"right",0)
  local st=(ss>sv) and (ss-sv+1) or 1
  for i=st,mn(#acts,st+sv-1) do
    local a,ay,on=acts[i],by+54+(i-st)*srh,(i==ss)
    ui.rr(g,bx+12,ay,bw-24,srh-6,7,on and 1 or 0,1,on and "light_gray" or 1)
    local vw=ui.mw(g,a.v or "","small",1)+14
    ui.pill(g,bx+bw-22-vw,ay+9,a.v or "",a.hi==true,false)
    ui.tx(g,bx+22,ay+8,a.t,"medium",on and 1 or 0,nil,1,bw-48-vw)
  end
end
function ui.sheetInput(ev,w,h,acts,ss)
  if ev.type=="key" then
    if ev.key=="back" then return nil,nil,(ev.phase=="up" or not ev.phase) end
    if ev.phase=="down" or ev.phase=="hold" or not ev.phase then
      if ev.key=="up" then return nil,((ss-2)%#acts)+1,false
      elseif ev.key=="down" then return nil,(ss%#acts)+1,false
      elseif ev.key=="left" then return nil,nil,true
      elseif ev.key=="ok" then return acts[ss],nil,false end
    end
    return nil,nil,false
  elseif (ev.type=="pointer" or ev.type=="touch") and (ev.phase=="up" or not ev.phase) and ev.gesture=="tap" then
    local bx,by,bw,bh,srh,sv=sGeom(w,h,#acts)
    if ev.x<bx or ev.x>bx+bw or ev.y<by or ev.y>by+bh then return nil,nil,true end
    local st=(ss>sv) and (ss-sv+1) or 1
    local i=st+fl((ev.y-(by+54))/srh)
    if ev.y>=by+54 and acts[i] then return acts[i],i,false end
  end
  return nil,nil,false
end

-- State & lazy module coordinator
local app={}
local MODS={"lib/browse","lib/mangadex","lib/download","lib/stream","lib/downloads"}
local function initState(ctx)
  local st=ctx.state
  if type(st.settings)~="table" then st.settings={data_saver=false,hd_xtc=true,ch_order="desc"} end
  if st.settings.hd_xtc==nil then st.settings.hd_xtc=true end
  if st.settings.ch_order~="asc" then st.settings.ch_order="desc" end
  if type(st.starred)~="table" then st.starred={} end
  if type(st.read_ids)~="table" then st.read_ids={} end
  if type(st.last_query)~="string" then st.last_query="" end
end
function app.saveSt(ctx) if ctx.save_state then pcall(ctx.save_state,ctx) end end
function app.setScreen(s) scr=s end
function app.unload(ctx,k1,k2)
  if not ctx.unload then return end
  for _,m in ipairs(MODS) do if m~=k1 and m~=k2 then ctx:unload(m) end end
  if ctx.gc then ctx:gc() end
end
function app.starIdx(ctx,id)
  for i,m in ipairs(ctx.state.starred) do if m.id==id then return i end end
end
function app.togStar(ctx,m)
  if not m or not m.id then return end
  local i=app.starIdx(ctx,m.id)
  if i then table.remove(ctx.state.starred,i); ctx.dialog:toast("Removed from Starred")
  else
    table.insert(ctx.state.starred,1,{id=m.id,title=m.title,year=m.year or 0,status=m.status or ""})
    while #ctx.state.starred>50 do table.remove(ctx.state.starred) end
    ctx.dialog:toast("Starred "..(m.title or "series"))
  end
  app.saveSt(ctx); ctx:invalidate()
end
function app.markId(ctx,id,v)
  if not id then return end
  local rm=ctx.state.read_ids; rm[id]=v and true or nil
  local n=0; for _ in pairs(rm) do n=n+1 end
  if n>200 then for k in pairs(rm) do if k~=id then rm[k]=nil; n=n-1; if n<=160 then break end end end end
  app.saveSt(ctx)
end
function app.startDl(ctx,chs)
  if not B.curM or #chs==0 then ctx.dialog:toast("No unread chapters to download"); return end
  app.unload(ctx,"lib/mangadex","lib/download"); scr="download"
  require("lib/download").start(ctx,{
    manga=B.curM,chapters=chs,settings=ctx.state.settings,screenW=W,
    onDone=function(c)
      app.unload(c,"lib/browse","lib/mangadex")
      require("lib/browse").syncLocal(c,B); scr="chapters"; c:invalidate()
    end,
  })
end
function app.startStrm(ctx,idx)
  if not B.curM or not B.cList[idx] then return end
  app.unload(ctx,"lib/mangadex","lib/stream"); scr="stream"
  require("lib/stream").open(ctx,{
    manga=B.curM,chapters=B.cList,index=idx,order=ctx.state.settings.ch_order,
    settings=ctx.state.settings,screenW=W,screenH=H,
    onMarkRead=function(c,id) app.markId(c,id,true) end,
    onExit=function(c)
      app.unload(c,"lib/browse","lib/mangadex")
      require("lib/browse").syncLocal(c,B); scr="chapters"; c:invalidate()
    end,
  })
end
function app.goBack(ctx)
  if scr=="home" then ctx:quit()
  elseif scr=="chapters" then scr="manga_list"; B.cList,B.cLoc={},{}; ctx:invalidate()
  else scr="home"; B.mList={}; app.unload(ctx); ctx:invalidate() end
end

local function hRows(ctx)
  local s,sc=ctx.state.settings,#ctx.state.starred
  return {
    {id="search",t="Search MangaDex",s="Find English manga by title",v="SEARCH"},
    {id="popular",t="Popular Manga",s="Most followed readable EN series",v="TOP"},
    {id="latest",t="Latest Readable",s="Recently updated EN chapters",v="NEW"},
    {id="starred",t="Starred Series",s=(sc==1) and "1 saved favorite" or (sc.." saved favorites"),v=ts(sc),hi=sc>0},
    {id="downloads",t="Downloads (/Manga/)",s="Offline .xtc reader & storage",v="LOCAL"},
    {id="settings",t="Settings & About",s=(s.data_saver and "Data Saver" or (s.hd_xtc and "HD 2x .xtc" or "Standard")).." · Uninstall info",v="CONF"},
  }
end
local function sRows(ctx)
  local s=ctx.state.settings
  return {
    {id="ds",t="Data Saver Mode",s="Use /data-saver/ smaller images",v=s.data_saver and "ON" or "OFF",hi=s.data_saver},
    {id="hd",t="HD 2x .xtc Output",s="2x resolution offline chapters",v=(not s.data_saver and s.hd_xtc) and "ON" or "OFF",hi=(not s.data_saver and s.hd_xtc)},
    {id="ord",t="Default Chapter Order",s="Newest or oldest first in feed",v=(s.ch_order=="asc") and "OLDEST" or "NEWEST"},
  }
end
local function drawCard(g,r,y,rw,bh,on)
  ui.rr(g,14,y,rw,bh-2,9,on and 1 or 0,1,on and "light_gray" or 1)
  local pw=ui.mw(g,r.v,"small",1)+14; ui.pill(g,14+rw-pw-10,y+18,r.v,r.hi==true,false)
  ui.tx(g,26,y+9,r.t,"medium",1,nil,1,rw-pw-34); ui.tx(g,26,y+34,r.s,"small",0,nil,1,rw-pw-34)
end
local function runHome(ctx,id)
  if id=="search" then
    ctx.input:text({title="Search MangaDex",text=ctx.state.last_query or "",max_bytes=64},function(c,s)
      s=type(s)=="string" and s:gsub("^%s+",""):gsub("%s+$","") or ""; if #s==0 then return end
      c.state.last_query=s; app.saveSt(c); require("lib/browse").loadManga(c,app,B,"search",s,0)
    end)
  elseif id=="popular" or id=="latest" or id=="starred" then require("lib/browse").loadManga(ctx,app,B,id,"",0)
  elseif id=="downloads" then
    app.unload(ctx,"lib/downloads"); scr="downloads"
    require("lib/downloads").open(ctx,{onExit=function(c) app.unload(c); scr="home"; c:invalidate() end})
  elseif id=="settings" then sSel,scr=1,"settings"; app.unload(ctx); ctx:invalidate() end
end
local function togSet(ctx,id)
  local s=ctx.state.settings
  if id=="ds" then s.data_saver=not s.data_saver
  elseif id=="hd" then s.hd_xtc=not s.hd_xtc; if s.hd_xtc then s.data_saver=false end
  elseif id=="ord" then s.ch_order=(s.ch_order=="asc") and "desc" or "asc" end
  app.saveSt(ctx); ctx:invalidate()
end

function on_load(ctx) local d=ctx.device and ctx.device:display(); if d and d.w and d.h then W,H=d.w,d.h end; initState(ctx) end
function on_resume(ctx)
  if scr=="downloads" then require("lib/downloads").refresh(ctx)
  elseif scr=="chapters" then require("lib/browse").syncLocal(ctx,B); ctx:invalidate() end
end
function on_leave(ctx)
  if scr=="download" then require("lib/download").stop()
  elseif scr=="stream" then require("lib/stream").stop(ctx)
  elseif scr=="downloads" then require("lib/downloads").stop() end
  app.saveSt(ctx)
end

function on_draw(ctx,g)
  W,H=g:size(); initState(ctx)
  if scr=="download" then require("lib/download").draw(ctx,g,ui); return
  elseif scr=="stream" then require("lib/stream").draw(ctx,g,ui); return
  elseif scr=="downloads" then require("lib/downloads").draw(ctx,g,ui); return
  elseif scr=="manga_list" or scr=="chapters" then require("lib/browse").draw(ctx,g,ui,app,B,scr); return end
  g:clear(0)
  if scr=="home" then
    local fm=(ctx.library and ctx.library.free_mb) and fl(tonumber(ctx.library:free_mb()) or 0) or nil
    ui.hdr(g,W,"Neko-Lite",fm and (fm.." MB") or "MangaDex","Exit")
    sel=ui.drawList(g,W,H,hRows(ctx),sel,62,68,function(r,y,rw,bh,on) drawCard(g,r,y,rw,bh,on) end)
    ui.ftr(g,W,H,"OK: Open · Back: Exit · MangaDex API v5")
  else
    ui.hdr(g,W,"Settings & About","v1.0.1","Back")
    local rows=sRows(ctx)
    sSel=ui.drawList(g,W,H,rows,sSel,62,68,function(r,y,rw,bh,on) drawCard(g,r,y,rw,bh,on) end)
    local iy=62+#rows*68+12; ui.rr(g,14,iy,W-28,126,9,0,1)
    ui.tx(g,26,iy+12,"Uninstall & SD Storage Safety","medium",1,nil,1,W-52)
    ui.tx(g,26,iy+42,"Uninstalling Neko-Lite removes only this app.","small",0,nil,1,W-52)
    ui.tx(g,26,iy+66,"Your downloaded /Manga/ .xtc chapters stay","small",0,nil,1,W-52)
    ui.tx(g,26,iy+90,"safe on SD and open in CrossDeck's XTC Reader.","small",0,nil,1,W-52)
    ui.ftr(g,W,H,"OK: Toggle Setting · Back: Home")
  end
end

function on_input(ctx,ev)
  if type(ev)~="table" then return true end
  if scr=="download" then return require("lib/download").input(ctx,ev,ui)
  elseif scr=="stream" then return require("lib/stream").input(ctx,ev,ui)
  elseif scr=="downloads" then return require("lib/downloads").input(ctx,ev,ui)
  elseif scr=="manga_list" or scr=="chapters" then return require("lib/browse").input(ctx,ev,ui,app,B,scr,W,H) end
  if ev.type=="key" then
    if ev.key=="back" then if ev.phase=="up" or not ev.phase then app.goBack(ctx) end; return true end
    if ev.phase=="down" or ev.phase=="hold" or not ev.phase then
      local isH=(scr=="home"); local rows=isH and hRows(ctx) or sRows(ctx); local cur=isH and sel or sSel
      if ev.key=="up" then cur=((cur-2)%#rows)+1
      elseif ev.key=="down" then cur=(cur%#rows)+1
      elseif ev.key=="ok" or ev.key=="right" or (not isH and ev.key=="left") then
        if isH then runHome(ctx,rows[cur].id) else togSet(ctx,rows[cur].id) end
        return true
      end
      if isH then sel=cur else sSel=cur end; ctx:invalidate()
    end
    return true
  elseif (ev.type=="pointer" or ev.type=="touch") and (ev.phase=="up" or not ev.phase) and ev.gesture=="tap" then
    if ev.y<=48 and ev.x>=W-104 then app.goBack(ctx); return true end
    local isH=(scr=="home"); local idx,r=ui.hitList(ev,H,isH and hRows(ctx) or sRows(ctx),isH and sel or sSel,62,68)
    if r then if isH then sel=idx; runHome(ctx,r.id) else sSel=idx; togSet(ctx,r.id) end end
  end
  return true
end
