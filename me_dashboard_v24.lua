local c=require("component")
local clock=require("computer")
local ev=require("event")
local u=require("unicode")
-- Подпись, ID и damage, либо список пар {ID, damage}. false = требуется идентификация.
local watch={
  {"Золото", "minecraft:gold_ingot"},
  {"Серебро", {{"ThermalFoundation:material",66},{"IC2:itemIngot",6}}, true},
  {"Железо", "minecraft:iron_ingot"},
  {"Олово", {{"ThermalFoundation:material",65},{"IC2:itemIngot",1}}, true},
  {"Медь", {{"ThermalFoundation:material",64},{"IC2:itemIngot",0}}, true},
  {"Свинец", {{"ThermalFoundation:material",67},{"IC2:itemIngot",5}}, true},
  {"Лазурит", "minecraft:dye", 4},
  {"Материя", "dwcity:Materia"},
  {"Палладий", "dwcity:SmallPalladium"},
}
if #watch==0 or not c.isAvailable("me_controller") or not c.isAvailable("gpu") then
  io.stderr:write("Нужны список ресурсов, МЭ-контроллер и видеокарта.\n")
  return
end
local me,g=c.me_controller,c.gpu
local originalW,originalH=g.getResolution()
local maxW,maxH=g.maxResolution()
local targetW,targetH=math.min(maxW,50),math.min(maxH,16)
if targetW<45 or targetH<16 then io.stderr:write("Нужно разрешение от 45 x 16.\n"); return end
if originalW~=targetW or originalH~=targetH then g.setResolution(targetW,targetH) end
local w,h=g.getResolution()
local rich=g.getDepth()>1
local bg,fg=g.getBackground(),g.getForeground()
local C={base=0x101820,bar=0x183249,sel=0x23465C,white=0xEDF6FF,gray=0x91AABE,
  cyan=0x79E1ED,up=0x80E7AC,down=0xFF928C,yellow=0xFFD281}
