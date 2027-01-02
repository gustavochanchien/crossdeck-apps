-- Tactics Chess: CrossDeck-native e-ink chess tactics trainer with mate packs, hints & rating
local SF,W,H = "chess.json",480,800
local fl,mn,mx,tn,ts,sf = math.floor,math.min,math.max,tonumber,tostring,string.format
local S,M,L,C,RT = "small","medium","large","center","right"
local FILES = "abcdefgh"
local PACKS = {
  {f="mate1.txt", n="Mate in 1"},
  {f="mate2.txt", n="Mate in 2"},
  {f="tactics.txt", n="Tactics"},
}

local SQ,BX,BY = 52,32,126
local D,counts,puz,bd,me = nil,{},nil,{},"w"
local ply,cx,cy,sel,last,hintLv,mistakes,shown,done = 1,4,4,nil,nil,0,0,false,false
local menu,msel,msg = false,1,"Arrows: Move · OK: Select · Back: Menu"
local G,O,R,PTS = nil,{},{},{}
local SHAPES = {
  p={.24,.86,.76,.86,.72,.76,.62,.70,.57,.46,.43,.46,.38,.70,.28,.76},
  r={.20,.86,.80,.86,.76,.74,.68,.70,.68,.36,.76,.32,.76,.16,.64,.16,.64,.24,.56,.24,.56,.16,.44,.16,.44,.24,.36,.24,.36,.16,.24,.16,.24,.32,.32,.36,.32,.70,.24,.74},
  n={.22,.86,.78,.86,.75,.74,.68,.66,.74,.44,.68,.24,.52,.14,.46,.22,.36,.16,.34,.28,.20,.44,.25,.53,.40,.48,.48,.44,.40,.62,.26,.74},
  b={.22,.86,.78,.86,.72,.75,.62,.68,.67,.44,.50,.20,.33,.44,.38,.68,.28,.75},
  q={.22,.86,.78,.86,.73,.74,.82,.30,.64,.52,.50,.22,.36,.52,.18,.30,.27,.74},
  k={.22,.86,.78,.86,.74,.74,.80,.46,.66,.30,.50,.38,.34,.30,.20,.46,.26,.74},
}

