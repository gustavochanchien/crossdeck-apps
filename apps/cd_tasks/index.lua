-- Checklists: CrossDeck-native e-ink task & checklist manager.
local F,W,H,fl="tasks.json",480,800,math.floor
local D,sel,mode,sSel,sTask,tabs=nil,1,"main",1,nil,{}
local O,R={},{}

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
  local pw=mw(g,s,"small",1)+14
  local fg,bg=inv and 0 or 1,inv and 1 or 0
  rr(g,x,y,pw,22,6,f and 1 or 0,1,fg)
  tx(g,x+7,y+1,s,"small",1,nil,f and bg or fg)
  return pw
end
local function trim(s) return tostring(s or ""):gsub("^%s+",""):gsub("%s+$","") end
local function dayWk(ctx)
  local n=ctx.clock and ctx.clock:now()
  if not n or not n.valid then return nil,nil end
  return string.format("%04d-%02d-%02d",n.year or 2026,n.month or 1,n.day or 1),"w"..fl((tonumber(n.epoch_sec) or 0)/604800)
end
local function save(ctx)
  if not D then return end
  local ok,s=pcall(ctx.json.encode,D)
  if ok and type(s)=="string" then ctx.storage:write(F,s) end
end
local function load(ctx)
  local raw,tbl=ctx.storage:read(F),nil
  if raw and #raw>0 then
    local ok,d=pcall(ctx.json.decode,raw)
    if ok and type(d)=="table" and type(d.lists)=="table" and #d.lists>0 then tbl=d end
  end
  D=tbl or {active=1,lists={
    {name="Today",items={
      {t="Read 20 minutes",d=false,p=1,r="daily",done_d=""},
      {t="Review notes",d=false,p=0,r="none",done_d=""},
    }},
    {name="Personal",items={}},
    {name="Reading",items={}},
  }}
  if not D.active or D.active<1 or D.active>#D.lists then D.active=1 end
  local dk,wk,ch=dayWk(ctx)
  for _,l in ipairs(D.lists) do
    if type(l.items)~="table" then l.items={} end
    if dk then
      for _,it in ipairs(l.items) do
        if it.d and ((it.r=="daily" and it.done_d~=dk) or (it.r=="weekly" and it.done_d~=wk)) then
          it.d,it.done_d,ch=false,"",true
        end
      end
    end
  end
  if ch or not tbl then save(ctx) end
