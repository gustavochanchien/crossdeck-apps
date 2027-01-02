-- StripDeck Comics: CrossDeck-native xkcd reader with offline cache, alt-text & lockscreen
local SF,W,H = "comics.json",480,800
local fl,mn,mx,tn,ts,sf = math.floor,math.min,math.max,tonumber,tostring,string.format
local S,M,L,C,RT = "small","medium","large","center","right"
local D,scr,bsel,msel,altOn,bsy,sLn,rng = nil,"view",4,1,false,false,"",0xC031C501
local G,FG,BG,O,R = nil,1,0,{},{}

local function nrand() rng=(rng*1664525+1013904223)&0xFFFFFFFF; return rng end
local function tx(x,y,s,f,b,a,w,iv) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,a,iv and BG or FG,w; G:text(x,y,s,O) end
local function mw(s,f,b) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,nil,nil,nil; return G:measure(s,O) end
local function rr(x,y,w,h,r,f,t,iv) R.fill,R.thickness,R.color=f==1,t or 1,iv and BG or FG; G:round_rect(x,y,w,h,r,R) end
local function ln(a,b,c,d,t) R.fill,R.thickness,R.color=nil,t or 1,FG; G:line(a,b,c,d,R) end
local function isLk(x) local ok,v=pcall(function() return x.lockscreen and x.lockscreen:is_default() end); return ok and v==true end
local function toast(x,m) if x.dialog and x.dialog.toast then pcall(x.dialog.toast,x.dialog,m) end end

local function syncState(x)
  if not x or not D then return end
  if type(x.state)=="table" then
    x.state.cur,x.state.latest,x.state.favs,x.state.hist,x.state.dark,x.state.has_img = D.cur,D.latest,D.favs,D.hist,D.dark,D.has_img
  end
  if x.storage and x.json then
    local ok,raw = pcall(x.json.encode,D)
    if ok and type(raw)=="string" then x.storage:write(SF,raw) end
  end
end

local function loadState(x)
  local tbl
  if x.storage and x.json then
    local raw = x.storage:read(SF)
    if raw and #raw>0 then
      local ok,d = pcall(x.json.decode,raw)
      if ok and type(d)=="table" then tbl=d end
    end
  end
  if not tbl and type(x.state)=="table" and (x.state.cur or x.state.favs or x.state.hist) then tbl=x.state end
  D = {
    cur = tbl and type(tbl.cur)=="table" and tbl.cur or nil,
    latest = tbl and tn(tbl.latest) or 3000,
    favs = tbl and type(tbl.favs)=="table" and tbl.favs or {},
    hist = tbl and type(tbl.hist)=="table" and tbl.hist or {},
    dark = tbl and tbl.dark==true or false,
    has_img = tbl and tbl.has_img==true or false,
  }
end

local function isFav(num)
  if not num then return false end
  for _,f in ipairs(D.favs) do if f.n==num then return true end end
  return false
end

local function toggleFav(x)
  local c = D.cur; if not c or not c.num then toast(x,"Load a comic first"); return end
  for i,f in ipairs(D.favs) do
    if f.n==c.num then table.remove(D.favs,i); syncState(x); toast(x,"Removed #"..c.num); return end
  end
  table.insert(D.favs,1,{n=c.num,t=c.title or ""})
  while #D.favs>24 do D.favs[#D.favs]=nil end
  syncState(x); toast(x,"Saved #"..c.num)
end

local function pushHist(c)
  if not c or not c.num then return end
  for i,h in ipairs(D.hist) do if h.n==c.num then table.remove(D.hist,i); break end end
  table.insert(D.hist,1,{n=c.num,t=c.title or ""})
  while #D.hist>15 do D.hist[#D.hist]=nil end
end

local function ensureWifi(x)
  if not x.net then return false,"No network" end
  if x.net.keep_wifi then pcall(x.net.keep_wifi,x.net,180000) end
  if x.net.status then
    local ok,st = pcall(x.net.status,x.net)
    if ok and st and st.connected then return true end
  end
  if x.net.connect then
    local ok,c,rsn = pcall(x.net.connect,x.net,15000)
    if ok and c then
      if x.net.keep_wifi then pcall(x.net.keep_wifi,x.net,180000) end
      return true
    end
    return false, rsn=="no_saved_wifi" and "No saved Wi-Fi" or "Offline"
  end
  return true
