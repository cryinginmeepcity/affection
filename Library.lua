-- Affection UI Library 2.0
-- Premium monochrome UI primitives for Luau executors.
-- Game-specific behavior is intentionally exposed through callbacks.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")

local Library = {
    Version = "2.0.0",
    Flags = {},
    Elements = {},
    Windows = {},
    IconProvider = nil,
}

local env = (getgenv and getgenv()) or _G
local function api(name)
    local value = env and env[name]
    if value ~= nil then return value end
    if _G then value = _G[name] end
    if value ~= nil then return value end
    if getfenv then
        local ok, scope = pcall(getfenv)
        if ok and scope then return scope[name] end
    end
end

local palette = {
    shell = Color3.fromRGB(10, 10, 11),
    surface = Color3.fromRGB(15, 15, 16),
    card = Color3.fromRGB(18, 18, 19),
    cardRaised = Color3.fromRGB(23, 23, 24),
    row = Color3.fromRGB(25, 25, 26),
    rowHover = Color3.fromRGB(31, 31, 32),
    field = Color3.fromRGB(22, 22, 23),
    track = Color3.fromRGB(42, 42, 43),
    white = Color3.fromRGB(244, 244, 244),
    text = Color3.fromRGB(232, 232, 232),
    subtext = Color3.fromRGB(151, 151, 153),
    muted = Color3.fromRGB(92, 92, 95),
    faint = Color3.fromRGB(62, 62, 64),
    line = Color3.fromRGB(52, 52, 53),
    danger = Color3.fromRGB(220, 137, 137),
}
Library.Palette = palette

local EASE = {
    hover = TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
    fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    smooth = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
    spring = TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
    page = TweenInfo.new(0.46, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut),
}

local function create(className, props)
    local object = Instance.new(className)
    local parent
    for key, value in pairs(props or {}) do
        if type(key) == "number" then
            value.Parent = object
        elseif key == "Parent" then
            parent = value
        else
            pcall(function() object[key] = value end)
        end
    end
    if parent then object.Parent = parent end
    return object
end

local function round(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 10)
    corner.Parent = object
    return corner
end

local function padding(object, top, right, bottom, left)
    local pad = Instance.new("UIPadding")
    pad.PaddingTop = UDim.new(0, top or 0)
    pad.PaddingRight = UDim.new(0, right or top or 0)
    pad.PaddingBottom = UDim.new(0, bottom or top or 0)
    pad.PaddingLeft = UDim.new(0, left or right or top or 0)
    pad.Parent = object
    return pad
end

local function stack(object, direction, gap, horizontal, vertical)
    local layout = Instance.new("UIListLayout")
    layout.FillDirection = direction or Enum.FillDirection.Vertical
    layout.Padding = UDim.new(0, gap or 0)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Left
    layout.VerticalAlignment = vertical or Enum.VerticalAlignment.Top
    layout.Parent = object
    return layout
end

local function setFont(label, weight, font)
    local family = font or "rbxasset://fonts/families/BuilderSans.json"
    local ok = pcall(function()
        label.FontFace = Font.new(family, weight or Enum.FontWeight.Regular)
    end)
    if not ok then label.Font = Enum.Font.Gotham end
end

local function tween(object, info, goal)
    if not object or object.Parent == nil then return end
    if type(info) == "number" then info = TweenInfo.new(info, Enum.EasingStyle.Quint, Enum.EasingDirection.Out) end
    local ok, animation = pcall(TweenService.Create, TweenService, object, info or EASE.smooth, goal)
    if ok and animation then animation:Play() end
    return animation
end

local function safe(callback, ...)
    if type(callback) ~= "function" then return end
    local args = table.pack(...)
    task.spawn(function()
        local ok, err = pcall(callback, table.unpack(args, 1, args.n))
        if not ok then warn("[Affection] callback error: " .. tostring(err)) end
    end)
end

local function mount(gui)
    local parent
    local getHui = api("gethui")
    if type(getHui) == "function" then pcall(function() parent = getHui() end) end
    if not parent then pcall(function() parent = game:GetService("CoreGui") end) end
    if not parent then parent = Players.LocalPlayer:WaitForChild("PlayerGui") end
    gui.Parent = parent
end

local function shadow(parent, blur, offset, transparency)
    local ok, result = pcall(Instance.new, "UIShadow")
    if not ok or not result then return nil end
    pcall(function() result.BlurRadius = UDim.new(0, blur or 40) end)
    pcall(function() result.Offset = UDim2.fromOffset(offset or 0, offset or 0) end)
    pcall(function() result.Transparency = transparency or 0.45 end)
    pcall(function() result.Color = Color3.new(0, 0, 0) end)
    result.Parent = parent
    return result
end

local function hexColor(value)
    if typeof(value) == "Color3" then return value end
    if type(value) ~= "string" then return palette.white end
    value = value:gsub("#", "")
    if #value == 3 then value = value:gsub("(.)", "%1%1") end
    local r = tonumber(value:sub(1, 2), 16) or 255
    local g = tonumber(value:sub(3, 4), 16) or 255
    local b = tonumber(value:sub(5, 6), 16) or 255
    return Color3.fromRGB(r, g, b)
end

local function iconImage(parent, name, size, color, zindex)
    local image = create("ImageLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(size or 18, size or 18),
        ImageColor3 = color or palette.subtext,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = zindex or 3,
        Parent = parent,
    })
    if type(name) == "string" and name:match("^rbxassetid://") then
        image.Image = name
    elseif Library.IconProvider and Library.IconProvider.Icon then
        task.spawn(function()
            local ok, result = pcall(Library.IconProvider.Icon, name, { Color = "#e8e8e8", Size = 128, StrokeWidth = 2.5 })
            if ok and result and image.Parent then image.Image = result end
        end)
    end
    return image
end

function Library:SetIcons(provider)
    self.IconProvider = provider
    return self
end

local function addHover(row, normal, hovered)
    row.MouseEnter:Connect(function()
        tween(row, EASE.hover, { BackgroundColor3 = hovered or palette.rowHover, BackgroundTransparency = 0 })
    end)
    row.MouseLeave:Connect(function()
        tween(row, EASE.hover, { BackgroundColor3 = normal or palette.row, BackgroundTransparency = 1 })
    end)
end

local function text(parent, value, size, color, weight, align)
    local label = create("TextLabel", {
        BackgroundTransparency = 1,
        Text = value or "",
        TextColor3 = color or palette.text,
        TextSize = size or 14,
        TextXAlignment = align or Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        AutomaticSize = Enum.AutomaticSize.XY,
        Parent = parent,
    })
    setFont(label, weight or Enum.FontWeight.Regular)
    return label
end

local function setFlag(element, value)
    if element.Flag then Library.Flags[element.Flag] = value end
end

local function animatedText(label, value)
    if not label or label.Text == tostring(value) then return end
    label.TextTransparency = math.max(label.TextTransparency, 0.45)
    label.Text = tostring(value)
    tween(label, EASE.hover, { TextTransparency = 0 })
end

local function revealText(root, instant)
    local order = 0
    for _, descendant in ipairs(root:GetDescendants()) do
        if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
            local base = descendant:GetAttribute("AffectionTextTransparency")
            if base == nil then base = descendant.TextTransparency; descendant:SetAttribute("AffectionTextTransparency", base) end
            if instant then
                descendant.TextTransparency = base
            else
                order = order + 1
                descendant.TextTransparency = 1
                task.delay(math.min(order * 0.012, 0.22), function()
                    if descendant.Parent then tween(descendant, EASE.smooth, { TextTransparency = base }) end
                end)
            end
        end
    end
end

