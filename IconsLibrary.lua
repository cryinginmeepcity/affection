
-- Lucide for Luau / Roblox. Original renderer; icon artwork from Lucide (ISC/MIT).
-- https://lucide.dev/license  |  https://github.com/lucide-icons/lucide
local Library = { Version = "1.3.0" }
local DEFAULT = { Color = "#ffffff", StrokeWidth = 1.85, Size = 64,
    NonScalingStroke = false, Supersampling = 3, DiskCache = true }
if type(table.clone) ~= "function" then
    function table.clone(source)
        local result = {}
        for key, value in pairs(source or {}) do result[key] = value end
        return result
    end
end
Library.Settings = table.clone(DEFAULT)
local env = (getgenv and getgenv()) or _G
local function api(name)
    local value = env and env[name]
    if value ~= nil then return value end
    local ok, result = pcall(function()
        return getfenv and getfenv()[name]
    end)
    return ok and result or nil
end
local read, write, exists, mkdir, isdir = api("readfile"), api("writefile"), api("isfile"), api("makefolder"), api("isfolder")
local listfiles, delfile = api("listfiles"), api("delfile")
local asset = api("getcustomasset") or api("getsynasset")
local dir = "LucideCache_v1"
local sources, geometry, memory, assets, aliases, custom = {}, {}, {}, {}, {house="home", close="x", menu="menu"}, {}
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
function Library.Reset() Library.Settings=table.clone(DEFAULT); return Library end
local function hash(s)
    local h=5381
    for i=1,#s do h=(h*33+s:byte(i))%4294967296 end
    return string.format("%08x",h)
end
local function fetch(name, useDisk)
    if custom[name] then return custom[name] end
    if sources[name] then return sources[name] end
    local path=dir.."/lucide_src_"..name..".svg"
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
-- Cached artwork. Four separate uses share the PNG and EditableImage paths.
-- Shadow is a nine-slice alpha mask with transparent outer pixels. The three
-- other images are independent tonal studies at their final display aspect.
local studies = {}
local dimensions = { shadow = 144, silver = 448, ribbon = 368, stage = 256 }
local function rasterStudy(kind)
	if studies[kind] then return studies[kind] end
	local size = dimensions[kind]
	local rgba = buffer.create(size * size * 4)
	local exp, sqrt, sin = math.exp, math.sqrt, math.sin
	local max, min, abs = math.max, math.min, math.abs
	local function bell(v, spread)
		return exp(-(v * v) / (spread * spread))
	end
	local state = 701
	local function dither(level, strength)
		state = (state * 48271) % 2147483647
		local grain = (state / 2147483647 - 0.5) * strength
		return math.clamp(math.floor(level + grain + 0.5), 0, 255)
	end
	-- A signed distance field around a rounded box. Coordinates are deliberately
	-- evaluated at pixel centres so the two ends of each stretch region match.
	local function shadow(i, j)
		local dx = abs(i - 71.5) - 19
		local dy = abs(j - 71.5) - 19
		local d = sqrt(max(dx, 0)^2 + max(dy, 0)^2) + min(max(dx, dy), 0) - 17
		local broad = 140 / (1 + exp((d + 0.7) / 6.7))
		local contact = 87 / (1 + exp((d + 1.5) / 1.65))
		return math.floor((broad + contact) * math.clamp((35 - d) / 7, 0, 1) + 0.5) * 16777216
	end
	-- Diffuse skylight fading behind the logotype. Offset the brightest points
	-- from the centre so the mark always sits on a quiet part of the image.
	local function silver(x, y)
		local dome = y + 0.086 - 0.30 * x^2 + 0.018 * sin(x * 5.6)
		local cloud = 142 * bell(dome, 0.252)
		local rim = 65 * bell(dome - 0.027, 0.093)
		local a = 38 * bell(x + 0.36, 0.30) * bell(y - 0.024, 0.217)
		local b = 22 * bell(x - 0.31, 0.20) * bell(y - 0.08, 0.14)
		local mist = 16 * bell(y - 0.18, 0.26)
		local level = 9 + cloud + rim + a + b + mist
		local l = dither(level, min(6.7, level * 0.06))
		return 4278190080 + l * 65793
	end
	-- A more directional, low horizon for the panoramic crop in Library.
	local function ribbon(x, y)
		local rise = 0.12 + 0.89 * (x - 0.08)^2 + 0.084 * sin(x * 6.5 + 0.29)
		local t = y - rise
		local band = 63 * bell(t, 0.19)
		local haze = 54 * bell(t - 0.025, 0.28)
		local edge = 127 * bell(t, 0.032 + (x + 0.28)^2 * 0.112) * bell(x + 0.28, 0.24)
		local light = (band + haze + edge) * (1 - 0.72 * bell(x + 0.019, 0.22))
		local l = dither(18 + light, min(6, light * 0.22))
		return 4278190080 + l * 65793
	end
	local function stage(x, y)
		local light = bell(x + 0.068, 0.356) * bell(y - 0.26, 0.355)
		local pool = bell(x, 0.278) * bell(y - 0.812, 0.052)
		local floor = bell(x, 0.17) * bell(y - 0.806, 0.018)
		local l = dither(17 + 27 * light + 28 * pool - 33 * floor, 2.45)
		return 4278190080 + l * 65793
	end
	local shade = kind == "stage" and stage or (kind == "ribbon" and ribbon or silver)
	local last = os.clock()
	for j = 0, size - 1 do
		local y = j / (size - 1)
		for i = 0, size - 1 do
			local pixel = kind == "shadow" and shadow(i, j) or shade(i / (size - 1) - 0.5, y)
			buffer.writeu32(rgba, (j * size + i) * 4, pixel)
		end
		if j % 8 == 7 and os.clock() - last > 0.005 then
			task.wait()
			last = os.clock()
		end
	end
	studies[kind] = { size, rgba }
	return studies[kind]