end

local function getJson(x,url)
  local okw,ew = ensureWifi(x); if not okw then return nil,ew end
  if x.gc then x:gc() end
  local r
  local ok,ret = pcall(x.net.request,x.net,{url=url,method="GET",timeout_ms=12000},function(_,rp) r=rp end)
  if not r and ok and type(ret)=="table" then r=ret end
  if not r then return nil,"Request failed" end
  if r.error=="no_network" then return nil,"Offline" end
  if r.error=="low_memory" then return nil,"Low memory" end
  if not r.ok or tn(r.status)~=200 or not r.body or #r.body==0 then return nil,ts(r.error or ("HTTP "..ts(r.status or 0))) end
  if x.gc then x:gc() end
  local dok,d = pcall(x.json.decode,r.body); r=nil
  if not dok or type(d)~="table" then return nil,"Bad JSON" end
  return d
end

local function dlImage(x,url)
  if not url or #url==0 or not x.net or not x.net.download then return false end
  local done,okdl = false,false
  local ok,res = pcall(x.net.download,x.net,{url=url,dest="data:comic.img",timeout_ms=25000,label="Loading comic..."},function(_,rp)
    done=true; okdl=(rp==true) or (type(rp)=="table" and rp.ok~=false)
  end)
  if done then return okdl end
  if not ok then return false end
  return res==true or (type(res)=="table" and res.ok~=false)
end

local function runNet(x,msg,fn)
  if bsy then return end
  bsy,sLn = true,msg; x:invalidate()
  local function go()
    local ok,e = pcall(fn)
    if x.gc then x:gc() end
    bsy,sLn = false,""
    if not ok then toast(x,"Err: "..ts(e)) end
    x:invalidate()
  end
  if x.after then x:after(30,go) else go() end
end

local function fetchComic(x,num)
  local url = num and sf("https://xkcd.com/%d/info.0.json",num) or "https://xkcd.com/info.0.json"
  runNet(x,num and ("Loading #"..num.."...") or "Loading latest...",function()
    local d,e = getJson(x,url)
    if not d then toast(x,e or "Offline"); return end
    local n = tn(d.num); if not n then toast(x,"Invalid comic"); return end
    local y,mo,dy = tn(d.year),tn(d.month),tn(d.day)
    local dt = (y and mo and dy) and sf("%04d-%02d-%02d",y,mo,dy) or ""
    local c = {num=fl(n),title=ts(d.safe_title or d.title or ("Comic #"..fl(n))),alt=ts(d.alt or ""),img=ts(d.img or ""),date=dt}
    if not num or c.num>(D.latest or 0) then D.latest=c.num end
    D.cur = c
    pushHist(c)
    D.has_img = dlImage(x,c.img)
    altOn,scr,bsel = false,"view",4
    syncState(x)
  end)
end

local function stepComic(x,delta)
  if not D.cur or not D.cur.num then fetchComic(x,nil); return end
  local n = D.cur.num + delta
  if n==404 then n = n + delta end
  if n<1 then toast(x,"First comic"); return end
  if delta>0 and D.latest and n>D.latest then toast(x,"Latest comic"); return end
  fetchComic(x,n)
end

local function randComic(x)
  local top = mx(2,D.latest or 3000)
  local n = (nrand()%top)+1
  if n==404 then n=405 end
  fetchComic(x,n)
end

local function drawImg(x,g,ix,iy,iw,ih)
  if g and g.image_file then
    local ok,res = pcall(g.image_file,g,"data:comic.img",ix,iy,iw,ih)
    if ok and res then return true end
  end
  if x and x.canvas and x.canvas.image_file then
    local ok,res = pcall(x.canvas.image_file,x.canvas,"data:comic.img",ix,iy,iw,ih)
    if ok and res then return true end
  end
  return false