local function formatNumber(value, decimals)
    if decimals and decimals > 0 then return string.format("%." .. decimals .. "f", value) end
    if value % 1 == 0 then return tostring(math.floor(value)) end
    return string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", "")
end

local function clampRound(value, minValue, maxValue, increment)
    value = math.clamp(tonumber(value) or minValue, minValue, maxValue)
    increment = increment or 1
    if increment > 0 then value = math.floor(value / increment + 0.5) * increment end
    return math.clamp(value, minValue, maxValue)
end

local Window = {}
Window.__index = Window
local Page = {}
Page.__index = Page
local Section = {}
Section.__index = Section

local function makeControlRow(section, options, height)
    options = options or {}
    local row = create("Frame", {
        Name = options.Name or "Control",
        BackgroundColor3 = palette.row,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, height or (options.Description and 54 or 42)),
        LayoutOrder = section._order,
        Parent = section.Holder,
    })
    round(row, 10)
    section._order = section._order + 1
    addHover(row)
    local label = text(row, options.Name or "Control", 14, palette.text, Enum.FontWeight.Medium)
    label.Position = UDim2.fromOffset(13, options.Description and 9 or 0)
    label.Size = UDim2.new(1, -130, 0, 20)
    label.AutomaticSize = Enum.AutomaticSize.None
    label.TextTruncate = Enum.TextTruncate.AtEnd
    if options.Description and options.Description ~= "" then
        local desc = text(row, options.Description, 11, palette.subtext, Enum.FontWeight.Regular)
        desc.Position = UDim2.fromOffset(13, 30)
        desc.Size = UDim2.new(1, -130, 0, 17)
        desc.AutomaticSize = Enum.AutomaticSize.None
        desc.TextTruncate = Enum.TextTruncate.AtEnd
        row.DescriptionLabel = desc
    end
    local element = { Root = row, Label = label, Name = options.Name or "Control", Flag = options.Flag, Section = section, Options = options }
    section.Elements[#section.Elements + 1] = element
    if element.Flag then Library.Elements[element.Flag] = element end

    local gear = create("ImageButton", {
        Name = "Settings",
        Active = true,
        AutoButtonColor = false,
        BackgroundColor3 = palette.cardRaised,
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(28, 28),
        Position = UDim2.new(1, -76, 0.5, -14),
        ImageTransparency = 1,
        ZIndex = 5,
        Parent = row,
    })
    round(gear, 8)
    local gearIcon = iconImage(gear, "settings-2", 14, palette.muted, 6)
    gearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    gearIcon.Position = UDim2.fromScale(0.5, 0.5)
    gear.MouseEnter:Connect(function()
        tween(gear, EASE.fast, { BackgroundTransparency = 0 })
        tween(gearIcon, EASE.fast, { ImageColor3 = palette.white, ImageTransparency = 0 })
    end)
    gear.MouseLeave:Connect(function()
        tween(gear, EASE.fast, { BackgroundTransparency = 1 })
        tween(gearIcon, EASE.fast, { ImageColor3 = palette.muted, ImageTransparency = 0.08 })
    end)
    row.MouseEnter:Connect(function() tween(gearIcon, EASE.hover, { ImageTransparency = 0.08 }) end)
    row.MouseLeave:Connect(function() tween(gearIcon, EASE.hover, { ImageTransparency = 0.35 }) end)
    gear.MouseButton1Click:Connect(function() section.Tab.Window:OpenControlMenu(element, gear) end)
    element.SettingsButton = gear
    element.SettingsIcon = gearIcon

    return row, element
end

function Section:_mount(element)
    self.Tab.Window.Elements = self.Tab.Window.Elements or {}
    self.Tab.Window.Elements[#self.Tab.Window.Elements + 1] = element
    if element.Flag then Library.Elements[element.Flag] = element end
    if element.GetSaveValue then
        local ok, value = pcall(element.GetSaveValue)
        if ok then element.DefaultValue = value end
    end
    return element
end

function Section:CreateToggle(options)
    options = options or {}
    local row, element = makeControlRow(self, options, options.Description and 54 or 42)
    local switch = create("Frame", {
        BackgroundColor3 = palette.track,
        Size = UDim2.fromOffset(42, 23),
        Position = UDim2.new(1, -43, 0.5, -11.5),
        Parent = row,
        ZIndex = 3,
    })
    round(switch, 12)
    local knob = create("Frame", { BackgroundColor3 = palette.muted, Size = UDim2.fromOffset(17, 17), Position = UDim2.new(0, 3, 0.5, -8.5), Parent = switch, ZIndex = 4 })
    round(knob, 9)
    local hit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, -82, 1, 0), Position = UDim2.fromOffset(0, 0), Parent = row, ZIndex = 2 })
    local value = options.CurrentValue == true
    local function render(instant)
        local info = instant and TweenInfo.new(0) or EASE.spring
        tween(knob, info, { Position = UDim2.new(value and 1 or 0, value and -20 or 3, 0.5, -8.5), BackgroundColor3 = value and palette.white or palette.muted })
        tween(switch, instant and TweenInfo.new(0) or EASE.hover, { BackgroundColor3 = value and palette.cardRaised or palette.track })
    end
    function element:Set(newValue, silent)
        value = newValue == true
        render(false)
        setFlag(element, value)
        if not silent then safe(options.Callback, value) end
    end
    function element:Get() return value end
    element.GetSaveValue = function() return value end
    element.LoadSaveValue = function(_, saved) element:Set(saved == true, true) end
    hit.MouseButton1Click:Connect(function() element:Set(not value) end)
    switch.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then element:Set(not value) end
    end)
    element.Render = render
    render(true)
    return self:_mount(element)
end

