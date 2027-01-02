-- FreeBooks: CrossDeck EPUB browser & downloader (lazy-loads lib/*).
local W,H=480,800
local fl,mn,mx,ts=math.floor,math.min,math.max,tostring
local S,M,L,RT="small","medium","large","right"
local O,R={},{}

local SRCS={
 {k="all",n="All Sources",t="ALL"},{k="gutenberg",n="Project Gutenberg",t="GUT"},
 {k="archive",n="Internet Archive",t="ARC"},{k="wikisource",n="Wikisource",t="WIKI"},
 {k="standard_ebooks",n="Standard Ebooks",t="SE"},
}
local GK={"all","fiction","non_fiction","curated"}

local A={
 scr="home",sel=1,gIdx=1,topics={},tBox={},lMode="popular",lTitle="",lWarn="",lPage=1,hasNext=false,
 books={},badges={},curB=nil,dSt=nil,dActs={},rPath="",rBytes=0,
 dlI={items={},complete=0,partial=0,total_bytes=0,free_mb=nil},sh=nil,shS=1,
}
local busy,bMsg,aQ,aCh,aTop,dRet,bSel,sawD,G=false,"","","popular",nil,"books",1,{},nil

local function tx(x,y,s,f,b,a,w,iv) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,a,iv and 0 or 1,w; G:text(x,y,ts(s or""),O) end
local function mw(s,f,b) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,nil,nil,nil; return G:measure(ts(s or""),O) end
local function rr(x,y,w,h,r,f,t,iv) R.fill,R.thickness,R.color=f==1,t or 1,iv and 0 or 1; G:round_rect(x,y,w,h,r,R) end
local function ln(a,b,c,d,t) R.fill,R.thickness,R.color=nil,t or 1,1; G:line(a,b,c,d,R) end
local function pill(x,y,s,f) local pw=mw(s,S,1)+14; rr(x,y,pw,22,6,f and 1 or 0,1); tx(x+7,y+1,s,S,1,nil,nil,f); return pw end
local function card(x,y,w,h,on) if on then R.fill,R.thickness,R.color=true,1,"light_gray"; G:round_rect(x,y,w,h,8,R) else rr(x,y,w,h,8,0,1) end end
local function dRow(ry,h,on,t1,t2,pv,hi,rW)
 card(14,ry,rW,h,on); local pw=0
 if pv and #pv>0 then pw=mw(pv,S,1)+14; pill(14+rW-pw-10,ry+fl((h-22)/2),pv,hi) end
 local tw=rW-pw-(pw>0 and 34 or 24)
 tx(26,ry+fl(h*0.14),t1,M,1,nil,tw); if t2 and #t2>0 then tx(26,ry+fl(h*0.56),t2,S,0,nil,tw) end
end
local function hdr(t,rL,bdg,hi)
 local bw=mw(rL,S,1)+18; local bx=W-bw-14; rr(bx,10,bw,28,7,0,1); tx(bx+9,14,rL,S,1); local mW=bx-22
 if bdg and #bdg>0 then local pw=mw(bdg,S,1)+14; local px=bx-pw-8; pill(px,13,bdg,hi); mW=px-22 end
 tx(16,10,t,L,1,nil,mx(60,mW)); ln(14,46,W-14,46,2)
end

local function gc(ctx) if ctx.gc then ctx:gc() end end
local function st(ctx)
 ctx.state=ctx.state or{}; local s=ctx.state
 if type(s.src)~="string" then s.src="all" end; if type(s.text_only)~="boolean" then s.text_only=false end
 if type(s.se_email)~="string" then s.se_email="" end; if type(s.starred)~="table" then s.starred={} end
 if type(s.last_q)~="string" then s.last_q="" end; return s
end
local function saveSt(ctx) if ctx.save_state then pcall(ctx.save_state,ctx) end end
local function sInfo(k) for _,v in ipairs(SRCS) do if v.k==k then return v end end; return SRCS[1] end
local function cycSrc(ctx,d)
 local s,i=st(ctx),1; for j,v in ipairs(SRCS) do if v.k==s.src then i=j; break end end
 s.src=SRCS[((i-1+d)%#SRCS)+1].k; saveSt(ctx); ctx:invalidate()
end
local function unV(ctx) if ctx.unload then pcall(ctx.unload,ctx,"lib/views") end end
local function withMod(ctx,name,fn)
 local ok,m=pcall(require,name); if not ok or type(m)~="table" then return false,"Load fail: "..name end
 local rok,r1,r2=pcall(fn,m); m=nil; if ctx.unload then pcall(ctx.unload,ctx,name) end; gc(ctx)
 if not rok then return false,ts(r1) end; return true,r1,r2
end
local function isStar(ctx,bk)
 if not bk then return false end
 for i,b in ipairs(st(ctx).starred) do if b.source==bk.source and ts(b.id)==ts(bk.id) then return true,i end end
end
local function togStar(ctx,bk)
 local s=st(ctx); local ok,i=isStar(ctx,bk)
 if ok then table.remove(s.starred,i); saveSt(ctx); ctx.dialog:toast("Removed star"); return end
 if #s.starred>=50 then table.remove(s.starred) end
 local c={}; for _,k in ipairs({"source","id","title","author","subject","lang","epub_url","no_images_url","year","downloads","size"}) do c[k]=bk[k] end
 table.insert(s.starred,1,c); saveSt(ctx); ctx.dialog:toast("Starred book")
end

local function scanDl(ctx) local ok,i=withMod(ctx,"lib/downloads",function(d) return d.scan(ctx) end); if ok and type(i)=="table" then A.dlI=i end end
local function scanBdg(ctx) local p=st(ctx).text_only; local ok,r=withMod(ctx,"lib/downloads",function(d) return d.annotate_list(ctx,A.books,p) end); A.badges=(ok and type(r)=="table") and r or{} end
local function buildDet(ctx)
 A.dActs={}; if not A.curB then return end
 local p,star=st(ctx).text_only,isStar(ctx,A.curB)
 local ok,ds,acts=withMod(ctx,"lib/downloads",function(d) return d.build_detail_actions(ctx,A.curB,star,p) end)
 A.dSt=(ok and type(ds)=="table") and ds or{state="none",path="",size=0,part_size=0}
 A.dActs=(ok and type(acts)=="table") and acts or{}; A.sel=mx(1,mn(#A.dActs,A.sel))
end
local function runAsync(ctx,msg,fn)
 if busy then return end; busy,bMsg=true,msg or"Working..."; ctx:invalidate()
 local function go()
  unV(ctx); gc(ctx); local ok,e=pcall(fn); busy,bMsg=false,""; gc(ctx)
  if not ok then ctx.dialog:toast("Error: "..ts(e)) end; ctx:invalidate()
 end
 if ctx.after then ctx:after(30,go) else go() end
end
local function loadTop(ctx)
 local gk=GK[A.gIdx]; local ok,ls=withMod(ctx,"lib/sources",function(sr) return sr.topics_for_group(gk) end)
 A.topics=(ok and type(ls)=="table") and ls or{}; A.sel=1
end
local function fetchPg(ctx,pg)
 local s=st(ctx); A.lPage=mx(1,pg or 1)
 local msg=A.lMode=="search" and("Searching: "..aQ) or(A.lMode=="topic" and aTop and("Loading "..aTop.label.."...") or"Loading books...")
 runAsync(ctx,msg,function()
  local ok,res,err=withMod(ctx,"lib/sources",function(sr)
   local stg=function(m) bMsg=m end
   if A.lMode=="search" then return sr.search(ctx,s.src,aQ,A.lPage,s.se_email,stg)
   elseif A.lMode=="topic" then return sr.fetch_topic(ctx,s.src,aTop,A.lPage,s.se_email,stg)
   else return sr.fetch_chart(ctx,s.src,aCh,A.lPage,s.se_email,stg) end
  end)
  if not ok or type(res)~="table" then ctx.dialog:toast(ts(err or res or"Fetch failed")); return end
  A.books,A.hasNext,A.lWarn=res.books or{},res.has_next==true,res.warning or""
  scanBdg(ctx); A.scr,A.sel="books",1; if #A.books==0 then ctx.dialog:toast("No matching EPUBs found") end
 end)
end
local function openDet(ctx,bk)
 bSel=A.sel; A.curB,A.scr,A.sel=bk,"detail",1; buildDet(ctx)
 if bk.source=="archive" and not bk.resolved then
  runAsync(ctx,"Resolving Archive EPUB...",function()
   local ok,rok,e=withMod(ctx,"lib/sources",function(sr) return sr.resolve_archive(ctx,A.curB) end)
   if not ok or not rok then ctx.dialog:toast(ts(e or"Using default Archive URL")) end; buildDet(ctx)
  end)
 else ctx:invalidate() end
end
local function startDl(ctx,bk,txtOnly,resm,ret)
 local s=st(ctx)
 if ctx.web and ctx.web.download and type(bk)=="table" then
  local useTxt=(txtOnly==true) and type(bk.no_images_url)=="string" and #bk.no_images_url>0
  local url=useTxt and bk.no_images_url or (bk.epub_url or"")
  if type(url)~="string" or url:sub(1,8)~="https://" then ctx.dialog:toast("No safe HTTPS EPUB URL available"); return end
  local okP,dest=withMod(ctx,"lib/downloads",function(d)
   if ctx.library and ctx.library.mkdir then pcall(ctx.library.mkdir,ctx.library,d.DIR) end
   local p=d.book_path(bk,useTxt)
   if resm==false then d.discard_partial(ctx,p) end
   return p
  end)
  if not okP or type(dest)~="string" then ctx.dialog:toast("Download path error"); return end
  local headers={Accept="application/epub+zip,application/octet-stream,*/*"}
  if bk.source=="standard_ebooks" and type(s.se_email)=="string" and #s.se_email>0 and ctx.base64 then
   headers.Authorization="Basic "..ctx.base64:encode(s.se_email..":")
  end
  local cb={}; for _,k in ipairs({"source","id","title","author","subject","lang","epub_url","no_images_url","year","downloads","size"}) do cb[k]=bk[k] end
  s._dl={bk=cb,ret=ret or"home"}
  local ok,err=ctx.web:download({
   tag="epub_dl",url=url,dest=dest,headers=headers,timeout_ms=45000,resume=(resm~=false),verify_zip=true,
   min_bytes=2048,max_bytes=33554432,reserve_mb=16,label="Downloading "..ts(bk.title or"EPUB"):sub(1,32),keep_wifi=false,
  })
  if not ok then s._dl=nil; ctx.dialog:toast("Busy: "..ts(err)) end
  return
 end
 runAsync(ctx,resm and"Resuming EPUB..."or"Downloading EPUB...",function()
  local ok,r=withMod(ctx,"lib/downloads",function(d) return d.download(ctx,bk,{text_only=txtOnly,resume=resm,se_email=s.se_email}) end)
  scanDl(ctx); scanBdg(ctx)
  if ok and type(r)=="table" and r.ok then A.rPath,A.rBytes,dRet,A.curB,A.scr,A.sel=r.path or"",r.bytes or 0,ret or"books",bk,"done",1
  else ctx.dialog:toast((type(r)=="table" and r.error) or ts(r or"Download failed")); if A.scr=="detail" then buildDet(ctx) end end
 end)
end

function on_web_result(ctx,res)
 local s=st(ctx); local dl=s._dl; s._dl=nil
 scanDl(ctx)
 if res and res.tag=="epub_dl" then
  if res.ok then
   A.rPath,A.rBytes,dRet,A.curB,A.scr,A.sel=res.path or"",fl(tonumber(res.bytes) or 0),(dl and dl.ret) or"home",dl and dl.bk,"done",1
  elseif res.cancelled then
   ctx.dialog:toast("Download paused (resumable)")
  else
   local code=tonumber(res.status) or 0
   local err=res.error
   if type(err)~="string" or #err==0 then
    err=(code==401 or code==403) and("Unauthorized (HTTP "..code..")") or(code>0 and("Download failed (HTTP "..code..")") or"Download interrupted — reopen to resume")
   end
   ctx.dialog:toast(err)
  end
  ctx:invalidate()
 end
end
local function openEpub(ctx,p)
 local ok,oOk,e=withMod(ctx,"lib/downloads",function(d) return d.open_book(ctx,p) end)
 if not ok or not oOk then ctx.dialog:toast(ts(e or oOk or"Could not open EPUB")) end
end

local UI={tx=tx,mw=mw,rr=rr,ln=ln,pill=pill,card=card,dRow=dRow,hdr=hdr,sInfo=sInfo,isStar=isStar}
local APP={
 cfg=function(c) return st(c) end,saveSt=saveSt,cycSrc=cycSrc,withMod=withMod,scanDl=scanDl,scanBdg=scanBdg,
 buildDet=buildDet,togStar=togStar,startDl=startDl,openEpub=openEpub,
 curB=function() return A.curB end,dSt=function() return A.dSt end,books=function() return A.books end,
}
local function appFor(ctx) APP.cfg=function(c) return st(c or ctx) end; return APP end

local function lGeom()
 local sc=A.scr
 if sc=="home" then return 98,76,6 elseif sc=="charts" then return 60,82,4
 elseif sc=="topics" then return 96,68,mx(1,fl((H-134)/68))
 elseif sc=="books" then local tp=#A.lWarn>0 and 86 or 58; return tp,78,mx(1,fl((H-tp-38)/78))
 elseif sc=="detail" then return 270,58,mx(1,fl((H-308)/58))
 elseif sc=="done" then return 440,66,2 elseif sc=="downloads" then return 58,70,mx(1,fl((H-96)/70))
 else return 58,74,4 end
end
local function rCnt()
 local sc=A.scr
 return sc=="home" and 6 or sc=="charts" and 4 or sc=="topics" and #A.topics or sc=="books" and #A.books
  or sc=="detail" and #A.dActs or sc=="done" and 2 or sc=="downloads" and #A.dlI.items or 4
end
function on_load(ctx) local d=ctx.device and ctx.device:display(); if d and d.w and d.h then W,H=d.w,d.h end; st(ctx); scanDl(ctx); gc(ctx) end
function on_leave(ctx) saveSt(ctx) end
function on_draw(ctx,g)
 G=g; W,H=g:size(); UI.W,UI.H=W,H; g:clear(0)
 local s,si=st(ctx),sInfo(st(ctx).src)
 local n=rCnt(); A.sel=n>0 and mx(1,mn(n,A.sel)) or 1
 local tp,rh,vis=lGeom(); local stI=A.sel>vis and(A.sel-vis+1) or 1
 local rW=W-(n>vis and 34 or 28)
 if A.scr=="home" then
  hdr("FreeBooks","Exit",si.t,false)
  rr(14,54,W-28,34,8,0,1); tx(24,62,"Source",S,1); tx(W-24,62,"<  "..si.n.."  >",S,1,RT,W-120)
  local dl=A.dlI
  local ds="/Books/FreeBooks/ · "..dl.complete.." EPUB"..(dl.complete==1 and""or"s")..(dl.partial>0 and(" · "..dl.partial.." part") or"")
  local rows={
   {"Search Books",#s.last_q>0 and('Last: "'..s.last_q..'"') or"Title, author or subject","FIND"},
   {"Popular Charts","Popular, Recent, Canon & Short","4"},
   {"Curated Topics","Fiction, Non-Fiction & Curated","20"},
   {"Starred Books","Saved offline reading list",ts(#s.starred)},
   {"Downloads",ds,dl.free_mb and(dl.free_mb.." MB") or ts(dl.complete),dl.partial>0},
   {"Settings",(#s.se_email>0 and"SE Patron ON"or"Standard Ebooks")..(s.text_only and" · Text-Only"or""),"SET"},
  }
  for i,r in ipairs(rows) do dRow(tp+(i-1)*rh,rh-8,i==A.sel,r[1],r[2],r[3],r[4],rW) end
 else
  A.tp,A.rh,A.vis,A.stI,A.rW,A.n,A.cfg=tp,rh,vis,stI,rW,n,s; require("lib/views").draw(ctx,g,UI,A)
 end
 ln(14,H-32,W-14,H-32,1)
 if busy then rr(14,H-29,W-28,25,6,1,1); tx(24,H-26,bMsg,S,1,nil,W-48,true)
 else
  local sc=A.scr
  local h=sc=="home" and"U/D: Move · L/R: Source · OK: Open · Back"
   or sc=="topics" and"U/D: Topic · L/R: Group · OK: Browse · Back"
   or(sc=="books" and A.lMode~="starred") and((A.lPage>1 and"< Prev · "or"").."L/R: Page"..(A.hasNext and" · Next >"or"").." · OK: Detail")
   or sc=="charts" and"U/D: Chart · L/R: Source · OK: Open · Back" or"U/D: Move · OK: Select · Back"
  tx(16,H-25,h,S,0,nil,W-32)
 end
end

local function goBack(ctx)
 if A.sh then A.sh=nil; ctx:invalidate(); return end
 local sc=A.scr
 if sc=="home" then saveSt(ctx); ctx:quit(); return end
 if sc=="done" then A.scr,A.sel=dRet,dRet=="books" and bSel or 1; if A.scr=="books" then scanBdg(ctx) end; ctx:invalidate(); return end
 if sc=="detail" then A.scr,A.sel="books",bSel; scanBdg(ctx); ctx:invalidate(); return end
 if sc=="books" then A.scr=A.lMode=="topic" and"topics"or(A.lMode=="popular" and"charts"or"home"); A.sel=1; if A.scr=="home" then unV(ctx) end; ctx:invalidate(); return end
 A.scr,A.sel="home",1; unV(ctx); scanDl(ctx); ctx:invalidate()
end

local function act(ctx)
 local s,sc=st(ctx),A.scr
 if sc=="home" then
  if A.sel==1 then
   ctx.input:text({title="Search ("..sInfo(s.src).t..")",text=s.last_q,max_bytes=80},function(c,q)
    q=type(q)=="string" and q:gsub("^%s+",""):gsub("%s+$","") or""; if #q==0 then return end
    st(c).last_q=q; saveSt(c); A.lMode,aQ,A.lTitle="search",q,"Search: "..q; fetchPg(c,1)
   end)
  elseif A.sel==2 then A.scr,A.sel="charts",1; ctx:invalidate()
  elseif A.sel==3 then A.scr,A.gIdx="topics",1; loadTop(ctx); ctx:invalidate()
  elseif A.sel==4 then A.lMode,A.lTitle,A.lWarn,A.hasNext,A.books="starred","Starred Books","",false,s.starred; scanBdg(ctx); A.scr,A.sel="books",1; ctx:invalidate()
  elseif A.sel==5 then scanDl(ctx); A.scr,A.sel="downloads",1; ctx:invalidate()
  elseif A.sel==6 then A.scr,A.sel="settings",1; ctx:invalidate() end
 elseif sc=="charts" then local c=require("lib/views").CHARTS[A.sel]; if c then A.lMode,aCh,A.lTitle="popular",c.id,c.t; fetchPg(ctx,1) end
 elseif sc=="topics" then local t=A.topics[A.sel]; if t then A.lMode,aTop,A.lTitle="topic",t,t.label; fetchPg(ctx,1) end
 elseif sc=="books" then if A.books[A.sel] then openDet(ctx,A.books[A.sel]) end
 elseif sc=="done" then if A.sel==1 then openEpub(ctx,A.rPath) else goBack(ctx) end
 else
  local V,ap=require("lib/views"),appFor(ctx)
  if sc=="detail" then V.act_detail(ctx,ap,A.dActs[A.sel])
  elseif sc=="downloads" then A.sh,A.shS=V.make_dl_sheet(ctx,ap,A.dlI.items[A.sel]),1; ctx:invalidate()
  elseif sc=="settings" then V.act_settings(ctx,ap,A.sel) end
 end
end

local function lr(ctx,d)
 local sc=A.scr
 if sc=="home" or sc=="charts" then cycSrc(ctx,d)
 elseif sc=="topics" then A.gIdx=((A.gIdx-1+d)%#GK)+1; loadTop(ctx); ctx:invalidate()
 elseif sc=="books" and A.lMode~="starred" then if d<0 and A.lPage>1 then fetchPg(ctx,A.lPage-1) elseif d>0 and A.hasNext then fetchPg(ctx,A.lPage+1) end
 elseif sc=="settings" then if A.sel==1 then cycSrc(ctx,d) elseif A.sel==2 then st(ctx).text_only=not st(ctx).text_only; saveSt(ctx); ctx:invalidate() end end
end

function on_input(ctx,ev)
 if type(ev)~="table" or busy then return true end
 if ev.type=="key" then
  local k,ph=ev.key,ev.phase
  if k=="back" then if ph=="up" or not ph then goBack(ctx) end; return true end
  if ph=="up" then if sawD[k] then sawD[k]=false; return true end
  elseif ph=="down" then sawD[k]=true elseif ph and ph~="hold" then return true end
  if A.sh then return require("lib/views").sheet_input(ctx,appFor(ctx),A,ev,W,H) end
  local n=rCnt()
  if k=="up" and n>0 then A.sel=((A.sel-2)%n)+1; ctx:invalidate()
  elseif k=="down" and n>0 then A.sel=(A.sel%n)+1; ctx:invalidate()
  elseif k=="left" then lr(ctx,-1) elseif k=="right" then lr(ctx,1) elseif k=="ok" then act(ctx) end; return true
 elseif ev.type=="pointer" or ev.type=="touch" then
  if ev.gesture=="swipe_left" and not A.sh then lr(ctx,1); return true end
  if ev.gesture=="swipe_right" and not A.sh then lr(ctx,-1); return true end
  if ev.gesture~="tap" then return false end
  if A.sh then return require("lib/views").sheet_input(ctx,appFor(ctx),A,ev,W,H) end
  local x,y=ev.x or 0,ev.y or 0
  if y<=46 and x>=W-104 then goBack(ctx); return true end
  if A.scr=="home" and y>=50 and y<=92 then cycSrc(ctx,x<W//2 and -1 or 1); return true end
  if A.scr=="topics" and y>=50 and y<=88 then
   for i,b in ipairs(A.tBox) do if x>=b.x and x<=b.x+b.w then A.gIdx=i; loadTop(ctx); ctx:invalidate(); return true end end; return true
  end
  if A.scr=="books" and A.lMode~="starred" and y>=H-36 then lr(ctx,x<W//2 and -1 or 1); return true end
  local tp,rh,vis=lGeom(); local n=rCnt()
  if n>0 and y>=tp and y<tp+vis*rh then
   local idx=(A.sel>vis and(A.sel-vis+1) or 1)+fl((y-tp)/rh); if idx>=1 and idx<=n then A.sel=idx; act(ctx); return true end
  end
 end
 return false
end