end

local paintings = {}
function Library.Paint(target, kind)
	assert(dimensions[kind], "Unknown artwork")
	local path = dir .. "/affection_" .. kind .. "_5.png"
	if asset and diskReady() then
		local ok, uri = pcall(function()
			if not assets[path] then
				local png = diskRead(path)
				if not png or png:sub(1, 8) ~= signature then
					local study = rasterStudy(kind)
					write(path, encode(study[2], study[1]))
				end
				assets[path] = asset(path)
			end
			return assets[path]
		end)
		if ok and type(uri) == "string" and uri ~= "" then
			target.Image = uri
			return true
		end
	end
	local study = rasterStudy(kind)
	local entry = paintings[kind]
	if not entry then
		local dimensions = Vector2.new(study[1], study[1])
		local bitmap = game:GetService("AssetService"):CreateEditableImage({ Size = dimensions })
		assert(bitmap, "EditableImage unavailable")
		bitmap:WritePixelsBuffer(Vector2.zero, dimensions, study[2])
		entry = { bitmap = bitmap, uses = 0 }
		paintings[kind] = entry
	end
	if not target.Parent then return false end
	target.ImageContent = Content.fromObject(entry.bitmap)
	entry.uses = entry.uses + 1
	target.Destroying:Connect(function()
		entry.uses = entry.uses - 1
		if entry.uses == 0 then
			entry.bitmap:Destroy()
			paintings[kind] = nil
		end
	end)
	return true
end

local function keyFor(name,svg,o)
    return name.."_"..hash(svg).."_"..o.Color:sub(2).."_"..string.format("%.17g",o.StrokeWidth):gsub("%.","p").."_"..o.Size.."_"..(o.NonScalingStroke and "1" or "0").."_"..o.Supersampling