function Section:CreateButton(options)
    options = options or {}
    local row, element = makeControlRow(self, options, 44)
    local button = create("TextButton", {
        AutoButtonColor = false,
        BackgroundColor3 = palette.field,
        Text = "",
        Size = UDim2.new(0, 100, 0, 30),
        Position = UDim2.new(1, -208, 0.5, -15),
        Parent = row,
        ZIndex = 3,
    })
    round(button, 9)
    local buttonIcon = iconImage(button, options.Icon or "arrow-up-right", 15, palette.subtext, 5)
    buttonIcon.AnchorPoint = Vector2.new(0, 0.5)
    buttonIcon.Position = UDim2.new(0, 10, 0.5, 0)
    local buttonText = text(button, options.ButtonText or "Open", 12, palette.text, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
    buttonText.Size = UDim2.new(1, -34, 1, 0)
    buttonText.Position = UDim2.fromOffset(27, 0)
    buttonText.AutomaticSize = Enum.AutomaticSize.None
    button.MouseEnter:Connect(function()
        tween(button, EASE.hover, { BackgroundColor3 = palette.rowHover })
        tween(buttonIcon, EASE.hover, { ImageColor3 = palette.white })
    end)
    button.MouseLeave:Connect(function()
        tween(button, EASE.hover, { BackgroundColor3 = palette.field })
        tween(buttonIcon, EASE.hover, { ImageColor3 = palette.subtext })
    end)
    button.MouseButton1Click:Connect(function()
        local scale = button:FindFirstChild("PressScale") or create("UIScale", { Name = "PressScale", Scale = 1, Parent = button })
        tween(scale, EASE.fast, { Scale = 0.96 })
        task.delay(0.08, function() tween(scale, EASE.spring, { Scale = 1 }) end)
        safe(options.Callback, element)
    end)
    element.Button = button
    element.Press = function() safe(options.Callback, element) end
    return self:_mount(element)
end

local function connectDrag(window, hit, track, knob, minValue, maxValue, apply)
    local dragging = false
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            apply(input.Position.X)
            tween(knob, EASE.fast, { Size = UDim2.fromOffset(18, 18) })
        end
    end)
    local changed = UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then apply(input.Position.X) end
    end)
    local ended = UserInputService.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            tween(knob, EASE.spring, { Size = UDim2.fromOffset(15, 15) })
        end
    end)
    window._connections[#window._connections + 1] = changed
    window._connections[#window._connections + 1] = ended
end

function Section:CreateSlider(options)
    options = options or {}
    local range = options.Range or { 0, 100 }
    local minValue, maxValue = range[1], range[2]
    local increment = options.Increment or 1
    local row, element = makeControlRow(self, options, 68)
    element.Label.Position = UDim2.fromOffset(13, 7)
    local valueLabel = text(row, "", 12, palette.subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
    valueLabel.Position = UDim2.new(1, -112, 0, 7)
    valueLabel.Size = UDim2.fromOffset(50, 18)
    valueLabel.AutomaticSize = Enum.AutomaticSize.None
    local track = create("Frame", { BackgroundColor3 = palette.track, Size = UDim2.new(1, -104, 0, 4), Position = UDim2.fromOffset(13, 48), Parent = row, ZIndex = 3 })
    round(track, 3)
    local fill = create("Frame", { BackgroundColor3 = palette.white, Size = UDim2.new(0, 0, 1, 0), Parent = track, ZIndex = 4 })
    round(fill, 3)
    local knob = create("Frame", { BackgroundColor3 = palette.white, Size = UDim2.fromOffset(15, 15), Position = UDim2.new(0, -7, 0.5, -7.5), Parent = track, ZIndex = 5 })
    round(knob, 8)
    local hit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, 18, 0, 28), Position = UDim2.fromOffset(-9, -12), Parent = track, ZIndex = 6 })
    local value = clampRound(options.CurrentValue or minValue, minValue, maxValue, increment)
    local function fraction() return maxValue == minValue and 0 or (value - minValue) / (maxValue - minValue) end
    local function render(instant)
        local frac = fraction()
        local info = instant and TweenInfo.new(0) or EASE.smooth
        tween(fill, info, { Size = UDim2.new(frac, 0, 1, 0) })
        tween(knob, info, { Position = UDim2.new(frac, 0, 0.5, -7.5) })
        animatedText(valueLabel, formatNumber(value, options.Decimals) .. (options.Suffix or ""))
    end
    local function apply(x)
        local frac = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        element:Set(minValue + (maxValue - minValue) * frac)
    end
    function element:Set(newValue, silent)
        value = clampRound(newValue, minValue, maxValue, increment)
        render(false)
        setFlag(element, value)
        if not silent then safe(options.Callback, value) end
    end
    function element:Get() return value end
    element.GetSaveValue = function() return value end
    element.LoadSaveValue = function(_, saved) if type(saved) == "number" then element:Set(saved, true) end end
    connectDrag(self.Tab.Window, hit, track, knob, minValue, maxValue, apply)
    element.Render = render
    render(true)
    return self:_mount(element)
end

function Section:CreateRangeSlider(options)
    options = options or {}
    local range = options.Range or { 0, 100 }
    local minValue, maxValue = range[1], range[2]
    local increment = options.Increment or 1
    local row, element = makeControlRow(self, options, 74)
    element.Label.Position = UDim2.fromOffset(13, 7)
    local values = options.CurrentValue or options.Values or { minValue, maxValue }
    local low, high = clampRound(values[1], minValue, maxValue, increment), clampRound(values[2], minValue, maxValue, increment)
    if low > high then low, high = high, low end
    local valueLabel = text(row, "", 12, palette.subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
    valueLabel.Position = UDim2.new(1, -112, 0, 7); valueLabel.Size = UDim2.fromOffset(50, 18); valueLabel.AutomaticSize = Enum.AutomaticSize.None
    local track = create("Frame", { BackgroundColor3 = palette.track, Size = UDim2.new(1, -104, 0, 4), Position = UDim2.fromOffset(13, 50), Parent = row, ZIndex = 3 }); round(track, 3)
    local fill = create("Frame", { BackgroundColor3 = palette.white, Parent = track, ZIndex = 4 }); round(fill, 3)
    local left = create("Frame", { BackgroundColor3 = palette.white, Size = UDim2.fromOffset(15, 15), Parent = track, ZIndex = 5 }); round(left, 8)
    local right = create("Frame", { BackgroundColor3 = palette.white, Size = UDim2.fromOffset(15, 15), Parent = track, ZIndex = 5 }); round(right, 8)
    local hit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.new(1, 18, 0, 28), Position = UDim2.fromOffset(-9, -12), Parent = track, ZIndex = 6 })
    local dragging = nil
    local function frac(v) return maxValue == minValue and 0 or (v - minValue) / (maxValue - minValue) end
    local function render(instant)
        local a, b = frac(low), frac(high); local info = instant and TweenInfo.new(0) or EASE.smooth
        tween(left, info, { Position = UDim2.new(a, -7, 0.5, -7.5) }); tween(right, info, { Position = UDim2.new(b, -7, 0.5, -7.5) })
        tween(fill, info, { Position = UDim2.new(a, 0, 0.5, -2), Size = UDim2.new(b - a, 0, 0, 4) })
        animatedText(valueLabel, formatNumber(low, options.Decimals) .. " — " .. formatNumber(high, options.Decimals) .. (options.Suffix or ""))
    end
    local function apply(x)
        local f = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        local n = clampRound(minValue + (maxValue - minValue) * f, minValue, maxValue, increment)
        local dl, dh = math.abs(n - low), math.abs(n - high)
        if dl <= dh then low = math.min(n, high) else high = math.max(n, low) end
        render(false); setFlag(element, { low, high }); safe(options.Callback, low, high)
    end
    function element:Set(a, b, silent)
        low = clampRound(a or low, minValue, maxValue, increment); high = clampRound(b or high, minValue, maxValue, increment)
        if low > high then low, high = high, low end
        render(false); setFlag(element, { low, high }); if not silent then safe(options.Callback, low, high) end
    end
    function element:Get() return low, high end
    element.GetSaveValue = function() return { low, high } end
    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            local x = input.Position.X; local a = track.AbsolutePosition.X; local w = math.max(track.AbsoluteSize.X, 1); local f = math.clamp((x-a)/w,0,1)
            dragging = math.abs(f-frac(low)) < math.abs(f-frac(high)) and "low" or "high"; apply(x)
        end
    end)
    self.Tab.Window._connections[#self.Tab.Window._connections + 1] = UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then apply(input.Position.X) end
    end)
    self.Tab.Window._connections[#self.Tab.Window._connections + 1] = UserInputService.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then dragging = nil end
    end)
    element.Render = render; render(true); return self:_mount(element)
end