end
local function cur() return D.lists[D.active] or D.lists[1] end
local function doneCnt(its) local d=0; for _,i in ipairs(its) do if i.d then d=d+1 end end; return d,#its end
local function isLk(ctx) local ok,v=pcall(function() return ctx.lockscreen and ctx.lockscreen:is_default() end); return ok and v==true end
local function swList(ctx,d)
  if #D.lists<=1 then return end
  D.active,sel=((D.active-1+d)%#D.lists)+1,1; save(ctx); ctx:invalidate()
end
local function togTask(ctx,i)
  local it=cur().items[i]; if not it then return end
  it.d=not it.d
  local dk,wk=dayWk(ctx)
  it.done_d=it.d and ((it.r=="weekly") and (wk or "") or (dk or "")) or ""
  save(ctx); ctx:invalidate()
end
local function addTask(ctx)
  ctx.input:text({title="New Task ("..cur().name..")",text="",max_bytes=96},function(c,s)
    s=type(s)=="string" and trim(s) or ""
    if #s==0 then return end
    table.insert(cur().items,1,{t=s,d=false,p=0,r="none",done_d=""})
    sel=2; save(c); c:invalidate()
  end)
end

local function sActs(ctx)
  local l=cur(); local dn,out,it=doneCnt(l.items),{},sTask and l.items[sTask]
  if it then
    local rl=(it.r=="daily") and "DAILY" or ((it.r=="weekly") and "WEEKLY" or "OFF")
    out[1]={id="tog",t=it.d and "Mark Open" or "Mark Done",v=it.d and "DONE" or "OPEN",hi=it.d}
    out[2]={id="rep",t="Repeat Rule",v=rl,hi=it.r~="none"}
    out[3]={id="pri",t="Priority",v=(it.p==1) and "HIGH !" or "NORMAL",hi=it.p==1}
    out[4]={id="edt",t="Edit Task",v="EDIT"}
    out[5]={id="del",t="Delete Task",v="DEL"}
  end
  local lk=isLk(ctx)
  out[#out+1]={id="clr",t="Clear Done ("..dn..")",v="CLEAR"}
  out[#out+1]={id="nl",t="New List",v="+ LIST"}
  out[#out+1]={id="rl",t="Rename List",v="EDIT"}
  if #D.lists>1 then out[#out+1]={id="dl",t="Delete List",v="DEL"} end
  out[#out+1]={id="lk",t="Lockscreen Card",v=lk and "ON" or "OFF",hi=lk}
  return out
end

local function runAct(ctx,a)
  if not a then return end
  local l=cur(); local it=sTask and l.items[sTask]
  if a.id=="tog" and it then togTask(ctx,sTask); return
  elseif a.id=="rep" and it then it.r=(it.r=="none") and "daily" or ((it.r=="daily") and "weekly" or "none"); save(ctx)
  elseif a.id=="pri" and it then it.p=(it.p==1) and 0 or 1; save(ctx)
  elseif a.id=="edt" and it then
    local i=sTask; mode="main"
    ctx.input:text({title="Edit Task",text=it.t or "",max_bytes=96},function(c,s)
      s=type(s)=="string" and trim(s) or ""
      if #s>0 and cur().items[i] then cur().items[i].t=s; save(c); c:invalidate() end
    end); return
  elseif a.id=="del" and it then
    table.remove(l.items,sTask); mode,sTask="main",nil
    sel=math.min(sel,#l.items+2); save(ctx); ctx.dialog:toast("Task deleted")
  elseif a.id=="clr" then
    local k,n={},0
    for _,x in ipairs(l.items) do if x.d then n=n+1 else k[#k+1]=x end end
    l.items,mode,sTask,sel=k,"main",nil,1; save(ctx); ctx.dialog:toast(n>0 and ("Cleared "..n.." done") or "Nothing to clear")
  elseif a.id=="nl" then
    mode="main"
    ctx.input:text({title="New List Name",text="",max_bytes=24},function(c,s)
      s=type(s)=="string" and trim(s) or ""; if #s==0 then return end
      D.lists[#D.lists+1]={name=s,items={}}; D.active,sel=#D.lists,1; save(c); c.dialog:toast("List created"); c:invalidate()
    end); return
  elseif a.id=="rl" then
    mode="main"
    ctx.input:text({title="Rename List",text=l.name or "",max_bytes=24},function(c,s)
      s=type(s)=="string" and trim(s) or ""; if #s>0 then cur().name=s; save(c); c:invalidate() end
    end); return
  elseif a.id=="dl" and #D.lists>1 then
    mode="main"
    ctx.dialog:confirm({title="Delete List?",text='Delete "'..l.name..'" and all tasks?'},function(c,ok)
      if ok and #D.lists>1 then
        table.remove(D.lists,D.active); if D.active>#D.lists then D.active=#D.lists end
        sel=1; save(c); c.dialog:toast("List deleted"); c:invalidate()
      end
    end); return
  elseif a.id=="lk" then
    save(ctx)
    if isLk(ctx) then if ctx.lockscreen then ctx.lockscreen:clear_default() end; ctx.dialog:toast("Lockscreen disabled")
    else if ctx.lockscreen then ctx.lockscreen:set_default(3600) end; ctx.dialog:toast("Checklists lockscreen ON!") end
  end
  ctx:invalidate()
end

local function lGeom() return 108,56,math.max(1,fl((H-144)/56)) end
local function sGeom(n) local bh=math.min(H-80,70+n*44); return 26,fl((H-bh)/2),W-52,bh,44,math.max(1,fl((bh-66)/44)) end

function on_load(ctx) local d=ctx.device:display(); if d and d.w and d.h then W,H=d.w,d.h end; load(ctx) end
function on_leave(ctx) save(ctx) end

function on_draw(ctx,g)
  W,H=g:size(); if not D then load(ctx) end; g:clear(0)
  local l=cur(); local its=l.items; local dn,tot=doneCnt(its); local rows=#its+2
  sel=math.max(1,math.min(rows,sel))

  local ew=mw(g,"Exit","small",1)+18; local ex=W-ew-14
  rr(g,ex,10,ew,28,7,0,1); tx(g,ex+9,14,"Exit","small",1)
  local pt=dn.."/"..tot.." done"; local px=ex-(mw(g,pt,"small",1)+14)-8
  pill(g,px,13,pt,tot>0 and dn==tot,false)
  tx(g,16,10,"Checklists","large",1,nil,1,px-22)
  g:line(14,46,W-14,46,{thickness=2})

  tabs={}
  local x,maxX,fTab,acc=14,W-14,1,0
  for i=1,D.active do
    acc=acc+mw(g,D.lists[i].name,"small",1)+24
    while acc>(maxX-x-24) and fTab<D.active do acc=acc-(mw(g,D.lists[fTab].name,"small",1)+24); fTab=fTab+1 end
  end
  if fTab>1 then tx(g,x,58,"<","small",1); x=x+14 end
  for i=fTab,#D.lists do
    local nm=D.lists[i].name; local tw=mw(g,nm,"small",1)+18
    if x+tw>maxX-12 then tx(g,maxX-10,58,">","small",1); break end
    local act=(i==D.active)
    if act then rr(g,x,54,tw,28,7,1,1,"light_gray"); rr(g,x,54,tw,28,7,0,2,1)
    else rr(g,x,54,tw,28,7,0,1,1) end
    tx(g,x+9,58,nm,"small",1,nil,1)
    tabs[#tabs+1]={i=i,x=x,w=tw}; x=x+tw+7
  end

  rr(g,14,90,W-28,8,4,0,1)
  if tot>0 and dn>0 then rr(g,14,90,math.max(8,fl((W-28)*dn/tot)),8,4,1) end

  local top,rh,vis=lGeom(); local hasS=(rows>vis)
  local rW,st=W-(hasS and 36 or 28),(sel>vis) and (sel-vis+1) or 1
  for r=st,math.min(rows,st+vis-1) do
    local ry,bh,on=top+(r-st)*rh,rh-8,(r==sel)
    if r==1 then
      if on then rr(g,14,ry,rW,bh,8,1,1,"light_gray") else rr(g,14,ry,rW,bh,8,0,2,1) end
      tx(g,26,ry+12,"+ New Task","medium",1,nil,1)
      tx(g,14+rW-12,ry+14,(#D.lists>1) and "< List >" or "OK to add","small",0,"right",1)
    elseif r==rows then
      local lk=isLk(ctx); local lt=lk and "LOCK ON" or "MENU"
      rr(g,14,ry,rW,bh,8,on and 1 or 0,1,on and "light_gray" or 1); tx(g,26,ry+12,"List & Lockscreen Options","medium",on and 1 or 0,nil,1)
      pill(g,14+rW-mw(g,lt,"small",1)-24,ry+13,lt,lk,false)
    else
      local it=its[r-1]
      rr(g,14,ry,rW,bh,8,on and 1 or 0,1,on and "light_gray" or 1); rr(g,24,ry+13,22,22,4,0,2,1)
      if it.d then g:polyline({{29,ry+24},{33,ry+29},{41,ry+19}},{thickness=2,color=1}) end
      local rx=14+rW-10
      if on then tx(g,rx,ry+14,">","small",1,"right",1); rx=rx-14 end
      if it.r=="daily" or it.r=="weekly" then
        local rl=(it.r=="daily") and "Daily" or "Weekly"
        rx=rx-(mw(g,rl,"small",1)+14); pill(g,rx,ry+13,rl,false,false); rx=rx-6
      end
      if it.p==1 then rx=rx-(mw(g,"!","small",1)+14); pill(g,rx,ry+13,"!",true,false); rx=rx-6 end
      local mtw=math.max(40,rx-58)
      tx(g,56,ry+12,it.t,"medium",(on or not it.d) and 1 or 0,nil,1,mtw)
      if it.d then g:line(56,ry+24,56+math.min(mtw,mw(g,it.t,"medium",0)),ry+24,{thickness=1,color=1}) end
    end
  end
  if hasS then
    local shT=vis*rh-8; rr(g,W-15,top,5,shT,2,0,1)
    local th=math.max(18,fl((shT*vis)/rows))
    rr(g,W-15,top+fl(((shT-th)*(st-1))/math.max(1,rows-vis)),5,th,2,1)
  end

  g:line(14,H-32,W-14,H-32,{thickness=1})
  tx(g,16,H-25,(sel==1) and "Left/Right: List · OK: New Task · Back: Exit"
    or ((sel==rows) and "OK: Lists & Lockscreen · Back: Exit" or "OK: Done · Right: Actions · Left: Prev List · Back"),"small",0,nil,1,W-32)

  if mode=="sheet" then
    local acts=sActs(ctx); sSel=math.max(1,math.min(#acts,sSel))
    local bx,by,bw,bh,srh,sv=sGeom(#acts)
    rr(g,bx,by,bw,bh,12,1,1,0); rr(g,bx,by,bw,bh,12,0,2,1)
    rr(g,bx,by,bw,46,12,1,1,1); g:rect(bx,by+34,bw,12,{fill=true,color=1})
    tx(g,bx+14,by+11,(sTask and its[sTask]) and its[sTask].t or (l.name.." · Options"),"medium",1,nil,0,bw-68)
    tx(g,bx+bw-14,by+13,sSel.."/"..#acts,"small",0,"right",0)
    local sst=(sSel>sv) and (sSel-sv+1) or 1
    for i=sst,math.min(#acts,sst+sv-1) do
      local a,ay,on=acts[i],by+54+(i-sst)*srh,(i==sSel)
      rr(g,bx+12,ay,bw-24,srh-6,7,on and 1 or 0,1,on and "light_gray" or 1)
      local vw=mw(g,a.v,"small",1)+14
      pill(g,bx+bw-22-vw,ay+8,a.v,a.hi==true,false)
      tx(g,bx+22,ay+7,a.t,"medium",on and 1 or 0,nil,1,bw-48-vw)
    end
  end
end

function on_input(ctx,ev)
  if type(ev)~="table" then return false end
  local rows=#cur().items+2
  if mode=="sheet" then
    local acts=sActs(ctx)
    if ev.type=="key" then
      if ev.key=="back" then if ev.phase=="up" or not ev.phase then mode="main"; ctx:invalidate() end; return true end
      if ev.phase=="down" or ev.phase=="hold" or not ev.phase then
        if ev.key=="up" then sSel=((sSel-2)%#acts)+1; ctx:invalidate()
        elseif ev.key=="down" then sSel=(sSel%#acts)+1; ctx:invalidate()
        elseif ev.key=="left" then mode="main"; ctx:invalidate()
        elseif ev.key=="ok" then runAct(ctx,acts[sSel]) end
      end
      return true
    elseif (ev.type=="pointer" or ev.type=="touch") and ev.gesture=="tap" then
      local bx,by,bw,bh,srh,sv=sGeom(#acts)
      if ev.x<bx or ev.x>bx+bw or ev.y<by or ev.y>by+bh then mode="main"; ctx:invalidate(); return true end
      local idx=((sSel>sv) and (sSel-sv+1) or 1)+fl((ev.y-(by+54))/srh)
      if ev.y>=by+54 and acts[idx] then sSel=idx; runAct(ctx,acts[idx]) end
      return true
    end
    return true
  end
  if ev.type=="key" then
    if ev.key=="back" then if ev.phase=="up" or not ev.phase then ctx:quit() end; return true end
    if ev.phase=="down" or ev.phase=="hold" or not ev.phase then
      if ev.key=="up" then sel=((sel-2)%rows)+1; ctx:invalidate()
      elseif ev.key=="down" then sel=(sel%rows)+1; ctx:invalidate()
      elseif ev.key=="left" then swList(ctx,-1)
      elseif ev.key=="right" then
        if sel==1 then swList(ctx,1) else mode,sTask,sSel="sheet",(sel<rows) and (sel-1) or nil,1; ctx:invalidate() end
      elseif ev.key=="ok" then
        if sel==1 then addTask(ctx) elseif sel==rows then mode,sTask,sSel="sheet",nil,1; ctx:invalidate() else togTask(ctx,sel-1) end
      end
      return true
    end
  elseif (ev.type=="pointer" or ev.type=="touch") and ev.gesture=="tap" then
    if ev.y<=46 and ev.x>=W-90 then ctx:quit(); return true end
    if ev.y>=50 and ev.y<=88 then
      for _,t in ipairs(tabs) do if ev.x>=t.x and ev.x<=t.x+t.w then D.active,sel=t.i,1; save(ctx); ctx:invalidate(); return true end end
      return true
    end
    local top,rh,vis=lGeom(); local st=(sel>vis) and (sel-vis+1) or 1
    if ev.y>=top and ev.y<top+vis*rh then
      local r=st+fl((ev.y-top)/rh)
      if r==1 then sel=1; addTask(ctx); return true
      elseif r==rows then sel,mode,sTask,sSel=r,"sheet",nil,1; ctx:invalidate(); return true
      elseif r>=2 and r<rows then
        sel=r; if ev.x<=66 then togTask(ctx,r-1) else mode,sTask,sSel="sheet",r-1,1; ctx:invalidate() end; return true
      end
    end
  end
  return false
end