end
local function getPNG(name,overrides)
    name=nameOf(name); local o=options(overrides); local svg=fetch(name,o.DiskCache); local key=keyFor(name,svg,o); local path=dir.."/lucide_icon_"..key..".png"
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
    local okContent, content = pcall(function() return Content end)
    assert(okContent and content and type(content.fromObject) == "function", "Lucide: Content.fromObject is unavailable")
    target.ImageContent=content.fromObject(image); target.ImageColor3=Color3.new(1,1,1); target.ImageRectOffset=Vector2.zero; target.ImageRectSize=Vector2.zero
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
function Library.Capabilities()
    local editable = false
    local http = api("request") ~= nil or api("http_request") ~= nil
    pcall(function()
        local service = game:GetService("AssetService")
        editable = service and service.CreateEditableImage ~= nil
        http = http or type(game.HttpGet) == "function"
    end)
    return {
        CustomAsset = asset ~= nil,
        Filesystem = diskReady(),
        Drawing = api("Drawing") ~= nil,
        Buffer = buffer ~= nil,
        EditableImage = editable,
        Http = http,
    }
end

-- A small local set keeps the first render useful when an executor blocks HTTP.
-- The geometry is still Lucide-compatible and can be replaced with Register.
local Builtin = {
    ["moon"] = '<svg viewBox="0 0 24 24"><path d="M20.985 12.486C20.718 17.461 16.461 21.267 11.486 20.999C6.512 20.731 2.696 16.475 2.964 11.5C3.211 6.926 6.853 3.282 11.428 3.03C10.159 5.749 10.722 8.976 12.835 11.09C14.95 13.202 18.18 13.76 20.985 12.486Z"/></svg>',
    ["scan"] = '<svg viewBox="0 0 24 24"><path d="M4 7V5a1 1 0 0 1 1-1h2M17 4h2a1 1 0 0 1 1 1v2M20 17v2a1 1 0 0 1-1 1h-2M7 20H5a1 1 0 0 1-1-1v-2"/></svg>',
    ["bookmark"] = '<svg viewBox="0 0 24 24"><path d="m19 21-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v16Z"/></svg>',
    ["keyboard"] = '<svg viewBox="0 0 24 24"><rect x="2" y="5" width="20" height="14" rx="2"/><path d="M6 9h.01M10 9h.01M14 9h.01M18 9h.01M6 12h.01M10 12h.01M14 12h.01M18 12h.01M8 15h8"/></svg>',
    ["sun"] = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5 19 19M5 19l1.5-1.5M17.5 6.5 19 5"/></svg>',
    ["list"] = '<svg viewBox="0 0 24 24"><path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/></svg>',
    ["move-3d"] = '<svg viewBox="0 0 24 24"><path d="M5 3v16h16M2 6l3-3 3 3M18 16l3 3-3 3M5 19 18 6M13 6h5v5"/></svg>',
    ["palette"] = '<svg viewBox="0 0 24 24"><circle cx="13.5" cy="6.5" r=".5"/><circle cx="17.5" cy="10.5" r=".5"/><circle cx="8.5" cy="7.5" r=".5"/><circle cx="6.5" cy="12.5" r=".5"/><path d="M12 22a10 10 0 1 1 10-10 4 4 0 0 1-4 4h-2a2 2 0 0 0-2 2c0 1 2 4-2 4Z"/></svg>',
    ["monitor"] = '<svg viewBox="0 0 24 24"><rect x="2" y="3" width="20" height="14" rx="2"/><path d="M8 21h8M12 17v4"/></svg>',
    ["mouse-pointer-click"] = '<svg viewBox="0 0 24 24"><path d="M5 3l1.5 3M3 10h3M10 3v3M4 16l2-2M14 6l2-2M9 9l5 13 2-6 6-2z"/></svg>',
    ["eye"] = '<svg viewBox="0 0 24 24"><path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/></svg>',
    ["folder"] = '<svg viewBox="0 0 24 24"><path d="M20 20H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4l3 3h9a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2Z"/></svg>',
    ["toggle-right"] = '<svg viewBox="0 0 24 24"><rect x="2" y="6" width="20" height="12" rx="6"/><circle cx="16" cy="12" r="2"/></svg>',
    ["sliders-vertical"] = '<svg viewBox="0 0 24 24"><path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3"/><circle cx="4" cy="12" r="2"/><circle cx="12" cy="10" r="2"/><circle cx="20" cy="14" r="2"/></svg>',
    ["external-link"] = '<svg viewBox="0 0 24 24"><path d="M15 3h6v6M10 14 21 3M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/></svg>',
    ["circle-check"] = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><path d="m9 12 2 2 4-4"/></svg>',
    ["maximize-2"] = '<svg viewBox="0 0 24 24"><path d="M15 3h6v6M9 21H3v-6M21 3l-7 7M3 21l7-7"/></svg>',
    ["chevron-left"] = '<svg viewBox="0 0 24 24"><path d="m15 18-6-6 6-6"/></svg>',
    ["user"] = '<svg viewBox="0 0 24 24"><path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>',
    ["check"] = '<svg viewBox="0 0 24 24"><path d="M20 6 9 17l-5-5"/></svg>',
    ["x"] = '<svg viewBox="0 0 24 24"><path d="m18 6-12 12M6 6l12 12"/></svg>',
    ["plus"] = '<svg viewBox="0 0 24 24"><path d="M5 12h14M12 5v14"/></svg>',
    ["minus"] = '<svg viewBox="0 0 24 24"><path d="M5 12h14"/></svg>',
    ["search"] = '<svg viewBox="0 0 24 24"><circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/></svg>',
    ["home"] = '<svg viewBox="0 0 24 24"><path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z"/><path d="M9 21v-6h6v6"/></svg>',
    ["settings"] = '<svg viewBox="0 0 24 24"><path d="M9.67 4.36a2.43 2.43 0 0 1 4.66 0 2.43 2.43 0 0 0 2.97 1.72 2.43 2.43 0 0 1 2.33 4.03 2.43 2.43 0 0 0 0 3.78 2.43 2.43 0 0 1-2.33 4.03 2.43 2.43 0 0 0-2.97 1.72 2.43 2.43 0 0 1-4.66 0 2.43 2.43 0 0 0-2.97-1.72 2.43 2.43 0 0 1-2.33-4.03 2.43 2.43 0 0 0 0-3.78A2.43 2.43 0 0 1 6.7 6.08a2.43 2.43 0 0 0 2.97-1.72Z"/><circle cx="12" cy="12" r="3.2"/></svg>',
    ["users"] = '<svg viewBox="0 0 24 24"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/></svg>',
    ["box"] = '<svg viewBox="0 0 24 24"><path d="M20 16.9a2 2 0 0 1-1 1.73l-6 3.46a2 2 0 0 1-2 0l-6-3.46a2 2 0 0 1-1-1.73V7.1a2 2 0 0 1 1-1.73l6-3.46a2 2 0 0 1 2 0l6 3.46a2 2 0 0 1 1 1.73zM4.3 6.1 12 10.6l7.7-4.5M12 10.6V22"/></svg>',
    ["menu"] = '<svg viewBox="0 0 24 24"><path d="M4 6h16M4 12h16M4 18h16"/></svg>',
    ["chevron-down"] = '<svg viewBox="0 0 24 24"><path d="m6 9 6 6 6-6"/></svg>',
    ["chevron-right"] = '<svg viewBox="0 0 24 24"><path d="m9 18 6-6-6-6"/></svg>',
    ["arrow-right"] = '<svg viewBox="0 0 24 24"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
    ["save"] = '<svg viewBox="0 0 24 24"><path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2Z"/><path d="M17 21v-8H7v8M7 3v5h8"/></svg>',
    ["folder-open"] = '<svg viewBox="0 0 24 24"><path d="m3 7 5 0 2 2h11v10H3z"/><path d="M3 9h18"/></svg>',
    ["trash-2"] = '<svg viewBox="0 0 24 24"><path d="M3 6h18M8 6V4h8v2M19 6l-1 15H6L5 6M10 11v6M14 11v6"/></svg>',
    ["copy"] = '<svg viewBox="0 0 24 24"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    ["eye-off"] = '<svg viewBox="0 0 24 24"><path d="m3 3 18 18"/><path d="M10.6 10.6a2 2 0 0 0 2.8 2.8"/><path d="M9.9 4.2A10.8 10.8 0 0 1 12 4c6.1 0 9.5 8 9.5 8a17.8 17.8 0 0 1-3.1 4.3M6.2 6.2C3.9 7.8 2.5 12 2.5 12s3.4 8 9.5 8a9.8 9.8 0 0 0 2.5-.3"/></svg>',
    ["layers-2"] = '<svg viewBox="0 0 24 24"><path d="m12 2 9 5-9 5-9-5 9-5Z"/><path d="m3 12 9 5 9-5M3 17l9 5 9-5"/></svg>',
    ["layout-grid"] = '<svg viewBox="0 0 24 24"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/></svg>',
    ["triangle-alert"] = '<svg viewBox="0 0 24 24"><path d="m10.3 3.2-8.5 15A1.7 1.7 0 0 0 3.3 21h17.4a1.7 1.7 0 0 0 1.5-2.8l-8.5-15a1.7 1.7 0 0 0-3.4 0Z"/><path d="M12 9v4M12 17h.01"/></svg>',
    ["info"] = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/></svg>',
    ["sparkles"] = '<svg viewBox="0 0 24 24"><path d="m12 3-1.4 5.6L5 10l5.6 1.4L12 17l1.4-5.6L19 10l-5.6-1.4zM5 17l-.6 2.4L2 20l2.4.6L5 23l.6-2.4L8 20l-2.4-.6z"/></svg>',
    ["scan-eye"] = '<svg viewBox="0 0 24 24"><path d="M3 7V5a2 2 0 0 1 2-2h2M17 3h2a2 2 0 0 1 2 2v2M21 17v2a2 2 0 0 1-2 2h-2M7 21H5a2 2 0 0 1-2-2v-2"/><path d="M2 12s3.5-5 10-5 10 5 10 5-3.5 5-10 5S2 12 2 12Z"/><circle cx="12" cy="12" r="2"/></svg>',
    ["mouse-pointer-2"] = '<svg viewBox="0 0 24 24"><path d="m4 4 7.1 16.9 2.2-7.1 7.1-2.2Z"/><path d="m15 15 5 5"/></svg>',
    ["rotate-ccw"] = '<svg viewBox="0 0 24 24"><path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/></svg>',
    ["refresh-cw"] = '<svg viewBox="0 0 24 24"><path d="M21 12a9 9 0 0 0-15-6.7L3 8"/><path d="M3 3v5h5M3 12a9 9 0 0 0 15 6.7l3-2.7"/><path d="M21 21v-5h-5"/></svg>',
    ["key-round"] = '<svg viewBox="0 0 24 24"><circle cx="7.5" cy="15.5" r="5.5"/><path d="m21 2-9.6 9.6M15 5l4 4M18 2l4 4"/></svg>',
    ["sliders-horizontal"] = '<svg viewBox="0 0 24 24"><path d="M21 4h-7M10 4H3M21 12h-9M8 12H3M21 20h-5M12 20H3"/><circle cx="12" cy="4" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="14" cy="20" r="2"/></svg>',
    ["wand-sparkles"] = '<svg viewBox="0 0 24 24"><path d="m15 4 5 5M13 6l5 5M3 21l8-8"/><path d="m18 14 .7 2.3L21 17l-2.3.7L18 20l-.7-2.3L15 17l2.3-.7zM6 3l.7 2.3L9 6l-2.3.7L6 9l-.7-2.3L3 6l2.3-.7z"/></svg>',
}