function Section:CreateNumberPicker(options)
    options = options or {}; local minValue, maxValue = options.Min or 0, options.Max or 100; local increment = options.Increment or 1
    local row, element = makeControlRow(self, options, 42)
    local holder = create("Frame", { BackgroundColor3 = palette.field, Size = UDim2.fromOffset(108, 28), Position = UDim2.new(1, -188, 0.5, -14), Parent = row, ZIndex = 3 }); round(holder, 9)
    local minus = create("TextButton", { BackgroundTransparency = 1, Text = "−", TextColor3 = palette.subtext, TextSize = 18, Size = UDim2.fromOffset(32, 28), Parent = holder, ZIndex = 4 }); setFont(minus, Enum.FontWeight.Medium)
    local valueLabel = text(holder, "", 12, palette.text, Enum.FontWeight.Medium, Enum.TextXAlignment.Center); valueLabel.Size = UDim2.fromOffset(44, 28); valueLabel.Position = UDim2.fromOffset(32, 0); valueLabel.AutomaticSize = Enum.AutomaticSize.None
    local plus = create("TextButton", { BackgroundTransparency = 1, Text = "+", TextColor3 = palette.subtext, TextSize = 18, Size = UDim2.fromOffset(32, 28), Position = UDim2.fromOffset(76, 0), Parent = holder, ZIndex = 4 }); setFont(plus, Enum.FontWeight.Medium)
    local value = clampRound(options.CurrentValue or minValue, minValue, maxValue, increment)
    local function render() animatedText(valueLabel, formatNumber(value, options.Decimals) .. (options.Suffix or "")) end
    function element:Set(newValue, silent) value = clampRound(newValue, minValue, maxValue, increment); render(); setFlag(element, value); if not silent then safe(options.Callback, value) end end
    element.Get = function() return value end; element.GetSaveValue = function() return value end; element.LoadSaveValue = function(_, v) if type(v)=="number" then element:Set(v,true) end end
    minus.MouseButton1Click:Connect(function() element:Set(value - increment) end); plus.MouseButton1Click:Connect(function() element:Set(value + increment) end)
    render(); return self:_mount(element)
end

function Section:CreateInput(options)
    options = options or {}; local row, element = makeControlRow(self, options, 42)
    local box = create("TextBox", { BackgroundColor3 = palette.field, ClearTextOnFocus = false, PlaceholderColor3 = palette.muted, PlaceholderText = options.Placeholder or "Type here", Text = tostring(options.CurrentValue or ""), TextColor3 = palette.text, TextSize = 12, Size = UDim2.fromOffset(options.Width or 118, 28), Position = UDim2.new(1, -(options.Width or 118) - 96, 0.5, -14), Parent = row, ZIndex = 3 }); round(box, 9); setFont(box, Enum.FontWeight.Regular); padding(box,0,8,0,8)
    local value = options.CurrentValue or ""
    box.FocusLost:Connect(function() value = box.Text; setFlag(element,value); safe(options.Callback,value) end)
    function element:Set(newValue, silent) value=tostring(newValue or ""); box.Text=value; setFlag(element,value); if not silent then safe(options.Callback,value) end end
    element.Get = function() return value end; element.GetSaveValue = function() return value end
    return self:_mount(element)
end
Section.CreateTextbox = Section.CreateInput

