
-- Lucide for Luau / Roblox. Original renderer; icon artwork from Lucide (ISC/MIT).
-- https://lucide.dev/license  |  https://github.com/lucide-icons/lucide
local Library = { Version = "2.0.0" }
local DEFAULT = { Color = "#ffffff", StrokeWidth = 3, Size = 256,
    NonScalingStroke = false, Supersampling = 3, DiskCache = true }
Library.Settings = table.clone(DEFAULT)
local env = (getgenv and getgenv()) or _G
local function api(name)
    if env and env[name] ~= nil then return env[name] end
    if _G and _G[name] ~= nil then return _G[name] end
    if getfenv then local ok, scope = pcall(getfenv); if ok and scope then return scope[name] end end
end
local read, write, exists, mkdir, isdir = api("readfile"), api("writefile"), api("isfile"), api("makefolder"), api("isfolder")
local asset = api("getcustomasset") or api("getsynasset")
local dir = "AffectionIconCache"
local sources, geometry, memory, assets, aliases, custom = {}, {}, {}, {}, {home="house", close="x", menu="menu", ["settings-2"]="settings-2", ["sliders-horizontal"]="sliders-horizontal", ["layout-grid"]="layout-grid", ["arrow-up-right"]="arrow-up-right", ["user-round"]="user-round", ["scan-line"]="scan-line", ["panel-bottom"]="panel-bottom", ["chevron-left"]="chevron-left", ["chevron-right"]="chevron-right", ["circle-help"]="circle-help", ["palette"]="palette", ["list"]="list", ["move-3d"]="move-3d", ["box"]="box", ["target"]="target"}, {}
local pending, fifo = {}, {}
local maxMemory = 48
local function diskReady()
    if not (read and write and mkdir and isdir) then return false end
    local ok = pcall(function() if not isdir(dir) then mkdir(dir) end end)
    return ok
end
local function diskRead(path)
    if not read then return nil end
    local ok, data = pcall(function() if exists and not exists(path) then return nil end return read(path) end)
    return ok and data or nil
