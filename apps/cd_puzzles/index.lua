-- GridBox Puzzles: CrossDeck-native Lights Out (with GF(2) solver hint) & Slide Puzzle (3x3-5x5)
local SF,W,H = "puzzles.json",480,800
local fl,mn,mx,tn,ts,sf = math.floor,math.min,math.max,tonumber,tostring,string.format
local S,M,L,C,RT = "small","medium","large","center","right"
local LO_SZ,SP_SZ = {4,5}, {3,4,5}

local rng = 0x681DB0C5
local mode = "lo" -- "lo" = Lights Out, "sp" = Slide Puzzle
local loSz,spSz = 4,4
local loBits,loMoves,loPar,loWon,loHint = 0,0,0,false,nil
local sp,spMoves,spSec,spWon = {},0,0,false
local cx,cy,focus,bsel = 0,0,"board",1
local msg = "Arrows: Move · OK: Toggle · Down: Menu"
local D = nil
local G,O,R,MAT,PIV,FREE = nil,{},{},{},{},{}

local function nrand() rng=(rng*1664525+1013904223)&0xFFFFFFFF; return rng end
local function fmtt(s) s=mx(0,s or 0); return sf("%02d:%02d",s//60,s%60) end
local function popcnt(v) local c=0; while v~=0 do v=v&(v-1); c=c+1 end; return c end
local function tx(x,y,s,f,b,a,w,c) O.font,O.bold,O.align,O.color,O.max_w=f or S,b==1,a,c==nil and 1 or c,w; G:text(x,y,s,O) end
local function rr(x,y,w,h,r,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:round_rect(x,y,w,h,r,R) end
local function rc(x,y,w,h,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:rect(x,y,w,h,R) end
local function ln(a,b,c,d,t) R.fill,R.thickness,R.color=nil,t or 1,1; G:line(a,b,c,d,R) end
local function ci(x,y,r,f,t,c) R.fill,R.thickness,R.color=f==1,t or 1,c==nil and 1 or c; G:circle(x,y,r,R) end

local function syncState(x)
  if not x or not D then return end
  local st = {mode=mode,loSz=loSz,spSz=spSz,loBest=D.loBest,spBestM=D.spBestM,spBestT=D.spBestT}
  if type(x.state)=="table" then for k,v in pairs(st) do x.state[k]=v end end
  if x.storage and x.json then local ok,raw=pcall(x.json.encode,st); if ok and type(raw)=="string" then x.storage:write(SF,raw) end end
  if x.gc then x:gc() end
end

local function loadState(x)
  local tbl
  if x.storage and x.json then
    local raw = x.storage:read(SF)
    if raw and #raw>0 then local ok,d=pcall(x.json.decode,raw); if ok and type(d)=="table" then tbl=d end end
  end
  if not tbl and type(x.state)=="table" and x.state.loBest then tbl=x.state end
  local function g(t,k) return tn(t and t[k]) or 0 end
  D = {
    loBest = {["4"]=g(tbl and tbl.loBest,"4"), ["5"]=g(tbl and tbl.loBest,"5")},
    spBestM = {["3"]=g(tbl and tbl.spBestM,"3"), ["4"]=g(tbl and tbl.spBestM,"4"), ["5"]=g(tbl and tbl.spBestM,"5")},
    spBestT = {["3"]=g(tbl and tbl.spBestT,"3"), ["4"]=g(tbl and tbl.spBestT,"4"), ["5"]=g(tbl and tbl.spBestT,"5")},
  }
  if tbl then
    if tbl.mode=="sp" then mode="sp" end
    if tbl.loSz==4 or tbl.loSz==5 then loSz=tbl.loSz end
    if tbl.spSz==3 or tbl.spSz==4 or tbl.spSz==5 then spSz=tbl.spSz end
  end
end

-- Exact GF(2) Lights Out toggle & optimal Gaussian Elimination solver (handles rank-deficient 4x4 & 5x5!)
local function loMask(r,c,sz)
  local m = 1 << (r*sz + c)
  if r>0 then m = m | (1 << ((r-1)*sz + c)) end
  if r<sz-1 then m = m | (1 << ((r+1)*sz + c)) end
  if c>0 then m = m | (1 << (r*sz + c - 1)) end
  if c<sz-1 then m = m | (1 << (r*sz + c + 1)) end
  return m
end

local function loSolve(bits,sz)
  local n,nf = sz*sz, 0
  for i=0,n-1 do
    local r,c = i//sz, i%sz
    MAT[i+1] = loMask(r,c,sz) | (((bits>>i)&1) << n)
  end
  local row = 1
  for col=0,n-1 do
    local f = nil
    for r=row,n do if ((MAT[r]>>col)&1)==1 then f=r; break end end
    if f then
      MAT[row],MAT[f] = MAT[f],MAT[row]
      for r=1,n do if r~=row and ((MAT[r]>>col)&1)==1 then MAT[r]=MAT[r]~MAT[row] end end
      PIV[row] = col; row = row + 1
    else
      nf = nf + 1; FREE[nf] = col
    end
  end
  for r=row,n do if ((MAT[r]>>n)&1)==1 then return nil end end
  local bestSol,bestCnt = nil,999
  for mask=0,(1<<nf)-1 do
    local sol = 0
    for k=1,nf do if ((mask>>(k-1))&1)==1 then sol = sol | (1 << FREE[k]) end end
    for r=row-1,1,-1 do
      local rhs = (MAT[r]>>n)&1
      local v = MAT[r] & ((1<<n)-1)
      local par = popcnt(v & sol) & 1
      if (rhs ~ par)==1 then sol = sol | (1 << PIV[r]) end
    end
    local cnt = popcnt(sol)
    if cnt < bestCnt then bestCnt,bestSol = cnt,sol end
  end
  return bestSol,bestCnt
end

local function newLo()
  local n = loSz*loSz
  local pool = {}
  for i=0,n-1 do pool[i+1]=i end
  for i=n,2,-1 do local j=(nrand()%i)+1; pool[i],pool[j]=pool[j],pool[i] end
  local k = loSz==4 and (6 + nrand()%4) or (8 + nrand()%5)
  loBits = 0
  for i=1,k do loBits = loBits ~ loMask(pool[i]//loSz, pool[i]%loSz, loSz) end
  if popcnt(loBits)<3 then loBits = loBits ~ loMask(0,0,loSz) ~ loMask(loSz-1,loSz-1,loSz) end
  local _,par = loSolve(loBits,loSz)
  loPar,loMoves,loWon,loHint = par or k, 0, false, nil
  cx,cy,focus = loSz//2, loSz//2, "board"
  msg = sf("Lights Out %dx%d · Par %d · OK: Toggle",loSz,loSz,loPar)
end

local function pressLo(x,r,c)
  if loWon then newLo(); return end
  loBits = loBits ~ loMask(r,c,loSz)
  loMoves = loMoves + 1; loHint = nil
  if loBits==0 then
    loWon = true
    local k = ts(loSz)
    if D.loBest[k]==0 or loMoves<D.loBest[k] then
      D.loBest[k] = loMoves; msg = sf("Cleared in %d moves! New Best! OK: New",loMoves)
    else msg = sf("Cleared in %d moves (Par %d)! OK: New",loMoves,loPar) end
    syncState(x)
  else
    msg = sf("%d lights left · Moves %d (Par %d)",popcnt(loBits),loMoves,loPar)
  end
end

local function hintLo()
  if loWon then return end
  local sol,cnt = loSolve(loBits,loSz)
  if not sol or sol==0 then msg="Already solved!"; return end
  local pick = nil
  local curBit = cy*loSz + cx
  if ((sol>>curBit)&1)==1 then pick = curBit
  else for i=0,loSz*loSz-1 do if ((sol>>i)&1)==1 then pick=i; break end end end
  if pick then
    loHint = pick; cx,cy = pick%loSz, pick//loSz
    msg = sf("Hint: Press R%d C%d (%d moves to clear)",cy+1,cx+1,cnt)
  end
end

-- Guaranteed-solvable Slide Puzzle (Fisher-Yates + exact parity check)
local function spSolved(a,n)
  for i=1,n-1 do if a[i]~=i then return false end end
  return a[n]==0
end

local function spSolvable(a,sz)
  local n,inv,bi = sz*sz,0,1
  for i=1,n do
    if a[i]==0 then bi=i
    else for j=i+1,n do if a[j]~=0 and a[i]>a[j] then inv=inv+1 end end end
  end
  if sz%2==1 then return (inv%2)==0 end
  local rowFromBot = sz - ((bi-1)//sz)
  return ((inv + rowFromBot) % 2) == 1
end

local function newSp()
  local n = spSz*spSz
  sp = {}
  for i=1,n-1 do sp[i]=i end; sp[n]=0
  for i=n,2,-1 do local j=(nrand()%i)+1; sp[i],sp[j]=sp[j],sp[i] end
  if not spSolvable(sp,spSz) then
    local a,b = sp[1]~=0 and 1 or 3, sp[2]~=0 and 2 or 3
    if a==b then b=4 end
    sp[a],sp[b] = sp[b],sp[a]
  end
  if spSolved(sp,n) then
    sp[1],sp[2],sp[3],sp[4] = sp[2],sp[1],sp[4],sp[3]
  end
  spMoves,spSec,spWon,focus = 0,0,false,"board"
  msg = sf("Slide %dx%d · Arrows slide tiles · OK: Menu",spSz,spSz)
end

local function findBlank()
  for i=1,spSz*spSz do if sp[i]==0 then return (i-1)//spSz, (i-1)%spSz, i end end
  return spSz-1, spSz-1, spSz*spSz
end

local function checkSpWin(x)
  if not spSolved(sp,spSz*spSz) then return end
  spWon = true
  local k,nb = ts(spSz),false
  if D.spBestM[k]==0 or spMoves<D.spBestM[k] then D.spBestM[k]=spMoves; nb=true end
  if D.spBestT[k]==0 or spSec<D.spBestT[k] then D.spBestT[k]=spSec; nb=true end
  msg = sf("Solved in %d moves (%s)!%s OK: New",spMoves,fmtt(spSec),nb and " New Best!" or "")
  syncState(x)
end

local function slideDir(x,dr,dc)
  if spWon then return false end
  local br,bc,bi = findBlank()
  -- Direction is tile movement direction: e.g. Left (dc=-1) moves tile at bc+1 into bc
  local tr,tc = br - dr, bc - dc
  if tr<0 or tr>=spSz or tc<0 or tc>=spSz then return false end
  local ti = tr*spSz + tc + 1
  sp[bi],sp[ti] = sp[ti],0
  spMoves = spMoves + 1
  msg = sf("Moves %d · Time %s",spMoves,fmtt(spSec))
  checkSpWin(x)
  return true
end

local function tapSpTile(x,r,c)
  if spWon then newSp(); return end
  local br,bc = findBlank()
  if (r~=br and c~=bc) or (r==br and c==bc) then return end
  local dr,dc = r==br and 0 or (r>br and 1 or -1), c==bc and 0 or (c>bc and 1 or -1)
  while br~=r or bc~=c do
    local nr,nc = br+dr, bc+dc
    sp[br*spSz+bc+1],sp[nr*spSz+nc+1] = sp[nr*spSz+nc+1],0
    br,bc,spMoves = nr,nc,spMoves+1
  end
  msg = sf("Moves %d · Time %s",spMoves,fmtt(spSec))
  checkSpWin(x)
end

-- Expose solver globally for verification & testability without bloating memory
_G.gridbox_solve_lo = loSolve

function on_load(x)
  local d = x.device and x.device:display()
  if d and d.w and d.h then W,H=d.w,d.h end
  pcall(function() local s=(x.clock:millis()~(x.clock:now().epoch_sec or 0))&0xFFFFFFFF; if s~=0 then rng=s end end)
  loadState(x)
  newLo(); newSp(); syncState(x)
  if x.set_tick then x:set_tick(1000) end
end

function on_tick(x)
  if mode=="sp" and not spWon and spMoves>0 then
    spSec = spSec + 1
    if spSec%5==0 then x:invalidate() end
  end
end

local function boardGeom()
  local sz = mode=="lo" and loSz or spSz
  local pad = 10
  local bw = mn(W-36, 430)
  local cs = (bw - (sz-1)*pad) // sz
  local tot = cs*sz + (sz-1)*pad
  return (W-tot)//2, 186, cs, pad, sz
end

function on_draw(x,g)
  G = g; if g.size then W,H=g:size() end
  g:clear(0)
  tx(16,10,"GridBox Puzzles",L,1)
  local statPill = mode=="lo" and sf("MOVES %d",loMoves) or sf("%s · %d",fmtt(spSec),spMoves)
  rr(W-132,12,116,28,7,0,2); tx(W-74,16,statPill,S,1,C)
  ln(14,48,W-14,48,2)

  -- Segmented mode switcher (y=58..94)
  local sw = (W-28)//2
  rr(14,58,W-28,36,8,0,2)
  if mode=="lo" then rr(16,60,sw-2,32,6,1,1,"light_gray") end
  rr(16,60,sw-2,32,6,0,mode=="lo" and 2 or 1,1)
  tx(16+(sw-2)//2,66,"Lights Out",S,mode=="lo" and 1 or 0,C,nil,1)
  if mode=="sp" then rr(14+sw,60,sw-2,32,6,1,1,"light_gray") end
  rr(14+sw,60,sw-2,32,6,0,mode=="sp" and 2 or 1,1)
  tx(14+sw+(sw-2)//2,66,"Slide Puzzle",S,mode=="sp" and 1 or 0,C,nil,1)

  -- Size selector + Best stats row (y=104..136)
  local szs = mode=="lo" and LO_SZ or SP_SZ
  local curSz = mode=="lo" and loSz or spSz
  for i,s in ipairs(szs) do
    local px,on = 14+(i-1)*64, s==curSz
    if on then rr(px,104,56,28,6,1,1,"light_gray") end
    rr(px,104,56,28,6,0,on and 2 or 1,1)
    tx(px+28,108,sf("%dx%d",s,s),S,1,C,nil,1)
  end
  local bestTxt
  if mode=="lo" then
    local b = D.loBest[ts(loSz)] or 0
    bestTxt = b>0 and sf("Par %d · Best %d",loPar,b) or sf("Par %d · Lights %d",loPar,popcnt(loBits))
  else
    local bm,bt = D.spBestM[ts(spSz)] or 0, D.spBestT[ts(spSz)] or 0
    bestTxt = bm>0 and sf("Best %d mv · %s",bm,fmtt(bt)) or "No best yet"
  end
  tx(W-16,109,bestTxt,S,1,RT)
  ln(14,144,W-14,144,1)

  local bx,by,cs,pad,sz = boardGeom()
  if mode=="lo" then
    for r=0,sz-1 do for c=0,sz-1 do
      local idx,px,py = r*sz+c, bx+c*(cs+pad), by+r*(cs+pad)
      local lit = ((loBits>>idx)&1)==1
      if lit then rr(px,py,cs,cs,10,1,1,1); ci(px+16,py+16,4,1,1,0); rr(px+10,py+10,cs-20,cs-20,6,0,1,0)
      else rr(px,py,cs,cs,10,0,1,1); ci(px+cs//2,py+cs//2,2,1,1,1) end
      if loHint==idx then
        local hc = lit and 0 or 1
        rc(px+6,py+6,14,4,1,1,hc); rc(px+6,py+6,4,14,1,1,hc)
        rc(px+cs-20,py+cs-10,14,4,1,1,hc); rc(px+cs-10,py+cs-20,4,14,1,1,hc)
        tx(px+cs//2,py+(cs-20)//2,"*",M,1,C,nil,hc)
      end
      if focus=="board" and r==cy and c==cx then
        if lit then rr(px+3,py+3,cs-6,cs-6,8,0,3,0) else rr(px+2,py+2,cs-4,cs-4,9,0,4,1) end
      end
    end end
  else
    for r=0,sz-1 do for c=0,sz-1 do
      local idx,px,py = r*sz+c+1, bx+c*(cs+pad), by+r*(cs+pad)
      local v = sp[idx]
      if v==0 then
        if g.pattern_rect then g:pattern_rect(px+4,py+4,cs-8,cs-8,1) end; rr(px,py,cs,cs,10,0,1,1)
      else
        local ok = (v==idx)
        rr(px,py,cs,cs,10,0,ok and 3 or 2,1)
        if ok then ci(px+cs-11,py+11,3,1,1,1) end
        tx(px+cs//2,py+(cs-(sz<=4 and 30 or 24))//2,ts(v),sz<=4 and L or M,1,C)
      end
    end end
  end

  local my = by + sz*cs + (sz-1)*pad + 20
  tx(W//2, my, msg, S, (mode=="lo" and loWon or spWon) and 1 or 0, C, W-28)

  local pills = mode=="lo" and {"Hint","New","Size","Slide"} or {"New","Size","Lights Out"}
  local nP = #pills
  local py,gap = H-96,8
  local pw = (W-28-gap*(nP-1))//nP
  for i=1,nP do
    local px,on = 14+(i-1)*(pw+gap), focus=="bar" and bsel==i
    if on then rr(px,py,pw,42,8,1,1,"light_gray") end
    rr(px,py,pw,42,8,0,on and 2 or 1,1)
    tx(px+pw//2,py+11,pills[i],S,1,C,pw-6,1)
  end

  ln(14,H-36,W-14,H-36,1)
  tx(16,H-27,mode=="lo" and "Arrows: Cursor · OK: Toggle · Down: Menu · Back" or "Arrows: Slide Tile · OK: Menu · Back",S,0,nil,W-32)
end

local function switchMode(x,nm)
  if mode==nm then return end
  mode,focus,bsel = nm,"board",1
  msg = mode=="lo" and sf("Lights Out %dx%d · Par %d · OK: Toggle",loSz,loSz,loPar) or sf("Slide %dx%d · Arrows slide tiles · OK: Menu",spSz,spSz)
  syncState(x)
end

local function cycleSize(x)
  if mode=="lo" then loSz = loSz==4 and 5 or 4; newLo()
  else spSz = spSz==3 and 4 or (spSz==4 and 5 or 3); newSp() end
  syncState(x)
end

local function runBar(x,i)
  if mode=="lo" then
    if i==1 then hintLo(); focus="board"
    elseif i==2 then newLo()
    elseif i==3 then cycleSize(x)
    else switchMode(x,"sp") end
  else
    if i==1 then newSp()
    elseif i==2 then cycleSize(x)
    else switchMode(x,"lo") end
  end
end

function on_input(x,ev)
  if type(ev)~="table" then return false end
  local tap = (ev.type=="pointer" or ev.type=="touch") and (ev.gesture=="tap" or (ev.phase=="up" and (not ev.gesture or ev.gesture=="")))
  if ev.type=="key" then
    if ev.key=="back" then
      if ev.phase=="up" or not ev.phase then
        if focus=="bar" then focus="board"; x:invalidate(); return true end
        syncState(x); x:quit(); return false
      end
      return true
    end
    if ev.phase=="up" then return true end
    local nP = mode=="lo" and 4 or 3
    if focus=="bar" then
      if ev.key=="left" then bsel=((bsel-2)%nP)+1
      elseif ev.key=="right" then bsel=(bsel%nP)+1
      elseif ev.key=="up" or ev.key=="down" then focus="board"
      elseif ev.key=="ok" then runBar(x,bsel) end
      x:invalidate(); return true
    end
    if mode=="lo" then
      if ev.key=="left" then cx=(cx-1)%loSz
      elseif ev.key=="right" then cx=(cx+1)%loSz
      elseif ev.key=="up" then cy=(cy-1)%loSz
      elseif ev.key=="down" then if cy<loSz-1 then cy=cy+1 else focus,bsel="bar",1 end
      elseif ev.key=="ok" then pressLo(x,cy,cx) end
    else
      if ev.key=="left" then slideDir(x,0,-1)
      elseif ev.key=="right" then slideDir(x,0,1)
      elseif ev.key=="up" then slideDir(x,-1,0)
      elseif ev.key=="down" then slideDir(x,1,0)
      elseif ev.key=="ok" then
        if spWon then newSp() else focus,bsel="bar",1 end
      end
    end
    x:invalidate(); return true
  elseif tap then
    local tx0,ty0 = ev.x or 0, ev.y or 0
    if ty0>=56 and ty0<=96 then
      switchMode(x, tx0<W//2 and "lo" or "sp"); x:invalidate(); return true
    end
    if ty0>=102 and ty0<=136 then
      local szs = mode=="lo" and LO_SZ or SP_SZ
      for i,s in ipairs(szs) do
        local px = 14+(i-1)*64
        if tx0>=px and tx0<=px+56 then
          if mode=="lo" then if loSz~=s then loSz=s; newLo(); syncState(x) end
          else if spSz~=s then spSz=s; newSp(); syncState(x) end end
          x:invalidate(); return true
        end
      end
    end
    local bx,by,cs,pad,sz = boardGeom()
    local tot = sz*cs + (sz-1)*pad
    if tx0>=bx and tx0<bx+tot and ty0>=by and ty0<by+tot then
      local c,r = (tx0-bx)//(cs+pad), (ty0-by)//(cs+pad)
      if c>=0 and c<sz and r>=0 and r<sz then
        focus="board"
        if mode=="lo" then cx,cy=c,r; pressLo(x,r,c) else tapSpTile(x,r,c) end
        x:invalidate(); return true
      end
    end
    local nP = mode=="lo" and 4 or 3
    local py,gap,pw = H-96,8,(W-28-8*(nP-1))//nP
    if ty0>=py and ty0<=py+42 then
      local i = (tx0-14)//(pw+gap)+1
      if i>=1 and i<=nP then bsel=i; runBar(x,i); x:invalidate(); return true end
    end
  end
  return false
end

function on_leave(x) syncState(x) end