function Section:CreateKeybind(options)
    options = options or {}; local row, element = makeControlRow(self, options, 42)
    local chip = create("TextButton", { AutoButtonColor=false, BackgroundColor3=palette.field, TextColor3=palette.subtext, TextSize=11, Text=tostring(options.CurrentValue or "None"), Size=UDim2.fromOffset(86,28), Position=UDim2.new(1,-182,0.5,-14), Parent=row, ZIndex=3 }); round(chip,9); setFont(chip,Enum.FontWeight.Medium)
    local value = options.CurrentValue or "None"; local capturing=false
    chip.MouseButton1Click:Connect(function() capturing=true; chip.Text="Press key"; tween(chip,EASE.hover,{BackgroundColor3=palette.rowHover}) end)
    local connection = UserInputService.InputBegan:Connect(function(input, processed)
        if not capturing or processed then return end
        if input.UserInputType == Enum.UserInputType.Keyboard then capturing=false; value=input.KeyCode.Name; chip.Text=value; setFlag(element,value); safe(options.Callback,value); tween(chip,EASE.hover,{BackgroundColor3=palette.field}) end
    end)
    self.Tab.Window._connections[#self.Tab.Window._connections+1]=connection
    function element:Set(v,silent) value=tostring(v or "None"); chip.Text=value; setFlag(element,value); if not silent then safe(options.Callback,value) end end
    element.Get = function() return value end; element.GetSaveValue=function() return value end
    return self:_mount(element)
end

function Section:CreateParagraph(options)
    options = options or {}
    local row = create("Frame", { BackgroundTransparency=1, Size=UDim2.new(1,0,0,options.Height or 50), LayoutOrder=self._order, Parent=self.Holder }); self._order = self._order + 1
    local title = text(row, options.Name or "", 14, palette.text, Enum.FontWeight.Medium); title.Position=UDim2.fromOffset(13,5); title.AutomaticSize=Enum.AutomaticSize.None; title.Size=UDim2.new(1,-26,0,20)
    local body = text(row, options.Content or options.Description or "", 11, palette.subtext, Enum.FontWeight.Regular); body.Position=UDim2.fromOffset(13,27); body.AutomaticSize=Enum.AutomaticSize.None; body.Size=UDim2.new(1,-26,0,18); body.TextWrapped=true
    return self:_mount({ Type="Paragraph", Root=row, Name=options.Name or "Paragraph", Section=self })
end
Section.CreateLabel = Section.CreateParagraph

function Section:CreateDropdown(options)
    options = options or {}; local row, element = makeControlRow(self, options, 42)
    local button = create("TextButton", { AutoButtonColor=false, BackgroundColor3=palette.field, TextColor3=palette.subtext, TextSize=11, Text=tostring(options.CurrentValue or options.Options and options.Options[1] or "Select"), Size=UDim2.fromOffset(options.Width or 128,28), Position=UDim2.new(1,-(options.Width or 128)-96,0.5,-14), Parent=row, ZIndex=3 }); round(button,9); setFont(button,Enum.FontWeight.Medium)
    local value=button.Text; local optionsList=options.Options or options.Values or {}; local menu
    local function close() if menu then menu:Destroy(); menu=nil end end
    local function open()
        close(); local popupOrigin=self.Tab.Window.PopupLayer.AbsolutePosition
        menu=create("Frame",{BackgroundColor3=palette.cardRaised, Size=UDim2.fromOffset(button.AbsoluteSize.X,math.min(220,#optionsList*30+12)),Position=UDim2.fromOffset(button.AbsolutePosition.X-popupOrigin.X,button.AbsolutePosition.Y-popupOrigin.Y+button.AbsoluteSize.Y+6),ZIndex=60,Parent=self.Tab.Window.PopupLayer}); round(menu,10); padding(menu,6); stack(menu,Enum.FillDirection.Vertical,2)
        for _, item in ipairs(optionsList) do
            local option=create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Text=tostring(item),TextColor3=(tostring(item)==value and palette.white or palette.subtext),TextSize=12,Size=UDim2.new(1,0,0,27),Parent=menu,ZIndex=61}); round(option,7); setFont(option,Enum.FontWeight.Regular)
            option.MouseEnter:Connect(function() tween(option,EASE.fast,{BackgroundColor3=palette.rowHover,BackgroundTransparency=0}) end); option.MouseLeave:Connect(function() tween(option,EASE.fast,{BackgroundTransparency=1}) end)
            option.MouseButton1Click:Connect(function() value=tostring(item); animatedText(button,value); setFlag(element,value); safe(options.Callback,item); close() end)
        end
    end
    button.MouseButton1Click:Connect(open)
    function element:Set(v,silent) value=tostring(v); animatedText(button,value); setFlag(element,value); if not silent then safe(options.Callback,v) end end
    element.Get=function() return value end; element.GetSaveValue=function() return value end
    return self:_mount(element)
end
Section.CreateSelector = Section.CreateDropdown

function Section:CreateColorPicker(options)
    options = options or {}; local row, element = makeControlRow(self, options, 42)
    local preview=create("TextButton",{AutoButtonColor=false,BackgroundColor3=hexColor(options.CurrentValue or "#ffffff"),Text="",Size=UDim2.fromOffset(30,24),Position=UDim2.new(1,-104,0.5,-12),Parent=row,ZIndex=3});round(preview,8)
    local value=preview.BackgroundColor3; local popup
    local swatches={Color3.fromRGB(244,244,244),Color3.fromRGB(180,180,180),Color3.fromRGB(118,118,118),Color3.fromRGB(68,68,68),Color3.fromRGB(28,28,28),Color3.fromRGB(220,160,160),Color3.fromRGB(160,190,170),Color3.fromRGB(170,180,215)}
    local function close() if popup then popup:Destroy();popup=nil end end
    preview.MouseButton1Click:Connect(function()
        close(); local popupOrigin=self.Tab.Window.PopupLayer.AbsolutePosition
        popup=create("Frame",{BackgroundColor3=palette.cardRaised,Size=UDim2.fromOffset(190,74),Position=UDim2.fromOffset(preview.AbsolutePosition.X-popupOrigin.X-160,preview.AbsolutePosition.Y-popupOrigin.Y+preview.AbsoluteSize.Y+6),ZIndex=60,Parent=self.Tab.Window.PopupLayer});round(popup,10);padding(popup,9);stack(popup,Enum.FillDirection.Horizontal,7,Enum.HorizontalAlignment.Left,Enum.VerticalAlignment.Center)
        for _, color in ipairs(swatches) do local sw=create("TextButton",{AutoButtonColor=false,BackgroundColor3=color,Text="",Size=UDim2.fromOffset(22,22),Parent=popup,ZIndex=61});round(sw,7);sw.MouseButton1Click:Connect(function() value=color;preview.BackgroundColor3=value;setFlag(element,value);safe(options.Callback,value);close() end) end
    end)
    function element:Set(v,silent) value=hexColor(v);preview.BackgroundColor3=value;setFlag(element,value);if not silent then safe(options.Callback,value) end end
    element.Get=function() return value end;element.GetSaveValue=function() return value end
    return self:_mount(element)
end

function Section:CreatePosition(options)
    options = options or {}; local row, element = makeControlRow(self, options, 44)
    local values = options.CurrentValue or options.Value or { X=0,Y=0,Z=0 }; local result={X=tonumber(values.X or values[1]) or 0,Y=tonumber(values.Y or values[2]) or 0,Z=tonumber(values.Z or values[3]) or 0}
    local holder=create("Frame",{BackgroundTransparency=1,Size=UDim2.fromOffset(174,30),Position=UDim2.new(1,-278,0.5,-15),Parent=row,ZIndex=3});stack(holder,Enum.FillDirection.Horizontal,5,Enum.HorizontalAlignment.Right,Enum.VerticalAlignment.Center)
    for _, axis in ipairs({"X","Y","Z"}) do
        local box=create("TextBox",{BackgroundColor3=palette.field,ClearTextOnFocus=false,TextColor3=palette.text,TextSize=11,Text=string.format("%.1f",result[axis]),Size=UDim2.fromOffset(52,28),Parent=holder,ZIndex=4});round(box,8);setFont(box,Enum.FontWeight.Regular);padding(box,0,5,0,5)
        box.FocusLost:Connect(function() result[axis]=tonumber(box.Text) or result[axis];box.Text=string.format("%.1f",result[axis]);setFlag(element,result);safe(options.Callback,result) end)
    end
    function element:Set(v,silent) result={X=tonumber(v.X or v[1]) or 0,Y=tonumber(v.Y or v[2]) or 0,Z=tonumber(v.Z or v[3]) or 0};setFlag(element,result);if not silent then safe(options.Callback,result) end end
    element.Get=function() return result end;element.GetSaveValue=function() return result end
    return self:_mount(element)
end

function Section:CreateObjectList(options)
    options = options or {}; local row, element = makeControlRow(self, options, options.Height or 156); row.ClipsDescendants=true
    local listFrame=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,-104,0,options.Height and options.Height-46 or 110),Position=UDim2.fromOffset(13,38),Parent=row,ZIndex=3});stack(listFrame,Enum.FillDirection.Vertical,2)
    local items={}; for _, item in ipairs(options.Items or {}) do items[#items+1]=tostring(item) end
    local function render()
        for _, child in ipairs(listFrame:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
        for index, item in ipairs(items) do
            local itemRow=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,24),Parent=listFrame,ZIndex=4});
            local label=text(itemRow,item,11,palette.subtext,Enum.FontWeight.Regular);label.Position=UDim2.fromOffset(8,0);label.Size=UDim2.new(1,-38,1,0);label.AutomaticSize=Enum.AutomaticSize.None
            local remove=create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Text="×",TextColor3=palette.muted,TextSize=15,Size=UDim2.fromOffset(26,24),Position=UDim2.new(1,-26,0,0),Parent=itemRow,ZIndex=5});setFont(remove,Enum.FontWeight.Regular)
            remove.MouseButton1Click:Connect(function() table.remove(items,index);render();setFlag(element,items);safe(options.Callback,items) end)
        end
    end
    function element:Add(item) items[#items+1]=tostring(item);render();setFlag(element,items);safe(options.Callback,items) end
    function element:Remove(item) for i,v in ipairs(items) do if v==item then table.remove(items,i);break end end;render();setFlag(element,items);safe(options.Callback,items) end
    function element:Get() return items end;element.GetSaveValue=function() return items end
    render(); return self:_mount(element)
end

function Section:CreatePreview(options)
    options = options or {}; local row, element = makeControlRow(self, options, options.Height or 250); row.ClipsDescendants=true
    local viewport=create("ViewportFrame",{BackgroundColor3=palette.surface,BackgroundTransparency=0,BorderSizePixel=0,Size=UDim2.new(1,-104,1,-50),Position=UDim2.fromOffset(13,38),Ambient=Color3.fromRGB(205,205,205),LightColor=Color3.fromRGB(255,255,255),LightDirection=Vector3.new(-0.45,-0.8,-0.55),ImageColor3=Color3.new(1,1,1),Parent=row,ZIndex=3});round(viewport,12)
    local world=Instance.new("WorldModel");world.Parent=viewport
    local camera=Instance.new("Camera");camera.FieldOfView=28;camera.Parent=viewport;viewport.CurrentCamera=camera
    local model
    local function makeMannequin()
        local m=Instance.new("Model");m.Name="PreviewDummy";m.Parent=world
        local function part(name,size,pos,color,shape)
            local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.Size=size;p.CFrame=CFrame.new(pos);p.Color=color;p.Material=Enum.Material.SmoothPlastic;p.Parent=m
            if shape then local s=Instance.new("SpecialMesh");s.MeshType=shape;s.Scale=Vector3.new(1,1,1);s.Parent=p end
            return p
        end
        local c=Color3.fromRGB(205,205,205)
        if options.Rig=="R15" then
            part("UpperTorso",Vector3.new(2.15,1.35,1.05),Vector3.new(0,3.55,0),c)
            part("LowerTorso",Vector3.new(2.0,1.15,1.0),Vector3.new(0,2.3,0),c)
            part("Head",Vector3.new(1.55,1.55,1.55),Vector3.new(0,5.15,0),c,Enum.MeshType.Head)
            part("LeftUpperArm",Vector3.new(.58,1.25,.58),Vector3.new(-1.35,3.55,0),c);part("LeftLowerArm",Vector3.new(.52,1.15,.52),Vector3.new(-1.35,2.35,0),c);part("LeftHand",Vector3.new(.62,.42,.62),Vector3.new(-1.35,1.55,0),c)
            part("RightUpperArm",Vector3.new(.58,1.25,.58),Vector3.new(1.35,3.55,0),c);part("RightLowerArm",Vector3.new(.52,1.15,.52),Vector3.new(1.35,2.35,0),c);part("RightHand",Vector3.new(.62,.42,.62),Vector3.new(1.35,1.55,0),c)
            part("LeftUpperLeg",Vector3.new(.72,1.35,.72),Vector3.new(-.52,1.45,0),c);part("LeftLowerLeg",Vector3.new(.68,1.35,.68),Vector3.new(-.52,.15,0),c);part("LeftFoot",Vector3.new(.78,.45,1.15),Vector3.new(-.52,-.72,-.16),c)
            part("RightUpperLeg",Vector3.new(.72,1.35,.72),Vector3.new(.52,1.45,0),c);part("RightLowerLeg",Vector3.new(.68,1.35,.68),Vector3.new(.52,.15,0),c);part("RightFoot",Vector3.new(.78,.45,1.15),Vector3.new(.52,-.72,-.16),c)
        else
            part("Torso",Vector3.new(2.2,2.7,1.15),Vector3.new(0,2.6,0),c);part("Head",Vector3.new(1.65,1.65,1.65),Vector3.new(0,4.8,0),c,Enum.MeshType.Head);part("LeftArm",Vector3.new(.65,2.5,.65),Vector3.new(-1.5,2.6,0),c);part("RightArm",Vector3.new(.65,2.5,.65),Vector3.new(1.5,2.6,0),c);part("LeftLeg",Vector3.new(.8,2.6,.8),Vector3.new(-.55,.2,0),c);part("RightLeg",Vector3.new(.8,2.6,.8),Vector3.new(.55,.2,0),c)
        end
        return m
    end
    local source=options.Model
    if typeof(source)=="Instance" then local ok,clone=pcall(function() return source:Clone() end);if ok and clone then clone.Parent=world;model=clone end end
    if not model and Players.LocalPlayer and Players.LocalPlayer.Character then local ok,clone=pcall(function() return Players.LocalPlayer.Character:Clone() end);if ok and clone then clone.Parent=world;model=clone end end
    if not model then model=makeMannequin() end
    local angle=0
    local pivotOrigin
    local function prepareModel(target)
        for _, descendant in ipairs(target:GetDescendants()) do
            if descendant:IsA("MeshPart") then
                pcall(function() descendant.RenderFidelity=Enum.RenderFidelity.Precise end)
                descendant.CanCollide=false; descendant.Anchored=true; descendant.CastShadow=false
                pcall(function() descendant.Material=Enum.Material.SmoothPlastic end)
                pcall(function() descendant.Reflectance=0 end)
            elseif descendant:IsA("BasePart") then
                descendant.CanCollide=false; descendant.Anchored=true; descendant.CastShadow=false
                pcall(function() descendant.Material=Enum.Material.SmoothPlastic end)
                pcall(function() descendant.Reflectance=0 end)
            elseif descendant:IsA("Humanoid") then
                pcall(function() descendant.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None end)
            elseif descendant:IsA("Decal") or descendant:IsA("Texture") then
                descendant.Transparency=1
            end
        end
        local oldAccent=world:FindFirstChild("PreviewHighlight")
        if oldAccent then oldAccent:Destroy() end
        local accent=Instance.new("Highlight");accent.Name="PreviewHighlight";accent.FillColor=Color3.fromRGB(255,255,255);accent.FillTransparency=.94;accent.OutlineColor=Color3.fromRGB(210,210,210);accent.OutlineTransparency=.82;accent.Adornee=target;accent.Parent=world
        local cf,size=target:GetBoundingBox();pivotOrigin=cf.Position
        local radius=math.max(size.X,size.Y,size.Z)
        camera.CFrame=CFrame.new(cf.Position+Vector3.new(0,radius*.12,radius*2.35),cf.Position+Vector3.new(0,radius*.42,0))
    end
    prepareModel(model)
    local connection=RunService.RenderStepped:Connect(function(dt)
        if model and model.Parent then
            angle=angle+dt*0.25
            model:PivotTo(CFrame.new(pivotOrigin)*CFrame.Angles(0,angle,0)*CFrame.new(-pivotOrigin))
        end
    end)
    self.Tab.Window._connections[#self.Tab.Window._connections+1]=connection
    element.Viewport=viewport;element.Model=model;element.SetModel=function(_,newModel)
        if typeof(newModel)~="Instance" then return end
        if model then model:Destroy() end
        local ok,clone=pcall(function() return newModel:Clone() end)
        if ok and clone then clone.Parent=world;model=clone;element.Model=model;angle=0;prepareModel(model) end
    end
    return self:_mount(element)
end

function Page:CreateSection(options)
    options = options or {}; local side=string.lower(options.Side or "Left");local section=setmetatable({Tab=self,Name=options.Name or "Section",Elements={},_order=1},Section)
    local card=create("Frame",{Name=options.Name or "Section",BackgroundColor3=palette.card,Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,LayoutOrder=self._sectionOrder,Parent=(side=="right" and self.Right or self.Left)});round(card,14);padding(card,15,15,15,15);stack(card,Enum.FillDirection.Vertical,10)
    section.Root=card;section.Holder=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,Parent=card});stack(section.Holder,Enum.FillDirection.Vertical,3)
    local header=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,29),Parent=card})
    local title=text(header,options.Name or "Section",16,palette.text,Enum.FontWeight.Medium);title.Position=UDim2.fromOffset(0,0);title.Size=UDim2.new(1,-80,0,22);title.AutomaticSize=Enum.AutomaticSize.None
    local number=string.format("%03d",self._sectionOrder);local meta=text(header,options.Meta or ("CARD // "..number),9,palette.muted,Enum.FontWeight.Medium,Enum.TextXAlignment.Right);meta.Position=UDim2.new(1,-4,0,2);meta.Size=UDim2.fromOffset(76,18);meta.AutomaticSize=Enum.AutomaticSize.None
    self._sectionOrder=self._sectionOrder+1;section.Header=header;section.Title=title;section.Meta=meta;table.insert(self.Sections,section);return section
