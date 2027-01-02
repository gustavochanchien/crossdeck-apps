-- Sudoku Zen: CrossDeck-native e-ink 9x9 Sudoku (bit-packed board for ultra-low RAM)
local W,H,CS,BX,BY = 480,800,48,24,78
local DN,DC = {"EASY","MED","HARD"}, {40,32,26}
local MICRO = {0x749A,0x73E7,0x79E7,0x49ED,0x79CF,0x7BCF,0x2527,0x7BEF,0x79EF}
local F1,F0,FG,T1,T2,T3,T4 = {fill=true,color=1},{fill=true,color=0},{fill=true,color="light_gray"},{thickness=1},{thickness=2},{thickness=3},{thickness=4}
local PLBL = {"1","2","3","4","5","6","7","8","9","Clr","Pen","Back"}

-- G[i]: bits 0..3=val(0..9), 4..7=sol(1..9), 8=given(256), 9..17=notes(9 bits)
local G,rng = {}, 0x50D0C017
local diff,best,elapsed,won = 1,{0,0,0},0,false
local cx,cy,pencil,mode,bsel,psel,dsel = 4,4,false,"grid",1,5,1
local msg = "OK: Enter digit  ·  Down past row 9: Menu"

local function bv(i) return (G[i] or 0) & 15 end
local function sv(i) return ((G[i] or 0) >> 4) & 15 end
local function isg(i) return ((G[i] or 0) & 256) ~= 0 end
local function nv(i) return ((G[i] or 0) >> 9) & 0x1FF end
local function setb(i,v) G[i] = (G[i] & ~15) | (v & 15) end
local function setn(i,m) G[i] = (G[i] & ~(0x1FF << 9)) | ((m & 0x1FF) << 9) end
local function nrand() rng = (rng*1664525 + 1013904223) & 0xFFFFFFFF; return rng end
local function shuf(t) for i=#t,2,-1 do local j=(nrand()%i)+1; t[i],t[j]=t[j],t[i] end end
local function fmtt(s) s=math.max(0,s or 0); return string.format("%02d:%02d",s//60,s%60) end
local function txt(g,x,y,s,f,b,al,c) g:text(x,y,s,{font=f or "small",bold=b,align=al,color=c}) end

local function count_sols(lim)
  local rm,cm,bm = {0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0}
  for i=1,81 do
    local v = bv(i)
    if v>0 then
      local r,c = (i-1)//9+1,(i-1)%9+1
      local b,bit = ((r-1)//3)*3+(c-1)//3+1, 1<<(v-1)
      if ((rm[r]|cm[c]|bm[b])&bit)~=0 then return 0 end
      rm[r],cm[c],bm[b] = rm[r]|bit, cm[c]|bit, bm[b]|bit
    end
  end
  local sols,nodes = 0,0
  local function dfs()
    nodes=nodes+1; if nodes>lim then sols=2; return end
    local bi,bc,bav = 0,10,0
    for i=1,81 do
      if bv(i)==0 then
        local r,c = (i-1)//9+1,(i-1)%9+1
        local av = (~(rm[r]|cm[c]|bm[((r-1)//3)*3+(c-1)//3+1])) & 0x1FF
        if av==0 then return end
        local cnt,t = 0,av
        while t~=0 do t=t&(t-1); cnt=cnt+1 end
        if cnt<bc then bi,bc,bav = i,cnt,av; if cnt==1 then break end end
      end
    end
    if bi==0 then sols=sols+1; return end
    local r,c = (bi-1)//9+1,(bi-1)%9+1
    local b = ((r-1)//3)*3+(c-1)//3+1
    for d=1,9 do
      local bit = 1<<(d-1)
      if (bav&bit)~=0 then
        setb(bi,d); rm[r],cm[c],bm[b] = rm[r]|bit,cm[c]|bit,bm[b]|bit
        dfs()
        setb(bi,0); rm[r],cm[c],bm[b] = rm[r]&~bit,cm[c]&~bit,bm[b]&~bit
        if sols>=2 then return end
      end
    end
  end
  dfs(); return sols
end

local function save_st(ctx)
  if not ctx or not ctx.storage then return end
  local t = {string.format("%d,%d,%d,%d,%d,%d",diff,elapsed,won and 1 or 0,best[1],best[2],best[3])}
  for i=1,81 do t[i+1]=tostring(G[i] or 0) end
  ctx.storage:write("save.txt",table.concat(t,","))
end

local function load_st(ctx)
  local raw = ctx.storage:read("save.txt")
  if not raw then return false end
  local a = {}
  for n in raw:gmatch("%d+") do a[#a+1]=tonumber(n) or 0 end
  if #a<87 then return false end
  diff,elapsed,won = math.max(1,math.min(3,a[1])),a[2],a[3]==1
  best = {a[4],a[5],a[6]}
  for i=1,81 do G[i]=a[i+6] end
  return true
end

local function generate(ctx,d)
  diff = d or diff
  local digs,rb,cb,rows,cols = {1,2,3,4,5,6,7,8,9},{0,1,2},{0,1,2},{},{}
  shuf(digs); shuf(rb); shuf(cb)
  for b=1,3 do
    local s,s2 = {0,1,2},{0,1,2}; shuf(s); shuf(s2)
    for k=1,3 do rows[#rows+1]=rb[b]*3+s[k]; cols[#cols+1]=cb[b]*3+s2[k] end
  end
  local tr = (nrand()&1)==1
  for r=0,8 do for c=0,8 do
    local rr,cc = rows[r+1],cols[c+1]
    if tr then rr,cc=cc,rr end
    local v = digs[((rr//3)+(rr%3)*3+cc)%9+1]
    G[r*9+c+1] = v|(v<<4)|256
  end end
  local target,order,left = DC[diff],{},81
  for i=1,41 do order[i]=i end; shuf(order)
  digs,rb,cb,rows,cols = nil,nil,nil,nil,nil
  if ctx.gc then ctx:gc() end
  for _,i in ipairs(order) do
    if left<=target then break end
    local j = 82-i; local rem = i==j and 1 or 2
    if bv(i)~=0 and left-rem>=target-1 then
      local si,sj = G[i],G[j]; G[i],G[j] = si&~271, sj&~271
      if count_sols(200)==1 then left=left-rem else G[i],G[j]=si,sj end
    end
  end
  order = nil
  elapsed,won,pencil,mode,cx,cy = 0,false,false,"grid",4,4
  msg = DN[diff].." ("..left.." clues) · OK: Edit"
  if ctx.gc then ctx:gc() end
  save_st(ctx)
end

local function conflict(i)
  local v=bv(i); if v==0 then return false end
  local r,c = (i-1)//9,(i-1)%9
  for k=0,8 do
    if r*9+k+1~=i and bv(r*9+k+1)==v then return true end
    if k*9+c+1~=i and bv(k*9+c+1)==v then return true end
  end
  local br,bc = (r//3)*3,(c//3)*3
  for dr=0,2 do for dc=0,2 do
    local bi=(br+dr)*9+bc+dc+1; if bi~=i and bv(bi)==v then return true end
  end end
  return false
end

local function clean_notes(i,d)
  local m,r,c = ~(1<<(d-1)),(i-1)//9,(i-1)%9
  for k=0,8 do setn(r*9+k+1,nv(r*9+k+1)&m); setn(k*9+c+1,nv(k*9+c+1)&m) end
  local br,bc = (r//3)*3,(c//3)*3
  for dr=0,2 do for dc=0,2 do local bi=(br+dr)*9+bc+dc+1; setn(bi,nv(bi)&m) end end
end

local function check_win(ctx)
  for i=1,81 do if bv(i)==0 or conflict(i) then return false end end
  won=true
  if best[diff]==0 or elapsed<best[diff] then best[diff]=elapsed; msg="Solved in "..fmtt(elapsed).."! New Best!"
  else msg="Solved in "..fmtt(elapsed).."! OK: New" end
  save_st(ctx); return true
end

local function place(ctx,i,d)
  if isg(i) or won then return end
  if d==0 then setb(i,0); setn(i,0); msg="Cleared"
  elseif pencil then setb(i,0); setn(i,nv(i)~(1<<(d-1))); msg="Pencil "..d
  else
    setb(i,d); setn(i,0); clean_notes(i,d)
    if not check_win(ctx) then msg = conflict(i) and "Conflict!" or ("Placed "..d) end
  end
  save_st(ctx)
end

local function hint(ctx)
  if won then return end
  local cur,tgt = cy*9+cx+1,nil
  if not isg(cur) and bv(cur)~=sv(cur) then tgt=cur
  else for i=1,81 do if not isg(i) and bv(i)~=sv(i) then tgt=i; break end end end
  if not tgt then return end
  cx,cy = (tgt-1)%9,(tgt-1)//9
  local v = sv(tgt); setb(tgt,v); setn(tgt,0); clean_notes(tgt,v)
  if not check_win(ctx) then msg="Hint: "..v.." at R"..(cy+1).."C"..(cx+1) end
  save_st(ctx)
end

local function pill(g,x,y,w,h,lbl,act)
  if act then g:round_rect(x,y,w,h,8,FG) end
  g:round_rect(x,y,w,h,8,T2)
  txt(g,x+w//2,y+(h-20)//2,lbl,"small",true,"center",1)
end
local function pbox() return (W-300)//2, cy<4 and BY+5*CS-10 or BY+18 end

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W,H=d.w,d.h end
  CS=math.min(48,(W-32)//9); BX=(W-CS*9)//2
  local seed=0x50D0C017
  pcall(function() seed=(ctx.clock:millis()~(ctx.clock:now().epoch_sec or 0))&0xFFFFFFFF end)
  if seed~=0 then rng=seed end
  if not load_st(ctx) then generate(ctx,1) end
  if ctx.set_tick then ctx:set_tick(1000) end
end

function on_tick(ctx)
  if not won then elapsed=elapsed+1; if elapsed%15==0 then ctx:invalidate() end end
end

function on_draw(ctx,g)
  g:clear(0)
  txt(g,20,12,"Sudoku Zen","large",true)
  local bt = best[diff]>0 and (" · Best "..fmtt(best[diff])) or ""
  txt(g,20,44,DN[diff]..bt..(pencil and " · PENCIL" or ""),"small")
  g:round_rect(W-102,14,82,34,8,T2); txt(g,W-61,21,fmtt(elapsed),"small",true,"center")
  g:line(18,68,W-18,68,T2)

  local cur_v,rem = bv(cy*9+cx+1),{9,9,9,9,9,9,9,9,9}
  for r=0,8 do for c=0,8 do
    local i,px,py = r*9+c+1, BX+c*CS, BY+r*CS
    local v = bv(i)
    if v>=1 and v<=9 then rem[v]=rem[v]-1 end
    g:rect(px,py,CS,CS,T1)
    if cur_v>0 and v==cur_v and (r~=cy or c~=cx) then g:rect(px+3,py+3,5,5,F1) end
    if v>0 then
      if isg(i) then txt(g,px+CS//2,py+(CS-30)//2,tostring(v),"large",true,"center")
      else txt(g,px+CS//2,py+(CS-24)//2,tostring(v),"medium",false,"center"); g:circle(px+CS-7,py+7,2,F1) end
      if conflict(i) then g:rect(px+6,py+CS-7,CS-12,4,F1) end
    else
      local m = nv(i)
      if m~=0 then for d=1,9 do if (m&(1<<(d-1)))~=0 then
        local bits,mx,my = MICRO[d], px+5+((d-1)%3)*14, py+4+((d-1)//3)*14
        for k=0,14 do if (bits&(1<<k))~=0 then g:rect(mx+(k%3)*2,my+(k//3)*2,2,2,F1) end end
      end end end
    end
    if mode=="grid" and r==cy and c==cx then g:rect(px+2,py+2,CS-4,CS-4,T4) end
  end end
  for k=0,3 do
    g:line(BX+k*3*CS,BY,BX+k*3*CS,BY+9*CS,T3); g:line(BX,BY+k*3*CS,BX+9*CS,BY+k*3*CS,T3)
  end

  local ry = BY+9*CS+16
  for d=1,9 do
    local rx,cnt = BX+(d-1)*CS, math.max(0,rem[d])
    local dn = cnt==0
    g:round_rect(rx+2,ry,CS-4,48,6,dn and F1 or T1)
    txt(g,rx+CS//2,ry+4,tostring(d),"medium",true,"center",dn and 0 or 1)
    txt(g,rx+CS//2,ry+27,dn and "-" or tostring(cnt),"small",false,"center",dn and 0 or 1)
  end
  txt(g,W//2,ry+60,msg,"small",won,"center")

  local by,bw = H-102,(W-56)//3
  if mode=="diff" then
    for i=1,3 do pill(g,18+(i-1)*(bw+10),by,bw,48,"NEW "..DN[i],dsel==i) end
    txt(g,W//2,H-36,"Left/Right: Difficulty  ·  OK: Start  ·  Back: Cancel","small",false,"center")
  else
    pill(g,18,by,bw,48,"New ("..DN[diff]..")",mode=="bar" and bsel==1)
    pill(g,28+bw,by,bw,48,pencil and "Pencil: ON" or "Pencil: OFF",(mode=="bar" and bsel==2) or (mode~="bar" and pencil))
    pill(g,38+bw*2,by,bw,48,"Hint",mode=="bar" and bsel==3)
    txt(g,W//2,H-36,"Arrows: Move  ·  OK: Pick  ·  Down past grid: Menu  ·  Back","small",false,"center")
  end

  if mode=="pick" then
    local ox,oy = pbox()
    g:round_rect(ox+5,oy+5,300,294,12,F1); g:round_rect(ox,oy,300,294,12,F0); g:round_rect(ox,oy,300,294,12,T3)
    txt(g,ox+150,oy+12,string.format("R%d C%d · %s",cy+1,cx+1,pencil and "PENCIL" or "DIGIT"),"small",true,"center")
    g:line(ox+14,oy+38,ox+286,oy+38,T1)
    for i=1,12 do
      local kx,ky,act = ox+16+((i-1)%3)*92, oy+48+((i-1)//3)*60, i==psel
      local lbl = (i==11 and pencil) and "Pen*" or PLBL[i]
      if act then g:round_rect(kx,ky,84,52,8,FG) end
      g:round_rect(kx,ky,84,52,8,T2)
      txt(g,kx+42,ky+(i<=9 and 11 or 16),lbl,i<=9 and "large" or "small",true,"center",1)
    end
  end
end

local function apply_pick(ctx,s)
  if s<=9 then place(ctx,cy*9+cx+1,s); mode="grid"
  elseif s==10 then place(ctx,cy*9+cx+1,0); mode="grid"
  elseif s==11 then pencil=not pencil; msg=pencil and "Pencil Mode ON" or "Pencil Mode OFF"
  else mode="grid" end
end

function on_input(ctx,ev)
  if type(ev)~="table" then return false end
  if ev.type=="key" then
    if ev.key=="back" then
      if ev.phase=="up" or not ev.phase then
        if mode=="pick" or mode=="bar" then mode="grid"; ctx:invalidate(); return true
        elseif mode=="diff" then mode="bar"; ctx:invalidate(); return true end
        save_st(ctx); ctx:quit(); return false
      end
      return true
    end
    if ev.phase=="up" then return true end
    if mode=="pick" then
      local r,c = (psel-1)//3,(psel-1)%3
      if ev.key=="left" then c=(c-1)%3 elseif ev.key=="right" then c=(c+1)%3
      elseif ev.key=="up" then r=(r-1)%4 elseif ev.key=="down" then r=(r+1)%4
      elseif ev.key=="ok" then apply_pick(ctx,psel); ctx:invalidate(); return true end
      psel = r*3+c+1
    elseif mode=="diff" then
      if ev.key=="left" then dsel=dsel==1 and 3 or dsel-1
      elseif ev.key=="right" then dsel=(dsel%3)+1
      elseif ev.key=="up" or ev.key=="down" then mode="grid"
      elseif ev.key=="ok" then generate(ctx,dsel) end
    elseif mode=="bar" then
      if ev.key=="left" then bsel=bsel==1 and 3 or bsel-1
      elseif ev.key=="right" then bsel=(bsel%3)+1
      elseif ev.key=="up" then mode="grid"; cy=8
      elseif ev.key=="down" then mode="grid"; cy=0
      elseif ev.key=="ok" then
        if bsel==1 then dsel=diff; mode="diff"
        elseif bsel==2 then pencil=not pencil; msg=pencil and "Pencil Mode ON" or "Pencil Mode OFF"; mode="grid"
        else hint(ctx); mode="grid" end
      end
    else
      if ev.key=="left" then cx=(cx-1)%9 elseif ev.key=="right" then cx=(cx+1)%9
      elseif ev.key=="up" then cy=(cy-1)%9
      elseif ev.key=="down" then if cy<8 then cy=cy+1 else mode="bar" end
      elseif ev.key=="ok" then
        if won then dsel=diff; mode="diff"
        else
          local i = cy*9+cx+1
          if isg(i) then msg="Given clue (locked) · Pick an editable cell"
          else local v=bv(i); psel=v>0 and v or 5; mode="pick" end
        end
      end
    end
    ctx:invalidate(); return true
  elseif (ev.type=="pointer" or ev.type=="touch") and (ev.gesture=="tap" or (ev.phase=="up" and (not ev.gesture or ev.gesture==""))) then
    local x,y = ev.x or 0, ev.y or 0
    if mode=="pick" then
      local ox,oy = pbox()
      local c,r = (x-(ox+16))//92,(y-(oy+48))//60
      if c>=0 and c<3 and r>=0 and r<4 and x>=ox+16 and y>=oy+48 then psel=r*3+c+1; apply_pick(ctx,psel)
      else mode="grid" end
      ctx:invalidate(); return true
    end
    if x>=BX and x<BX+9*CS and y>=BY and y<BY+9*CS then
      cx,cy,mode = (x-BX)//CS,(y-BY)//CS,"grid"
      local i = cy*9+cx+1
      if not isg(i) and not won then local v=bv(i); psel=v>0 and v or 5; mode="pick" end
      ctx:invalidate(); return true
    end
    local by,bw = H-102,(W-56)//3
    if y>=by and y<=by+48 then
      local idx = ((x-18)//(bw+10))+1
      if idx>=1 and idx<=3 then
        if mode=="diff" then generate(ctx,idx)
        elseif idx==1 then dsel=diff; mode="diff"
        elseif idx==2 then pencil=not pencil; mode="grid"
        else hint(ctx); mode="grid" end
        ctx:invalidate(); return true
      end
    end
  end
  return false
end

function on_leave(ctx) save_st(ctx) end
