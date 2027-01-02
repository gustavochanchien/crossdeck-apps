-- Quick Notes: CrossDeck-native e-ink notes, reader & offline QR share.
local F,W,H,fl="notes.json",480,800,math.floor
local D,scr,sel,cIdx,aSel,sPos=nil,"list",1,1,1,1
local qrImg,qrId,qrTr,O,R=nil,nil,false,{},{}

local function tx(g,x,y,s,fn,b,al,c,w)
  O.font,O.bold,O.align,O.color,O.max_w=fn or "small",b==1,al,c==nil and 1 or c,w
  g:text(x,y,s,O)
end
local function mw(g,s,fn,b)
  O.font,O.bold,O.align,O.color,O.max_w=fn or "small",b==1,nil,nil,nil
  return g:measure(s,O)
end
local function rr(g,x,y,w,h,r,f,th,c)
  R.fill,R.thickness,R.color=f==1,th or 1,c==nil and 1 or c
  g:round_rect(x,y,w,h,r,R)
end
local function pill(g,x,y,s,f,inv)
  local pw=mw(g,s,"small",1)+14; local fg,bg=inv and 0 or 1,inv and 1 or 0
  rr(g,x,y,pw,22,6,f and 1 or 0,1,fg); tx(g,x+7,y+1,s,"small",1,nil,f and bg or fg); return pw