end
Page.Section=Page.CreateSection

function Page:Clear()
    for _, child in ipairs(self.Left:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
    for _, child in ipairs(self.Right:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
    self.Sections={};self._sectionOrder=1
end

function Window:OpenControlMenu(element, anchor)
    if self.PopupLayer:FindFirstChild("ControlMenu") then self.PopupLayer.ControlMenu:Destroy() end
    local popupOrigin=self.PopupLayer.AbsolutePosition
    local menu=create("Frame",{Name="ControlMenu",BackgroundColor3=palette.cardRaised,Size=UDim2.fromOffset(150,112),Position=UDim2.fromOffset(anchor.AbsolutePosition.X-popupOrigin.X-122,anchor.AbsolutePosition.Y-popupOrigin.Y+anchor.AbsoluteSize.Y+6),ZIndex=80,Parent=self.PopupLayer});round(menu,11);padding(menu,6);stack(menu,Enum.FillDirection.Vertical,2)
    local actions={"Bind",element.Pinned and "Unpin" or "Pin","Reset"}
    for _, action in ipairs(actions) do
        local button=create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Text=action,TextColor3=palette.subtext,TextSize=12,Size=UDim2.new(1,0,0,29),Parent=menu,ZIndex=81});round(button,7);setFont(button,Enum.FontWeight.Regular);padding(button,0,9,0,9)
        button.MouseEnter:Connect(function() tween(button,EASE.fast,{BackgroundColor3=palette.rowHover,BackgroundTransparency=0,TextColor3=palette.white}) end);button.MouseLeave:Connect(function() tween(button,EASE.fast,{BackgroundTransparency=1,TextColor3=palette.subtext}) end)
        button.MouseButton1Click:Connect(function()
            if action=="Pin" or action=="Unpin" then element.Pinned=not element.Pinned;safe(element.Options and element.Options.OnPinned,element.Pinned)
            elseif action=="Reset" and element.DefaultValue~=nil and element.Set then
                if type(element.DefaultValue)=="table" then element:Set(element.DefaultValue[1],element.DefaultValue[2]) else element:Set(element.DefaultValue) end
            elseif action=="Bind" then safe(element.Options and element.Options.OnBind,element)
            end
            menu:Destroy()
        end)
    end