end

local function wrapBox(g,x,y,w,h,s,fn)
  if g.text_box then
    g:text_box(x,y,w,h,s,{font=fn or S,color=FG})
  else
    tx(x,y,s,fn or S,0,nil,w)
  end
end

function on_load(x)
  local d = x.device and x.device:display()
  if d and d.w and d.h then W,H=d.w,d.h end
  pcall(function() local s=(x.clock:millis()~(x.clock:now().epoch_sec or 0))&0xFFFFFFFF; if s~=0 then rng=s end end)
  loadState(x)
  if not D.cur and x.net then
    local ok,st = pcall(function() return x.net:status() end)
    if ok and st and st.connected then fetchComic(x,nil) end
  end
end

local function drawSub(x,g)
  local ttl = scr=="menu" and "StripDeck Menu" or (scr=="favs" and "Saved Favorites" or "Recent History")
  local bw = mw("< Back",S,1)+18
  rr(W-bw-14,10,bw,28,7,0,1); tx(W-bw-5,14,"< Back",S,1)
  tx(16,10,ttl,L,1,nil,W-bw-38); ln(14,46,W-14,46,2)
  local items
  if scr=="menu" then
    local lk = isLk(x)
    items = {
      {t="Jump to Comic #",s="Enter any xkcd number",p="JUMP"},
      {t="Saved Favorites",s=#D.favs.." bookmarked comics",p=ts(#D.favs)},
      {t="Recent History",s=#D.hist.." recently viewed",p=ts(#D.hist)},
      {t="Fetch Latest",s="Load newest xkcd strip",p="SYNC"},
      {t="Sleep Lockscreen",s=lk and "Shows cached comic" or "Off",p=lk and "ON" or "OFF",hi=lk},
      {t="Dark Mode",s="Invert paper & ink",p=D.dark and "DARK" or "LIGHT",hi=D.dark},
    }
  else
    local src = scr=="favs" and D.favs or D.hist
    items = {}
    for _,it in ipairs(src) do items[#items+1]={t="#"..it.n.." · "..it.t,s="Open comic",p="OPEN",num=it.n} end
  end
  if #items==0 then
    rr(16,80,W-32,120,10,0,1)
    tx(W//2,126,scr=="favs" and "No saved favorites yet." or "No recent history yet.",M,1,C)
  else
    msel = mx(1,mn(#items,msel))
    local vis = mx(1,(H-102)//58)
    local st = msel>vis and (msel-vis+1) or 1
    for i=st,mn(#items,st+vis-1) do
      local it,ry,on = items[i], 58+(i-st)*58, i==msel
      local iv,hi = on and D.dark, it.hi==true
      if on then
        R.fill,R.thickness,R.color = true,1,"light_gray"
        G:round_rect(14,ry,W-28,50,8,R)
      else
        rr(14,ry,W-28,50,8,0,1)
      end
      local pw = mw(it.p,S,1)+14
      rr(W-24-pw,ry+14,pw,22,6,hi and 1 or 0,1,iv)
      tx(W-17-pw,ry+15,it.p,S,1,nil,nil,hi~=iv)
      tx(24,ry+6,it.t,M,1,nil,W-64-pw,iv)
      tx(24,ry+29,it.s,S,0,nil,W-64-pw,iv)
    end
  end
  ln(14,H-34,W-14,H-34,1)
  tx(16,H-26,"Up/Down: Move · OK: Select · Back: Return",S,0,nil,W-32)
end

function on_draw(x,g)
  G = g; if g.size then W,H = g:size() end
  BG,FG = D.dark and 1 or 0, D.dark and 0 or 1
  g:clear(BG)
  if scr~="view" then drawSub(x,g); return end
  local c = D.cur
  local fav = c and isFav(c.num) or false
  local mLbl = fav and "★ Menu" or "Menu"
  local mw0 = mw(mLbl,S,1)+16
  rr(W-14-mw0,12,mw0,26,7,0,1); tx(W-14-mw0+8,15,mLbl,S,1)
  local hdr = c and sf("#%d · %s",c.num,c.title) or "StripDeck Comics"
  tx(16,12,hdr,M,1,nil,W-mw0-36)
  ln(14,48,W-14,48,2)

  local fx,fy,fw,fh = 14,58,W-28,H-168
  rr(fx,fy,fw,fh,10,0,1)
  if not c then
    tx(W//2,fy+fh//2-44,"StripDeck Comics",L,1,C)
    tx(W//2,fy+fh//2-6,"Clean e-ink xkcd reader",M,0,C)
    tx(W//2,fy+fh//2+30,"Press OK or tap here to fetch latest",S,0,C,fw-36)
  else
    local drawn = drawImg(x,g,fx+8,fy+8,fw-16,fh-16)
    if not drawn then
      tx(fx+18,fy+16,"xkcd #"..c.num,L,1)
      if #c.date>0 then tx(fx+fw-18,fy+22,c.date,S,0,RT) end
      tx(fx+18,fy+54,c.title,M,1,nil,fw-36)
      ln(fx+18,fy+86,fx+fw-18,fy+86,1)
      tx(fx+18,fy+96,"ALT-TEXT PREVIEW",S,1)
      wrapBox(g,fx+18,fy+122,fw-36,fh-168,#c.alt>0 and c.alt or "(No alt-text)",M)
      tx(fx+18,fy+fh-32,D.has_img and "Image cached: data:comic.img" or "Text view (offline or image unavailable)",S,0,nil,fw-36)
    end
  end

  local lbls = {"Prev","Next","Rand","Alt",fav and "Saved" or "Save"}
  local py,ph,gap = H-98,42,6
  local pw = (W-28-gap*4)//5
  for i=1,5 do
    local px,on = 14+(i-1)*(pw+gap), i==bsel
    if on then
      R.fill,R.thickness,R.color = true,1,"light_gray"
      G:round_rect(px,py,pw,ph,8,R)
      rr(px,py,pw,ph,8,0,2)
    else
      rr(px,py,pw,ph,8,0,1)
    end
    tx(px+pw//2,py+11,lbls[i],S,1,C,pw-6,on and D.dark)
  end

  ln(14,H-36,W-14,H-36,1)
  if #sLn>0 then
    rr(14,H-30,W-28,24,6,1,1); tx(22,H-28,sLn,S,1,nil,W-44,true)
  else
    tx(16,H-27,"L/R: Bar · OK: Alt/Run · Up: Menu · Back",S,0,nil,W-32)
  end

  if altOn and c then
    local mx0,my0,mw1,mh1 = 24,132,W-48,H-296
    rr(mx0+5,my0+5,mw1,mh1,12,1,1)
    rr(mx0,my0,mw1,mh1,12,1,1,true)
    rr(mx0,my0,mw1,mh1,12,0,3)
    tx(mx0+16,my0+14,sf("#%d · Alt-Text",c.num),M,1,nil,mw1-32)
    if #c.date>0 then tx(mx0+mw1-16,my0+18,c.date,S,0,RT) end
    ln(mx0+14,my0+46,mx0+mw1-14,my0+46,1)
    wrapBox(g,mx0+16,my0+58,mw1-32,mh1-100,#c.alt>0 and c.alt or "(No alt-text for this comic.)",M)
    ln(mx0+14,my0+mh1-36,mx0+mw1-14,my0+mh1-36,1)
    tx(W//2,my0+mh1-28,"OK / Back / Tap to close",S,1,C)
  end
end

local function runBar(x,i)
  if not D.cur and i~=3 then fetchComic(x,nil); return end
  if i==1 then stepComic(x,-1)
  elseif i==2 then stepComic(x,1)
  elseif i==3 then randComic(x)
  elseif i==4 then altOn = not altOn; x:invalidate()
  elseif i==5 then toggleFav(x); x:invalidate() end
end

local function runMenu(x,i)
  if scr=="menu" then
    if i==1 then
      if x.input and x.input.text then
        x.input:text({title="Jump to xkcd #",text=D.cur and ts(D.cur.num) or "",max_bytes=8},function(a,b)
          local c2 = type(a)=="table" and a or x
          local s = type(b)=="string" and b or (type(a)=="string" and a or "")
          local n = tn(s:match("%d+"))
          if n and n>=1 and n~=404 then fetchComic(c2,fl(n)) elseif n==404 then toast(c2,"#404 does not exist!") end
        end)
      end
    elseif i==2 then scr,msel="favs",1; x:invalidate()
    elseif i==3 then scr,msel="hist",1; x:invalidate()
    elseif i==4 then fetchComic(x,nil)
    elseif i==5 then
      syncState(x)
      if isLk(x) then if x.lockscreen then x.lockscreen:clear_default() end; toast(x,"Lockscreen OFF")
      else if x.lockscreen then x.lockscreen:set_default(3600) end; toast(x,"Lockscreen ON!") end
      x:invalidate()
    elseif i==6 then D.dark=not D.dark; syncState(x); x:invalidate() end
  else
    local src = scr=="favs" and D.favs or D.hist
    if src[i] then fetchComic(x,src[i].n) end
  end
end

function on_input(x,ev)
  if type(ev)~="table" or bsy then return true end
  local tap = (ev.type=="pointer" or ev.type=="touch") and (ev.gesture=="tap" or (ev.phase=="up" and (not ev.gesture or ev.gesture=="")))
  if ev.type=="key" then
    if ev.key=="back" then
      if ev.phase=="up" or not ev.phase then
        if altOn then altOn=false; x:invalidate(); return true end
        if scr=="favs" or scr=="hist" then scr,msel="menu",1; x:invalidate(); return true end
        if scr=="menu" then scr="view"; x:invalidate(); return true end
        syncState(x); x:quit(); return false
      end
      return true
    end
    if ev.phase=="up" then return true end
    if altOn then
      if ev.key=="ok" or ev.key=="down" then altOn=false; x:invalidate() end
      return true
    end
    if scr~="view" then
      local n = scr=="menu" and 6 or #(scr=="favs" and D.favs or D.hist)
      if ev.key=="up" or ev.key=="left" then if n>0 then msel=((msel-2)%n)+1 end; x:invalidate()
      elseif ev.key=="down" or ev.key=="right" then if n>0 then msel=(msel%n)+1 end; x:invalidate()
      elseif ev.key=="ok" and n>0 then runMenu(x,msel) end
      return true
    end
    if ev.key=="left" then bsel=((bsel-2)%5)+1; x:invalidate()
    elseif ev.key=="right" then bsel=(bsel%5)+1; x:invalidate()
    elseif ev.key=="up" then scr,msel="menu",1; x:invalidate()
    elseif ev.key=="ok" then runBar(x,bsel) end
    return true
  elseif tap then
    local tx0,ty0 = ev.x or 0, ev.y or 0
    if altOn then altOn=false; x:invalidate(); return true end
    if scr~="view" then
      if ty0<=46 and tx0>=W-120 then scr = scr=="menu" and "view" or "menu"; msel=1; x:invalidate(); return true end
      local n = scr=="menu" and 6 or #(scr=="favs" and D.favs or D.hist)
      local vis = mx(1,(H-102)//58)
      local st = msel>vis and (msel-vis+1) or 1
      local i = st + (ty0-58)//58
      if ty0>=58 and i>=1 and i<=n then msel=i; runMenu(x,i); return true end
      return true
    end
    if ty0<=48 and tx0>=W-120 then scr,msel="menu",1; x:invalidate(); return true end
    if ty0>=H-102 and ty0<=H-48 then
      local gap,pw = 6,(W-28-24)//5
      local i = (tx0-14)//(pw+gap)+1
      if i>=1 and i<=5 then bsel=i; runBar(x,i); return true end
    elseif ty0>=58 and ty0<=H-110 then
      if not D.cur then fetchComic(x,nil) else altOn=not altOn; x:invalidate() end
      return true
    end
  end
  return false
end

function on_leave(x) syncState(x) end