end
local function normalizeName(name)
    assert(type(name)=="string", "Lucide: name must be a string")
    name = name:gsub("(%u)(%u%l)", "%1-%2"):gsub("(%l%d?)(%u)", "%1-%2"):gsub("[%s_]+", "-"):lower()
    assert(#name <= 100 and name:match("^[a-z0-9][a-z0-9%-]*$"), "Lucide: invalid icon name")
    return name
end
local function nameOf(name)
    name=normalizeName(name); return aliases[name] or name
end
local function colorOf(c)
    if typeof(c)=="Color3" then return string.format("#%02x%02x%02x", math.floor(c.R*255+.5),math.floor(c.G*255+.5),math.floor(c.B*255+.5)) end
    assert(type(c)=="string", "Lucide: Color must be hex or Color3")
    c=c:lower():gsub("^#", "")
    if #c==3 then c=c:gsub("(.)", "%1%1") end
    assert(#c==6 and c:match("^%x+$"), "Lucide: invalid hex color")
    return "#"..c
end
local function options(overrides, base)
    local o = table.clone(base or Library.Settings)
    for k,v in pairs(overrides or {}) do assert(DEFAULT[k]~=nil, "Lucide: unknown setting "..tostring(k)); o[k]=v end
    o.Color = colorOf(o.Color)
    assert(type(o.Size)=="number" and o.Size%1==0 and o.Size>=16 and o.Size<=512,"Lucide: Size must be integer 16..512")
    assert(type(o.StrokeWidth)=="number" and o.StrokeWidth>=0.25 and o.StrokeWidth<=6,"Lucide: StrokeWidth must be 0.25..6")
    assert(type(o.Supersampling)=="number" and o.Supersampling%1==0 and o.Supersampling>=1 and o.Supersampling<=4,"Lucide: Supersampling must be 1..4")
    assert(type(o.NonScalingStroke)=="boolean" and type(o.DiskCache)=="boolean", "Lucide: expected boolean")
    return o
end
function Library.Configure(o) Library.Settings=options(o); return Library end
function Library.Common(name, properties, overrides)
    return Library.Create(name, properties or {}, overrides or { Color = "#e8e8e8", Size = 128, StrokeWidth = 2.5 })
end
function Library.Reset() Library.Settings=table.clone(DEFAULT); return Library end
local function hash(s)
    local h=5381
    for i=1,#s do h=(h*33+s:byte(i))%4294967296 end
    return string.format("%08x",h)
end
local function fetch(name, useDisk)
    if custom[name] then return custom[name] end
    if sources[name] then return sources[name] end
    local path=dir.."/"..name..".svg"
    local svg=useDisk and diskRead(path)
    if type(svg)~="string" or not svg:find("<svg",1,true) then
        local urls={"https://raw.githubusercontent.com/lucide-icons/lucide/main/icons/"..name..".svg", "https://cdn.jsdelivr.net/npm/lucide-static@latest/icons/"..name..".svg", "https://api.iconify.design/lucide/"..name..".svg"}
        local req=api("request") or api("http_request") or (api("syn") and api("syn").request)
        for _,url in ipairs(urls) do
            local ok, body=pcall(function()
                if req then local res=req({Url=url,Method="GET"}); assert(res.StatusCode==200 or res.StatusCode==nil); return res.Body end
                return game:HttpGet(url)
            end)
            if ok and type(body)=="string" and #body<100000 and body:find("<svg",1,true) then svg=body; break end
        end
        assert(type(svg)=="string" and svg:find("<svg",1,true), "Lucide: icon unavailable: "..name)
        if useDisk and diskReady() then pcall(write,path,svg) end
    end
    sources[name]=svg; return svg
end
-- SVG number scanner, including packed negatives, decimals, exponents, and arc flags.
local function scanner(s)
    local i=1
    local function skip() while s:sub(i,i):match("[%s,]") do i=i+1 end end
    local function peek() skip(); return s:sub(i,i) end
    local function number(flag)
        skip()
        if flag then local v=s:sub(i,i); assert(v=="0" or v=="1","Lucide: invalid arc flag"); i=i+1; return tonumber(v) end
        local sub=s:sub(i)
        local token=sub:match("^[+-]?%d+%.?%d*[eE][+-]?%d+") or sub:match("^[+-]?%.%d+[eE][+-]?%d+") or sub:match("^[+-]?%d+%.?%d*") or sub:match("^[+-]?%.%d+")
        assert(token,"Lucide: invalid SVG number near "..sub:sub(1,20)); i=i+#token; return tonumber(token)
    end
    return peek,number,function() local c=peek(); i=i+1; return c end
end
local sqrt,sin,cos,ceil,abs,pi=math.sqrt,math.sin,math.cos,math.ceil,math.abs,math.pi
local function length(x,y) return sqrt(x*x+y*y) end
local function segments(svg,scale)
    local out={}
    local function line(x,y,a,b) out[#out+1]={x,y,a,b} end
    local function steps(v) return math.max(1,math.min(256,ceil(v*scale/3))) end
    local function cubic(x,y,a,b,c,d,e,f)
        local n=steps(length(a-x,b-y)+length(c-a,d-b)+length(e-c,f-d)); local px,py=x,y
        for k=1,n do local t=k/n; local u=1-t; local nx=u^3*x+3*u*u*t*a+3*u*t*t*c+t^3*e; local ny=u^3*y+3*u*u*t*b+3*u*t*t*d+t^3*f; line(px,py,nx,ny); px,py=nx,ny end
    end
    local function quad(x,y,a,b,c,d) cubic(x,y,x+2*(a-x)/3,y+2*(b-y)/3,c+2*(a-c)/3,d+2*(b-d)/3,c,d) end
    local function arc(x,y,rx,ry,angle,large,sweep,ex,ey)
        rx,ry=abs(rx),abs(ry)
        if x==ex and y==ey then return end
        if rx==0 or ry==0 then line(x,y,ex,ey); return end
        local phi=angle*pi/180; local cp,sp=cos(phi),sin(phi)
        local dx,dy=(x-ex)/2,(y-ey)/2
        local xp,yp=cp*dx+sp*dy,-sp*dx+cp*dy
        local q=xp*xp/(rx*rx)+yp*yp/(ry*ry)
        if q>1 then local k=sqrt(q); rx,ry=rx*k,ry*k end
        local r2,s2=rx*rx,ry*ry
        local den=r2*yp*yp+s2*xp*xp
        local coef=(large==sweep and -1 or 1)*sqrt(math.max(0,(r2*s2-den)/den))
        local cxp,cyp=coef*rx*yp/ry,-coef*ry*xp/rx
        local cx,cy=cp*cxp-sp*cyp+(x+ex)/2,sp*cxp+cp*cyp+(y+ey)/2
        local ux,uy=(xp-cxp)/rx,(yp-cyp)/ry
        local vx,vy=(-xp-cxp)/rx,(-yp-cyp)/ry
        local start=math.atan2(uy,ux); local delta=math.atan2(ux*vy-uy*vx,ux*vx+uy*vy)
        if sweep==0 and delta>0 then delta=delta-2*pi elseif sweep==1 and delta<0 then delta=delta+2*pi end
        local n=steps(abs(delta)*math.max(rx,ry)); local px,py=x,y
        for k=1,n do local t=start+delta*k/n; local nx=cx+cp*rx*cos(t)-sp*ry*sin(t); local ny=cy+sp*rx*cos(t)+cp*ry*sin(t); if k==n then nx,ny=ex,ey end; line(px,py,nx,ny); px,py=nx,ny end
    end
    local function path(d)
        local peek,num,take=scanner(d); local x,y,mx,my=0,0,0,0; local cmd,prev="",""; local cx,cy,qx,qy=0,0,0,0
        while peek()~="" do
            if peek():match("%a") then cmd=take() end
            assert(cmd~="","Lucide: SVG command missing")
            local u=cmd:upper(); local rel=cmd~=u
            local function point() local a,b=num(),num(); if rel then a,b=a+x,b+y end; return a,b end
            if u=="M" then x,y=point(); mx,my=x,y; cmd=rel and "l" or "L"
            elseif u=="L" then local a,b=point(); line(x,y,a,b); x,y=a,b
            elseif u=="H" then local a=num(); if rel then a=a+x end; line(x,y,a,y); x=a
            elseif u=="V" then local b=num(); if rel then b=b+y end; line(x,y,x,b); y=b
            elseif u=="C" then local a,b=point(); local c,e=point(); local f,g=point(); cubic(x,y,a,b,c,e,f,g); cx,cy=c,e; x,y=f,g
            elseif u=="S" then local a,b=x,y; if prev=="C" or prev=="S" then a,b=2*x-cx,2*y-cy end; local c,e=point(); local f,g=point(); cubic(x,y,a,b,c,e,f,g); cx,cy=c,e; x,y=f,g
            elseif u=="Q" then local a,b=point(); local c,e=point(); quad(x,y,a,b,c,e); qx,qy=a,b; x,y=c,e
            elseif u=="T" then local a,b=x,y; if prev=="Q" or prev=="T" then a,b=2*x-qx,2*y-qy end; local c,e=point(); quad(x,y,a,b,c,e); qx,qy=a,b; x,y=c,e
            elseif u=="A" then local rx,ry,r,l,s=num(),num(),num(),num(true),num(true); local a,b=point(); arc(x,y,rx,ry,r,l,s,a,b); x,y=a,b
            elseif u=="Z" then if x~=mx or y~=my then line(x,y,mx,my) end; x,y=mx,my; cmd=""
            else error("Lucide: unsupported SVG path command "..u) end
            prev=u
        end
    end
    local function ellipse(x,y,rx,ry)
        local n=math.max(12,steps(2*pi*math.max(rx,ry))); local px,py=x+rx,y
        for k=1,n do local t=2*pi*k/n; local nx,ny=x+rx*cos(t),y+ry*sin(t); line(px,py,nx,ny); px,py=nx,ny end
    end
    local function attrs(s)
        local a={}; for k,q,v in s:gmatch("([%w_:%-]+)%s*=%s*(['\"])(.-)%2") do a[k]=v end; return a
    end
    local root=attrs(svg:match("<svg%s+([^>]+)>") or "")
    assert((root.viewBox or "24"):match("^%s*0[%s,]+0[%s,]+24[%s,]+24%s*$") or root.viewBox==nil,"Lucide: only 24x24 viewBox supported")
    for tag,raw in svg:gmatch("<([%a][%w:%-]*)%s*([^<>]-)>") do
        local a=attrs(raw)
        assert(not a.transform,"Lucide: transformed SVG elements are not supported")
        local function v(k,d) return tonumber(a[k]) or d or 0 end
        if tag=="path" then path(assert(a.d,"Lucide: missing path data"))
        elseif tag=="circle" then ellipse(v("cx"),v("cy"),v("r"),v("r"))
        elseif tag=="ellipse" then ellipse(v("cx"),v("cy"),v("rx"),v("ry"))
        elseif tag=="line" then line(v("x1"),v("y1"),v("x2"),v("y2"))
        elseif tag=="polyline" or tag=="polygon" then
            local peek,num=scanner(a.points or ""); local x,y=num(),num(); local sx,sy=x,y
            while peek()~="" do local nx,ny=num(),num(); line(x,y,nx,ny); x,y=nx,ny end
            if tag=="polygon" then line(x,y,sx,sy) end
        elseif tag=="rect" then
            local x,y,w,h=v("x"),v("y"),v("width"),v("height"); local rx=math.min(w/2,v("rx",v("ry"))); local ry=math.min(h/2,v("ry",rx))
            if rx<=0 or ry<=0 then line(x,y,x+w,y); line(x+w,y,x+w,y+h); line(x+w,y+h,x,y+h); line(x,y+h,x,y)
            else
                line(x+rx,y,x+w-rx,y); arc(x+w-rx,y,rx,ry,0,0,1,x+w,y+ry)
                line(x+w,y+ry,x+w,y+h-ry); arc(x+w,y+h-ry,rx,ry,0,0,1,x+w-rx,y+h)
                line(x+w-rx,y+h,x+rx,y+h); arc(x+rx,y+h,rx,ry,0,0,1,x,y+h-ry)
                line(x,y+h-ry,x,y+ry); arc(x,y+ry,rx,ry,0,0,1,x+rx,y)
            end
        end
    end
    assert(#out>0 and #out<=20000,"Lucide: empty or overly complex SVG")
    return out
end
-- Round-capped, round-joined stroke rasterization with supersampled alpha coverage.
local function raster(svg,o)
    local size,ss=o.Size,o.Supersampling; local n=size*ss; local scale=n/24
    local radius=o.StrokeWidth/2*(o.NonScalingStroke and ss or scale)
    local mask=buffer.create(n*n); local r2=radius*radius
    local gkey=hash(svg)..":"..n; local lines=geometry[gkey]
    if not lines then lines=segments(svg,scale); if next(geometry) and #fifo%16==0 then geometry={} end; geometry[gkey]=lines end
    for _,s in ipairs(lines) do
        local x,y,a,b=s[1]*scale,s[2]*scale,s[3]*scale,s[4]*scale; local dx,dy=a-x,b-y; local d2=dx*dx+dy*dy
        local minx=math.max(0,math.floor(math.min(x,a)-radius)); local maxx=math.min(n-1,ceil(math.max(x,a)+radius))
        local miny=math.max(0,math.floor(math.min(y,b)-radius)); local maxy=math.min(n-1,ceil(math.max(y,b)+radius))
        for yy=miny,maxy do
            local py=yy+.5-y; local row=yy*n
            for xx=minx,maxx do
                if buffer.readu8(mask,row+xx)==0 then
                    local px=xx+.5-x; local t=d2>0 and math.max(0,math.min(1,(px*dx+py*dy)/d2)) or 0
                    local ex,ey=px-t*dx,py-t*dy
                    if ex*ex+ey*ey<=r2 then buffer.writeu8(mask,row+xx,1) end
                end
            end
        end
    end
    local r,g,b=tonumber(o.Color:sub(2,3),16),tonumber(o.Color:sub(4,5),16),tonumber(o.Color:sub(6,7),16)
    local rgba=buffer.create(size*size*4)
    for y=0,size-1 do for x=0,size-1 do
        local count=0; for sy=0,ss-1 do for sx=0,ss-1 do count=count+buffer.readu8(mask,(y*ss+sy)*n+x*ss+sx) end end
        local p=(y*size+x)*4; buffer.writeu8(rgba,p,r); buffer.writeu8(rgba,p+1,g); buffer.writeu8(rgba,p+2,b); buffer.writeu8(rgba,p+3,math.floor(count*255/(ss*ss)+.5))
    end end
    return rgba
end
-- PNG RGBA8 encoder, standard CRC32, Adler32 and zlib stored blocks.
local bx,ba,br=bit32.bxor,bit32.band,bit32.rshift
local crcTable={}
for i=0,255 do local c=i; for _=1,8 do c=ba(c,1)==1 and bx(br(c,1),0xedb88320) or br(c,1) end; crcTable[i]=c end
local function be(n) return string.char(ba(br(n,24),255),ba(br(n,16),255),ba(br(n,8),255),ba(n,255)) end
local function chunk(kind,data)
    local s=kind..data; local c=0xffffffff
    for i=1,#s do c=bx(br(c,8),crcTable[ba(bx(c,s:byte(i)),255)]) end
    return be(#data)..s..be(bx(c,0xffffffff))
end
local signature="\137PNG\r\n\26\n"
local function encode(rgba,size)
    local raw=buffer.tostring(rgba); local rows={}; local stride=size*4
    for y=0,size-1 do rows[y+1]="\0"..raw:sub(y*stride+1,(y+1)*stride) end
    raw=table.concat(rows); local z={"\120\1"}; local a,b=1,0
    for i=1,#raw do a=(a+raw:byte(i))%65521; b=(b+a)%65521 end
    for i=1,#raw,65535 do local len=math.min(65535,#raw-i+1); local inv=65535-len; z[#z+1]=string.char(i+len>#raw and 1 or 0,len%256,math.floor(len/256),inv%256,math.floor(inv/256))..raw:sub(i,i+len-1) end
    z[#z+1]=be(b*65536+a)
    return signature..chunk("IHDR",be(size)..be(size)..string.char(8,6,0,0,0))..chunk("IDAT",table.concat(z))..chunk("IEND","")
end
local function keyFor(name,svg,o)
    return name.."_"..hash(svg).."_"..o.Color:sub(2).."_"..string.format("%.17g",o.StrokeWidth):gsub("%.","p").."_"..o.Size.."_"..(o.NonScalingStroke and "1" or "0").."_"..o.Supersampling
end
local function getPNG(name,overrides)
    name=nameOf(name); local o=options(overrides); local svg=fetch(name,o.DiskCache); local key=keyFor(name,svg,o); local path=dir.."/"..key..".png"
    if memory[key] then return memory[key],key,path,o end
    if pending[key] then while pending[key] do task.wait() end; if memory[key] then return memory[key],key,path,o end end
    pending[key]=true
    local ok,png=pcall(function()
        local cached=o.DiskCache and diskRead(path)
        if type(cached)=="string" and cached:sub(1,8)==signature then return cached end
        local data=encode(raster(svg,o),o.Size)
        if o.DiskCache and diskReady() then pcall(write,path,data) end
        return data
    end)
    pending[key]=nil; if not ok then error(png,2) end
    memory[key]=png; fifo[#fifo+1]=key
    if #fifo>maxMemory then memory[table.remove(fifo,1)]=nil end
    return png,key,path,o
end
function Library.GetPNG(name,o) local data=getPNG(name,o); return data end
function Library.GetSVG(name) return fetch(nameOf(name),options().DiskCache) end
function Library.Icon(name,o)
    assert(asset,"Lucide: executor has no getcustomasset/getsynasset; use GetPNG or Apply with EditableImage")
    local png,key,path=getPNG(name,o)
    if assets[key] then return assets[key] end
    assert(diskReady(),"Lucide: executor asset loading requires filesystem APIs")
    if diskRead(path)~=png then write(path,png) end
    local uri=asset(path); assert(type(uri)=="string" and #uri>0,"Lucide: asset loader returned no URI"); assets[key]=uri; return uri
end
function Library.Apply(target,name,o)
    assert(typeof(target)=="Instance" and (target:IsA("ImageLabel") or target:IsA("ImageButton")),"Lucide: expected ImageLabel or ImageButton")
    if asset and diskReady() then
        local ok,uri=pcall(Library.Icon,name,o)
        if ok then target.Image=uri; target.ImageColor3=Color3.new(1,1,1); target.ImageRectOffset=Vector2.zero; target.ImageRectSize=Vector2.zero; return target end
    end
    local opt=options(o); local rgba=raster(fetch(nameOf(name),opt.DiskCache),opt)
    local image=game:GetService("AssetService"):CreateEditableImage({Size=Vector2.new(opt.Size,opt.Size)})
    assert(image,"Lucide: EditableImage unavailable or memory budget exceeded")
    image:WritePixelsBuffer(Vector2.zero,Vector2.new(opt.Size,opt.Size),rgba)
    target.ImageContent=Content.fromObject(image); target.ImageColor3=Color3.new(1,1,1); target.ImageRectOffset=Vector2.zero; target.ImageRectSize=Vector2.zero
    return target,image -- caller owns the EditableImage; destroy it when no longer used
end
function Library.Create(name,properties,o)
    properties=properties or {}; local class=properties.ClassName or "ImageLabel"
    assert(class=="ImageLabel" or class=="ImageButton","Lucide: invalid image class")
    local obj=Instance.new(class); obj.BackgroundTransparency=1; obj.Size=UDim2.fromOffset(24,24); obj.ScaleType=Enum.ScaleType.Fit
    if class=="ImageButton" then obj.AutoButtonColor=false end
    local ok,result,editable=pcall(function()
        local _,image=Library.Apply(obj,name,o)
        for k,v in pairs(properties) do if k~="ClassName" and k~="Parent" then obj[k]=v end end
        obj.Parent=properties.Parent; return obj,image
    end)
    if not ok then obj:Destroy(); error(result,2) end; return result,editable
end
function Library.ApplyDrawing(target,name,o) target.Data=Library.GetPNG(name,o); return target end
function Library.Set(target,name,o)
    if typeof(target)=="Instance" then return Library.Apply(target,name,o) end
    return Library.ApplyDrawing(target,name,o)
end
function Library.Drawing(name,properties,o)
    local d=api("Drawing"); assert(d and d.new,"Lucide: Drawing API unavailable")
    local obj=d.new("Image"); local ok,err=pcall(function()
        obj.Size=Vector2.new(24,24); obj.Visible=false; Library.ApplyDrawing(obj,name,o)
        for k,v in pairs(properties or {}) do obj[k]=v end
    end)
    if not ok then pcall(function() obj:Remove() end); error(err,2) end; return obj
end
function Library.Preload(names,o,mode)
    local results,errors={},{}; assert(mode==nil or mode=="PNG" or mode=="Asset","Lucide: invalid preload mode")
    local fn=mode=="PNG" and Library.GetPNG or Library.Icon
    for _,name in ipairs(names) do local ok,res=pcall(fn,name,o); if ok then results[name]=res else errors[name]=tostring(res) end; task.wait() end
    return results,errors
end
function Library.Alias(alias,name) local a=normalizeName(alias); local n=nameOf(name); aliases[a]=n; return Library end
function Library.Register(name,svg)
    name=nameOf(name); assert(type(svg)=="string" and #svg<100000 and svg:find("<svg",1,true),"Lucide: expected SVG string")
    segments(svg,4); custom[name]=svg; return Library
end
function Library.ClearMemory() memory={}; fifo={}; geometry={}; assets={}; sources={} end
function Library.Capabilities() return {CustomAsset=asset~=nil, Filesystem=diskReady(), Drawing=api("Drawing")~=nil, Buffer=buffer~=nil} end
return Library