end

function Window:Notify(options)
    options=options or {};local toast=create("Frame",{BackgroundColor3=palette.cardRaised,Size=UDim2.fromOffset(options.Width or 280,54),Position=UDim2.new(1,-24,1,18),AnchorPoint=Vector2.new(1,1),ZIndex=100,Parent=self.ToastLayer});round(toast,12);shadow(toast,30,4,.45)
    local title=text(toast,options.Title or "Affection",13,palette.text,Enum.FontWeight.Medium);title.Position=UDim2.fromOffset(14,8)
    local body=text(toast,options.Content or "",11,palette.subtext,Enum.FontWeight.Regular);body.Position=UDim2.fromOffset(14,28);body.Size=UDim2.new(1,-28,0,18);body.AutomaticSize=Enum.AutomaticSize.None;body.TextTruncate=Enum.TextTruncate.AtEnd
    tween(toast,EASE.spring,{Position=UDim2.new(1,-24,1,-24)});task.delay(options.Duration or 3,function() if toast.Parent then tween(toast,EASE.smooth,{Position=UDim2.new(1,-24,1,18)});task.delay(.5,function()if toast.Parent then toast:Destroy()end end) end end)
    return toast
end

function Window:SelectTab(tab, instant)
    if self.ActiveTab==tab then return end
    local previous=self.ActiveTab;self.ActiveTab=tab
    if previous and previous.Root then
        previous.Root.Visible=true
        tween(previous.Root,instant and TweenInfo.new(0) or EASE.page,{GroupTransparency=1,Position=UDim2.new(0,0,0,18)})
        if not instant then task.delay(0.48,function() if previous ~= self.ActiveTab and previous.Root.Parent then previous.Root.Visible=false end end) end
    end
    tab.Root.Visible=true;tab.Root.Position=UDim2.new(0,0,0,-18);tab.Root.GroupTransparency=1
    revealText(tab.Root, instant)
    task.defer(function() tween(tab.Root,instant and TweenInfo.new(0) or EASE.page,{GroupTransparency=0,Position=UDim2.new(0,0,0,0)}) end)
    for _, item in ipairs(self.DockItems) do
        local active=item.Tab==tab
        tween(item.Button,EASE.hover,{BackgroundColor3=active and palette.cardRaised or palette.surface,BackgroundTransparency=active and 0 or 1})
        tween(item.Label,EASE.hover,{TextColor3=active and palette.text or palette.muted,TextTransparency=active and 0 or .12})
        tween(item.Icon,EASE.hover,{ImageColor3=active and palette.white or palette.muted})
    end
    safe(self.OnPageChanged,tab)
end

function Window:CreateTab(options)
    options=options or {};local tab=setmetatable({Window=self,Name=options.Name or "Tab",Icon=options.Icon or "layout-grid",Sections={},_sectionOrder=1},Page)
    tab.Root=create("CanvasGroup",{Name=tab.Name,BackgroundTransparency=1,GroupTransparency=1,Size=UDim2.fromScale(1,1),Position=UDim2.fromScale(0,0),Visible=false,Parent=self.PageLayer})
    tab.Scroll=create("ScrollingFrame",{Active=true,AutomaticCanvasSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(),ScrollBarImageColor3=palette.muted,ScrollBarImageTransparency=.8,ScrollBarThickness=2,Size=UDim2.fromScale(1,1),Parent=tab.Root})
    tab.Content=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,-28,0,0),AutomaticSize=Enum.AutomaticSize.Y,Position=UDim2.fromOffset(14,12),Parent=tab.Scroll})
    tab.Left=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(.5,-7,0,0),AutomaticSize=Enum.AutomaticSize.Y,Parent=tab.Content});tab.Right=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(.5,-7,0,0),AutomaticSize=Enum.AutomaticSize.Y,Position=UDim2.new(.5,7,0,0),Parent=tab.Content})
    stack(tab.Left,Enum.FillDirection.Vertical,10);stack(tab.Right,Enum.FillDirection.Vertical,10)
    local dockButton=create("TextButton",{AutoButtonColor=false,BackgroundColor3=palette.surface,BackgroundTransparency=1,Text="",Size=UDim2.fromOffset(options.Width or 84,38),Parent=self.Dock});round(dockButton,11)
    local ico=iconImage(dockButton,tab.Icon,16,palette.muted,4);ico.AnchorPoint=Vector2.new(0,0.5);ico.Position=UDim2.new(0,10,0.5,0)
    local label=text(dockButton,tab.Name,11,palette.muted,Enum.FontWeight.Medium,Enum.TextXAlignment.Center);label.Size=UDim2.new(1,-34,1,0);label.Position=UDim2.fromOffset(30,0);label.AutomaticSize=Enum.AutomaticSize.None
    dockButton.MouseButton1Click:Connect(function() self:SelectTab(tab) end)
    self.DockItems[#self.DockItems+1]={Tab=tab,Button=dockButton,Icon=ico,Label=label};self.Tabs[#self.Tabs+1]=tab
    if not self.ActiveTab then self:SelectTab(tab,true) end
    return tab
end

function Window:SetVisible(visible)
    self.Visible=visible;self.Gui.Enabled=visible
end

local function ensureFolder(path)
    local makefolder = api("makefolder")
    local isfolder = api("isfolder")
    if type(makefolder) ~= "function" then return end
    local current = ""
    for part in string.gmatch(path, "[^/]+") do
        current = current == "" and part or current .. "/" .. part
        local exists = false
        if type(isfolder) == "function" then pcall(function() exists = isfolder(current) end) end
        if not exists then pcall(makefolder, current) end
    end
end

function Window:SaveConfig(name)
    name = tostring(name or "Default"):gsub("[^%w_%-]", "_")
    local write = api("writefile")
    if type(write) ~= "function" then return false, "writefile is unavailable" end
    local values = {}
    for _, element in ipairs(self.Elements or {}) do
        if element.Flag and element.GetSaveValue then
            local ok, value = pcall(element.GetSaveValue)
            if ok then values[element.Flag] = value end
        end
    end
    local folder = self.ConfigFolder or "Affection/configs"
    ensureFolder(folder)
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, values)
    if not ok then return false, encoded end
    local saved = pcall(write, folder .. "/" .. name .. ".json", encoded)
    return saved, saved and nil or "could not write configuration"
end

function Window:LoadConfig(name)
    name = tostring(name or "Default"):gsub("[^%w_%-]", "_")
    local read = api("readfile"); local isfile = api("isfile")
    if type(read) ~= "function" then return false, "readfile is unavailable" end
    local path = (self.ConfigFolder or "Affection/configs") .. "/" .. name .. ".json"
    if type(isfile) == "function" then local exists = false; pcall(function() exists = isfile(path) end); if not exists then return false, "configuration not found" end end
    local okRead, raw = pcall(read, path); if not okRead then return false, raw end
    local okDecode, values = pcall(HttpService.JSONDecode, HttpService, raw); if not okDecode or type(values) ~= "table" then return false, "invalid configuration" end
    for _, element in ipairs(self.Elements or {}) do
        local value = element.Flag and values[element.Flag]
        if value ~= nil and element.LoadSaveValue then pcall(element.LoadSaveValue, element, value) end
    end
    return true