end
local function relQr() if qrImg then pcall(function() qrImg:release() end); qrImg,qrId=nil,nil end end
local function save(ctx) if not D then return end; local ok,s=pcall(ctx.json.encode,D); if ok and type(s)=="string" then ctx.storage:write(F,s) end end
local function sortN()
  if not D or type(D.notes)~="table" then return end
  local out={}
  for _,n in ipairs(D.notes) do if n.pin then out[#out+1]=n end end
  for _,n in ipairs(D.notes) do if not n.pin then out[#out+1]=n end end
  D.notes=out
end
local function load(ctx)
  local raw,tbl=ctx.storage:read(F),nil
  if raw and #raw>0 then local ok,d=pcall(ctx.json.decode,raw); if ok and type(d)=="table" and type(d.notes)=="table" then tbl=d end end
  if tbl then D=tbl; if not D.next_id then D.next_id=#D.notes+1 end
  else
    D={next_id=2,notes={{id=1,pin=true,t="Welcome to Quick Notes",
      b="Press OK to read or edit.\nUse QR Share to beam notes to your phone 100% offline, or pin a note for your lockscreen."}}}
    save(ctx)
  end
  sortN()
end
local function isLk(ctx) local ok,v=pcall(function() return ctx.lockscreen and ctx.lockscreen:is_default() end); return ok and v==true end
local function wStats(s) s=tostring(s or ""); local _,wc=s:gsub("%S+",""); return wc,#s end
local function findId(id) for i,n in ipairs(D.notes) do if n.id==id then return i end end; return 1 end

local function newNote(ctx)
  ctx.input:text({title="Note Title",text="",max_bytes=64},function(c,ttl)
    if type(ttl)~="string" then return end
    ttl=ttl:gsub("^%s+",""):gsub("%s+$",""); if #ttl==0 then ttl="Untitled Note" end
    c.input:text({title="Note Body",text="",max_bytes=1024},function(c2,b)
      if b==nil then return end
      local id=D.next_id or (#D.notes+1); D.next_id=id+1
      table.insert(D.notes,1,{id=id,t=ttl,b=tostring(b or ""),pin=false})
      sortN(); cIdx=findId(id); sel,aSel,sPos,scr=cIdx+1,1,1,"read"; save(c2); c2:invalidate()
    end)
  end)
end

local function getQr(ctx,n)
  if qrImg and qrId==n.id then return qrImg end
  relQr()
  local p=(n.t or "")..((#(n.b or "")>0) and ("\n\n"..n.b) or ""); if #p==0 then p="(empty)" end
  qrTr=(#p>420); if qrTr then p=p:sub(1,420) end
  local ok,im=pcall(function() return ctx.qr and ctx.qr:encode(p) end)
  if ok and im then qrImg,qrId=im,n.id; return im end
  return nil
end

local function acts(ctx,n)
  return {
    {id="ed",l="Edit Body"},{id="rn",l="Rename"},{id="pn",l=n.pin and "Unpin" or "Pin"},
    {id="qr",l="QR Share"},{id="lk",l=isLk(ctx) and "Lock: ON" or "Lockscreen"},{id="dl",l="Delete"},
  }
end

local function runAct(ctx,idx)
  local n=D.notes[cIdx]; if not n then scr="list"; ctx:invalidate(); return end
  local a=acts(ctx,n)[idx]; if not a then return end
  local nid=n.id
  if a.id=="ed" then
    ctx.input:text({title="Edit Note",text=n.b or "",max_bytes=1024},function(c,s)
      if type(s)~="string" then return end
      local ni=findId(nid)
      if D.notes[ni] then D.notes[ni].b=s; relQr(); sPos=1; save(c); c.dialog:toast("Note saved"); c:invalidate() end
    end)
  elseif a.id=="rn" then
    ctx.input:text({title="Rename Note",text=n.t or "",max_bytes=64},function(c,s)
      s=type(s)=="string" and s:gsub("^%s+",""):gsub("%s+$","") or ""
      local ni=findId(nid)
      if #s>0 and D.notes[ni] then D.notes[ni].t=s; relQr(); save(c); c:invalidate() end
    end)
  elseif a.id=="pn" then
    n.pin=not n.pin; sortN(); cIdx=findId(nid); sel=cIdx+1
    save(ctx); ctx.dialog:toast(n.pin and "Pinned to top & lockscreen" or "Unpinned"); ctx:invalidate()
  elseif a.id=="qr" then scr="qr"; ctx:invalidate()
  elseif a.id=="lk" then
    save(ctx)
    if isLk(ctx) then if ctx.lockscreen then ctx.lockscreen:clear_default() end; ctx.dialog:toast("Lockscreen disabled")
    else if ctx.lockscreen then ctx.lockscreen:set_default(3600) end; ctx.dialog:toast("Quick Notes lockscreen ON!") end
    ctx:invalidate()
  elseif a.id=="dl" then
    ctx.dialog:confirm({title="Delete Note?",text='Delete "'..(n.t or "Note")..'"?'},function(c,ok)
      if ok then
        local ni=findId(nid)
        if D.notes[ni] and D.notes[ni].id==nid then
          table.remove(D.notes,ni); relQr(); scr="list"
          sel=math.min(sel,#D.notes+1); save(c); c.dialog:toast("Note deleted"); c:invalidate()
        end
      end
    end)
  end
end

local function lGeom() return 58,52,86,math.max(1,fl((H-148)/86)) end
local function bGeom() return 14,H-122,fl((W-44)/3),38,8 end
local function scroll(b,dir)
  b=tostring(b or ""); if #b<=1 then sPos=1; return end
  if dir>0 and sPos+220<#b then local sp=b:find("[%s\n]",sPos+220); sPos=sp and (sp+1) or (sPos+220)
  elseif dir<0 and sPos>1 then
    local t=math.max(1,sPos-220); local sp=(t>1) and b:find("[%s\n]",t) or nil
    sPos=(sp and sp<sPos) and (sp+1) or t
  end
end

function on_load(ctx) local d=ctx.device:display(); if d and d.w and d.h then W,H=d.w,d.h end; load(ctx) end
function on_leave(ctx) relQr(); save(ctx) end

function on_draw(ctx,g)
  W,H=g:size(); if not D then load(ctx) end; g:clear(0)

  if scr=="qr" then
    local n=D.notes[cIdx]
    if n then
      local bw=mw(g,"< Note","small",1)+18
      rr(g,W-bw-14,10,bw,28,7,0,1); tx(g,W-bw-5,14,"< Note","small",1)
      tx(g,16,10,"QR Share","large",1); g:line(14,46,W-14,46,{thickness=2})
      tx(g,W//2,66,n.t or "Note","large",1,"center",1,W-40)
      local qsz=math.min(288,W-80,H-280); local qx,qy=(W-qsz)//2,124
      rr(g,qx-16,qy-16,qsz+32,qsz+32,12,0,2)
      local im=getQr(ctx,n)
      if im then g:image(im,qx,qy,{w=qsz,h=qsz})
      else tx(g,W//2,qy+qsz//2-12,"QR encode unavailable","medium",0,"center") end
      local _,cc=wStats((n.t or "")..(n.b or ""))
      tx(g,W//2,qy+qsz+36,"Scan with phone camera · 100% offline","medium",1,"center",1,W-32)
      tx(g,W//2,qy+qsz+66,qrTr and "Trimmed to 420 chars for crisp scan" or (cc.." chars encoded"),"small",0,"center")
      g:line(14,H-32,W-14,H-32,{thickness=1}); tx(g,W//2,H-25,"Press Back / OK or Tap to return","small",0,"center")
      return
    end
    scr="list"
  end

  if scr=="read" then
    local n=D.notes[cIdx]
    if n then
      local bw=mw(g,"< List","small",1)+18; local bx=W-bw-14
      rr(g,bx,10,bw,28,7,0,1); tx(g,bx+9,14,"< List","small",1)
      local rx=bx-8
      if n.pin then rx=rx-(mw(g,"PIN","small",1)+14); pill(g,rx,13,"PIN",true,false); rx=rx-8 end
      tx(g,16,10,n.t or "Note","large",1,nil,1,rx-16); g:line(14,46,W-14,46,{thickness=2})
      local wc,cc=wStats(n.b)
      tx(g,16,54,wc.." words · "..cc.." chars","small")
      tx(g,W-16,54,(sPos>1) and ("Pos "..sPos) or (isLk(ctx) and "Lockscreen ON" or ("Note "..cIdx.."/"..#D.notes)),"small",isLk(ctx) and 1 or 0,"right")
      local bH=H-214; rr(g,14,80,W-28,bH,10,0,1)
      local b=tostring(n.b or "")
      if #b==0 then tx(g,30,98,"(Empty note — select Edit Body to write)","small")
      else g:text_box(30,94,W-60,bH-28,(sPos>1 and sPos<=#b) and b:sub(sPos) or b,{font="medium",line_height=26}) end
      local al=acts(ctx,n); aSel=math.max(1,math.min(#al,aSel))
      local x0,y0,abw,abh,gp=bGeom()
      for i,a in ipairs(al) do
        local ax,ay,on=x0+((i-1)%3)*(abw+gp),y0+((i>3) and (abh+gp) or 0),(i==aSel)
        if on then rr(g,ax,ay,abw,abh,8,1,1,"light_gray"); rr(g,ax,ay,abw,abh,8,0,2,1)
        else rr(g,ax,ay,abw,abh,8,0,1,1) end
        tx(g,ax+abw//2,ay+9,a.l,"small",1,"center",1,abw-10)
      end
      g:line(14,H-32,W-14,H-32,{thickness=1})
      tx(g,16,H-25,"Left/Right: Action · OK: Run · Up/Down: Scroll · Back","small",0,nil,1,W-32)
      return
    end
    scr="list"
  end

  local ns=D.notes; sel=math.max(1,math.min(#ns+1,sel))
  local ew=mw(g,"Exit","small",1)+18; local ex=W-ew-14
  rr(g,ex,10,ew,28,7,0,1); tx(g,ex+9,14,"Exit","small",1)
  local cnt=(sel>1 and #ns>0) and ((sel-1).."/"..#ns) or (#ns.." notes")
  tx(g,ex-10,14,cnt,"small",1,"right")
  tx(g,16,10,"Quick Notes","large",1,nil,1,ex-mw(g,cnt,"small",1)-30)
  g:line(14,46,W-14,46,{thickness=2})

  local top,nH,cH,vis=lGeom(); local hasS=(#ns>vis)
  local rW,onN=W-(hasS and 36 or 28),(sel==1)
  if onN then rr(g,14,top,rW,nH-8,8,1,1,"light_gray") else rr(g,14,top,rW,nH-8,8,0,2,1) end
  tx(g,26,top+10,"+ New Note","medium",1,nil,1)
  tx(g,14+rW-12,top+12,isLk(ctx) and "LOCK ON" or "OK to create","small",0,"right",1)

  local lTop=top+nH
  if #ns==0 then
    rr(g,14,lTop+20,rW,116,10,0,1)
    tx(g,14+rW//2,lTop+48,"No notes yet","medium",1,"center")
    tx(g,14+rW//2,lTop+80,"Press OK on + New Note to start writing.","small",0,"center")
  else
    local nsel=math.max(1,sel-1); local st=(nsel>vis) and (nsel-vis+1) or 1
    for i=st,math.min(#ns,st+vis-1) do
      local n,ry,on=ns[i],lTop+(i-st)*cH,(sel==i+1); local rx=14+rW-10
      rr(g,14,ry,rW,cH-8,8,on and 1 or 0,1,on and "light_gray" or 1)
      if n.pin then rx=rx-(mw(g,"PIN","small",1)+14); pill(g,rx,ry+8,"PIN",true,false); rx=rx-8 end
      tx(g,24,ry+8,n.t or "Untitled","medium",1,nil,1,math.max(60,rx-26))
      local sn=tostring(n.b or ""):gsub("[\r\n]+"," ")
      g:text_box(24,ry+35,rW-22,40,(#sn>0) and sn or "(Empty note)",{font="small",color=1,line_height=19})
    end
    if hasS then
      local shT=vis*cH-8; rr(g,W-15,lTop,5,shT,2,0,1)
      local th=math.max(18,fl((shT*vis)/#ns))
      rr(g,W-15,lTop+fl(((shT-th)*(st-1))/math.max(1,#ns-vis)),5,th,2,1)
    end
  end
  g:line(14,H-32,W-14,H-32,{thickness=1}); tx(g,16,H-25,"Up/Down: Browse · OK: Open Note · Back: Exit","small",0,nil,1,W-32)
end

function on_input(ctx,ev)
  if type(ev)~="table" then return false end
  if scr=="qr" then
    if (ev.type=="key" and ((ev.key=="back" and (ev.phase=="up" or not ev.phase)) or (ev.key~="back" and (ev.phase=="down" or not ev.phase))))
      or ((ev.type=="pointer" or ev.type=="touch") and ev.gesture=="tap") then relQr(); scr="read"; ctx:invalidate() end
    return true
  end
  if scr=="read" then
    local n=D.notes[cIdx]
    if ev.type=="key" then
      if ev.key=="back" then if ev.phase=="up" or not ev.phase then relQr(); scr="list"; ctx:invalidate() end; return true end
      if ev.phase=="down" or ev.phase=="hold" or not ev.phase then
        if ev.key=="left" then aSel=((aSel-2)%6)+1; ctx:invalidate()
        elseif ev.key=="right" then aSel=(aSel%6)+1; ctx:invalidate()
        elseif ev.key=="up" and n then scroll(n.b,-1); ctx:invalidate()
        elseif ev.key=="down" and n then scroll(n.b,1); ctx:invalidate()
        elseif ev.key=="ok" then runAct(ctx,aSel) end
      end
      return true
    elseif (ev.type=="pointer" or ev.type=="touch") and ev.gesture=="tap" then
      if ev.y<=46 and ev.x>=W-100 then relQr(); scr="list"; ctx:invalidate(); return true end
      local x0,y0,abw,abh,gp=bGeom()
      if ev.y>=y0 and ev.y<=y0+abh*2+gp then
        local c=fl((ev.x-x0)/(abw+gp))
        if c>=0 and c<=2 then aSel=((ev.y>=y0+abh+4) and 3 or 0)+c+1; runAct(ctx,aSel); return true end
      elseif ev.y>=80 and ev.y<y0-6 and n then scroll(n.b,(ev.y>(80+y0)//2) and 1 or -1); ctx:invalidate(); return true end
    end
    return true
  end
  local rows=#D.notes+1
  if ev.type=="key" then
    if ev.key=="back" then if ev.phase=="up" or not ev.phase then ctx:quit() end; return true end
    if ev.phase=="down" or ev.phase=="hold" or not ev.phase then
      if ev.key=="up" then sel=((sel-2)%rows)+1; ctx:invalidate()
      elseif ev.key=="down" then sel=(sel%rows)+1; ctx:invalidate()
      elseif ev.key=="ok" then
        if sel==1 then newNote(ctx) elseif D.notes[sel-1] then cIdx,aSel,sPos,scr=sel-1,1,1,"read"; ctx:invalidate() end
      end
      return true
    end
  elseif (ev.type=="pointer" or ev.type=="touch") and ev.gesture=="tap" then
    if ev.y<=46 and ev.x>=W-90 then ctx:quit(); return true end
    local top,nH,cH,vis=lGeom()
    if ev.y>=top and ev.y<top+nH then sel=1; newNote(ctx); return true end
    local lTop=top+nH
    if ev.y>=lTop and #D.notes>0 then
      local st=(math.max(1,sel-1)>vis) and (math.max(1,sel-1)-vis+1) or 1
      local idx=st+fl((ev.y-lTop)/cH)
      if D.notes[idx] then sel,cIdx,aSel,sPos,scr=idx+1,idx,1,1,"read"; ctx:invalidate(); return true end
    end
  end
  return false
end