local function ensureBuiltin(name)
    name = nameOf(name)
    if custom[name] then return custom[name] end
    if not sources[name] and Builtin[name] then
        sources[name] = Builtin[name]
    end
    return sources[name]
end

local oldFetch = fetch
fetch = function(name, useDisk)
    local normalized = nameOf(name)
    local localSvg = ensureBuiltin(normalized)
    if localSvg then
        return localSvg
    end
    local ok, result = pcall(oldFetch, normalized, useDisk)
    if ok and type(result) == "string" then
        return result
    end
    error("Lucide icon unavailable: " .. tostring(name), 2)
end

for alias, target in pairs({
    home = "home", close = "x", menu = "menu", gear = "settings", cog = "settings",
    users = "users", player = "user", visual = "scan-eye", visuals = "scan-eye",
    config = "settings", folder = "folder", remove = "trash-2", refresh = "refresh-cw",
}) do
    pcall(function() Library.Alias(alias, target) end)
end

function Library.FallbackGlyph(name)
    local glyphs = {
        ["home"] = "⌂", ["settings"] = "⚙", ["search"] = "⌕", ["users"] = "●",
        ["box"] = "□", ["check"] = "✓", ["x"] = "×", ["plus"] = "+",
        ["minus"] = "−", ["info"] = "i", ["sparkles"] = "✦", ["key-round"] = "⌕",
    }
    return glyphs[nameOf(name)] or "•"