end

function Window:CreateConfigTab(options)
    options = options or {}
    local tab = self:CreateTab({ Name = options.Name or "Configs", Icon = options.Icon or "folder", Width = options.Width or 86 })
    local section = tab:CreateSection({ Name = "Configurations", Meta = "CARD // CFG", Side = "Left" })
    local current = options.FileName or "Default"
    section:CreateInput({ Name = "Configuration name", CurrentValue = current, Placeholder = "Default", Flag = "__affection_config_name", Callback = function(value) current = value end })
    section:CreateButton({ Name = "Save configuration", ButtonText = "Save", Icon = "save", Callback = function() local ok, err = self:SaveConfig(current); self:Notify({ Title = ok and "Configuration saved" or "Save failed", Content = ok and current or tostring(err) }) end })
    section:CreateButton({ Name = "Load configuration", ButtonText = "Load", Icon = "folder-open", Callback = function() local ok, err = self:LoadConfig(current); self:Notify({ Title = ok and "Configuration loaded" or "Load failed", Content = ok and current or tostring(err) }) end })
    return tab
end
function Window:Toggle() self:SetVisible(not self.Visible) end
function Window:SetScale(value) self.Scale.Scale=math.clamp(value or 1,0.75,1.5) end
function Window:Destroy()
    for _, connection in ipairs(self._connections) do pcall(function() connection:Disconnect() end) end
    if self.Gui then self.Gui:Destroy() end
    for index, item in ipairs(Library.Windows) do if item==self then table.remove(Library.Windows,index) break end end
end
function Window:OnPageChanged(callback) self.OnPageChanged=callback end

function Library:CreateWindow(options)
    options=options or {}
    local width=options.Width or 960;local height=options.Height or 620
    local gui=create("ScreenGui",{Name="AffectionUI",IgnoreGuiInset=true,ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,DisplayOrder=options.DisplayOrder or 100})
    mount(gui)
    local window=setmetatable({Gui=gui,Visible=true,Tabs={},DockItems={},Elements={},_connections={},OnPageChanged=nil,ConfigFolder=options.ConfigFolder or "Affection/configs"},Window)
    window.Scale=create("UIScale",{Scale=options.Scale or .92,Parent=gui})
    local shell=create("Frame",{Name="Shell",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(width,height),BackgroundColor3=palette.shell,Parent=gui});round(shell,18);shadow(shell,75,18,.28);window.Shell=shell
    local header=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,58),Parent=shell});window.Header=header
    local dots=create("Frame",{BackgroundTransparency=1,Size=UDim2.fromOffset(70,20),Position=UDim2.fromOffset(18,19),Parent=header});stack(dots,Enum.FillDirection.Horizontal,9,Enum.HorizontalAlignment.Left,Enum.VerticalAlignment.Center)
    for _,color in ipairs({Color3.fromRGB(228,92,87),Color3.fromRGB(236,196,76),Color3.fromRGB(101,199,102)}) do local dot=create("Frame",{BackgroundColor3=color,Size=UDim2.fromOffset(12,12),Parent=dots});round(dot,8) end
    local back=create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Text="‹",TextColor3=palette.subtext,TextSize=30,Size=UDim2.fromOffset(24,30),Position=UDim2.fromOffset(100,14),Parent=header});setFont(back,Enum.FontWeight.Regular)
    local forward=create("TextButton",{AutoButtonColor=false,BackgroundTransparency=1,Text="›",TextColor3=palette.subtext,TextSize=30,Size=UDim2.fromOffset(24,30),Position=UDim2.fromOffset(130,14),Parent=header});setFont(forward,Enum.FontWeight.Regular)
    local brand=text(header,options.Name or "affection",13,palette.text,Enum.FontWeight.Medium);brand.Position=UDim2.fromOffset(170,19)
    local version=text(header,options.Version or "02",9,palette.muted,Enum.FontWeight.Medium);version.Position=UDim2.fromOffset(170+(#(options.Name or "affection")*8)+8,21)
    local search=create("TextBox",{BackgroundColor3=palette.field,ClearTextOnFocus=false,PlaceholderColor3=palette.muted,PlaceholderText="Search",Text="",TextColor3=palette.text,TextSize=12,Size=UDim2.fromOffset(300,32),Position=UDim2.new(.5,-150,0,13),Parent=header});round(search,10);setFont(search,Enum.FontWeight.Regular);padding(search,0,12,0,34);window.Search=search
    local searchIcon=iconImage(search,"search",15,palette.muted,3);searchIcon.Position=UDim2.fromOffset(11,8)
    search:GetPropertyChangedSignal("Text"):Connect(function()
        local query=string.lower(search.Text or "")
        for _, element in ipairs(window.Elements) do
            if element.Root and element.Root.Parent then
                local hay=string.lower(tostring(element.Name or ""))
                element.Root.Visible=(query=="" or string.find(hay,query,1,true)~=nil)
            end
        end
    end)
    local meta=text(header,"AFFECTION // "..(options.Build or "002"),9,palette.muted,Enum.FontWeight.Medium,Enum.TextXAlignment.Right);meta.Position=UDim2.new(1,-140,0,22);meta.Size=UDim2.fromOffset(120,16);meta.AutomaticSize=Enum.AutomaticSize.None
    local content=create("Frame",{BackgroundTransparency=1,Size=UDim2.new(1,-24,1,-122),Position=UDim2.fromOffset(12,58),Parent=shell});window.PageLayer=content
    local dock=create("Frame",{AnchorPoint=Vector2.new(.5,1),BackgroundColor3=palette.surface,Size=UDim2.fromOffset(370,50),Position=UDim2.new(.5,0,1,-13),Parent=shell});round(dock,25);shadow(dock,28,8,.52);padding(dock,6,6,6,6);stack(dock,Enum.FillDirection.Horizontal,3,Enum.HorizontalAlignment.Center,Enum.VerticalAlignment.Center);window.Dock=dock
    local popup=create("Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,1),ZIndex=70,Parent=shell});window.PopupLayer=popup
    local toastLayer=create("Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,1),ZIndex=100,Parent=shell});window.ToastLayer=toastLayer
    local dragStart, shellStart
    header.InputBegan:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then dragStart=input.Position;shellStart=shell.Position end end)
    UserInputService.InputChanged:Connect(function(input) if dragStart and input.UserInputType==Enum.UserInputType.MouseMovement then local d=input.Position-dragStart;shell.Position=shellStart+UDim2.fromOffset(d.X,d.Y) end end)
    UserInputService.InputEnded:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 then dragStart=nil end end)
    local toggleKey=options.ToggleKey or Enum.KeyCode.RightShift
    window._connections[#window._connections+1]=UserInputService.InputBegan:Connect(function(input,processed) if not processed and input.KeyCode==toggleKey then window:Toggle() end end)
    window._connections[#window._connections+1]=UserInputService.InputBegan:Connect(function(input) if input.UserInputType==Enum.UserInputType.MouseButton1 and window.PopupLayer then local p=input.Position;for _, child in ipairs(window.PopupLayer:GetChildren()) do if child:IsA("GuiObject") and child.AbsolutePosition.X>p.X then end end end end)
    Library.Windows[#Library.Windows+1]=window
    if options.Visible==false then window:SetVisible(false) end
    return window
end

Section.CreateRange = Section.CreateRangeSlider
Section.CreateColor = Section.CreateColorPicker
Section.CreateList = Section.CreateObjectList
Section.CreateViewport = Section.CreatePreview
Section.CreatePositionPicker = Section.CreatePosition
Library.Window = Library.CreateWindow
Library.Create = Library.CreateWindow

return Library
