-- StripDeck Comics lockscreen: clean e-ink sleep screen for the last cached xkcd comic
local SF,W,H = "comics.json",480,800
local D,G,FG,BG,O,R = nil,nil,1,0,{},{}
local WD = {"Sun","Mon","Tue","Wed","Thu","Fri","Sat"}
local MO = {"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}

local function tx(x,y,s,f,b,a,w) O.font,O.bold,O.align,O.color,O.max_w=f or "small",b==1,a,FG,w; G:text(x,y,s,O) end
local function rr(x,y,w,h,r,f,t) R.fill,R.thickness,R.color=f==1,t or 1,FG; G:round_rect(x,y,w,h,r,R) end
local function ln(a,b,c,d,t) R.fill,R.thickness,R.color=nil,t or 1,FG; G:line(a,b,c,d,R) end

function on_load(x)
  local d = x.device and x.device:display()
  if d and d.w and d.h then W,H=d.w,d.h end
  if x.lock and x.lock.set_interval then pcall(x.lock.set_interval,x.lock,3600) end
  if x.storage and x.json then
    local raw = x.storage:read(SF)
    if raw and #raw>0 then
      local ok,tbl = pcall(x.json.decode,raw)
      if ok and type(tbl)=="table" then D=tbl end
    end
  end
  D = D or {dark=false}
  if x.gc then x:gc() end
end

function on_draw(x,g)
  G = g; if g.size then W,H=g:size() end
  D = D or {dark=false}
  BG,FG = D.dark and 1 or 0, D.dark and 0 or 1
  g:clear(BG)

  local now = x.clock and x.clock:now()
  local bat = x.device and x.device:battery() or {percent=0}
  local dt = (now and now.valid) and string.format("%s, %s %d",WD[(now.weekday or 0)+1] or "",MO[now.month or 1] or "",now.day or 1) or "StripDeck"
  local bStr = string.format("%d%%%s",bat.percent or 0,bat.charging and "+" or "")
  tx(20,16,dt,"small",1,nil,W-110)
  tx(W-20,16,bStr,"small",1,"right")
  ln(20,42,W-20,42,1)

  local c = type(D.cur)=="table" and D.cur or nil
  if not c then
    rr(20,120,W-40,170,12,0,2)
    tx(W//2,174,"StripDeck Comics","large",1,"center")
    tx(W//2,216,"Open StripDeck to cache a comic.","small",0,"center",W-72)
  else
    tx(20,52,string.format("#%d · %s",c.num or 0,c.title or "xkcd"),"medium",1,nil,W-40)
    local fx,fy,fw,fh = 20,88,W-40,H-188
    rr(fx,fy,fw,fh,10,0,1)
    local drawn = false
    if g.image_file then
      local ok,res = pcall(g.image_file,g,"data:comic.img",fx+8,fy+8,fw-16,fh-16)
      drawn = ok and res
    elseif x.canvas and x.canvas.image_file then
      local ok,res = pcall(x.canvas.image_file,x.canvas,"data:comic.img",fx+8,fy+8,fw-16,fh-16)
      drawn = ok and res
    end
    if not drawn then
      tx(fx+18,fy+24,"xkcd #"..tostring(c.num or 0),"large",1)
      tx(fx+18,fy+62,tostring(c.title or ""),"medium",1,nil,fw-36)
      ln(fx+18,fy+96,fx+fw-18,fy+96,1)
      if g.text_box then
        g:text_box(fx+18,fy+112,fw-36,fh-136,tostring(c.alt or ""),{font="medium",color=FG})
      else
        tx(fx+18,fy+112,tostring(c.alt or ""),"medium",0,nil,fw-36)
      end
    end
    if c.alt and #c.alt>0 then
      local ay = fy+fh+10
      if g.text_box then
        g:text_box(20,ay,W-40,46,c.alt,{font="small",color=FG})
      else
        tx(20,ay,c.alt,"small",0,nil,W-40)
      end
    end
  end

  ln(20,H-36,W-20,H-36,1)
  tx(20,H-26,c and c.date or "xkcd.com","small")
  tx(W-20,H-26,"StripDeck","small",1,"right")
  if x.lock and x.lock.done then pcall(x.lock.done,x.lock) end
end