local function tx(x,y,s,f,b,a,w,c) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,a,c==nil and 1 or c,w; G:text(x,y,s,O) end
local function mw(s,f,b) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,nil,nil,nil; return G:measure(s,O) end
local function rr(x,y,w,h,r,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:round_rect(x,y,w,h,r,R) end
local function rc(x,y,w,h,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:rect(x,y,w,h,R) end
local function ln(a,b,c,d,t,col) R.fill,R.thickness,R.color=nil,t or 1,col==nil and 1 or col; G:line(a,b,c,d,R) end
local function ci(x,y,r,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:circle(x,y,r,R) end
local function pg(pts,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:polygon(pts,R) end

local function syncState(x)
  if not x or not D then return end
  if type(x.state)=="table" then
    x.state.pack,x.state.rating,x.state.streak,x.state.best_streak,x.state.idx,x.state.solved = D.pack,D.rating,D.streak,D.best_streak,D.idx,D.solved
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
    if raw and #raw>0 then local ok,d=pcall(x.json.decode,raw); if ok and type(d)=="table" then tbl=d end end
  end
  if not tbl and type(x.state)=="table" and x.state.rating then tbl=x.state end
  local function g(t,k,d) return mx(d,tn(t and t[k]) or d) end
  D = {
    pack = mx(1,mn(3,tn(tbl and tbl.pack) or 1)),
    rating = mx(400,mn(2400,tn(tbl and tbl.rating) or 1200)),
    streak = g(tbl,"streak",0), best_streak = g(tbl,"best_streak",0),
    idx = {g(tbl and tbl.idx,1,1), g(tbl and tbl.idx,2,1), g(tbl and tbl.idx,3,1)},
    solved = {g(tbl and tbl.solved,1,0), g(tbl and tbl.solved,2,0), g(tbl and tbl.solved,3,0)},
  }
end

local function openPack(x,k)
  local pk = x.package or x.data; if not pk or not pk.open_text then return nil end
  local ok,r = pcall(pk.open_text,pk,PACKS[k].f,{max_line_bytes=256})
  return (ok and r and type(r)~="string") and r or nil
end

local function packCount(x,k)
  if counts[k] then return counts[k] end
  local r,n = openPack(x,k),0
  if r then
    while true do local ok,l=pcall(r.read_line,r); if not ok or l==nil then break end; if #l>0 then n=n+1 end end
    pcall(r.close,r)
  end
  counts[k]=n; return n
end

local function readPuzzle(x,k,idx)
  local r = openPack(x,k); if not r then return nil end
  local ln0
  for _=1,idx do local ok,l=pcall(r.read_line,r); if not ok or l==nil then ln0=nil; break end; ln0=l end
  pcall(r.close,r)
  if not ln0 then return nil end
  local fen,mv,th = ln0:match("^([^|]+)|([^|]+)|?(.*)$")
  if not fen or not mv then return nil end
  local mvs = {}
  for m in mv:gmatch("%S+") do mvs[#mvs+1]=m end
  return {fen=fen, moves=mvs, theme=(th and #th>0) and th or PACKS[k].n}
end

local function sqIdx(u) return (u:byte(2)-49)*8 + (u:byte(1)-96) end
local function idxUci(s) local f,r=(s-1)%8,(s-1)//8; return FILES:sub(f+1,f+1)..ts(r+1) end
local function isW(p) return p and p:upper()==p end
local function visToSq(vc,vr) return (me=="w" and (7-vr) or vr)*8 + (me=="w" and vc or (7-vc)) + 1 end
local function sqToVis(s) local f,r=(s-1)%8,(s-1)//8; return me=="w" and f or (7-f), me=="w" and (7-r) or r end

local function parseFen(fen)
  for i=1,64 do bd[i]=nil end
  local pos,sd = fen:match("^(%S+)%s+([wb])")
  me = sd or "w"
  local r,f = 8,1
  for ch in (pos or ""):gmatch(".") do
    if ch=="/" then r,f=r-1,1
    elseif ch:match("%d") then f=f+tn(ch)
    else bd[(r-1)*8+f]=ch; f=f+1 end
  end
end

local function applyUci(u)
  local a,b = sqIdx(u:sub(1,2)), sqIdx(u:sub(3,4))
  local p = bd[a]; if not p then return end
  local df = (b-1)%8 - (a-1)%8
  if p:lower()=="k" and math.abs(df)==2 then
    local rf,rt = df>0 and (a+3) or (a-4), df>0 and (a+1) or (a-1)
    bd[rt],bd[rf] = bd[rf],nil
  end
  if p:lower()=="p" and df~=0 and not bd[b] then bd[b+(isW(p) and -8 or 8)]=nil end
  bd[b],bd[a] = p,nil
  local pr = u:sub(5,5)
  if pr~="" then bd[b]=isW(p) and pr:upper() or pr:lower() end
  last = {a,b}
end

local function loadPuzzle(x,k,i)
  D.pack = k or D.pack
  local n = packCount(x,D.pack)
  if n==0 then puz,msg=nil,"No puzzles found in data/"; return end
  i = ((i-1)%n)+1; D.idx[D.pack]=i
  puz = readPuzzle(x,D.pack,i)
  if not puz then msg="Failed to read puzzle"; return end
  parseFen(puz.fen)
  ply,sel,last,hintLv,mistakes,shown,done = 1,nil,nil,0,0,false,false
  local s0 = puz.moves[1] and sqIdx(puz.moves[1]:sub(1,2))
  if s0 then cx,cy = sqToVis(s0) else cx,cy=4,4 end
  msg = (me=="w" and "White" or "Black").." to move · "..puz.theme
  syncState(x)
  if x.gc then x:gc() end
end

local function drawShape(list,x,y,wh,fi)
  local n = #list
  for i=1,n,2 do PTS[i],PTS[i+1]=x+fl(list[i]*SQ), y+fl(list[i+1]*SQ) end
  for i=n+1,#PTS do PTS[i]=nil end
  if not wh then pg(PTS,1,1,0) end
  pg(PTS,1,1,fi); pg(PTS,0,wh and 2 or 1,1)
end

local function drawPiece(p,x,y)
  local pl,wh = p:lower(), isW(p)
  local fi,ou,m = wh and 0 or 1, wh and 1 or 0, SQ
  local sh = SHAPES[pl]; if not sh then return end
  if pl=="k" then
    local cx0,cy0 = x+fl(.50*m), y+fl(.16*m)
    ln(cx0,cy0-6,cx0,cy0+7,3,1); ln(cx0-5,cy0-1,cx0+5,cy0-1,3,1)
  end
  drawShape(sh,x,y,wh,fi)
  if pl=="p" then
    local hx,hy,hr = x+fl(.50*m), y+fl(.31*m), fl(.15*m)
    if not wh then ci(hx,hy,hr+2,1,1,0) end
    ci(hx,hy,hr,1,1,fi); ci(hx,hy,hr,0,wh and 2 or 1,1)
  elseif pl=="r" and not wh then
    ln(x+fl(.33*m),y+fl(.40*m),x+fl(.67*m),y+fl(.40*m),2,0)
  elseif pl=="n" then
    ci(x+fl(.42*m),y+fl(.31*m),2,1,1,ou)
  elseif pl=="b" then
    local fx,fy,fr = x+fl(.50*m), y+fl(.14*m), fl(.06*m)
    ci(fx,fy,fr,1,1,fi); ci(fx,fy,fr,0,wh and 2 or 1,1)
    ln(x+fl(.44*m),y+fl(.42*m),x+fl(.56*m),y+fl(.54*m),2,ou)
    ln(x+fl(.56*m),y+fl(.42*m),x+fl(.44*m),y+fl(.54*m),2,ou)
  elseif pl=="q" then
    ci(x+fl(.18*m),y+fl(.26*m),3,1,1,fi); ci(x+fl(.18*m),y+fl(.26*m),3,0,1,1)
    ci(x+fl(.50*m),y+fl(.18*m),3,1,1,fi); ci(x+fl(.50*m),y+fl(.18*m),3,0,1,1)
    ci(x+fl(.82*m),y+fl(.26*m),3,1,1,fi); ci(x+fl(.82*m),y+fl(.26*m),3,0,1,1)
    if not wh then ln(x+fl(.32*m),y+fl(.73*m),x+fl(.68*m),y+fl(.73*m),2,0) end
  elseif pl=="k" and not wh then
    ln(x+fl(.50*m),y+fl(.44*m),x+fl(.50*m),y+fl(.66*m),2,0)
    ln(x+fl(.38*m),y+fl(.55*m),x+fl(.62*m),y+fl(.55*m),2,0)
  end
end

local function tryMove(x,fromSq,toSq)
  if not puz or done then return end
  local exp = puz.moves[ply]; if not exp then return end
  local u = idxUci(fromSq)..idxUci(toSq)
  if u == exp:sub(1,4) then
    applyUci(exp); ply = ply + 1; sel = nil; hintLv = 0
    if puz.moves[ply] then applyUci(puz.moves[ply]); ply = ply + 1 end
    if ply > #puz.moves then
      done = true
      D.solved[D.pack] = D.solved[D.pack] + 1
      local clean = (mistakes==0 and not shown)
      if clean then
        D.streak = D.streak + 1
        if D.streak > D.best_streak then D.best_streak = D.streak end
        D.rating = mn(2400, D.rating + 12)
        msg = "Solved! +12 ELO · OK for Next"
      else
        D.rating = mn(2400, D.rating + (shown and 0 or 4))
        msg = shown and "Solution shown · OK for Next" or "Solved! +4 ELO · OK for Next"
      end
      syncState(x)
    else
      msg = "Great move! Find the follow-up..."
    end
  else
    mistakes = mistakes + 1
    if mistakes == 1 then
      D.streak = 0
      D.rating = mx(400, D.rating - 8)
      syncState(x)
    end
    sel = nil
    msg = "Wrong move ("..u..") · Try again!"
  end
end

local function doHint(x)
  if not puz or done or not puz.moves[ply] then return end
  hintLv = mn(2, hintLv + 1)
  local s0 = sqIdx(puz.moves[ply]:sub(1,2))
  cx,cy = sqToVis(s0)
  sel = s0
  msg = hintLv==1 and ("Hint: Move piece on "..puz.moves[ply]:sub(1,2)) or ("Hint: Play "..puz.moves[ply]:sub(1,4))
  x:invalidate()
end

local function doShow(x)
  if not puz or done then return end
  shown = true; D.streak = 0
  while puz.moves[ply] do applyUci(puz.moves[ply]); ply = ply + 1 end
  done,sel,hintLv = true,nil,0
  msg = "Solution: "..table.concat(puz.moves," ").." · OK: Next"
  syncState(x); x:invalidate()
end

local function doSkip(x)
  D.streak = 0
  loadPuzzle(x, D.pack, D.idx[D.pack] + 1)
  x:invalidate()
end

local function doSwitchPack(x)
  local nk = (D.pack % #PACKS) + 1
  loadPuzzle(x, nk, D.idx[nk] or 1)
  x:invalidate()
end

function on_load(x)
  local d = x.device and x.device:display()
  if d and d.w and d.h then W,H=d.w,d.h end
  SQ = mn(54, (W-40)//8); BX = (W-SQ*8)//2
  loadState(x)
  loadPuzzle(x, D.pack, D.idx[D.pack])
end

function on_draw(x,g)
  G = g; if g.size then W,H=g:size() end
  g:clear(0)
  local mLbl = "Menu"
  local mw0 = mw(mLbl,S,1)+16
  rr(W-14-mw0,12,mw0,26,7,0,1); tx(W-14-mw0+8,15,mLbl,S,1)
  local rPill = "ELO "..D.rating
  local rw0 = mw(rPill,S,1)+14
  rr(W-22-mw0-rw0,12,rw0,26,7,1,1); tx(W-22-mw0-rw0+7,15,rPill,S,1,nil,nil,0)
  tx(16,10,"Tactics Chess",L,1,nil,W-mw0-rw0-40)

  local pk = PACKS[D.pack]
  local sub = sf("%s %d/%d · Streak %d (Best %d) · Solved %d",pk.n,D.idx[D.pack],packCount(x,D.pack),D.streak,D.best_streak,D.solved[D.pack])
  tx(16,46,sub,S,0,nil,W-32)
  ln(14,70,W-14,70,2)

  local sideLbl = done and "SOLVED" or (me=="w" and "WHITE TO MOVE" or "BLACK TO MOVE")
  local spw = mw(sideLbl,S,1)+14
  rr(16,80,spw,24,6,done and 1 or 0,2); tx(23,82,sideLbl,S,1,nil,nil,done and 0 or 1)
  tx(26+spw,82,puz and puz.theme or "",M,1,nil,W-42-spw)

  for vr=0,7 do for vc=0,7 do
    local s = visToSq(vc,vr)
    local px,py = BX+vc*SQ, BY+vr*SQ
    local darkSq = (((s-1)%8 + (s-1)//8) % 2) == 0
    if darkSq then
      if g.pattern_rect then g:pattern_rect(px,py,SQ,SQ,1)
      else rc(px+3,py+3,SQ-6,SQ-6,0,1,1) end
    end
    if bd[s] then drawPiece(bd[s],px,py) end
    if last and (s==last[1] or s==last[2]) then
      rc(px+1,py+1,10,3,1); rc(px+1,py+1,3,10,1)
      rc(px+SQ-11,py+SQ-4,10,3,1); rc(px+SQ-4,py+SQ-11,3,10,1)
    end
    if hintLv>=1 and puz and puz.moves[ply] then
      local hs,ht = sqIdx(puz.moves[ply]:sub(1,2)), sqIdx(puz.moves[ply]:sub(3,4))
      if s==hs or (hintLv>=2 and s==ht) then
        rc(px+3,py+3,SQ-6,SQ-6,0,2,1); ci(px+SQ-8,py+8,3,1,1,1)
      end
    end
    if sel==s then
      rc(px+2,py+2,SQ-4,SQ-4,0,3,1)
      rc(px+2,py+2,8,8,1); rc(px+SQ-10,py+2,8,8,1)
      rc(px+2,py+SQ-10,8,8,1); rc(px+SQ-10,py+SQ-10,8,8,1)
    end
    if not menu and vc==cx and vr==cy then
      rc(px+1,py+1,SQ-2,SQ-2,0,4,1)
    end
  end end
  rc(BX-2,BY-2,SQ*8+4,SQ*8+4,0,2,1)

  for k=0,7 do
    local fi = me=="w" and (k+1) or (8-k)
    local rk = me=="w" and (8-k) or (k+1)
    tx(BX+k*SQ+SQ//2, BY+SQ*8+5, FILES:sub(fi,fi), S, 1, C)
    tx(BX-14, BY+k*SQ+(SQ-18)//2, ts(rk), S, 1, C)
  end

  local sy = BY + SQ*8 + 34
  tx(W//2, sy, msg, S, done and 1 or 0, C, W-28)

  local by,bh,gap = H-96,42,8
  local bw = (W-28-gap*3)//4
  local btns = {"Hint","Solution","Skip",pk.n}
  for i=1,4 do
    local bx0 = 14+(i-1)*(bw+gap)
    rr(bx0,by,bw,bh,8,0,1)
    tx(bx0+bw//2,by+11,btns[i],S,1,C,bw-6)
  end

  ln(14,H-36,W-14,H-36,1)
  tx(16,H-27,"Arrows: Cursor · OK: Select/Move · Back: Deselect/Menu",S,0,nil,W-32)

  if menu then
    local items = {"Hint","Show Solution","Skip Puzzle","Switch Pack ("..pk.n..")","Resume","Exit App"}
    local mw1,mh1 = 310, 56 + #items*46 + 12
    local mx0,my0 = (W-mw1)//2, (H-mh1)//2
    rr(mx0+5,my0+5,mw1,mh1,12,1,1)
    rr(mx0,my0,mw1,mh1,12,1,1,0)
    rr(mx0,my0,mw1,mh1,12,0,3,1)
    tx(mx0+mw1//2,my0+14,"Tactics Menu",M,1,C)
    ln(mx0+14,my0+44,mx0+mw1-14,my0+44,1)
    for i,lbl in ipairs(items) do
      local ry,on = my0+52+(i-1)*46, i==msel
      if on then rr(mx0+16,ry,mw1-32,38,8,1,1,"light_gray") end
      rr(mx0+16,ry,mw1-32,38,8,0,on and 2 or 1,1)
      tx(mx0+mw1//2,ry+9,lbl,S,1,C,mw1-44,1)
    end
  end
end

local function selectSq(x,vc,vr)
  cx,cy = vc,vr
  if done then loadPuzzle(x,D.pack,D.idx[D.pack]+1); return end
  local s = visToSq(vc,vr)
  local p = bd[s]
  local own = p and ((me=="w" and isW(p)) or (me=="b" and not isW(p)))
  if not sel then
    if own then sel=s; msg="Selected "..idxUci(s).." · Pick target square"
    else msg="Select a "..(me=="w" and "White" or "Black").." piece" end
  elseif sel==s then
    sel=nil; msg="Deselected"
  elseif own then
    sel=s; msg="Selected "..idxUci(s).." · Pick target square"
  else
    tryMove(x,sel,s)
  end
end

local function runMenu(x,i)
  menu = false
  if i==1 then doHint(x)
  elseif i==2 then doShow(x)
  elseif i==3 then doSkip(x)
  elseif i==4 then doSwitchPack(x)
  elseif i==5 then x:invalidate()
  elseif i==6 then syncState(x); x:quit() end
end

function on_input(x,ev)
  if type(ev)~="table" then return false end
  local tap = (ev.type=="pointer" or ev.type=="touch") and (ev.gesture=="tap" or (ev.phase=="up" and (not ev.gesture or ev.gesture=="")))
  if ev.type=="key" then
    if ev.key=="back" then
      if ev.phase=="up" or not ev.phase then
        if menu then menu=false; x:invalidate(); return true end
        if sel then sel=nil; msg="Deselected"; x:invalidate(); return true end
        menu,msel = true,1; x:invalidate(); return true
      end
      return true
    end
    if ev.phase=="up" then return true end
    if menu then
      if ev.key=="up" or ev.key=="left" then msel=((msel-2)%6)+1; x:invalidate()
      elseif ev.key=="down" or ev.key=="right" then msel=(msel%6)+1; x:invalidate()
      elseif ev.key=="ok" then runMenu(x,msel) end
      return true
    end
    if ev.key=="left" then cx=(cx-1)%8
    elseif ev.key=="right" then cx=(cx+1)%8
    elseif ev.key=="up" then cy=(cy-1)%8
    elseif ev.key=="down" then cy=(cy+1)%8
    elseif ev.key=="ok" then selectSq(x,cx,cy) end
    x:invalidate(); return true
  elseif tap then
    local tx0,ty0 = ev.x or 0, ev.y or 0
    if menu then
      local mw1,mh1 = 310, 56 + 6*46 + 12
      local mx0,my0 = (W-mw1)//2, (H-mh1)//2
      if tx0>=mx0+16 and tx0<=mx0+mw1-16 and ty0>=my0+52 and ty0<my0+52+6*46 then
        local i = (ty0-(my0+52))//46 + 1
        if i>=1 and i<=6 then msel=i; runMenu(x,i); return true end
      else menu=false; x:invalidate(); return true end
    end
    if ty0<=48 and tx0>=W-90 then menu,msel=true,1; x:invalidate(); return true end
    if tx0>=BX and tx0<BX+SQ*8 and ty0>=BY and ty0<BY+SQ*8 then
      selectSq(x,(tx0-BX)//SQ,(ty0-BY)//SQ); x:invalidate(); return true
    end
    local by,gap,bw = H-96,8,(W-28-24)//4
    if ty0>=by and ty0<=by+42 then
      local i = (tx0-14)//(bw+gap)+1
      if i==1 then doHint(x) elseif i==2 then doShow(x) elseif i==3 then doSkip(x) elseif i==4 then doSwitchPack(x) end
      return true
    end
  end
  return false
end

function on_leave(x) syncState(x) end
