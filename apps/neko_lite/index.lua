-- Neko-Lite thin router (~4 KB): keeps UI modules unloaded during MangaDex Wi-Fi/HTTPS calls
-- so ESP32-C3 has maximum contiguous SRAM for Wi-Fi + TLS.
local W,H,fl,ts=480,800,math.floor,tostring
local scr,sel,sSel="home",1,1
local netBusy,netMsg=false,""
local B={prevKind="popular",mList={},mTot=0,mOff=0,mQ="",lSel=1,curM=nil,cList={},cTot=0,cOff=0,cRsn=nil,cLoc={},cSel=1}

local app={}
local MODS={"lib/ui","lib/browse","lib/mangadex","lib/download","lib/stream","lib/downloads"}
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
      app.unload(c,"lib/browse","lib/ui")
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
      app.unload(c,"lib/browse","lib/ui")
      require("lib/browse").syncLocal(c,B); scr="chapters"; c:invalidate()
    end,
  })
end
function app.goBack(ctx)
  if scr=="home" then ctx:quit()
  elseif scr=="chapters" then scr="manga_list"; B.cList,B.cLoc={},{}; ctx:invalidate()
  else scr="home"; B.mList={}; app.unload(ctx,"lib/ui"); ctx:invalidate() end
end

local function runNet(ctx,msg,fn)
  if netBusy then return end
  netBusy,netMsg=true,msg
  ctx:invalidate()
  local function go()
    app.unload(ctx)
    local ok,err=pcall(fn)
    app.unload(ctx)
    netBusy,netMsg=false,""
    if not ok then ctx.dialog:toast("Error: "..ts(err)) end
    ctx:invalidate()
  end
  if ctx.after then ctx:after(30,go) else go() end
end

local MANGA_FILTER={result=true,total=true,data={{id=true,type=true,attributes={title=true,altTitles={{en=true}},year=true,status=true}}}}
local FEED_FILTER={result=true,total=true,data={{id=true,type=true,attributes={volume=true,chapter=true,title=true,pages=true,externalUrl=true}}}}
local MD_HDR={["User-Agent"]="CrossDeck-NekoLite/1.0",["Accept"]="application/json"}
local function urlEnc(ctx,s)
  if ctx.url and ctx.url.encode then return ctx.url:encode(ts(s)) end
  return ts(s):gsub("([^%w%-_%.~])",function(c) return string.format("%%%02X",c:byte()) end)
end
local function isUuid(id)
  return type(id)=="string" and #id==36 and id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")~=nil
end

function app.loadManga(ctx,kind,q,off)
  B.prevKind=kind
  if kind=="starred" then
    B.mList=ctx.state.starred; B.mTot=#B.mList; B.mOff=0; B.lSel=1
    scr="manga_list"; app.unload(ctx,"lib/browse","lib/ui"); ctx:invalidate(); return
  end
  local lb=(kind=="search") and ('Searching "'..q..'"...') or (kind=="latest" and "Loading latest..." or "Loading popular...")
  if ctx.web and ctx.web.fetch then
    local o=math.max(0,fl(tonumber(off) or 0))
    local url
    if kind=="search" then
      local sq=ts(q or ""):gsub("^%s+",""):gsub("%s+$","")
      url="https://api.mangadex.org/manga?limit=10&offset="..o.."&availableTranslatedLanguage%5B%5D=en&hasAvailableChapters=true&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive&order%5Brelevance%5D=desc&title="..urlEnc(ctx,sq)
    else
      local ord=(kind=="latest") and "order%5BlatestUploadedChapter%5D=desc" or "order%5BfollowedCount%5D=desc"
      url="https://api.mangadex.org/manga?limit=10&offset="..o.."&availableTranslatedLanguage%5B%5D=en&hasAvailableChapters=true&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive&"..ord
    end
    ctx.state._w={op="manga",kind=kind,q=q or "",off=o,prevScr=scr,sel=sel}
    local ok,err=ctx.web:fetch({
      tag="manga",url=url,headers=MD_HDR,json_filter=MANGA_FILTER,
      max_items=10,parse_json=true,timeout_ms=20000,label=lb,keep_wifi=false,
    })
    if not ok then ctx.state._w=nil; ctx.dialog:toast("Busy: "..ts(err)) end
    return
  end
  runNet(ctx,lb,function()
    local md=require("lib/mangadex")
    local res,err=(kind=="search") and md.search(ctx,q,off) or md.popular(ctx,off,kind)
    if not res then ctx.dialog:toast(err or "MangaDex error"); return end
    B.mList,B.mTot,B.mOff,B.mQ=res.items,res.total,res.offset,q or ""
    B.lSel=1; scr="manga_list"
  end)
end