-- Золото, серебро, железо, олово, медь, свинец, лазурит, материя, палладий.
local resourceColor={0xFFD34D,0xE7EDF7,0xC6AF9C,0xA7E7DF,0xFF8F55,0xABA5D2,0x679BFF,0xF57DDF,0xA9D27B}
local hist,fail={},{}
for i=1,#watch do hist[i]={} end
local step=math.max(2.5,60/#watch)
local sel,scan=1,1
-- Экран 3×2: 50×16 знаков, все девять строк без прокрутки.
local rows=9
local sep=w-32
local cw=8
local function text(s,n)
  if u.len(s)>n then return u.sub(s,1,n-1).."…" end
  return s
end
local function paint(x,y,s,t,b)
  g.setForeground(rich and t or 0xFFFFFF)
  g.setBackground(rich and b or 0)
  g.set(x,y,s)
end
local function row(y,back)
  g.setBackground(rich and back or 0)
  g.fill(1,y,w,1," ")
end
local function num(n,signed)
  if n==nil then return "--",C.gray end
  local a=math.abs(n)
  local prefix=n<0 and "-" or (signed and n>0 and "+" or "")
  local color=signed and (n>0 and C.up or (n<0 and C.down or C.gray)) or C.white
  local v=a>=1e9 and string.format("%.1fG",a/1e9) or
    a>=1e6 and string.format("%.1fM",a/1e6) or
    a>=1e4 and string.format("%.1fk",a/1e3) or string.format("%.0f",a)
  if signed and a>0 and a<1 then v=string.format("%.1f",a) end
  return prefix..v,color
end
local function totals(i)
  local q=hist[i]
  local b,a=q[#q],q[#q-1]
  if not b or fail[i] then return nil end
  local rate=a and b.t>a.t and (b.n-a.n)*60/(b.t-a.t) or nil
  local v15,v60
  for k=#q-1,1,-1 do
    local dt=b.t-q[k].t
    if not v15 and dt>=900 and dt<=900+step*#watch*2 then v15=b.n-q[k].n end
    if dt>=3600 then
      if dt<=3600+step*#watch*2 then v60=b.n-q[k].n end
      break
    end
  end
  return b.n,rate,v15,v60
end
local function read(i)
  local e=watch[i]
  if not e[2] then return end
  local variants=type(e[2])=="table" and e[2] or {{e[2],e[3]}}
  local n=0
  for _,v in ipairs(variants) do
    local ok,t,err=pcall(me.getItemsInNetwork,{name=v[1],damage=v[2]})
    if not ok or type(t)~="table" then fail[i]=tostring(ok and (err or "нет ответа") or t); return end
    for _,stack in pairs(t) do n=n+(tonumber(stack.size) or 0) end
    if #variants>1 then os.sleep(0) end
  end
  fail[i]=nil
  local q=hist[i]
  q[#q+1]={t=clock.uptime(),n=n}
  if #q>64 then table.remove(q,1) end
end
local function draw()
  g.setBackground(rich and C.base or 0)
  g.fill(1,1,w,h," ")
  row(1,C.bar)
  paint(2,1,text("МЭ МОНИТОР 2.4  |  3×2  |  РЕСУРСЫ: "..#watch,w-2),C.cyan,C.bar)
  paint(2,2,text("↑ ↓: график   Q: выход",w-2),C.gray,C.base)
  row(3,C.bar)
  paint(2,3,"РЕСУРС",C.cyan,C.bar)
  for j,s in ipairs({"ОСТАТОК","/МИН","Δ 15М","Δ 1Ч"}) do paint(sep+(j-1)*cw,3,s,C.cyan,C.bar) end
  local first=math.floor((sel-1)/rows)*rows+1
  for k=0,rows-1 do
    local i,y=first+k,4+k
    if watch[i] then
      local back=i==sel and C.sel or C.base
      row(y,back)
      paint(2,y,text((i==sel and "> " or "  ")..watch[i][1],sep-2),resourceColor[i] or C.white,back)
      if not watch[i][2] then paint(sep,y,text("НУЖЕН ID",cw-1),C.yellow,back)
      elseif fail[i] then paint(sep,y,"ОШИБКА",C.yellow,back)
      else
        local a,b,d,e=totals(i)
        local v={a,b,d,e}
        for j=1,4 do
          local s,ink=num(v[j],j>1)
          if j==1 and type(watch[i][2])=="table" and v[j]==0 then s,ink="0?",C.yellow end
          paint(sep+(j-1)*cw,y,text(s,cw-1),ink,back)
        end
      end
    end
  end
  row(13,C.bar)
  local q=hist[sel]
  local now=totals(sel)
  local title=watch[sel][1].." / История запаса"
  if now then title=title.." / "..num(now) end
  paint(2,13,text(title,w-2),resourceColor[sel] or C.cyan,C.bar)
  if not watch[sel][2] then
    paint(2,14,text("Уточните: предмет, капсула или жидкость.",w-2),C.yellow,C.base)
  elseif fail[sel] then
    paint(2,14,text(fail[sel],w-2),C.yellow,C.base)
  elseif #q<2 then
    paint(2,14,"График появится после двух замеров.",C.gray,C.base)
  else
    local start=math.max(1,#q-math.min(46,w-2)+1)
    local lo,hi=q[start].n,q[start].n
    for k=start+1,#q do lo=math.min(lo,q[k].n); hi=math.max(hi,q[k].n) end
    local glyphs={"▁","▂","▃","▄","▅","▆","▇","█"}
    for k=start,#q do
      local level=hi==lo and 12 or 1+math.floor(15*(q[k].n-lo)/(hi-lo)+0.5)
      for j=0,math.floor((level-1)/8) do
        paint(k-start+2,15-j,glyphs[math.min(8,level-8*j)],resourceColor[sel] or C.cyan,C.base)
      end
    end
  end
  paint(2,h,text("Δ: чистое изменение  |  0?: проверьте ID",w-2),C.gray,C.base)
end
local function restore()
  if w~=originalW or h~=originalH then g.setResolution(originalW,originalH) end
  g.setForeground(fg);g.setBackground(bg)
  require("term").clear()
end
local function run()
  while true do
    read(scan)
    scan=scan%#watch+1
    draw()
    local deadline=clock.uptime()+step
    while true do
      local left=deadline-clock.uptime()
      if left<=0 then break end
      local signal,_,char,key=ev.pull(left,"key_down")
      if not signal then break end
      if key==16 or char==113 or char==81 then return end
      if key==200 then sel=(sel-2)%#watch+1; draw()
      elseif key==208 then sel=sel%#watch+1; draw() end
    end
  end
end
local ok,e=pcall(run)
restore()
if not ok then io.stderr:write(tostring(e).."\n") end