end

function Library.Get(name, overrides)
    local ok, result = pcall(function()
        return Library.Icon(name, overrides)
    end)
    if ok then
        return result
    end
    return nil, result
end

function Library.TryApply(target, name, overrides)
    local ok, result = pcall(function()
        return Library.Apply(target, name, overrides)
    end)
    return ok, result
end

function Library.RegisterMany(map)
    for name, svg in pairs(map or {}) do
        local ok = pcall(function() Library.Register(name, svg) end)
        if not ok then
            warn("Lucide registration failed for " .. tostring(name))
        end
    end
    return Library
end

function Library.SetDirectory(path)
    if type(path) == "string" and #path > 0 then
        dir = path:gsub("[/\\]+$", "")
    end
    return Library
end

function Library.GetDirectory()
    return dir
end

function Library.ClearDisk()
    if not diskReady() or not listfiles or not delfile then
        return false
    end
    local ok, files = pcall(listfiles, dir)
    if not ok or type(files) ~= "table" then
        return false
    end
    local cleared = true
    for _, path in ipairs(files) do
        local base = path:match("[^/\\]+$") or ""
        local owned = base:match("^lucide_icon_[%w_%-]+%.png$")
            or base:match("^lucide_src_[%w%-]+%.svg$")
            or base == "affection_silver_4.png" or base == "affection_stage_4.png"
            or base == "affection_silver_5.png" or base == "affection_stage_5.png"
            or base == "affection_ribbon_5.png" or base == "affection_shadow_5.png"
        local removed = not owned or pcall(delfile, dir .. "/" .. base)
        if not removed then
            cleared = false
        end
    end
    Library.ClearMemory()
    return cleared
end

function Library.Names()
    local names = {}
    for key in pairs(Builtin) do table.insert(names, key) end
    for key in pairs(custom) do if not Builtin[key] then table.insert(names, key) end end
    table.sort(names)
    return names
end

function Library.PreloadCommon(overrides)
    local names = { "home", "settings", "search", "users", "box", "check", "x", "plus", "minus", "chevron-down", "arrow-right", "save", "folder-open", "sparkles", "scan-eye" }
    return Library.Preload(names, overrides, "Asset")
end

function Library.IconData(name, overrides)
    local ok, data = pcall(function()
        return Library.GetPNG(name, overrides)
    end)
    return ok and data or nil
end

return Library