function app.loadChapters(ctx,m,off)
  B.curM=m
  if ctx.web and ctx.web.fetch then
    if not m or not isUuid(m.id) then ctx.dialog:toast("Invalid manga ID"); return end
    local o=math.max(0,fl(tonumber(off) or 0))
    local ord=(ctx.state.settings.ch_order=="asc") and "asc" or "desc"
    local url="https://api.mangadex.org/manga/"..m.id.."/feed?translatedLanguage%5B%5D=en&includeEmptyPages=0&includeExternalUrl=0&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive&order%5Bchapter%5D="..ord.."&limit=15&offset="..o
    ctx.state._w={op="chapters",m=m,off=o,prevKind=B.prevKind,mQ=B.mQ,mOff=B.mOff,mTot=B.mTot,lSel=B.lSel,mList=B.mList,prevScr=scr}
    local ok,err=ctx.web:fetch({
      tag="chapters",url=url,headers=MD_HDR,json_filter=FEED_FILTER,
      max_items=15,parse_json=true,timeout_ms=20000,label="Loading chapters...",keep_wifi=false,
    })
    if not ok then ctx.state._w=nil; ctx.dialog:toast("Busy: "..ts(err)) end
    return
  end
  runNet(ctx,"Loading chapters...",function()
    local md=require("lib/mangadex")
    local res,err=md.chapters(ctx,m.id,off,ctx.state.settings.ch_order)
    if not res then ctx.dialog:toast(err or "Failed loading chapters"); return end
    B.cList,B.cTot,B.cOff,B.cRsn,B.cLoc=res.items,res.total,res.offset,res.reason,{}
    B.cSel=(#B.cList>0) and 2 or 1; scr="chapters"
  end)
end

function on_web_result(ctx,res)
  initState(ctx)
  local w=ctx.state._w
  ctx.state._w=nil
  local md=require("lib/mangadex")
  local err=md.formatWebErr(res)
  if err then
    md=nil; app.unload(ctx,"lib/ui")
    if w and w.prevScr=="home" then scr="home"; sel=w.sel or sel end
    ctx.dialog:toast(err)
    ctx:invalidate()
    return
  end
  local d=type(res.json)=="table" and res.json or nil
  if not d and type(res.body)=="string" and #res.body>0 then
    local ok,parsed=pcall(ctx.json.decode,res.body)
    if ok and type(parsed)=="table" then d=parsed end
  end
  if not d then
    md=nil; app.unload(ctx,"lib/ui")
    ctx.dialog:toast("Invalid MangaDex response")
    ctx:invalidate()
    return
  end
  if res.tag=="manga" and w then
    local parsed=md.parseMangaList(d,w.off)
    B.prevKind,B.mList,B.mTot,B.mOff,B.mQ=w.kind or "popular",parsed.items,parsed.total,parsed.offset,w.q or ""
    B.lSel=1; scr="manga_list"
  elseif res.tag=="chapters" and w then
    local parsed=md.parseChapters(d,w.off)
    B.curM=w.m; B.prevKind=w.prevKind or B.prevKind; B.mQ=w.mQ or ""; B.mOff=w.mOff or 0
    B.mTot=w.mTot or 0; B.lSel=w.lSel or 1; B.mList=type(w.mList)=="table" and w.mList or {}
    B.cList,B.cTot,B.cOff,B.cRsn,B.cLoc=parsed.items,parsed.total,parsed.offset,parsed.reason,{}
    B.cSel=(#B.cList>0) and 2 or 1; scr="chapters"
  end
  md=nil; d=nil; app.unload(ctx,"lib/browse","lib/ui")
  ctx:invalidate()
end

function app.runHome(ctx,id)
  if id=="search" then
    ctx.input:text({title="Search MangaDex",text=ctx.state.last_query or "",max_bytes=64},function(c,s)
      s=type(s)=="string" and s:gsub("^%s+",""):gsub("%s+$","") or ""; if #s==0 then return end
      c.state.last_query=s; app.saveSt(c); app.loadManga(c,"search",s,0)
    end)
  elseif id=="popular" or id=="latest" or id=="starred" then app.loadManga(ctx,id,"",0)
  elseif id=="downloads" then
    app.unload(ctx,"lib/downloads","lib/ui"); scr="downloads"
    require("lib/downloads").open(ctx,{onExit=function(c) app.unload(c,"lib/ui"); scr="home"; c:invalidate() end})
  elseif id=="settings" then sSel,scr=1,"settings"; app.unload(ctx,"lib/ui"); ctx:invalidate() end
end

function app.togSet(ctx,id)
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
  if netBusy then
    g:clear(0)
    local bw,bh=W-72,86; local bx,by=36,fl((H-bh)/2)
    g:round_rect(bx,by,bw,bh,12,{fill=true,color="light_gray"})
    g:round_rect(bx,by,bw,bh,12,{thickness=2,color=1})
    g:text(W/2,by+30,netMsg,{font="medium",bold=true,align="center",color=1,max_w=bw-24})
    return
  end
  local ui=require("lib/ui")
  if scr=="download" then require("lib/download").draw(ctx,g,ui); return
  elseif scr=="stream" then require("lib/stream").draw(ctx,g,ui); return
  elseif scr=="downloads" then require("lib/downloads").draw(ctx,g,ui); return
  elseif scr=="manga_list" or scr=="chapters" then
    local br=require("lib/browse")
    if scr=="chapters" and B.curM and #B.cList>0 and next(B.cLoc)==nil then br.syncLocal(ctx,B) end
    br.draw(ctx,g,ui,app,B,scr); return
  end
  sel,sSel=ui.drawMain(ctx,g,W,H,scr,sel,sSel)
end

function on_input(ctx,ev)
  if type(ev)~="table" then return true end
  if netBusy then return true end
  local ui=require("lib/ui")
  if scr=="download" then return require("lib/download").input(ctx,ev,ui)
  elseif scr=="stream" then return require("lib/stream").input(ctx,ev,ui)
  elseif scr=="downloads" then return require("lib/downloads").input(ctx,ev,ui)
  elseif scr=="manga_list" or scr=="chapters" then return require("lib/browse").input(ctx,ev,ui,app,B,scr,W,H) end
  local handled
  sel,sSel,handled=ui.inputMain(ctx,ev,W,H,scr,sel,sSel,app)
  return handled
end
