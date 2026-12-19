-- Affection UI Library 3.0
-- Premium monochrome interface primitives for Luau executors.
--
-- The library deliberately keeps game behavior outside the UI layer.  Every
-- game-specific action is exposed through a callback, so the same interface
-- can be used for a visual tool, a settings panel, or a harmless showcase.
--
-- Design rules
--   * IgnoreGuiInset is always enabled.
--   * The shell uses depth, spacing, and light instead of a border on every row.
--   * Motion is coordinated through one animation clock.  Text, pages, controls,
--     overlays, and previews share the same easing language.
--   * Labels are human and quiet.  There are no technical card codes or filler.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")

local env = (getgenv and getgenv()) or _G

if type(table.clone) ~= "function" then
	function table.clone(source)
		local result = {}
		for key, value in pairs(source or {}) do
			result[key] = value
		end
		return result
	end
end

if type(table.clear) ~= "function" then
	function table.clear(source)
		for key in pairs(source or {}) do
			source[key] = nil
		end
	end
end

local Library = {
	Version = "3.0.0",
	Build = "monochrome",
	Windows = {},
	Elements = {},
	Themes = {},
	Plugins = {},
	IconProvider = nil,
	ActiveWindow = nil,
}

local function executorApi(name)
	local value = env and env[name]
	if value ~= nil then
		return value
	end
	if _G and _G[name] ~= nil then
		return _G[name]
	end
	local ok, result = pcall(function()
		return getfenv and getfenv()[name]
	end)
	return ok and result or nil
end

local function safe(callback, ...)
	if type(callback) ~= "function" then
		return false
	end
	local ok, result = pcall(callback, ...)
	if not ok then
		warn("Affection callback error: " .. tostring(result))
	end
	return ok, result
end

local function clone(value, seen)
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] then
		return seen[value]
	end
	local copy = {}
	seen[value] = copy
	for key, item in pairs(value) do
		copy[clone(key, seen)] = clone(item, seen)
	end
	return copy
end

local function merge(base, override)
	local result = clone(base or {})
	for key, value in pairs(override or {}) do
		if type(value) == "table" and type(result[key]) == "table" then
			result[key] = merge(result[key], value)
		else
			result[key] = value
		end
	end
	return result
end

local function clamp(value, minimum, maximum)
	return math.max(minimum, math.min(maximum, value))
end

local function roundTo(value, increment)
	increment = increment or 1
	if increment == 0 then
		return value
	end
	return math.floor(value / increment + 0.5) * increment
end

local function normalizeNumber(value, minimum, maximum, increment)
	value = tonumber(value) or minimum or 0
	if minimum ~= nil then
		value = math.max(minimum, value)
	end
	if maximum ~= nil then
		value = math.min(maximum, value)
	end
	if increment then
		value = roundTo(value, increment)
	end
	if minimum ~= nil then
		value = math.max(minimum, value)
	end
	if maximum ~= nil then
		value = math.min(maximum, value)
	end
	return value
end

local function unpackColor(value, fallback)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "table" then
		if value.R and value.G and value.B then
			return Color3.new(value.R, value.G, value.B)
		end
		if value[1] and value[2] and value[3] then
			return Color3.fromRGB(value[1], value[2], value[3])
		end
	end
	if type(value) == "string" then
		local hex = value:gsub("^#", "")
		if #hex == 3 then
			hex = hex:gsub("(.)", "%1%1")
		end
		if #hex == 6 and hex:match("^[%da-fA-F]+$") then
			return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
		end
	end
	return fallback or Color3.new(1, 1, 1)
end

local function colorToHex(value)
	value = unpackColor(value, Color3.new(1, 1, 1))
	return string.format("#%02X%02X%02X", math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5))
end

local function isGui(value)
	return typeof(value) == "Instance" and value:IsA("GuiObject")
end

local function isText(value)
	return typeof(value) == "Instance" and (value:IsA("TextLabel") or value:IsA("TextButton") or value:IsA("TextBox"))
end

local function setProperty(instance, property, value)
	if not instance or instance.Parent == nil then
		return
	end
	pcall(function()
		instance[property] = value
	end)
end

local function setFont(instance, weight)
	if not instance then
		return
	end
	local ok = pcall(function()
		if Font and Font.new then
			instance.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", weight or Enum.FontWeight.Regular)
		else
			instance.Font = Enum.Font.Gotham
		end
	end)
	if not ok then
		pcall(function()
			instance.Font = Enum.Font.Gotham
		end)
	end
end

local function create(className, properties)
	local instance = Instance.new(className)
	for property, value in pairs(properties or {}) do
		pcall(function()
			instance[property] = value
		end)
	end
	return instance
end

local function addCorner(instance, radius)
	local corner = create("UICorner", {
		CornerRadius = UDim.new(0, radius or 10),
		Parent = instance,
	})
	return corner
end

local function addPadding(instance, left, right, top, bottom)
	local padding = create("UIPadding", {
		PaddingLeft = UDim.new(0, left or 0),
		PaddingRight = UDim.new(0, right or 0),
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		Parent = instance,
	})
	return padding
end

local function addList(instance, direction, spacing, horizontal, vertical)
	local layout = create("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, spacing or 0),
		HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vertical or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = instance,
	})
	return layout
end

local function addStroke(instance, color, transparency, thickness)
	local stroke = create("UIStroke", {
		Color = color or Color3.new(1, 1, 1),
		Transparency = transparency == nil and 0.9 or transparency,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = instance,
	})
	return stroke
end

local function addShadow(parent, size, transparency, zIndex)
	local shadow = create("ImageLabel", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Image = "rbxassetid://1316045217",
		ImageColor3 = Color3.new(0, 0, 0),
		ImageTransparency = transparency or 0.55,
		Position = UDim2.fromScale(0.5, 0.5),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(10, 10, 118, 118),
		Size = UDim2.new(1, size or 38, 1, size or 38),
		ZIndex = zIndex or -1,
		Parent = parent,
	})
	return shadow
end

local function addGradient(instance, color, transparency, rotation)
	local gradient = create("UIGradient", {
		Color = color or ColorSequence.new(Color3.new(1, 1, 1)),
		Rotation = rotation or 0,
		Transparency = transparency or NumberSequence.new(0),
		Parent = instance,
	})
	return gradient
end

local function textLabel(parent, content, size, color, weight, alignment)
	local label = create("TextLabel", {
		Active = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(100, size or 16),
		Text = tostring(content or ""),
		TextColor3 = color or Color3.new(1, 1, 1),
		TextSize = size or 14,
		TextTransparency = 0,
		TextXAlignment = alignment or Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		Parent = parent,
	})
	setFont(label, weight or Enum.FontWeight.Regular)
	return label
end

local function buttonLabel(parent, content, size, color, weight, alignment)
	local label = create("TextButton", {
		Active = true,
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(100, size or 16),
		Text = tostring(content or ""),
		TextColor3 = color or Color3.new(1, 1, 1),
		TextSize = size or 14,
		TextTransparency = 0,
		TextXAlignment = alignment or Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = parent,
	})
	setFont(label, weight or Enum.FontWeight.Regular)
	return label
end

local function tween(instance, info, properties)
	if not instance then
		return nil
	end
	local ok, animation = pcall(function()
		return TweenService:Create(instance, info, properties)
	end)
	if not ok then
		for property, value in pairs(properties or {}) do
			setProperty(instance, property, value)
		end
		return nil
	end
	animation:Play()
	return animation
end

local Easing = {
	Immediate = TweenInfo.new(0),
	Fast = TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Hover = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Page = TweenInfo.new(0.48, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Spring = TweenInfo.new(0.56, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
}

local Palette = {
	Canvas = Color3.fromRGB(10, 10, 11),
	Shell = Color3.fromRGB(17, 17, 18),
	ShellRaised = Color3.fromRGB(22, 22, 23),
	Surface = Color3.fromRGB(25, 25, 26),
	SurfaceRaised = Color3.fromRGB(31, 31, 32),
	Field = Color3.fromRGB(33, 33, 34),
	FieldHover = Color3.fromRGB(41, 41, 42),
	Divider = Color3.fromRGB(46, 46, 47),
	Text = Color3.fromRGB(246, 246, 246),
	Subtext = Color3.fromRGB(177, 177, 178),
	Muted = Color3.fromRGB(112, 112, 114),
	Faint = Color3.fromRGB(76, 76, 78),
	White = Color3.fromRGB(255, 255, 255),
	Black = Color3.fromRGB(0, 0, 0),
	Positive = Color3.fromRGB(228, 228, 228),
	Negative = Color3.fromRGB(164, 164, 164),
}

local DarkPalette = clone(Palette)

local function resolvePalette(input)
	local result = clone(Palette)
	for key, value in pairs(input or {}) do
		if result[key] ~= nil then
			result[key] = unpackColor(value, result[key])
		end
	end
	return result
end

local function setTextAnimated(label, value, options)
	if not label then
		return
	end
	options = options or {}
	local target = tostring(value or "")
	if options.instant then
		label.Text = target
		label.TextTransparency = options.transparency or 0
		return
	end
	local start = tostring(label.Text or "")
	label.TextTransparency = 0.35
	local length = math.max(#start, #target)
	local duration = options.duration or clamp(length * 0.009, 0.12, 0.42)
	local token = (label:GetAttribute("AffectionTextToken") or 0) + 1
	label:SetAttribute("AffectionTextToken", token)
	task.spawn(function()
		for index = 0, length do
			if label:GetAttribute("AffectionTextToken") ~= token or label.Parent == nil then
				return
			end
			local progress = length == 0 and 1 or index / length
			local characters = math.floor(#target * progress + 0.5)
			label.Text = target:sub(1, characters)
			task.wait(duration / math.max(length, 1))
		end
		label.Text = target
		tween(label, Easing.Fast, { TextTransparency = options.transparency or 0 })
	end)
end

local function revealTree(root, instant, depth)
	if not root then
		return
	end
	depth = depth or 0
	local delay = instant and 0 or math.min(depth * 0.018, 0.2)
	if isText(root) then
		local old = root.TextTransparency
		root.TextTransparency = 1
		task.delay(delay, function()
			if root.Parent then
				tween(root, Easing.Smooth, { TextTransparency = old or 0 })
			end
		end)
	elseif root:IsA("ImageLabel") or root:IsA("ImageButton") then
		local old = root.ImageTransparency
		root.ImageTransparency = 1
		task.delay(delay, function()
			if root.Parent then
				tween(root, Easing.Smooth, { ImageTransparency = old or 0 })
			end
		end)
	end
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("GuiObject") then
			revealTree(child, instant, depth + 1)
		end
	end
end

local function alpha(instance, value)
	if not instance then
		return
	end
	if isText(instance) then
		instance.TextTransparency = value
	elseif instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
		instance.ImageTransparency = value
	elseif instance:IsA("Frame") then
		instance.BackgroundTransparency = value
	end
end

local function formatNumber(value, decimals)
	decimals = decimals or 2
	if decimals <= 0 then
		return tostring(math.floor(value + 0.5))
	end
	local stringValue = string.format("%." .. decimals .. "f", value)
	stringValue = stringValue:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
	return stringValue
end

local function formattedValue(formatter, value, fallback)
	if type(formatter) == "function" then
		local ok, result = pcall(formatter, value)
		if ok and result ~= nil then
			return tostring(result)
		end
	end
	return tostring(fallback)
end

local function getMousePosition()
	local ok, position = pcall(function()
		return UserInputService:GetMouseLocation()
	end)
	return ok and position or Vector2.zero
end

local function inputIsPointer(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function normalizeKeyCode(key)
	if type(key) == "string" then
		local ok, result = pcall(function()
			return Enum.KeyCode[key]
		end)
		if ok and result then
			return result
		end
	end
	return key or Enum.KeyCode.RightShift
end

local function connectPointer(gui, began, changed, ended)
	local connections = {}
	connections[#connections + 1] = gui.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			safe(began, input)
		end
	end)
	connections[#connections + 1] = UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			safe(changed, input)
		end
	end)
	connections[#connections + 1] = UserInputService.InputEnded:Connect(function(input)
		if inputIsPointer(input) then
			safe(ended, input)
		end
	end)
	return connections
end

local function getGuiRoot(gui)
	if gui and gui:IsA("ScreenGui") then
		return gui
	end
	if gui and gui:FindFirstAncestorOfClass("ScreenGui") then
		return gui:FindFirstAncestorOfClass("ScreenGui")
	end
	return nil
end

local function pointInside(gui, point)
	if not gui or not gui.Parent or not point then
		return false
	end
	local position = gui.AbsolutePosition
	local size = gui.AbsoluteSize
	return point.X >= position.X and point.X <= position.X + size.X and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

local function createIcon(parent, name, size, color, className)
	local class = className or "ImageLabel"
	local icon = create(class, {
		Active = false,
		BackgroundTransparency = 1,
		Image = "",
		ImageColor3 = color or Palette.Subtext,
		ImageTransparency = 0,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(size or 18, size or 18),
		Parent = parent,
	})
	if class == "ImageButton" then
		icon.AutoButtonColor = false
	end
	local provider = Library.IconProvider or rawget(env, "AffectionIcons")
	local glyphs = {
		home = "H",
		settings = "S",
		search = "?",
		users = "U",
		box = "O",
		check = "+",
		x = "x",
		plus = "+",
		minus = "-",
		info = "i",
		sparkles = "*",
		menu = "=",
		["chevron-down"] = "v",
		["arrow-right"] = ">",
		["scan-eye"] = "o",
	}
	local fallbackGlyph = glyphs[tostring(name)] or "."
	if provider and type(provider.FallbackGlyph) == "function" then
		local ok, result = pcall(provider.FallbackGlyph, name)
		if ok and result then
			fallbackGlyph = tostring(result)
		end
	end
	local fallback = textLabel(icon, fallbackGlyph, math.max(12, (size or 18) - 2), color or Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
	fallback.Size = UDim2.fromScale(1, 1)
	fallback.Position = UDim2.fromScale(0, 0)
	fallback.TextYAlignment = Enum.TextYAlignment.Center
	icon:GetPropertyChangedSignal("ImageColor3"):Connect(function()
		if fallback.Parent then
			fallback.TextColor3 = icon.ImageColor3
		end
	end)
	if provider then
		task.spawn(function()
			local ok = pcall(function()
				if provider.Apply then
					provider.Apply(icon, name, { Size = 96, Color = color or Palette.Subtext })
				elseif provider.Icon then
					icon.Image = provider.Icon(name, { Size = 96, Color = color or Palette.Subtext })
				end
			end)
			if ok and icon.Parent and fallback.Parent then
				local rendered = icon.Image ~= ""
				pcall(function()
					rendered = rendered or icon.ImageContent ~= nil
				end)
				if rendered then
					fallback.Visible = false
				end
			end
		end)
	end
	icon:SetAttribute("AffectionIcon", tostring(name or ""))
	return icon
end

function Library:SetIconProvider(provider)
	self.IconProvider = provider
	return self
end

function Library:GetPalette()
	return clone(Palette)
end

function Library:Configure(options)
	options = options or {}
	if options.Palette then
		Palette = resolvePalette(options.Palette)
	end
	if options.IconProvider then
		self.IconProvider = options.IconProvider
	end
	if options.Motion then
		self.Motion = merge(self.Motion or {}, options.Motion)
	end
	return self
end

Library.Motion = {
	Enabled = true,
	ReduceMotion = false,
	PageDuration = 0.48,
	HoverDuration = 0.22,
	RevealDuration = 0.34,
}

-- A small capability layer keeps executor-specific functions out of the UI.
local Capability = {}
Capability.__index = Capability

function Capability.new()
	local self = setmetatable({}, Capability)
	local syn = executorApi("syn")
	self.request = executorApi("request") or executorApi("http_request") or (type(syn) == "table" and syn.request)
	self.writefile = executorApi("writefile")
	self.readfile = executorApi("readfile")
	self.isfile = executorApi("isfile")
	self.isfolder = executorApi("isfolder")
	self.makefolder = executorApi("makefolder")
	self.delfile = executorApi("delfile")
	self.getcustomasset = executorApi("getcustomasset") or executorApi("getsynasset")
	self.setclipboard = executorApi("setclipboard") or executorApi("toclipboard")
	self.hookmetamethod = executorApi("hookmetamethod")
	self.getconnections = executorApi("getconnections")
	self.queue_on_teleport = executorApi("queue_on_teleport") or executorApi("queueonteleport")
	self.identifyexecutor = executorApi("identifyexecutor")
	return self
end

function Capability:Has(name)
	return type(self[name]) == "function"
end

function Capability:Name()
	if type(self.identifyexecutor) == "function" then
		local ok, value = pcall(self.identifyexecutor)
		if ok and value then
			return tostring(value)
		end
	end
	return "Unknown executor"
end

function Capability:Request(url, method, body, headers)
	method = method or "GET"
	if self.request then
		local ok, response = pcall(self.request, {
			Url = url,
			Method = method,
			Body = body,
			Headers = headers or {},
		})
		if ok and response then
			return response.Body or response.body or response
		end
	end
	local ok, response = pcall(function()
		if method == "GET" then
			return game:HttpGet(url)
		end
		return game:HttpPost(url, body or "")
	end)
	return ok and response or nil
end

function Capability:EnsureFolder(path)
	if not self.makefolder then
		return false
	end
	local current = ""
	for part in tostring(path):gmatch("[^/\\]+") do
		current = current == "" and part or current .. "/" .. part
		local exists = false
		if self.isfolder then
			pcall(function()
				exists = self.isfolder(current)
			end)
		end
		if not exists then
			pcall(self.makefolder, current)
		end
	end
	return true
end

function Capability:Write(path, content)
	if not self.writefile then
		return false, "writefile is unavailable"
	end
	local directory = tostring(path):match("^(.*)[/\\][^/\\]+$")
	if directory then
		self:EnsureFolder(directory)
	end
	local ok, result = pcall(self.writefile, path, content)
	return ok, result
end

function Capability:Read(path)
	if not self.readfile then
		return nil, "readfile is unavailable"
	end
	local ok, result = pcall(self.readfile, path)
	return ok and result or nil, ok and nil or result
end

function Capability:Exists(path)
	if not self.isfile then
		return false
	end
	local ok, result = pcall(self.isfile, path)
	return ok and result or false
end

function Capability:Delete(path)
	if not self.delfile then
		return false
	end
	local ok = pcall(self.delfile, path)
	return ok
end

function Capability:Asset(path)
	if not self.getcustomasset then
		return nil
	end
	local ok, result = pcall(self.getcustomasset, path)
	return ok and result or nil
end

function Capability:Copy(value)
	if not self.setclipboard then
		return false
	end
	return pcall(self.setclipboard, tostring(value))
end

function Capability:Snapshot()
	return {
		Executor = self:Name(),
		Filesystem = self:Has("writefile") and self:Has("readfile"),
		CustomAssets = self:Has("getcustomasset"),
		Requests = self.request ~= nil,
		Drawing = executorApi("Drawing") ~= nil,
		EditableImage = pcall(function()
			return game:GetService("AssetService"):CreateEditableImage()
		end),
		Clipboard = self:Has("setclipboard"),
	}
end

Library.Capabilities = Capability.new()

function Library:GetCapabilities()
	return self.Capabilities:Snapshot()
end

local function saveableValue(element)
	if type(element.GetSaveValue) == "function" then
		local ok, value = pcall(element.GetSaveValue, element)
		if ok then
			return value
		end
	end
	if type(element.Get) == "function" then
		local ok, value = pcall(element.Get, element)
		if ok then
			return value
		end
	end
	return element.Value
end

local function setElementValue(element, value, silent)
	if type(element.LoadSaveValue) == "function" then
		return safe(element.LoadSaveValue, element, value, silent)
	end
	if type(element.Set) == "function" then
		return safe(element.Set, element, value, silent)
	end
	return false
end

local function registerElement(window, element)
	if not window or not element then
		return element
	end
	element.Window = window
	element.Id = element.Id or (element.Type .. "_" .. tostring(#window.Elements + 1))
	window.Elements[#window.Elements + 1] = element
	if element.Flag then
		Library.Elements[element.Flag] = element
		window.Flags[element.Flag] = element
	end
	if type(element.GetSaveValue) == "function" then
		local ok, value = pcall(element.GetSaveValue, element)
		if ok then
			element.DefaultValue = clone(value)
		end
	end
	return element
end

local Section = {}
Section.__index = Section

function Section:_mount(element)
	element.Section = self
	element.Window = self.Window
	element.Name = element.Name or element.Options and element.Options.Name or element.Type
	element.Description = element.Description or element.Options and element.Options.Description
	element.SearchText = string.lower(tostring(element.Name) .. " " .. tostring(element.Description or ""))
	registerElement(self.Window, element)
	return element
end

function Section:_row(options, height)
	options = options or {}
	self._order = self._order + 1
	local row = create("Frame", {
		Active = true,
		BackgroundColor3 = Palette.Surface,
		BackgroundTransparency = 1,
		LayoutOrder = self._order,
		Size = UDim2.new(1, 0, 0, height or 46),
		Parent = self.Body,
	})
	local hover = create("Frame", {
		BackgroundColor3 = Palette.SurfaceRaised,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = row,
	})
	addCorner(hover, 10)
	local title = textLabel(row, options.Name or "Setting", options.TitleSize or 13, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(13, options.Description and 8 or 0)
	title.Size = UDim2.new(1, -190, 0, options.Description and 20 or height or 46)
	if options.Description then
		local description = textLabel(row, options.Description, 11, Palette.Muted, Enum.FontWeight.Regular)
		description.Position = UDim2.fromOffset(13, 27)
		description.Size = UDim2.new(1, -190, 0, 18)
		description.TextTruncate = Enum.TextTruncate.AtEnd
	end
	row.MouseEnter:Connect(function()
		tween(hover, Easing.Hover, { BackgroundTransparency = 0 })
	end)
	row.MouseLeave:Connect(function()
		tween(hover, Easing.Hover, { BackgroundTransparency = 1 })
	end)
	return row, title, hover
end

function Section:_setFlag(element, value)
	element.Value = value
	if element.Flag then
		self.Window.Flags[element.Flag] = element
		Library.Elements[element.Flag] = element
	end
	return value
end

function Section:CreateToggle(options)
	options = options or {}
	local row = self:_row(options, options.Height or (options.Description and 58 or 46))
	local track = create("Frame", {
		BackgroundColor3 = Palette.Field,
		Size = UDim2.fromOffset(42, 24),
		Position = UDim2.new(1, -58, 0.5, -12),
		ZIndex = 3,
		Parent = row,
	})
	addCorner(track, 12)
	local knob = create("Frame", {
		BackgroundColor3 = Palette.Muted,
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.fromOffset(3, 3),
		ZIndex = 4,
		Parent = track,
	})
	addCorner(knob, 9)
	local element = self:_mount({
		Type = "Toggle",
		Root = row,
		Track = track,
		Knob = knob,
		Options = options,
		Flag = options.Flag,
		Value = options.CurrentValue ~= nil and options.CurrentValue == true or options.Default == true,
		Set = function(element, value, silent)
			value = value == true
			element.Value = value
			tween(track, Easing.Smooth, { BackgroundColor3 = value and Palette.White or Palette.Field })
			tween(knob, Easing.Spring, {
				BackgroundColor3 = value and Palette.Black or Palette.Muted,
				Position = value and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3),
			})
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
			return value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, value, silent)
			return element:Set(value == true, silent)
		end,
	})
	row.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			element:Set(not element.Value)
		end
	end)
	element:Set(element.Value, true)
	return element
end

function Section:CreateButton(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local button = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.Field,
		Text = options.ButtonText or options.Label or "Open",
		TextColor3 = Palette.Subtext,
		TextSize = 11,
		Size = UDim2.fromOffset(options.Width or 94, 30),
		Position = UDim2.new(1, -(options.Width or 94) - 13, 0.5, -15),
		ZIndex = 3,
		Parent = row,
	})
	setFont(button, Enum.FontWeight.Medium)
	addCorner(button, 9)
	local icon
	if options.Icon then
		icon = createIcon(button, options.Icon, 14, Palette.Subtext)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 9, 0.5, 0)
		button.TextXAlignment = Enum.TextXAlignment.Center
		button.Text = "  " .. (options.ButtonText or options.Label or "Open")
	end
	local element = self:_mount({
		Type = "Button",
		Root = row,
		Button = button,
		Options = options,
		Flag = options.Flag,
		Invoke = function(element, ...)
			safe(options.Callback, ...)
			return element
		end,
		Set = function(element)
			element:Invoke()
		end,
		GetSaveValue = function()
			return nil
		end,
	})
	button.MouseEnter:Connect(function()
		tween(button, Easing.Hover, { BackgroundColor3 = Palette.White, TextColor3 = Palette.Black })
		if icon then
			tween(icon, Easing.Hover, { ImageColor3 = Palette.Black })
		end
	end)
	button.MouseLeave:Connect(function()
		tween(button, Easing.Hover, { BackgroundColor3 = Palette.Field, TextColor3 = Palette.Subtext })
		if icon then
			tween(icon, Easing.Hover, { ImageColor3 = Palette.Subtext })
		end
	end)
	button.MouseButton1Click:Connect(function()
		element:Invoke()
	end)
	return element
end

local function sliderPosition(track, value, minimum, maximum)
	if maximum == minimum then
		return 0
	end
	return clamp((value - minimum) / (maximum - minimum), 0, 1)
end

function Section:CreateSlider(options)
	options = options or {}
	local range = options.Range or { options.Min or 0, options.Max or 100 }
	local first, second = tonumber(range[1]) or 0, tonumber(range[2]) or 100
	local minimum, maximum = math.min(first, second), math.max(first, second)
	local increment = options.Increment or 1
	local row = self:_row(options, options.Height or 69)
	local valueLabel = textLabel(row, "", 11, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	valueLabel.Position = UDim2.new(1, -13, 0, options.Description and 8 or 4)
	valueLabel.Size = UDim2.fromOffset(70, 18)
	local track = create("Frame", {
		Active = true,
		BackgroundColor3 = Palette.Field,
		Size = UDim2.new(1, -26, 0, 5),
		Position = UDim2.new(0, 13, 1, -17),
		ZIndex = 3,
		Parent = row,
	})
	addCorner(track, 4)
	local fill = create("Frame", {
		BackgroundColor3 = Palette.White,
		Size = UDim2.new(0, 0, 1, 0),
		ZIndex = 4,
		Parent = track,
	})
	addCorner(fill, 4)
	local knob = create("Frame", {
		BackgroundColor3 = Palette.White,
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		ZIndex = 5,
		Parent = track,
	})
	addCorner(knob, 6)
	local value = normalizeNumber(options.CurrentValue or options.Default or minimum, minimum, maximum, increment)
	local element = self:_mount({
		Type = "Slider",
		Root = row,
		Track = track,
		Fill = fill,
		Knob = knob,
		ValueLabel = valueLabel,
		Options = options,
		Flag = options.Flag,
		Min = minimum,
		Max = maximum,
		Increment = increment,
		Value = value,
		Set = function(element, nextValue, silent)
			value = normalizeNumber(nextValue, minimum, maximum, increment)
			element.Value = value
			local progress = sliderPosition(track, value, minimum, maximum)
			valueLabel.Text = formattedValue(options.Format, value, formatNumber(value, options.Decimals or (increment < 1 and 2 or 0)))
			tween(fill, Easing.Hover, { Size = UDim2.new(progress, 0, 1, 0) })
			tween(knob, Easing.Spring, { Position = UDim2.new(progress, 0, 0.5, 0) })
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
			return value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	local dragging = false
	local function update(input)
		local x = input.Position.X
		local left = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		local progress = width <= 0 and 0 or clamp((x - left) / width, 0, 1)
		element:Set(minimum + (maximum - minimum) * progress)
	end
	track.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			dragging = true
			update(input)
		end
	end)
	local changedConnection = UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			update(input)
		end
	end)
	local endedConnection = UserInputService.InputEnded:Connect(function(input)
		if inputIsPointer(input) then
			dragging = false
		end
	end)
	self.Window:_track(changedConnection)
	self.Window:_track(endedConnection)
	row.MouseEnter:Connect(function()
		tween(knob, Easing.Hover, { Size = UDim2.fromOffset(15, 15) })
	end)
	row.MouseLeave:Connect(function()
		if not dragging then
			tween(knob, Easing.Hover, { Size = UDim2.fromOffset(12, 12) })
		end
	end)
	element:Set(value, true)
	return element
end

function Section:CreateRangeSlider(options)
	options = options or {}
	local range = options.Range or { options.Min or 0, options.Max or 100 }
	local first, second = tonumber(range[1]) or 0, tonumber(range[2]) or 100
	local minimum, maximum = math.min(first, second), math.max(first, second)
	local increment = options.Increment or 1
	local row = self:_row(options, options.Height or 78)
	local minLabel = textLabel(row, "", 11, Palette.Subtext, Enum.FontWeight.Medium)
	minLabel.Position = UDim2.new(0, 13, 0, options.Description and 8 or 4)
	minLabel.Size = UDim2.fromOffset(82, 18)
	local maxLabel = textLabel(row, "", 11, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	maxLabel.Position = UDim2.new(1, -95, 0, options.Description and 8 or 4)
	maxLabel.Size = UDim2.fromOffset(82, 18)
	local track = create("Frame", {
		Active = true,
		BackgroundColor3 = Palette.Field,
		Size = UDim2.new(1, -26, 0, 5),
		Position = UDim2.new(0, 13, 1, -17),
		ZIndex = 3,
		Parent = row,
	})
	addCorner(track, 4)
	local fill = create("Frame", {
		BackgroundColor3 = Palette.White,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 4,
		Parent = track,
	})
	addCorner(fill, 4)
	local leftKnob = create("Frame", {
		BackgroundColor3 = Palette.White,
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 5,
		Parent = track,
	})
	local rightKnob = leftKnob:Clone()
	rightKnob.Parent = track
	addCorner(leftKnob, 6)
	addCorner(rightKnob, 6)
	local low = normalizeNumber(options.CurrentMin or options.DefaultMin or minimum, minimum, maximum, increment)
	local high = normalizeNumber(options.CurrentMax or options.DefaultMax or maximum, minimum, maximum, increment)
	low, high = math.min(low, high), math.max(low, high)
	local element = self:_mount({
		Type = "RangeSlider",
		Root = row,
		Track = track,
		Fill = fill,
		LeftKnob = leftKnob,
		RightKnob = rightKnob,
		Options = options,
		Flag = options.Flag,
		Min = minimum,
		Max = maximum,
		Value = { low, high },
		Set = function(element, first, second, silent)
			if type(first) == "table" then
				second = first[2]
				first = first[1]
			end
			low = normalizeNumber(first or low, minimum, maximum, increment)
			high = normalizeNumber(second or high, minimum, maximum, increment)
			if low > high then
				low, high = high, low
			end
			element.Value = { low, high }
			local left = sliderPosition(track, low, minimum, maximum)
			local right = sliderPosition(track, high, minimum, maximum)
			minLabel.Text = formattedValue(options.Format, low, formatNumber(low, options.Decimals or (increment < 1 and 2 or 0)))
			maxLabel.Text = formattedValue(options.Format, high, formatNumber(high, options.Decimals or (increment < 1 and 2 or 0)))
			tween(fill, Easing.Hover, { Position = UDim2.new(left, 0, 0, 0), Size = UDim2.new(right - left, 0, 1, 0) })
			tween(leftKnob, Easing.Spring, { Position = UDim2.new(left, 0, 0.5, 0) })
			tween(rightKnob, Easing.Spring, { Position = UDim2.new(right, 0, 0.5, 0) })
			self:_setFlag(element, { low, high })
			if not silent then
				safe(options.Callback, low, high, element)
			end
			return element.Value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, nil, silent)
		end,
	})
	local dragging = nil
	local function update(input)
		local x = input.Position.X
		local left = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		local progress = width <= 0 and 0 or clamp((x - left) / width, 0, 1)
		local value = minimum + (maximum - minimum) * progress
		if dragging == "low" then
			element:Set(value, high)
		else
			element:Set(low, value)
		end
	end
	local function begin(input)
		if not inputIsPointer(input) then
			return
		end
		local x = input.Position.X
		local width = track.AbsoluteSize.X
		local progress = width <= 0 and 0 or clamp((x - track.AbsolutePosition.X) / width, 0, 1)
		local value = minimum + (maximum - minimum) * progress
		dragging = math.abs(value - low) <= math.abs(value - high) and "low" or "high"
		update(input)
	end
	track.InputBegan:Connect(begin)
	local changedConnection = UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			update(input)
		end
	end)
	local endedConnection = UserInputService.InputEnded:Connect(function(input)
		if inputIsPointer(input) then
			dragging = nil
		end
	end)
	self.Window:_track(changedConnection)
	self.Window:_track(endedConnection)
	element:Set({ low, high }, nil, true)
	return element
end

function Section:CreateNumberPicker(options)
	options = options or {}
	local first, second = tonumber(options.Min or 0) or 0, tonumber(options.Max or 100) or 100
	local minimum, maximum = math.min(first, second), math.max(first, second)
	local increment = tonumber(options.Increment or 1) or 1
	local row = self:_row(options, options.Height or 46)
	local holder = create("Frame", {
		BackgroundColor3 = Palette.Field,
		Size = UDim2.fromOffset(options.Width or 112, 30),
		Position = UDim2.new(1, -(options.Width or 112) - 13, 0.5, -15),
		ZIndex = 3,
		Parent = row,
	})
	addCorner(holder, 9)
	local minus = buttonLabel(holder, "−", 18, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
	minus.Size = UDim2.fromOffset(32, 30)
	minus.Position = UDim2.fromOffset(0, 0)
	local valueLabel = textLabel(holder, "", 12, Palette.Text, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
	valueLabel.Size = UDim2.fromOffset((options.Width or 112) - 64, 30)
	valueLabel.Position = UDim2.fromOffset(32, 0)
	local plus = buttonLabel(holder, "+", 18, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
	plus.Size = UDim2.fromOffset(32, 30)
	plus.Position = UDim2.new(1, -32, 0, 0)
	local element = self:_mount({
		Type = "NumberPicker",
		Root = row,
		Holder = holder,
		ValueLabel = valueLabel,
		Options = options,
		Flag = options.Flag,
		Min = minimum,
		Max = maximum,
		Increment = increment,
		Value = normalizeNumber(options.CurrentValue or options.Default or minimum, minimum, maximum, increment),
		Set = function(element, value, silent)
			value = normalizeNumber(value, minimum, maximum, increment)
			element.Value = value
			valueLabel.Text = formattedValue(options.Format, value, formatNumber(value, options.Decimals or (increment < 1 and 2 or 0)))
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
			return value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, value, silent)
			return element:Set(value, silent)
		end,
	})
	minus.MouseButton1Click:Connect(function()
		element:Set(element.Value - increment)
	end)
	plus.MouseButton1Click:Connect(function()
		element:Set(element.Value + increment)
	end)
	minus.MouseEnter:Connect(function()
		tween(minus, Easing.Fast, { TextColor3 = Palette.White })
	end)
	minus.MouseLeave:Connect(function()
		tween(minus, Easing.Fast, { TextColor3 = Palette.Subtext })
	end)
	plus.MouseEnter:Connect(function()
		tween(plus, Easing.Fast, { TextColor3 = Palette.White })
	end)
	plus.MouseLeave:Connect(function()
		tween(plus, Easing.Fast, { TextColor3 = Palette.Subtext })
	end)
	element:Set(element.Value, true)
	return element
end

function Section:CreateInput(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local width = options.Width or 142
	local box = create("TextBox", {
		BackgroundColor3 = Palette.Field,
		ClearTextOnFocus = false,
		PlaceholderColor3 = Palette.Muted,
		PlaceholderText = options.Placeholder or "Type here",
		Text = tostring(options.CurrentValue or options.Default or ""),
		TextColor3 = Palette.Text,
		TextSize = options.TextSize or 11,
		Size = UDim2.fromOffset(width, 30),
		Position = UDim2.new(1, -width - 13, 0.5, -15),
		ZIndex = 3,
		Parent = row,
	})
	setFont(box, Enum.FontWeight.Regular)
	addCorner(box, 9)
	addPadding(box, 10, 10, 0, 0)
	local element = self:_mount({
		Type = "Input",
		Root = row,
		Input = box,
		Options = options,
		Flag = options.Flag,
		Value = tostring(options.CurrentValue or options.Default or ""),
		Set = function(element, value, silent)
			element.Value = tostring(value or "")
			box.Text = element.Value
			self:_setFlag(element, element.Value)
			if not silent then
				safe(options.Callback, element.Value, element)
			end
			return element.Value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, value, silent)
			return element:Set(value, silent)
		end,
	})
	box.FocusLost:Connect(function(enterPressed)
		element:Set(box.Text)
		safe(options.OnFocusLost, box.Text, enterPressed, element)
	end)
	box.Focused:Connect(function()
		tween(box, Easing.Hover, { BackgroundColor3 = Palette.FieldHover })
	end)
	box.FocusLost:Connect(function()
		tween(box, Easing.Hover, { BackgroundColor3 = Palette.Field })
	end)
	return element
end

Section.CreateTextbox = Section.CreateInput

function Section:CreateKeybind(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local width = options.Width or 96
	local chip = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.Field,
		Text = tostring(options.CurrentValue or options.Default or "None"),
		TextColor3 = Palette.Subtext,
		TextSize = 11,
		Size = UDim2.fromOffset(width, 30),
		Position = UDim2.new(1, -width - 13, 0.5, -15),
		ZIndex = 3,
		Parent = row,
	})
	setFont(chip, Enum.FontWeight.Medium)
	addCorner(chip, 9)
	local value = tostring(options.CurrentValue or options.Default or "None")
	local capturing = false
	local connection
	local element = self:_mount({
		Type = "Keybind",
		Root = row,
		Chip = chip,
		Options = options,
		Flag = options.Flag,
		Value = value,
		Set = function(element, nextValue, silent)
			value = tostring(nextValue or "None")
			element.Value = value
			chip.Text = value
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
			return value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	chip.MouseButton1Click:Connect(function()
		capturing = true
		chip.Text = "Press a key"
		tween(chip, Easing.Hover, { BackgroundColor3 = Palette.FieldHover, TextColor3 = Palette.Text })
	end)
	connection = UserInputService.InputBegan:Connect(function(input, processed)
		if not capturing or processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			capturing = false
			element:Set(input.KeyCode.Name)
			tween(chip, Easing.Hover, { BackgroundColor3 = Palette.Field, TextColor3 = Palette.Subtext })
			safe(options.OnBind, input.KeyCode, element)
		end
	end)
	self.Window:_track(connection)
	element._destroy = function()
		if connection then
			connection:Disconnect()
		end
	end
	return element
end

function Section:CreateParagraph(options)
	options = options or {}
	self._order = self._order + 1
	local height = options.Height or (options.Content and 58 or 36)
	local frame = create("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = self._order,
		Size = UDim2.new(1, 0, 0, height),
		Parent = self.Body,
	})
	local title = textLabel(frame, options.Name or options.Title or "", options.TitleSize or 13, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(13, 3)
	title.Size = UDim2.new(1, -26, 0, 20)
	local content = textLabel(frame, options.Content or options.Description or "", options.TextSize or 11, Palette.Subtext, Enum.FontWeight.Regular)
	content.Position = UDim2.fromOffset(13, options.Name and 24 or 5)
	content.Size = UDim2.new(1, -26, 1, options.Name and -27 or -10)
	content.TextWrapped = true
	content.TextYAlignment = Enum.TextYAlignment.Top
	local element = self:_mount({
		Type = "Paragraph",
		Root = frame,
		Title = title,
		Content = content,
		Options = options,
		Set = function(element, value)
			setTextAnimated(element.Content, value)
		end,
		GetSaveValue = function()
			return nil
		end,
	})
	return element
end

Section.CreateLabel = Section.CreateParagraph

function Section:CreateSeparator(options)
	options = options or {}
	self._order = self._order + 1
	local frame = create("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = self._order,
		Size = UDim2.new(1, 0, 0, options.Height or 18),
		Parent = self.Body,
	})
	local line = create("Frame", {
		BackgroundColor3 = Palette.Divider,
		BackgroundTransparency = options.Transparency or 0.55,
		Size = UDim2.new(1, -26, 0, 1),
		Position = UDim2.new(0, 13, 0.5, 0),
		Parent = frame,
	})
	local element = self:_mount({
		Type = "Separator",
		Root = frame,
		Line = line,
		Options = options,
		GetSaveValue = function()
			return nil
		end,
	})
	return element
end

function Section:CreateProgress(options)
	options = options or {}
	local row = self:_row(options, options.Height or 62)
	local valueLabel = textLabel(row, "", 11, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	valueLabel.Position = UDim2.new(1, -13, 0, options.Description and 8 or 4)
	valueLabel.Size = UDim2.fromOffset(72, 18)
	local track = create("Frame", {
		BackgroundColor3 = Palette.Field,
		Size = UDim2.new(1, -26, 0, 6),
		Position = UDim2.new(0, 13, 1, -17),
		Parent = row,
	})
	addCorner(track, 4)
	local fill = create("Frame", {
		BackgroundColor3 = Palette.White,
		Size = UDim2.new(0, 0, 1, 0),
		Parent = track,
	})
	addCorner(fill, 4)
	local maximum = math.max(0, tonumber(options.Max or 100) or 100)
	local value = normalizeNumber(options.CurrentValue or options.Default or 0, 0, maximum)
	local element = self:_mount({
		Type = "Progress",
		Root = row,
		Track = track,
		Fill = fill,
		ValueLabel = valueLabel,
		Options = options,
		Flag = options.Flag,
		Value = value,
		Set = function(element, nextValue, silent)
			value = normalizeNumber(nextValue, 0, maximum)
			element.Value = value
			local progress = maximum == 0 and 0 or value / maximum
			valueLabel.Text = formattedValue(options.Format, value, formatNumber(value, options.Decimals or 0) .. (options.ShowPercent and "%" or ""))
			tween(fill, Easing.Smooth, { Size = UDim2.new(progress, 0, 1, 0) })
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	element:Set(value, true)
	return element
end

local function closePopup(window, popup)
	if popup and popup.Parent then
		tween(popup, Easing.Fast, { GroupTransparency = 1, Position = popup.Position + UDim2.fromOffset(0, 6) })
		task.delay(0.16, function()
			if popup and popup.Parent then
				popup:Destroy()
			end
		end)
	end
	if window and window._popup == popup then
		window._popup = nil
	end
end

function Section:CreateDropdown(options)
	options = options or {}
	local values = options.Options or options.Values or {}
	local width = options.Width or 140
	local row = self:_row(options, options.Height or 46)
	local button = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.Field,
		Text = "",
		TextColor3 = Palette.Subtext,
		TextSize = 11,
		Size = UDim2.fromOffset(width, 30),
		Position = UDim2.new(1, -width - 13, 0.5, -15),
		ZIndex = 4,
		Parent = row,
	})
	setFont(button, Enum.FontWeight.Medium)
	addCorner(button, 9)
	local label = textLabel(button, "", 11, Palette.Subtext, Enum.FontWeight.Medium)
	label.Position = UDim2.fromOffset(10, 0)
	label.Size = UDim2.new(1, -30, 1, 0)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	local chevron = createIcon(button, "chevron-down", 14, Palette.Muted)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -9, 0.5, 0)
	local value = options.CurrentValue or options.Default or values[1]
	local menu
	local element = self:_mount({
		Type = "Dropdown",
		Root = row,
		Button = button,
		Label = label,
		Options = options,
		Flag = options.Flag,
		Value = value,
		Set = function(element, nextValue, silent)
			value = nextValue
			element.Value = value
			label.Text = tostring(value or options.Placeholder or "Select")
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
			return value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	local function open()
		if menu and menu.Parent then
			closePopup(self.Window, menu)
			tween(chevron, Easing.Fast, { Rotation = 0 })
			return
		end
		if self.Window._popup then
			closePopup(self.Window, self.Window._popup)
		end
		local popupLayer = self.Window.PopupLayer
		local origin = popupLayer.AbsolutePosition
		menu = create("CanvasGroup", {
			BackgroundColor3 = Palette.SurfaceRaised,
			GroupTransparency = 1,
			Position = UDim2.fromOffset(button.AbsolutePosition.X - origin.X, button.AbsolutePosition.Y - origin.Y + button.AbsoluteSize.Y + 7),
			Size = UDim2.fromOffset(width, math.min(240, math.max(42, #values * 34 + 12))),
			ZIndex = 90,
			Parent = popupLayer,
		})
		addCorner(menu, 11)
		addPadding(menu, 6, 6, 6, 6)
		addList(menu, Enum.FillDirection.Vertical, 2)
		self.Window._popup = menu
		for index, option in ipairs(values) do
			local optionButton = create("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = Palette.SurfaceRaised,
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Text = tostring(option),
				TextColor3 = option == value and Palette.Text or Palette.Subtext,
				TextSize = 11,
				Size = UDim2.new(1, 0, 0, 31),
				ZIndex = 91,
				Parent = menu,
			})
			setFont(optionButton, Enum.FontWeight.Medium)
			addCorner(optionButton, 8)
			addPadding(optionButton, 10, 10, 0, 0)
			optionButton.MouseEnter:Connect(function()
				tween(optionButton, Easing.Fast, { BackgroundTransparency = 0, TextColor3 = Palette.Text })
			end)
			optionButton.MouseLeave:Connect(function()
				tween(optionButton, Easing.Fast, { BackgroundTransparency = 1, TextColor3 = option == value and Palette.Text or Palette.Subtext })
			end)
			optionButton.MouseButton1Click:Connect(function()
				element:Set(option)
				closePopup(self.Window, menu)
			end)
		end
		menu.Position = menu.Position + UDim2.fromOffset(0, -6)
		tween(menu, Easing.Smooth, { GroupTransparency = 0, Position = menu.Position + UDim2.fromOffset(0, 6) })
		tween(chevron, Easing.Fast, { Rotation = 180 })
	end
	button.MouseButton1Click:Connect(open)
	row.MouseLeave:Connect(function()
		if not menu then
			return
		end
	end)
	self.Window:_registerPopupCloser(button, function()
		closePopup(self.Window, menu)
		tween(chevron, Easing.Fast, { Rotation = 0 })
	end)
	element:Set(value, true)
	return element
end

Section.CreateSelector = Section.CreateDropdown

function Section:CreateMultiDropdown(options)
	options = options or {}
	local values = options.Options or options.Values or {}
	local selected = {}
	for _, value in ipairs(options.CurrentValue or options.Default or {}) do
		selected[tostring(value)] = true
	end
	local width = options.Width or 140
	local row = self:_row(options, options.Height or 46)
	local button = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.Field,
		Text = "",
		Size = UDim2.fromOffset(width, 30),
		Position = UDim2.new(1, -width - 13, 0.5, -15),
		ZIndex = 4,
		Parent = row,
	})
	addCorner(button, 9)
	local label = textLabel(button, "", 11, Palette.Subtext, Enum.FontWeight.Medium)
	label.Position = UDim2.fromOffset(10, 0)
	label.Size = UDim2.new(1, -30, 1, 0)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	local chevron = createIcon(button, "chevron-down", 14, Palette.Muted)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -9, 0.5, 0)
	local menu
	local function list()
		local result = {}
		for _, option in ipairs(values) do
			if selected[tostring(option)] then
				result[#result + 1] = option
			end
		end
		return result
	end
	local element = self:_mount({
		Type = "MultiDropdown",
		Root = row,
		Button = button,
		Label = label,
		Options = options,
		Flag = options.Flag,
		Value = list(),
		Set = function(element, nextValue, silent)
			selected = {}
			for _, value in ipairs(nextValue or {}) do
				selected[tostring(value)] = true
			end
			element.Value = list()
			label.Text = #element.Value == 0 and (options.Placeholder or "Any") or table.concat(element.Value, ", ")
			self:_setFlag(element, element.Value)
			if not silent then
				safe(options.Callback, clone(element.Value), element)
			end
			return element.Value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	local function open()
		if menu and menu.Parent then
			closePopup(self.Window, menu)
			tween(chevron, Easing.Fast, { Rotation = 0 })
			return
		end
		if self.Window._popup then
			closePopup(self.Window, self.Window._popup)
		end
		local popupLayer = self.Window.PopupLayer
		local origin = popupLayer.AbsolutePosition
		menu = create("CanvasGroup", {
			BackgroundColor3 = Palette.SurfaceRaised,
			GroupTransparency = 1,
			Position = UDim2.fromOffset(button.AbsolutePosition.X - origin.X, button.AbsolutePosition.Y - origin.Y + button.AbsoluteSize.Y + 7),
			Size = UDim2.fromOffset(width, math.min(260, math.max(42, #values * 34 + 12))),
			ZIndex = 90,
			Parent = popupLayer,
		})
		addCorner(menu, 11)
		addPadding(menu, 6, 6, 6, 6)
		addList(menu, Enum.FillDirection.Vertical, 2)
		self.Window._popup = menu
		for index, option in ipairs(values) do
			local optionButton = create("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = Palette.SurfaceRaised,
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Text = tostring(option),
				TextColor3 = selected[tostring(option)] and Palette.Text or Palette.Subtext,
				TextSize = 11,
				Size = UDim2.new(1, 0, 0, 31),
				ZIndex = 91,
				Parent = menu,
			})
			setFont(optionButton, Enum.FontWeight.Medium)
			addCorner(optionButton, 8)
			addPadding(optionButton, 10, 10, 0, 0)
			optionButton.MouseEnter:Connect(function()
				tween(optionButton, Easing.Fast, { BackgroundTransparency = 0, TextColor3 = Palette.Text })
			end)
			optionButton.MouseLeave:Connect(function()
				tween(optionButton, Easing.Fast, { BackgroundTransparency = 1, TextColor3 = selected[tostring(option)] and Palette.Text or Palette.Subtext })
			end)
			optionButton.MouseButton1Click:Connect(function()
				selected[tostring(option)] = not selected[tostring(option)]
				element:Set(list())
				optionButton.TextColor3 = selected[tostring(option)] and Palette.Text or Palette.Subtext
			end)
		end
		menu.Position = menu.Position + UDim2.fromOffset(0, -6)
		tween(menu, Easing.Smooth, { GroupTransparency = 0, Position = menu.Position + UDim2.fromOffset(0, 6) })
		tween(chevron, Easing.Fast, { Rotation = 180 })
	end
	button.MouseButton1Click:Connect(open)
	self.Window:_registerPopupCloser(button, function()
		closePopup(self.Window, menu)
		tween(chevron, Easing.Fast, { Rotation = 0 })
	end)
	element:Set(element.Value, true)
	return element
end

Section.CreateMultiSelect = Section.CreateMultiDropdown

local function rgbToHsv(color)
	local h, s, v = color:ToHSV()
	return h, s, v
end

function Section:CreateColorPicker(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local preview = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = unpackColor(options.CurrentValue or options.Default, Palette.White),
		Text = "",
		Size = UDim2.fromOffset(34, 26),
		Position = UDim2.new(1, -47, 0.5, -13),
		ZIndex = 4,
		Parent = row,
	})
	addCorner(preview, 8)
	local value = preview.BackgroundColor3
	local popup
	local element = self:_mount({
		Type = "ColorPicker",
		Root = row,
		Preview = preview,
		Options = options,
		Flag = options.Flag,
		Value = value,
		Set = function(element, nextValue, silent)
			value = unpackColor(nextValue, value)
			element.Value = value
			preview.BackgroundColor3 = value
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
			return value
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return colorToHex(element.Value)
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	local function makeColorPopup()
		if popup and popup.Parent then
			closePopup(self.Window, popup)
			return
		end
		if self.Window._popup then
			closePopup(self.Window, self.Window._popup)
		end
		local popupLayer = self.Window.PopupLayer
		local origin = popupLayer.AbsolutePosition
		popup = create("CanvasGroup", {
			BackgroundColor3 = Palette.SurfaceRaised,
			GroupTransparency = 1,
			Position = UDim2.fromOffset(preview.AbsolutePosition.X - origin.X - 168, preview.AbsolutePosition.Y - origin.Y + preview.AbsoluteSize.Y + 7),
			Size = UDim2.fromOffset(202, 222),
			ZIndex = 90,
			Parent = popupLayer,
		})
		addCorner(popup, 12)
		addPadding(popup, 12, 12, 12, 12)
		self.Window._popup = popup
		local hue, saturation, brightness = rgbToHsv(value)
		local map = create("Frame", {
			BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
			Size = UDim2.new(1, 0, 0, 130),
			Parent = popup,
		})
		addCorner(map, 9)
		local whiteGradient = addGradient(map, ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1)), NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }), 0)
		local blackOverlay = create("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0,
			Size = UDim2.fromScale(1, 1),
			Parent = map,
		})
		addCorner(blackOverlay, 9)
		addGradient(blackOverlay, ColorSequence.new(Color3.new(0, 0, 0), Color3.new(0, 0, 0)), NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }), 90)
		local marker = create("Frame", {
			BackgroundColor3 = Palette.White,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(12, 12),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(saturation, 0, 1 - brightness, 0),
			ZIndex = 5,
			Parent = map,
		})
		addCorner(marker, 6)
		local markerStroke = addStroke(marker, Palette.Black, 0.25, 2)
		local hueBar = create("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, 0, 0, 10),
			Position = UDim2.new(0, 0, 0, 142),
			Parent = popup,
		})
		addCorner(hueBar, 5)
		local hueGradient = addGradient(hueBar, ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
			ColorSequenceKeypoint.new(0.16, Color3.fromHSV(0.16, 1, 1)),
			ColorSequenceKeypoint.new(0.33, Color3.fromHSV(0.33, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromHSV(0.5, 1, 1)),
			ColorSequenceKeypoint.new(0.66, Color3.fromHSV(0.66, 1, 1)),
			ColorSequenceKeypoint.new(0.83, Color3.fromHSV(0.83, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.fromHSV(1, 1, 1)),
		}), NumberSequence.new(0), 0)
		local hueMarker = create("Frame", {
			BackgroundColor3 = Palette.White,
			Size = UDim2.fromOffset(4, 16),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(hue, 0, 0.5, 0),
			ZIndex = 4,
			Parent = hueBar,
		})
		addCorner(hueMarker, 2)
		local hex = create("TextBox", {
			BackgroundColor3 = Palette.Field,
			ClearTextOnFocus = false,
			PlaceholderColor3 = Palette.Muted,
			PlaceholderText = "#FFFFFF",
			Text = colorToHex(value),
			TextColor3 = Palette.Text,
			TextSize = 11,
			Size = UDim2.new(1, -68, 0, 29),
			Position = UDim2.new(0, 0, 1, -29),
			Parent = popup,
		})
		setFont(hex, Enum.FontWeight.Regular)
		addCorner(hex, 8)
		addPadding(hex, 9, 9, 0, 0)
		local close = create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Palette.White,
			Text = "Done",
			TextColor3 = Palette.Black,
			TextSize = 11,
			Size = UDim2.fromOffset(58, 29),
			Position = UDim2.new(1, -58, 1, -29),
			Parent = popup,
		})
		setFont(close, Enum.FontWeight.Medium)
		addCorner(close, 8)
		local function update()
			local color = Color3.fromHSV(hue, saturation, brightness)
			preview.BackgroundColor3 = color
			marker.Position = UDim2.new(saturation, 0, 1 - brightness, 0)
			hueMarker.Position = UDim2.new(hue, 0, 0.5, 0)
			hex.Text = colorToHex(color)
			element:Set(color)
		end
		local mapDrag = false
		map.InputBegan:Connect(function(input)
			if inputIsPointer(input) then
				mapDrag = true
			end
		end)
		hueBar.InputBegan:Connect(function(input)
			if inputIsPointer(input) then
				local progress = clamp((input.Position.X - hueBar.AbsolutePosition.X) / hueBar.AbsoluteSize.X, 0, 1)
				hue = progress
				update()
			end
		end)
		local changedConnection = UserInputService.InputChanged:Connect(function(input)
			if not mapDrag then
				return
			end
			local x = clamp((input.Position.X - map.AbsolutePosition.X) / map.AbsoluteSize.X, 0, 1)
			local y = clamp((input.Position.Y - map.AbsolutePosition.Y) / map.AbsoluteSize.Y, 0, 1)
			saturation, brightness = x, 1 - y
			update()
		end)
		local endedConnection = UserInputService.InputEnded:Connect(function(input)
			if inputIsPointer(input) then
				mapDrag = false
			end
		end)
		self.Window:_track(changedConnection)
		self.Window:_track(endedConnection)
		hex.FocusLost:Connect(function()
			local nextColor = unpackColor(hex.Text, value)
			hue, saturation, brightness = rgbToHsv(nextColor)
			element:Set(nextColor)
			map.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
			update()
		end)
		close.MouseButton1Click:Connect(function()
			closePopup(self.Window, popup)
		end)
		popup.Position = popup.Position + UDim2.fromOffset(0, -6)
		tween(popup, Easing.Smooth, { GroupTransparency = 0, Position = popup.Position + UDim2.fromOffset(0, 6) })
	end
	preview.MouseButton1Click:Connect(makeColorPopup)
	self.Window:_registerPopupCloser(preview, function()
		closePopup(self.Window, popup)
	end)
	element:Set(value, true)
	return element
end

Section.CreateColor = Section.CreateColorPicker

function Section:CreatePosition(options)
	options = options or {}
	local row = self:_row(options, options.Height or 48)
	local values = options.CurrentValue or options.Default or { X = 0, Y = 0, Z = 0 }
	local current = {
		X = tonumber(values.X or values[1]) or 0,
		Y = tonumber(values.Y or values[2]) or 0,
		Z = tonumber(values.Z or values[3]) or 0,
	}
	local holder = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(180, 30),
		Position = UDim2.new(1, -193, 0.5, -15),
		Parent = row,
	})
	addList(holder, Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	local boxes = {}
	for _, axis in ipairs({ "X", "Y", "Z" }) do
		local box = create("TextBox", {
			BackgroundColor3 = Palette.Field,
			ClearTextOnFocus = false,
			Text = formatNumber(current[axis], options.Decimals or 1),
			TextColor3 = Palette.Text,
			TextSize = 10,
			Size = UDim2.fromOffset(56, 30),
			Parent = holder,
		})
		setFont(box, Enum.FontWeight.Regular)
		addCorner(box, 8)
		addPadding(box, 5, 5, 0, 0)
		local axisLabel = textLabel(box, axis, 9, Palette.Muted, Enum.FontWeight.Medium, Enum.TextXAlignment.Left)
		axisLabel.Size = UDim2.fromOffset(10, 30)
		axisLabel.Position = UDim2.fromOffset(5, 0)
		box.TextXAlignment = Enum.TextXAlignment.Right
		box:GetPropertyChangedSignal("Text"):Connect(function()
			local number = tonumber(box.Text)
			if number then
				current[axis] = number
			end
		end)
		boxes[axis] = box
	end
	local element = self:_mount({
		Type = "Position",
		Root = row,
		Holder = holder,
		Boxes = boxes,
		Options = options,
		Flag = options.Flag,
		Value = current,
		Set = function(element, nextValue, silent)
			nextValue = nextValue or {}
			current = {
				X = tonumber(nextValue.X or nextValue[1]) or 0,
				Y = tonumber(nextValue.Y or nextValue[2]) or 0,
				Z = tonumber(nextValue.Z or nextValue[3]) or 0,
			}
			element.Value = current
			for _, axis in ipairs({ "X", "Y", "Z" }) do
				boxes[axis].Text = formatNumber(current[axis], options.Decimals or 1)
			end
			self:_setFlag(element, clone(current))
			if not silent then
				safe(options.Callback, clone(current), element)
			end
			return current
		end,
		Get = function(element)
			return clone(element.Value)
		end,
		GetSaveValue = function(element)
			return clone(element.Value)
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	for _, axis in ipairs({ "X", "Y", "Z" }) do
		boxes[axis].FocusLost:Connect(function()
			current[axis] = tonumber(boxes[axis].Text) or current[axis]
			element:Set(current)
		end)
	end
	element:Set(current, true)
	return element
end

Section.CreatePositionPicker = Section.CreatePosition

function Section:CreateSegmented(options)
	options = options or {}
	local values = options.Options or options.Values or {}
	local row = self:_row(options, options.Height or 48)
	local holder = create("Frame", {
		BackgroundColor3 = Palette.Field,
		Size = UDim2.fromOffset(options.Width or 180, 30),
		Position = UDim2.new(1, -(options.Width or 180) - 13, 0.5, -15),
		Parent = row,
	})
	addCorner(holder, 9)
	addList(holder, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local selected = options.CurrentValue or options.Default or values[1]
	local buttons = {}
	local element = self:_mount({
		Type = "Segmented",
		Root = row,
		Holder = holder,
		Buttons = buttons,
		Options = options,
		Flag = options.Flag,
		Value = selected,
		Set = function(element, value, silent)
			selected = value
			element.Value = value
			for option, button in pairs(buttons) do
				button.BackgroundTransparency = option == value and 0 or 1
				button.BackgroundColor3 = Palette.White
				button.TextColor3 = option == value and Palette.Black or Palette.Muted
			end
			self:_setFlag(element, value)
			if not silent then
				safe(options.Callback, value, element)
			end
		end,
		Get = function(element)
			return element.Value
		end,
		GetSaveValue = function(element)
			return element.Value
		end,
		LoadSaveValue = function(element, value, silent)
			return element:Set(value, silent)
		end,
	})
	for index, option in ipairs(values) do
		local button = create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Palette.White,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Text = tostring(option),
			TextColor3 = Palette.Muted,
			TextSize = 10,
			Size = UDim2.new(1 / math.max(#values, 1), -2, 1, -4),
			Parent = holder,
		})
		setFont(button, Enum.FontWeight.Medium)
		addCorner(button, 7)
		buttons[option] = button
		button.MouseButton1Click:Connect(function()
			element:Set(option)
		end)
	end
	element:Set(selected, true)
	return element
end

Section.CreateSelectorBar = Section.CreateSegmented

function Section:CreateToggleNumber(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local toggleWidth = 42
	local numberWidth = options.NumberWidth or 72
	local track = create("Frame", {
		BackgroundColor3 = Palette.Field,
		Size = UDim2.fromOffset(toggleWidth, 24),
		Position = UDim2.new(1, -numberWidth - toggleWidth - 28, 0.5, -12),
		Parent = row,
	})
	addCorner(track, 12)
	local knob = create("Frame", {
		BackgroundColor3 = Palette.Muted,
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.fromOffset(3, 3),
		Parent = track,
	})
	addCorner(knob, 9)
	local number = create("TextBox", {
		BackgroundColor3 = Palette.Field,
		ClearTextOnFocus = false,
		TextColor3 = Palette.Text,
		TextSize = 11,
		Text = tostring(options.CurrentValue or options.Default or options.Min or 0),
		Size = UDim2.fromOffset(numberWidth, 30),
		Position = UDim2.new(1, -numberWidth - 13, 0.5, -15),
		Parent = row,
	})
	setFont(number, Enum.FontWeight.Regular)
	addCorner(number, 9)
	addPadding(number, 9, 9, 0, 0)
	local first, second = tonumber(options.Min or 0) or 0, tonumber(options.Max or 100) or 100
	local minimum, maximum = math.min(first, second), math.max(first, second)
	local increment = tonumber(options.Increment or 1) or 1
	local enabled = options.Enabled == nil and true or options.Enabled == true
	local value = normalizeNumber(options.CurrentValue or options.Default or minimum, minimum, maximum, increment)
	local element = self:_mount({
		Type = "ToggleNumber",
		Root = row,
		Track = track,
		Knob = knob,
		Input = number,
		Options = options,
		Flag = options.Flag,
		Value = { Enabled = enabled, Number = value },
		Set = function(element, nextValue, silent)
			if type(nextValue) == "boolean" then
				enabled = nextValue
			elseif type(nextValue) == "table" then
				enabled = nextValue.Enabled == true
				value = normalizeNumber(nextValue.Number or nextValue[2] or value, minimum, maximum, increment)
			end
			element.Value = { Enabled = enabled, Number = value }
			number.Text = formatNumber(value, options.Decimals or (increment < 1 and 2 or 0))
			tween(track, Easing.Smooth, { BackgroundColor3 = enabled and Palette.White or Palette.Field })
			tween(knob, Easing.Spring, {
				BackgroundColor3 = enabled and Palette.Black or Palette.Muted,
				Position = enabled and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3),
			})
			self:_setFlag(element, clone(element.Value))
			if not silent then
				safe(options.Callback, clone(element.Value), element)
			end
			return element.Value
		end,
		Get = function(element)
			return clone(element.Value)
		end,
		GetSaveValue = function(element)
			return clone(element.Value)
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	track.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			element:Set(not enabled)
		end
	end)
	number.FocusLost:Connect(function()
		value = normalizeNumber(number.Text, minimum, maximum, increment)
		element:Set({ Enabled = enabled, Number = value })
	end)
	element:Set({ Enabled = enabled, Number = value }, true)
	return element
end

Section.CreateToggleWithNumber = Section.CreateToggleNumber

function Section:CreateObjectList(options)
	options = options or {}
	local height = options.Height or 180
	local row = self:_row(options, height)
	row.ClipsDescendants = true
	local listHeight = height - (options.Name and 43 or 30)
	local list = create("ScrollingFrame", {
		Active = true,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarImageColor3 = Palette.Muted,
		ScrollBarImageTransparency = 0.55,
		ScrollBarThickness = 2,
		Size = UDim2.new(1, -26, 0, listHeight),
		Position = UDim2.fromOffset(13, options.Name and 39 or 10),
		Parent = row,
	})
	addList(list, Enum.FillDirection.Vertical, 2)
	local items = {}
	for _, item in ipairs(options.Items or {}) do
		items[#items + 1] = type(item) == "table" and clone(item) or tostring(item)
	end
	local element
	local function itemName(item)
		if type(item) == "table" then
			return tostring(item.Name or item.Label or item.Id or "Object")
		end
		return tostring(item)
	end
	local function render()
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for index, item in ipairs(items) do
			local itemIndex = index
			local line = create("Frame", {
				BackgroundColor3 = Palette.Field,
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Size = UDim2.new(1, -4, 0, 30),
				Parent = list,
			})
			addCorner(line, 8)
			local label = textLabel(line, itemName(item), 11, Palette.Subtext, Enum.FontWeight.Regular)
			label.Position = UDim2.fromOffset(10, 0)
			label.Size = UDim2.new(1, -42, 1, 0)
			label.TextTruncate = Enum.TextTruncate.AtEnd
			local remove = buttonLabel(line, "×", 16, Palette.Muted, Enum.FontWeight.Regular, Enum.TextXAlignment.Center)
			remove.Size = UDim2.fromOffset(28, 30)
			remove.Position = UDim2.new(1, -30, 0, 0)
			line.MouseEnter:Connect(function()
				tween(line, Easing.Fast, { BackgroundTransparency = 0, BackgroundColor3 = Palette.FieldHover })
				tween(remove, Easing.Fast, { TextColor3 = Palette.Text })
			end)
			line.MouseLeave:Connect(function()
				tween(line, Easing.Fast, { BackgroundTransparency = 1 })
				tween(remove, Easing.Fast, { TextColor3 = Palette.Muted })
			end)
			remove.MouseButton1Click:Connect(function()
				local removed = table.remove(items, itemIndex)
				render()
				safe(options.OnRemove, removed, element)
				safe(options.Callback, clone(items), element)
			end)
		end
	end
	element = self:_mount({
		Type = "ObjectList",
		Root = row,
		List = list,
		Options = options,
		Flag = options.Flag,
		Value = items,
		Set = function(element, nextValue, silent)
			items = {}
			for _, item in ipairs(nextValue or {}) do
				items[#items + 1] = type(item) == "table" and clone(item) or tostring(item)
			end
			element.Value = items
			render()
			self:_setFlag(element, clone(items))
			if not silent then
				safe(options.Callback, clone(items), element)
			end
			return items
		end,
		Add = function(element, item)
			items[#items + 1] = type(item) == "table" and clone(item) or tostring(item)
			element.Value = items
			render()
			safe(options.OnAdd, item, element)
			safe(options.Callback, clone(items), element)
		end,
		Remove = function(element, item)
			for index, existing in ipairs(items) do
				if existing == item or itemName(existing) == itemName(item) then
					table.remove(items, index)
					break
				end
			end
			element.Value = items
			render()
			safe(options.Callback, clone(items), element)
		end,
		Clear = function(element)
			return element:Set({})
		end,
		Get = function(element)
			return clone(element.Value)
		end,
		GetSaveValue = function(element)
			return clone(element.Value)
		end,
		LoadSaveValue = function(element, nextValue, silent)
			return element:Set(nextValue, silent)
		end,
	})
	element:Set(items, true)
	return element
end

Section.CreateList = Section.CreateObjectList

local function prepareViewportModel(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CastShadow = false
		elseif descendant:IsA("Script") or descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") then
			descendant:Destroy()
		elseif descendant:IsA("Humanoid") then
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
	end
end

function Section:CreatePreview(options)
	options = options or {}
	local height = options.Height or 290
	local row = self:_row(options, height)
	row.ClipsDescendants = true
	local viewport = create("ViewportFrame", {
		Active = true,
		Ambient = Color3.fromRGB(178, 178, 178),
		BackgroundColor3 = Palette.Canvas,
		BorderSizePixel = 0,
		LightColor = Color3.fromRGB(255, 255, 255),
		LightDirection = Vector3.new(-0.45, -0.75, -0.4),
		Size = UDim2.new(1, -26, 1, -(options.Name and 39 or 13)),
		Position = UDim2.fromOffset(13, options.Name and 38 or 12),
		Parent = row,
	})
	addCorner(viewport, 12)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = options.FieldOfView or 28
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local element
	local model
	local rotation = 0
	local pivot
	local dragStart
	local dragRotation = 0
	local function loadModel(source)
		if model then
			model:Destroy()
			model = nil
		end
		if typeof(source) ~= "Instance" then
			return
		end
		local ok, cloneModel = pcall(function()
			return source:Clone()
		end)
		if not ok or not cloneModel then
			return
		end
		model = cloneModel
		model.Parent = world
		prepareViewportModel(model)
		local cf, size = model:GetBoundingBox()
		pivot = cf.Position
		local radius = math.max(size.X, size.Y, size.Z)
		camera.CFrame = CFrame.new(cf.Position + Vector3.new(0, radius * 0.08, radius * 2.45), cf.Position + Vector3.new(0, radius * 0.42, 0))
		if options.Highlight then
			local highlight = Instance.new("Highlight")
			highlight.FillColor = Palette.White
			highlight.FillTransparency = 0.94
			highlight.OutlineColor = Palette.White
			highlight.OutlineTransparency = 0.85
			highlight.Adornee = model
			highlight.Parent = world
		end
	end
	local element = self:_mount({
		Type = "Preview",
		Root = row,
		Viewport = viewport,
		World = world,
		Camera = camera,
		Options = options,
		Model = nil,
		SetModel = function(element, source)
			loadModel(source)
			element.Model = model
		end,
		Rotate = function(element, amount)
			rotation = rotation + (amount or 0)
		end,
		GetSaveValue = function()
			return nil
		end,
	})
	viewport.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			dragStart = input.Position
			dragRotation = rotation
		end
	end)
	local changedConnection = UserInputService.InputChanged:Connect(function(input)
		if dragStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			rotation = dragRotation + (input.Position.X - dragStart.X) * 0.01
		end
	end)
	local endedConnection = UserInputService.InputEnded:Connect(function(input)
		if inputIsPointer(input) then
			dragStart = nil
		end
	end)
	self.Window:_track(changedConnection)
	self.Window:_track(endedConnection)
	local renderConnection = RunService.RenderStepped:Connect(function(delta)
		if model and model.Parent and pivot then
			if options.AutoRotate then
				rotation = rotation + delta * (options.RotationSpeed or 0.35)
			end
			model:PivotTo(CFrame.new(pivot) * CFrame.Angles(0, rotation, 0) * CFrame.new(-pivot))
		end
	end)
	self.Window:_track(renderConnection)
	if options.Model then
		element:SetModel(options.Model)
	end
	return element
end

Section.CreateViewport = Section.CreatePreview

function Section:CreateESPPreview(options)
	options = options or {}
	local height = options.Height or 290
	local row = self:_row(options, height)
	row.ClipsDescendants = true
	local canvas = create("Frame", {
		BackgroundColor3 = Palette.Canvas,
		Size = UDim2.new(1, -26, 1, -(options.Name and 39 or 13)),
		Position = UDim2.fromOffset(13, options.Name and 38 or 12),
		Parent = row,
	})
	addCorner(canvas, 12)
	local topShade = create("Frame", {
		BackgroundColor3 = Palette.Surface,
		BackgroundTransparency = 0.82,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 0.2, 0),
		Parent = canvas,
	})
	local ground = create("Frame", {
		BackgroundColor3 = Palette.Divider,
		BackgroundTransparency = 0.45,
		Size = UDim2.new(0.7, 0, 0, 1),
		Position = UDim2.new(0.15, 0, 0.84, 0),
		Parent = canvas,
	})
	local box = create("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(92, 176),
		Position = UDim2.new(0.5, -46, 0.5, -93),
		Parent = canvas,
	})
	local function line(parent, position, size)
		return create("Frame", {
			BackgroundColor3 = Palette.White,
			BackgroundTransparency = 0.15,
			Position = position,
			Size = size,
			Parent = parent,
		})
	end
	local corners = {
		line(box, UDim2.fromOffset(0, 0), UDim2.fromOffset(20, 2)),
		line(box, UDim2.fromOffset(0, 0), UDim2.fromOffset(2, 20)),
		line(box, UDim2.new(1, -20, 0, 0), UDim2.fromOffset(20, 2)),
		line(box, UDim2.new(1, -2, 0, 0), UDim2.fromOffset(2, 20)),
		line(box, UDim2.fromOffset(0, 154), UDim2.fromOffset(20, 2)),
		line(box, UDim2.fromOffset(0, 156), UDim2.fromOffset(2, 20)),
		line(box, UDim2.new(1, -20, 1, -2), UDim2.fromOffset(20, 2)),
		line(box, UDim2.new(1, -2, 1, -20), UDim2.fromOffset(2, 20)),
	}
	local head = create("Frame", {
		BackgroundColor3 = Palette.White,
		BackgroundTransparency = 0.08,
		Size = UDim2.fromOffset(48, 48),
		Position = UDim2.new(0.5, -24, 0, 22),
		Parent = box,
	})
	addCorner(head, 24)
	local body = create("Frame", {
		BackgroundColor3 = Palette.White,
		BackgroundTransparency = 0.18,
		Size = UDim2.fromOffset(56, 80),
		Position = UDim2.new(0.5, -28, 0, 74),
		Parent = box,
	})
	addCorner(body, 12)
	local leftLeg = create("Frame", {
		BackgroundColor3 = Palette.White,
		BackgroundTransparency = 0.3,
		Size = UDim2.fromOffset(13, 62),
		Position = UDim2.fromOffset(29, 145),
		Rotation = 4,
		Parent = box,
	})
	addCorner(leftLeg, 6)
	local rightLeg = leftLeg:Clone()
	rightLeg.Position = UDim2.fromOffset(50, 145)
	rightLeg.Rotation = -4
	rightLeg.Parent = box
	local label = textLabel(canvas, options.PreviewName or "Player", 11, Palette.Text, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
	label.Position = UDim2.new(0.5, -60, 0, 13)
	label.Size = UDim2.fromOffset(120, 18)
	local distance = textLabel(canvas, options.DistanceText or "24 studs", 10, Palette.Muted, Enum.FontWeight.Regular, Enum.TextXAlignment.Center)
	distance.Position = UDim2.new(0.5, -60, 1, -28)
	distance.Size = UDim2.fromOffset(120, 18)
	local bars = {}
	local function createBar(offset, color)
		local bar = create("Frame", {
			BackgroundColor3 = color or Palette.White,
			BackgroundTransparency = 0.15,
			Size = UDim2.fromOffset(68, 3),
			Position = UDim2.new(0.5, -34, 0, offset),
			Parent = box,
		})
		addCorner(bar, 2)
		bars[#bars + 1] = bar
		return bar
	end
	createBar(180, Palette.White)
	createBar(186, Palette.Muted)
	local element = self:_mount({
		Type = "ESPPreview",
		Root = row,
		Canvas = canvas,
		Box = box,
		Options = options,
		Value = {
			Box = true,
			Name = true,
			Distance = true,
			Health = true,
		},
		SetEffect = function(element, key, enabled, silent)
			element.Value[key] = enabled == true
			if key == "Box" then
				for _, corner in ipairs(corners) do
					corner.Visible = element.Value.Box
				end
			elseif key == "Name" then
				label.Visible = element.Value.Name
			elseif key == "Distance" then
				distance.Visible = element.Value.Distance
			elseif key == "Health" then
				for _, bar in ipairs(bars) do
					bar.Visible = element.Value.Health
				end
			end
			if not silent then
				safe(options.Callback, clone(element.Value), element)
			end
		end,
		Set = function(element, value, silent)
			for key, enabled in pairs(value or {}) do
				element:SetEffect(key, enabled, silent)
			end
			if silent then
				return element.Value
			end
			return element.Value
		end,
		Get = function(element)
			return clone(element.Value)
		end,
		GetSaveValue = function(element)
			return clone(element.Value)
		end,
		LoadSaveValue = function(element, value, silent)
			return element:Set(value, silent)
		end,
	})
	return element
end

Section.CreateESP = Section.CreateESPPreview

function Section:CreateChart(options)
	options = options or {}
	local height = options.Height or 150
	local row = self:_row(options, height)
	local chart = create("Frame", {
		BackgroundColor3 = Palette.Canvas,
		Size = UDim2.new(1, -26, 1, -(options.Name and 39 or 13)),
		Position = UDim2.fromOffset(13, options.Name and 38 or 12),
		Parent = row,
	})
	addCorner(chart, 12)
	local data = {}
	for _, entry in ipairs(options.Data or { 0, 20, 32, 24, 46, 42, 58 }) do
		data[#data + 1] = tonumber(entry) or 0
	end
	local lineFrames = {}
	local points = {}
	local function clear()
		for _, child in ipairs(chart:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		table.clear(lineFrames)
		table.clear(points)
	end
	local function draw()
		clear()
		local minimum, maximum = math.huge, -math.huge
		for _, value in ipairs(data) do
			minimum, maximum = math.min(minimum, value), math.max(maximum, value)
		end
		if minimum == maximum then
			maximum = minimum + 1
		end
		for index = 1, 3 do
			local grid = create("Frame", {
				BackgroundColor3 = Palette.Divider,
				BackgroundTransparency = 0.75,
				Size = UDim2.new(1, -24, 0, 1),
				Position = UDim2.new(0, 12, index / 4, 0),
				Parent = chart,
			})
			lineFrames[#lineFrames + 1] = grid
		end
		local previous
		for index, value in ipairs(data) do
			local chartWidth = math.max(chart.AbsoluteSize.X - 24, 1)
			local chartHeight = math.max(chart.AbsoluteSize.Y - 24, 1)
			local x = 12 + ((index - 1) / math.max(#data - 1, 1)) * chartWidth
			local y = 12 + (1 - (value - minimum) / (maximum - minimum)) * chartHeight
			local point = create("Frame", {
				BackgroundColor3 = Palette.White,
				Size = UDim2.fromOffset(5, 5),
				Position = UDim2.fromOffset(x - 2.5, y - 2.5),
				Parent = chart,
			})
			addCorner(point, 3)
			points[#points + 1] = point
			if previous then
				local start = previous
				local dx, dy = x - start.X, y - start.Y
				local length = math.sqrt(dx * dx + dy * dy)
				local segment = create("Frame", {
					BackgroundColor3 = Palette.Subtext,
					BackgroundTransparency = 0.15,
					Size = UDim2.fromOffset(length, 2),
					Position = UDim2.fromOffset(start.X, start.Y),
					Rotation = math.deg(math.atan2(dy, dx)),
					Parent = chart,
				})
				lineFrames[#lineFrames + 1] = segment
			end
			previous = { X = x, Y = y }
		end
	end
	local element = self:_mount({
		Type = "Chart",
		Root = row,
		Chart = chart,
		Options = options,
		Data = data,
		Set = function(element, nextData)
			data = nextData or {}
			element.Data = data
			draw()
			safe(options.Callback, clone(data), element)
		end,
		Append = function(element, value)
			data[#data + 1] = tonumber(value) or 0
			draw()
		end,
		Get = function(element)
			return clone(element.Data)
		end,
		GetSaveValue = function(element)
			return clone(element.Data)
		end,
		LoadSaveValue = function(element, value)
			return element:Set(value)
		end,
	})
	chart:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	task.defer(draw)
	return element
end

Section.CreateGraph = Section.CreateChart

function Section:CreateCard(options)
	options = options or {}
	local height = options.Height or 78
	self._order = self._order + 1
	local card = create("Frame", {
		BackgroundColor3 = options.BackgroundColor or Palette.SurfaceRaised,
		LayoutOrder = self._order,
		Size = UDim2.new(1, 0, 0, height),
		Parent = self.Body,
	})
	addCorner(card, options.Radius or 13)
	local icon
	if options.Icon then
		icon = createIcon(card, options.Icon, options.IconSize or 22, options.IconColor or Palette.White)
		icon.Position = UDim2.fromOffset(15, 15)
	end
	local title = textLabel(card, options.Title or options.Name or "", options.TitleSize or 14, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(options.Icon and 50 or 15, 13)
	title.Size = UDim2.new(1, -30 - (options.Icon and 35 or 0), 0, 22)
	local body = textLabel(card, options.Content or options.Description or "", options.TextSize or 11, Palette.Subtext, Enum.FontWeight.Regular)
	body.Position = UDim2.fromOffset(options.Icon and 50 or 15, 38)
	body.Size = UDim2.new(1, -30 - (options.Icon and 35 or 0), 0, height - 42)
	body.TextWrapped = true
	local element = self:_mount({
		Type = "Card",
		Root = card,
		Title = title,
		Content = body,
		Icon = icon,
		Options = options,
		SetTitle = function(element, value)
			setTextAnimated(title, value)
		end,
		SetContent = function(element, value)
			setTextAnimated(body, value)
		end,
		GetSaveValue = function()
			return nil
		end,
	})
	if type(options.Callback) == "function" then
		card.InputBegan:Connect(function(input)
			if inputIsPointer(input) then
				safe(options.Callback, element)
			end
		end)
	end
	return element
end

Section.CreateInfoCard = Section.CreateCard

local Page = {}
Page.__index = Page

function Page:CreateSection(options)
	options = options or {}
	local side = string.lower(options.Side or "Left")
	local parent = side == "right" and self.Right or self.Left
	self._sectionOrder = self._sectionOrder + 1
	local section = setmetatable({
		Tab = self,
		Window = self.Window,
		Name = options.Name or "Section",
		Description = options.Description,
		Elements = {},
		_order = 0,
	}, Section)
	local card = create("Frame", {
		BackgroundColor3 = options.BackgroundColor or Palette.Surface,
		LayoutOrder = self._sectionOrder,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = parent,
	})
	addCorner(card, options.Radius or 13)
	section.Root = card
	local header = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, options.Description and 58 or 45),
		Parent = card,
	})
	section.Header = header
	local title = textLabel(header, options.Name or "Section", options.TitleSize or 15, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(15, options.Description and 9 or 0)
	title.Size = UDim2.new(1, -30, 0, 22)
	section.Title = title
	if options.Description then
		local description = textLabel(header, options.Description, 11, Palette.Muted, Enum.FontWeight.Regular)
		description.Position = UDim2.fromOffset(15, 32)
		description.Size = UDim2.new(1, -30, 0, 17)
		description.TextTruncate = Enum.TextTruncate.AtEnd
		section.DescriptionLabel = description
	end
	local collapse = options.Collapsible
	if collapse then
		local arrow = createIcon(header, "chevron-down", 14, Palette.Muted)
		arrow.AnchorPoint = Vector2.new(1, 0.5)
		arrow.Position = UDim2.new(1, -15, 0.5, 0)
		section.Collapsed = options.Collapsed == true
		section.CollapseIcon = arrow
		header.InputBegan:Connect(function(input)
			if inputIsPointer(input) then
				section:SetCollapsed(not section.Collapsed)
			end
		end)
	end
	local body = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = card,
	})
	addPadding(body, 11, 11, 0, 11)
	addList(body, Enum.FillDirection.Vertical, 2)
	section.Body = body
	section.ElementsHolder = body
	section.SetTitle = function(target, value)
		setTextAnimated(title, value)
		target.Name = tostring(value)
	end
	section.SetDescription = function(target, value)
		if target.DescriptionLabel then
			setTextAnimated(target.DescriptionLabel, value)
		end
	end
	section.SetCollapsed = function(target, collapsed, instant)
		target.Collapsed = collapsed == true
		if target.Body then
			target.Body.Visible = not target.Collapsed
		end
		if target.CollapseIcon then
			tween(target.CollapseIcon, instant and Easing.Immediate or Easing.Smooth, { Rotation = target.Collapsed and -90 or 0 })
		end
	end
	section:SetCollapsed(section.Collapsed, true)
	self.Sections[#self.Sections + 1] = section
	return section
end

Page.Section = Page.CreateSection

function Page:Clear()
	for _, section in ipairs(self.Sections) do
		if section.Root then
			section.Root:Destroy()
		end
	end
	if self.Window then
		for index = #self.Window.Elements, 1, -1 do
			local element = self.Window.Elements[index]
			if element and element.Section and element.Section.Tab == self then
				if element.Flag then
					self.Window.Flags[element.Flag] = nil
					if Library.Elements[element.Flag] == element then
						Library.Elements[element.Flag] = nil
					end
				end
				table.remove(self.Window.Elements, index)
			end
		end
	end
	self.Sections = {}
	self._sectionOrder = 0
end

function Page:SetTitle(value)
	self.Name = tostring(value or self.Name)
	if self.DockLabel then
		setTextAnimated(self.DockLabel, self.Name)
	end
	end

function Page:SetIcon(name)
	self.IconName = name
	if self.DockIcon then
		local provider = self.Window.IconProvider or rawget(env, "AffectionIcons")
		if provider and provider.Apply then
			pcall(provider.Apply, self.DockIcon, name, { Size = 96, Color = Palette.Subtext })
		end
	end
	end

local Window = {}
Window.__index = Window

function Window:_track(connection)
	if connection then
		self._connections[#self._connections + 1] = connection
	end
	return connection
end

function Window:_registerPopupCloser(owner, callback)
	self._popupClosers[#self._popupClosers + 1] = { Owner = owner, Callback = callback }
	end

function Window:_closePopupIfOutside(position)
	if self._searchOpen and not pointInside(self.Search, position) and not pointInside(self.SearchPanel, position) then
		self:CloseSearch()
	end
	if not self._popup or not self._popup.Parent then
		self._popup = nil
		return
	end
	local popup = self._popup
	local inside = position.X >= popup.AbsolutePosition.X and position.X <= popup.AbsolutePosition.X + popup.AbsoluteSize.X and position.Y >= popup.AbsolutePosition.Y and position.Y <= popup.AbsolutePosition.Y + popup.AbsoluteSize.Y
	if not inside then
		closePopup(self, popup)
		for _, closer in ipairs(self._popupClosers) do
			safe(closer.Callback, position)
		end
	end
end

function Window:_setWindowPosition(position)
	if not self.Shell then
		return
	end
	self.Shell.Position = position
	end

function Window:SetVisible(visible, instant)
	if self._destroyed then
		return
	end
	visible = visible == true
	self.Visible = visible
	if self._onVisibleChanged then
		safe(self._onVisibleChanged, visible, self)
	end
	if visible then
		self.Gui.Enabled = true
		if instant or not self.MotionEnabled then
			self.Shell.BackgroundTransparency = 0
			self.Backdrop.BackgroundTransparency = self.BackdropTransparency
		else
			self.Shell.Position = self._closedPosition or UDim2.fromScale(0.5, 0.54)
			tween(self.Shell, Easing.Spring, { Position = self._openPosition })
			tween(self.Backdrop, Easing.Smooth, { BackgroundTransparency = self.BackdropTransparency })
		end
	else
		if instant or not self.MotionEnabled then
			self.Gui.Enabled = false
		else
			tween(self.Shell, Easing.Fast, { Position = self._closedPosition or UDim2.fromScale(0.5, 0.54) })
			tween(self.Backdrop, Easing.Fast, { BackgroundTransparency = 1 })
			task.delay(0.18, function()
				if not self.Visible and self.Gui then
					self.Gui.Enabled = false
				end
			end)
		end
		self:CloseMenu()
	end
	end

function Window:Toggle()
	self:SetVisible(not self.Visible)
	end

function Window:SetScale(value)
	self.UserScale = clamp(tonumber(value) or 1, self.MinScale, self.MaxScale)
	if self.Scale then
		tween(self.Scale, Easing.Smooth, { Scale = self.UserScale })
	end
	return self.UserScale
	end

function Window:SetTitle(title, subtitle)
	if title then
		setTextAnimated(self.TitleLabel, title)
	end
	if subtitle and self.SubtitleLabel then
		setTextAnimated(self.SubtitleLabel, subtitle)
	end
	end

function Window:SetToggleKey(key)
	self.ToggleKey = normalizeKeyCode(key)
	end

function Window:SelectTab(tab, instant)
	if not tab or self.ActiveTab == tab then
		return tab
	end
	local previous = self.ActiveTab
	self.ActiveTab = tab
	if previous and previous.Root then
		previous.Root.Visible = true
		tween(previous.Root, chooseMotion(self, instant, Easing.Page), {
			GroupTransparency = 1,
			Position = UDim2.fromOffset(0, 18),
		})
		task.delay(instant and 0 or 0.42, function()
			if self.ActiveTab ~= previous and previous.Root then
				previous.Root.Visible = false
			end
		end)
	end
	tab.Root.Visible = true
	tab.Root.Position = UDim2.fromOffset(0, -18)
	tab.Root.GroupTransparency = 1
	revealTree(tab.Root, instant or not self.MotionEnabled)
	task.defer(function()
		if tab.Root and tab.Root.Parent then
			tween(tab.Root, chooseMotion(self, instant, Easing.Page), {
				GroupTransparency = 0,
				Position = UDim2.fromOffset(0, 0),
			})
		end
	end)
	for _, item in ipairs(self.DockItems) do
		local active = item.Tab == tab
		if item.Background then
			tween(item.Background, Easing.Hover, { BackgroundTransparency = active and 0 or 1, BackgroundColor3 = Palette.SurfaceRaised })
		end
		if item.Label then
			tween(item.Label, Easing.Hover, { TextColor3 = active and Palette.Text or Palette.Muted, TextTransparency = active and 0 or 0.08 })
		end
		if item.Icon then
			tween(item.Icon, Easing.Hover, { ImageColor3 = active and Palette.White or Palette.Muted })
		end
	end
	if self._onPageChanged then
		safe(self._onPageChanged, tab, previous)
	end
	return tab
	end

function Window:CreateTab(options)
	options = options or {}
	local tab = setmetatable({
		Window = self,
		Name = options.Name or "Tab",
		IconName = options.Icon or "layout-grid",
		Sections = {},
		_sectionOrder = 0,
		Elements = {},
	}, Page)
	tab.Root = create("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = self.PageLayer,
	})
	tab.Scroll = create("ScrollingFrame", {
		Active = true,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarImageColor3 = Palette.Muted,
		ScrollBarImageTransparency = 0.7,
		ScrollBarThickness = 2,
		Size = UDim2.fromScale(1, 1),
		Parent = tab.Root,
	})
	tab.Content = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -28, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(14, 12),
		Parent = tab.Scroll,
	})
	tab.Left = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0.5, -7, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = tab.Content,
	})
	tab.Right = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0.5, 7, 0, 0),
		Size = UDim2.new(0.5, -7, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = tab.Content,
	})
	addList(tab.Left, Enum.FillDirection.Vertical, 10)
	addList(tab.Right, Enum.FillDirection.Vertical, 10)
	local item = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.SurfaceRaised,
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.fromOffset(options.Width or 90, 38),
		Parent = self.Dock,
	})
	addCorner(item, 10)
	local icon = createIcon(item, tab.IconName, 16, Palette.Muted)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, options.Label and 9 or 11, 0.5, 0)
	local label = textLabel(item, tab.Name, 11, Palette.Muted, Enum.FontWeight.Medium, Enum.TextXAlignment.Center)
	label.Position = UDim2.new(0, options.Label and 29 or 0, 0, 0)
	label.Size = UDim2.new(1, options.Label and -34 or 0, 1, 0)
	label.TextTransparency = options.Label == false and 1 or 0
	tab.DockButton = item
	tab.DockIcon = icon
	tab.DockLabel = label
	item.MouseEnter:Connect(function()
		tween(item, Easing.Hover, { BackgroundTransparency = 0, BackgroundColor3 = Palette.SurfaceRaised })
		if self.ActiveTab ~= tab then
			tween(label, Easing.Hover, { TextColor3 = Palette.Text })
			tween(icon, Easing.Hover, { ImageColor3 = Palette.White })
		end
	end)
	item.MouseLeave:Connect(function()
		if self.ActiveTab ~= tab then
			tween(item, Easing.Hover, { BackgroundTransparency = 1 })
			tween(label, Easing.Hover, { TextColor3 = Palette.Muted })
			tween(icon, Easing.Hover, { ImageColor3 = Palette.Muted })
		end
	end)
	item.MouseButton1Click:Connect(function()
		self:SelectTab(tab)
	end)
	self.Tabs[#self.Tabs + 1] = tab
	self.DockItems[#self.DockItems + 1] = { Tab = tab, Button = item, Background = item, Icon = icon, Label = label }
	if not self.ActiveTab then
		self:SelectTab(tab, true)
	end
	return tab
	end

function Window:CreatePage(options)
	return self:CreateTab(options)
	end

function Window:Back()
	if #self._history == 0 then
		return false
	end
	local tab = table.remove(self._history)
	return self:SelectTab(tab)
	end

function Window:CloseMenu()
	if self._searchOpen then
		self:CloseSearch()
	end
	if self._popup then
		closePopup(self, self._popup)
	end
	if self._modal and self._modal.Parent then
		self._modal:Destroy()
		self._modal = nil
	end
	end

function Window:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self.Visible = false
	for _, element in ipairs(self.Elements) do
		if element.Flag and Library.Elements[element.Flag] == element then
			Library.Elements[element.Flag] = nil
		end
		if element._destroy then
			safe(element._destroy)
		end
	end
	for _, connection in ipairs(self._connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	if self.Gui then
		self.Gui:Destroy()
	end
	for index, window in ipairs(Library.Windows) do
		if window == self then
			table.remove(Library.Windows, index)
			break
		end
	end
	if Library.ActiveWindow == self then
		Library.ActiveWindow = nil
	end
	end

local function chooseMotion(window, instant, preferred)
	if instant or not window.MotionEnabled then
		return Easing.Immediate
	end
	return preferred
end

local function createWindowShell(options)
	local gui = create("ScreenGui", {
		DisplayOrder = options.DisplayOrder or 600,
		IgnoreGuiInset = true,
		Name = options.GuiName or "AffectionInterface",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local parent = options.Parent
	if not parent then
		local player = Players.LocalPlayer
		parent = player and player:FindFirstChildOfClass("PlayerGui")
		if not parent then
			parent = game:GetService("CoreGui")
		end
	end
	gui.Parent = parent
	local backdrop = create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = gui,
	})
	local shell = create("Frame", {
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Palette.Shell,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(options.Width or 980, options.Height or 640),
		ZIndex = 5,
		Parent = gui,
	})
	addCorner(shell, options.Radius or 18)
	addShadow(shell, 46, 0.34, 4)
	local inner = create("Frame", {
		BackgroundColor3 = Palette.Canvas,
		BackgroundTransparency = 0.28,
		Size = UDim2.new(1, -2, 1, -2),
		Position = UDim2.fromOffset(1, 1),
		ZIndex = 5,
		Parent = shell,
	})
	addCorner(inner, options.Radius or 18)
	local header = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 70),
		ZIndex = 8,
		Parent = shell,
	})
	local content = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.new(1, 0, 1, -132),
		ZIndex = 7,
		Parent = shell,
	})
	local dock = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = Palette.Surface,
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(options.DockWidth or 420, 50),
		ZIndex = 20,
		Parent = shell,
	})
	addCorner(dock, 25)
	addShadow(dock, 26, 0.48, 19)
	addPadding(dock, 6, 6, 6, 6)
	addList(dock, Enum.FillDirection.Horizontal, 3, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local popupLayer = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 70,
		Parent = shell,
	})
	local modalLayer = create("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 120,
		Parent = shell,
	})
	local toastLayer = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 150,
		Parent = shell,
	})
	return gui, backdrop, shell, inner, header, content, dock, popupLayer, modalLayer, toastLayer
end

function Library:CreateWindow(options)
	options = options or {}
	local gui, backdrop, shell, inner, header, pageLayer, dock, popupLayer, modalLayer, toastLayer = createWindowShell(options)
	local window = setmetatable({
		Library = self,
		IconProvider = self.IconProvider,
		Gui = gui,
		Backdrop = backdrop,
		Shell = shell,
		Inner = inner,
		Header = header,
		PageLayer = pageLayer,
		Dock = dock,
		PopupLayer = popupLayer,
		ModalLayer = modalLayer,
		ToastLayer = toastLayer,
		Tabs = {},
		DockItems = {},
		Elements = {},
		Flags = {},
		_connections = {},
		_popupClosers = {},
		_history = {},
		Visible = options.Visible ~= false,
		MotionEnabled = options.Animations ~= false,
		MinScale = options.MinScale or 0.72,
		MaxScale = options.MaxScale or 1.24,
		UserScale = options.Scale or 1,
		ToggleKey = normalizeKeyCode(options.ToggleKey),
		BackdropTransparency = options.BackdropTransparency or 0.42,
		_openPosition = UDim2.fromScale(0.5, 0.5),
		_closedPosition = UDim2.fromScale(0.5, 0.54),
	}, Window)
	window.Scale = create("UIScale", { Scale = window.UserScale, Parent = gui })
	window._openPosition = shell.Position
	window._closedPosition = UDim2.fromScale(0.5, 0.54)
	backdrop.BackgroundTransparency = window.Visible and window.BackdropTransparency or 1

	local controls = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(17, 18),
		Size = UDim2.fromOffset(74, 22),
		Parent = header,
	})
	addList(controls, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	for _, color in ipairs({ Color3.fromRGB(226, 96, 91), Color3.fromRGB(237, 199, 85), Color3.fromRGB(103, 191, 105) }) do
		local dot = create("Frame", {
			BackgroundColor3 = color,
			Size = UDim2.fromOffset(11, 11),
			Parent = controls,
		})
		addCorner(dot, 6)
	end
	local title = textLabel(header, options.Title or options.Name or "Affection", 14, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(111, 14)
	title.Size = UDim2.fromOffset(160, 22)
	window.TitleLabel = title
	local subtitle = textLabel(header, options.Subtitle or "", 10, Palette.Muted, Enum.FontWeight.Regular)
	subtitle.Position = UDim2.fromOffset(111, 36)
	subtitle.Size = UDim2.fromOffset(260, 18)
	window.SubtitleLabel = subtitle
	local search = create("TextBox", {
		BackgroundColor3 = Palette.Field,
		ClearTextOnFocus = false,
		PlaceholderColor3 = Palette.Muted,
		PlaceholderText = "Search settings",
		Text = "",
		TextColor3 = Palette.Text,
		TextSize = 11,
		Size = UDim2.fromOffset(options.SearchWidth or 240, 32),
		Position = UDim2.new(0.5, -(options.SearchWidth or 240) / 2, 0, 13),
		ZIndex = 9,
		Parent = header,
	})
	setFont(search, Enum.FontWeight.Regular)
	addCorner(search, 10)
	addPadding(search, 34, 42, 0, 0)
	window.Search = search
	local searchIcon = createIcon(search, "search", 15, Palette.Muted)
	searchIcon.Position = UDim2.fromOffset(11, 8)
	local searchShortcut = textLabel(search, "Ctrl K", 9, Palette.Muted, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	searchShortcut.Position = UDim2.new(1, -40, 0, 0)
	searchShortcut.Size = UDim2.fromOffset(34, 32)
	local headerMenu = create("TextButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = Palette.Muted,
		TextSize = 16,
		Size = UDim2.fromOffset(34, 32),
		Position = UDim2.new(1, -75, 0, 13),
		Parent = header,
	})
	setFont(headerMenu, Enum.FontWeight.Bold)
	local headerMenuIcon = createIcon(headerMenu, "menu", 16, Palette.Muted)
	headerMenuIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	headerMenuIcon.Position = UDim2.fromScale(0.5, 0.5)
	local closeButton = create("TextButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = Palette.Muted,
		TextSize = 16,
		Size = UDim2.fromOffset(30, 32),
		Position = UDim2.new(1, -40, 0, 13),
		Parent = header,
	})
	setFont(closeButton, Enum.FontWeight.Regular)
	local closeIcon = createIcon(closeButton, "x", 16, Palette.Muted)
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	closeButton.MouseEnter:Connect(function()
		tween(closeButton, Easing.Fast, { TextColor3 = Palette.Text })
		tween(closeIcon, Easing.Fast, { ImageColor3 = Palette.Text })
	end)
	closeButton.MouseLeave:Connect(function()
		tween(closeButton, Easing.Fast, { TextColor3 = Palette.Muted })
		tween(closeIcon, Easing.Fast, { ImageColor3 = Palette.Muted })
	end)
	closeButton.MouseButton1Click:Connect(function()
		window:SetVisible(false)
	end)
	local handle = create("Frame", {
		BackgroundColor3 = Palette.Divider,
		BackgroundTransparency = 0.7,
		Size = UDim2.new(1, -32, 0, 1),
		Position = UDim2.fromOffset(16, 68),
		Parent = header,
	})
	window.HeaderRule = handle
	local searchPanel = create("CanvasGroup", {
		BackgroundColor3 = Palette.SurfaceRaised,
		GroupTransparency = 1,
		Position = UDim2.new(0.5, -170, 0, 52),
		Size = UDim2.fromOffset(340, 0),
		Visible = false,
		ZIndex = 100,
		Parent = popupLayer,
	})
	addCorner(searchPanel, 12)
	addPadding(searchPanel, 6, 6, 6, 6)
	window.SearchPanel = searchPanel
	window.SearchResults = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = searchPanel,
	})
	addList(window.SearchResults, Enum.FillDirection.Vertical, 2)
	searchPanel.Size = UDim2.fromOffset(340, 0)
	search.Focused:Connect(function()
		window:OpenSearch()
	end)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		window:ApplySearch(search.Text)
	end)
	headerMenu.MouseButton1Click:Connect(function()
		window:OpenMenu({
			{ Name = "Reset layout", Icon = "rotate-ccw", Callback = function() window:SetScale(1) end },
			{ Name = "Reduce motion", Icon = "sparkles", Callback = function() window.MotionEnabled = not window.MotionEnabled end },
			{ Name = "Close menu", Icon = "eye-off", Callback = function() window:SetVisible(false) end },
		})
	end)
	local dragStart, shellStart
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if pointInside(search, input.Position) or pointInside(headerMenu, input.Position) or pointInside(closeButton, input.Position) then
				return
			end
			dragStart = input.Position
			shellStart = shell.Position
		end
	end)
	window:_track(UserInputService.InputChanged:Connect(function(input)
		if dragStart and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
			local x = clamp(shellStart.X.Offset + delta.X, -viewport.X * 0.2, viewport.X * 0.2)
			local y = clamp(shellStart.Y.Offset + delta.Y, -viewport.Y * 0.25, viewport.Y * 0.25)
			shell.Position = UDim2.new(shellStart.X.Scale, x, shellStart.Y.Scale, y)
		end
	end))
	window:_track(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragStart = nil
		end
	end))
	window:_track(UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == window.ToggleKey then
			window:Toggle()
		elseif input.KeyCode == Enum.KeyCode.K and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			window:FocusSearch()
		end
	end))
	window:_track(UserInputService.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			window:_closePopupIfOutside(input.Position)
		end
	end))
	window:_track(UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			window:SetScale(window.UserScale + input.Position.Z * 0.03)
		end
	end))
	window._searchOpen = false
	window._searchToken = 0
	window._onPageChanged = options.OnPageChanged
	window._onVisibleChanged = options.OnVisibleChanged
	window.MotionEnabled = options.Animations ~= false
	window._connections[#window._connections + 1] = gui.AncestryChanged:Connect(function(_, parent)
		if not parent and not window._destroyed then
			window:Destroy()
		end
	end)
	self.Windows[#self.Windows + 1] = window
	self.ActiveWindow = window
	if not window.Visible then
		window:SetVisible(false, true)
	end
	return window
end

function Window:OpenSearch()
	if self._searchOpen then
		return
	end
	self._searchOpen = true
	self.SearchPanel.Visible = true
	self.SearchPanel.Size = UDim2.fromOffset(340, 0)
	self.SearchPanel.Position = UDim2.new(0.5, -170, 0, 52)
	tween(self.SearchPanel, chooseMotion(self, false, Easing.Smooth), {
		GroupTransparency = 0,
		Size = UDim2.fromOffset(340, 296),
		Position = UDim2.new(0.5, -170, 0, 59),
	})
	end

function Window:CloseSearch()
	if not self._searchOpen then
		return
	end
	self._searchOpen = false
	tween(self.SearchPanel, chooseMotion(self, false, Easing.Fast), { GroupTransparency = 1, Size = UDim2.fromOffset(340, 0) })
	task.delay(0.16, function()
		if not self._searchOpen and self.SearchPanel then
			self.SearchPanel.Visible = false
		end
	end)
	end

function Window:FocusSearch()
	self:SetVisible(true)
	self:OpenSearch()
	task.defer(function()
		if self.Search then
			self.Search:CaptureFocus()
		end
	end)
	end

function Window:_collectSearchResults(query)
	query = string.lower(tostring(query or "")):gsub("^%s+", ""):gsub("%s+$", "")
	local results = {}
	if query == "" then
		for _, tab in ipairs(self.Tabs) do
			results[#results + 1] = { Kind = "Tab", Title = tab.Name, Subtitle = "Open page", Tab = tab, Icon = tab.IconName }
		end
		return results
	end
	local function score(text)
		text = string.lower(text)
		if text == query then
			return 100
		end
		if text:sub(1, #query) == query then
			return 75
		end
		if text:find(query, 1, true) then
			return 50
		end
		return 0
	end
	for _, tab in ipairs(self.Tabs) do
		local tabScore = score(tab.Name)
		if tabScore > 0 then
			results[#results + 1] = { Kind = "Tab", Title = tab.Name, Subtitle = "Open page", Tab = tab, Score = tabScore, Icon = tab.IconName }
		end
		for _, section in ipairs(tab.Sections) do
			local sectionScore = score(section.Name)
			if sectionScore > 0 then
				results[#results + 1] = { Kind = "Section", Title = section.Name, Subtitle = tab.Name, Tab = tab, Section = section, Score = sectionScore, Icon = "layers-2" }
			end
			for _, element in ipairs(section.Elements) do
				local elementScore = score(element.SearchText or element.Name or "")
				if elementScore > 0 then
					results[#results + 1] = { Kind = element.Type, Title = element.Name, Subtitle = section.Name, Tab = tab, Section = section, Element = element, Score = elementScore, Icon = "sliders-horizontal" }
				end
			end
		end
	end
	table.sort(results, function(a, b)
		return (a.Score or 0) > (b.Score or 0)
	end)
	return results
	end

function Window:ApplySearch(query)
	self:OpenSearch()
	for _, child in ipairs(self.SearchResults:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local results = self:_collectSearchResults(query)
	for index, result in ipairs(results) do
		local row = create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Palette.SurfaceRaised,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Text = "",
			Size = UDim2.new(1, 0, 0, 42),
			Parent = self.SearchResults,
		})
		addCorner(row, 9)
		local icon = createIcon(row, result.Icon or "search", 15, Palette.Muted)
		icon.Position = UDim2.fromOffset(10, 13)
		local title = textLabel(row, result.Title, 11, Palette.Text, Enum.FontWeight.Medium)
		title.Position = UDim2.fromOffset(34, 6)
		title.Size = UDim2.new(1, -44, 0, 18)
		local subtitle = textLabel(row, result.Subtitle or result.Kind or "", 10, Palette.Muted, Enum.FontWeight.Regular)
		subtitle.Position = UDim2.fromOffset(34, 23)
		subtitle.Size = UDim2.new(1, -44, 0, 15)
		row.MouseEnter:Connect(function()
			tween(row, Easing.Fast, { BackgroundTransparency = 0 })
		end)
		row.MouseLeave:Connect(function()
			tween(row, Easing.Fast, { BackgroundTransparency = 1 })
		end)
		row.MouseButton1Click:Connect(function()
			self:SelectTab(result.Tab)
			self:CloseSearch()
			self.Search.Text = ""
			if result.Section then
				result.Section:SetCollapsed(false)
			end
			if result.Element and result.Element.Root then
				tween(result.Element.Root, Easing.Spring, { BackgroundTransparency = 0 })
				task.delay(0.7, function()
					if result.Element.Root then
						tween(result.Element.Root, Easing.Smooth, { BackgroundTransparency = 1 })
					end
				end)
			end
		end)
	end
	end

local ToastKinds = {
	Default = { Color = Palette.White, Icon = "info" },
	Success = { Color = Palette.White, Icon = "check" },
	Warning = { Color = Palette.Subtext, Icon = "triangle-alert" },
	Danger = { Color = Palette.Subtext, Icon = "x" },
}

function Window:Notify(options)
	if type(options) == "string" then
		options = { Title = options }
	end
	options = options or {}
	local kind = ToastKinds[options.Type or "Default"] or ToastKinds.Default
	local toast = create("CanvasGroup", {
		BackgroundColor3 = Palette.SurfaceRaised,
		GroupTransparency = 1,
		Position = UDim2.new(1, 24, 1, -24),
		Size = UDim2.fromOffset(options.Width or 286, options.Height or 64),
		ZIndex = 151,
		Parent = self.ToastLayer,
	})
	addCorner(toast, 13)
	addShadow(toast, 20, 0.48, 150)
	local accent = create("Frame", {
		BackgroundColor3 = kind.Color,
		BackgroundTransparency = 0.12,
		Size = UDim2.fromOffset(3, 32),
		Position = UDim2.fromOffset(12, 16),
		Parent = toast,
	})
	addCorner(accent, 2)
	local icon = createIcon(toast, options.Icon or kind.Icon, 16, kind.Color)
	icon.Position = UDim2.fromOffset(26, 13)
	local title = textLabel(toast, options.Title or "Affection", 12, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(50, 9)
	title.Size = UDim2.new(1, -62, 0, 20)
	local content = textLabel(toast, options.Content or options.Description or "", 10, Palette.Subtext, Enum.FontWeight.Regular)
	content.Position = UDim2.fromOffset(50, 30)
	content.Size = UDim2.new(1, -62, 0, 20)
	content.TextTruncate = Enum.TextTruncate.AtEnd
	local current = 0
	for _, child in ipairs(self.ToastLayer:GetChildren()) do
		if child:IsA("GuiObject") and child ~= toast then
			current = current + 1
		end
	end
	local target = UDim2.new(1, -20, 1, -24 - current * 72)
	toast.Position = UDim2.new(1, 24, 1, -24 - current * 72)
	tween(toast, chooseMotion(self, false, Easing.Spring), { GroupTransparency = 0, Position = target })
	local duration = options.Duration or 3.2
	task.delay(duration, function()
		if toast and toast.Parent then
			tween(toast, chooseMotion(self, false, Easing.Smooth), { GroupTransparency = 1, Position = target + UDim2.fromOffset(16, 0) })
			task.delay(0.35, function()
				if toast and toast.Parent then
					toast:Destroy()
				end
			end)
		end
	end)
	return toast
end

function Window:OpenMenu(items)
	self:CloseMenu()
	if type(items) ~= "table" or #items == 0 then
		return nil
	end
	local origin = self.PopupLayer.AbsolutePosition
	local anchor = self.Header
	local width = 186
	local height = math.min(250, #items * 38 + 12)
	local menu = create("CanvasGroup", {
		BackgroundColor3 = Palette.SurfaceRaised,
		GroupTransparency = 1,
		Position = UDim2.fromOffset(anchor.AbsolutePosition.X - origin.X + anchor.AbsoluteSize.X - width - 18, anchor.AbsolutePosition.Y - origin.Y + anchor.AbsoluteSize.Y - 4),
		Size = UDim2.fromOffset(width, height),
		ZIndex = 100,
		Parent = self.PopupLayer,
	})
	addCorner(menu, 12)
	addPadding(menu, 6, 6, 6, 6)
	addList(menu, Enum.FillDirection.Vertical, 2)
	self._popup = menu
	for index, item in ipairs(items) do
		local button = create("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Palette.SurfaceRaised,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Text = "",
			Size = UDim2.new(1, 0, 0, 34),
			Parent = menu,
		})
		addCorner(button, 8)
		if item.Icon then
			local itemIcon = createIcon(button, item.Icon, 14, Palette.Muted)
			itemIcon.Position = UDim2.fromOffset(10, 10)
		end
		local label = textLabel(button, item.Name or item.Label or "Action", 11, Palette.Subtext, Enum.FontWeight.Medium)
		label.Position = UDim2.fromOffset(item.Icon and 34 or 11, 0)
		label.Size = UDim2.new(1, -(item.Icon and 44 or 22), 1, 0)
		button.MouseEnter:Connect(function()
			tween(button, Easing.Fast, { BackgroundTransparency = 0, BackgroundColor3 = Palette.FieldHover })
			tween(label, Easing.Fast, { TextColor3 = Palette.Text })
		end)
		button.MouseLeave:Connect(function()
			tween(button, Easing.Fast, { BackgroundTransparency = 1 })
			tween(label, Easing.Fast, { TextColor3 = Palette.Subtext })
		end)
		button.MouseButton1Click:Connect(function()
			closePopup(self, menu)
			safe(item.Callback, self, item)
		end)
	end
	menu.Position = menu.Position + UDim2.fromOffset(0, -6)
	tween(menu, chooseMotion(self, false, Easing.Smooth), { GroupTransparency = 0, Position = menu.Position + UDim2.fromOffset(0, 6) })
	return menu
end

local function modalShell(window, options, height)
	if window._modal then
		window._modal:Destroy()
	end
	local veil = create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.28,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 121,
		Parent = window.ModalLayer,
	})
	local sheet = create("CanvasGroup", {
		BackgroundColor3 = Palette.SurfaceRaised,
		GroupTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(options.Width or 360, height or 250),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 122,
		Parent = window.ModalLayer,
	})
	addCorner(sheet, 16)
	addShadow(sheet, 42, 0.5, 121)
	window._modal = sheet
	local title = textLabel(sheet, options.Title or "", 16, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(22, 18)
	title.Size = UDim2.new(1, -44, 0, 24)
	local body = textLabel(sheet, options.Content or options.Description or "", 11, Palette.Subtext, Enum.FontWeight.Regular)
	body.Position = UDim2.fromOffset(22, 48)
	body.Size = UDim2.new(1, -44, 0, 42)
	body.TextWrapped = true
	body.TextYAlignment = Enum.TextYAlignment.Top
	task.defer(function()
		tween(sheet, chooseMotion(window, false, Easing.Spring), { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) })
	end)
	return sheet, veil, title, body
end

function Window:Confirm(options)
	options = options or {}
	local sheet, veil, _, _ = modalShell(self, options, options.Height or 194)
	local cancel = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.Field,
		Text = options.CancelText or "Cancel",
		TextColor3 = Palette.Subtext,
		TextSize = 11,
		Size = UDim2.fromOffset(108, 34),
		Position = UDim2.new(1, -232, 1, -52),
		Parent = sheet,
	})
	setFont(cancel, Enum.FontWeight.Medium)
	addCorner(cancel, 9)
	local confirm = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.White,
		Text = options.ConfirmText or "Continue",
		TextColor3 = Palette.Black,
		TextSize = 11,
		Size = UDim2.fromOffset(108, 34),
		Position = UDim2.new(1, -116, 1, -52),
		Parent = sheet,
	})
	setFont(confirm, Enum.FontWeight.Medium)
	addCorner(confirm, 9)
	local function finish(result)
		if sheet.Parent then
			tween(sheet, chooseMotion(self, false, Easing.Fast), { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.54) })
			tween(veil, chooseMotion(self, false, Easing.Fast), { BackgroundTransparency = 1 })
			task.delay(0.18, function()
				if sheet.Parent then
					sheet:Destroy()
				end
				if veil.Parent then
					veil:Destroy()
				end
				if self._modal == sheet then
					self._modal = nil
				end
			end)
		end
		safe(options.Callback, result)
		return result
	end
	cancel.MouseButton1Click:Connect(function()
		finish(false)
	end)
	confirm.MouseButton1Click:Connect(function()
		finish(true)
	end)
	return { Close = function() finish(false) end, Confirm = function() finish(true) end }
end

function Window:Prompt(options)
	options = options or {}
	local sheet, veil = modalShell(self, options, options.Height or 244)
	local input = create("TextBox", {
		BackgroundColor3 = Palette.Field,
		ClearTextOnFocus = false,
		PlaceholderColor3 = Palette.Muted,
		PlaceholderText = options.Placeholder or "Type here",
		Text = options.Default or "",
		TextColor3 = Palette.Text,
		TextSize = 11,
		Size = UDim2.new(1, -44, 0, 34),
		Position = UDim2.fromOffset(22, 102),
		Parent = sheet,
	})
	setFont(input, Enum.FontWeight.Regular)
	addCorner(input, 9)
	addPadding(input, 10, 10, 0, 0)
	local cancel = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.Field,
		Text = options.CancelText or "Cancel",
		TextColor3 = Palette.Subtext,
		TextSize = 11,
		Size = UDim2.fromOffset(108, 34),
		Position = UDim2.new(1, -232, 1, -52),
		Parent = sheet,
	})
	setFont(cancel, Enum.FontWeight.Medium)
	addCorner(cancel, 9)
	local confirm = create("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = Palette.White,
		Text = options.ConfirmText or "Save",
		TextColor3 = Palette.Black,
		TextSize = 11,
		Size = UDim2.fromOffset(108, 34),
		Position = UDim2.new(1, -116, 1, -52),
		Parent = sheet,
	})
	setFont(confirm, Enum.FontWeight.Medium)
	addCorner(confirm, 9)
	local function finish(value, accepted)
		if sheet.Parent then
			tween(sheet, chooseMotion(self, false, Easing.Fast), { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.54) })
			task.delay(0.18, function()
				if sheet.Parent then sheet:Destroy() end
				if veil.Parent then veil:Destroy() end
				if self._modal == sheet then self._modal = nil end
			end)
		end
		safe(options.Callback, accepted and value or nil, accepted)
		return accepted and value or nil
	end
	cancel.MouseButton1Click:Connect(function() finish(nil, false) end)
	confirm.MouseButton1Click:Connect(function() finish(input.Text, true) end)
	return { Input = input, Close = function() finish(nil, false) end, Submit = function() finish(input.Text, true) end }
end

function Window:OpenOnboarding(options)
	options = options or {}
	if self._onboarding then
		return self._onboarding
	end
	local veil = create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.18,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 180,
		Parent = self.Gui,
	})
	local panel = create("CanvasGroup", {
		BackgroundColor3 = Palette.Shell,
		GroupTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.fromOffset(options.Width or 820, options.Height or 520),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 181,
		Parent = self.Gui,
	})
	addCorner(panel, 19)
	addShadow(panel, 52, 0.5, 180)
	self._onboarding = panel
	local left = create("Frame", {
		BackgroundColor3 = Palette.Surface,
		Size = UDim2.new(0.45, 0, 1, 0),
		Parent = panel,
	})
	addCorner(left, 19)
	local leftOverlay = create("Frame", {
		BackgroundColor3 = Palette.Canvas,
		BackgroundTransparency = 0.42,
		Size = UDim2.fromScale(1, 1),
		Parent = left,
	})
	addCorner(leftOverlay, 19)
	local glow = create("Frame", {
		BackgroundColor3 = Palette.White,
		BackgroundTransparency = 0.96,
		Size = UDim2.fromOffset(330, 330),
		Position = UDim2.new(0.5, -165, 0.5, -190),
		Parent = left,
	})
	addCorner(glow, 165)
	local mark = textLabel(left, options.Brand or self.TitleLabel.Text or "Affection", 28, Palette.White, Enum.FontWeight.SemiBold, Enum.TextXAlignment.Center)
	mark.Position = UDim2.new(0, 24, 0.5, -87)
	mark.Size = UDim2.new(1, -48, 0, 38)
	local welcome = textLabel(left, options.Welcome or "A quieter way to work.", 13, Palette.Subtext, Enum.FontWeight.Regular, Enum.TextXAlignment.Center)
	welcome.Position = UDim2.new(0, 30, 0.5, -45)
	welcome.Size = UDim2.new(1, -60, 0, 22)
	local progress = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -72, 0, 34),
		Position = UDim2.new(0, 36, 1, -74),
		Parent = left,
	})
	addList(progress, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	local dots = {}
	for index = 1, 3 do
		local dot = create("Frame", {
			BackgroundColor3 = index == 1 and Palette.White or Palette.Faint,
			Size = UDim2.fromOffset(index == 1 and 28 or 8, 8),
			Parent = progress,
		})
		addCorner(dot, 4)
		dots[index] = dot
	end
	local right = create("Frame", {
		BackgroundColor3 = Palette.Canvas,
		Position = UDim2.new(0.45, 0, 0, 0),
		Size = UDim2.new(0.55, 0, 1, 0),
		Parent = panel,
	})
	addCorner(right, 19)
	local content = create("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = 0,
		Size = UDim2.new(1, -80, 1, -82),
		Position = UDim2.fromOffset(40, 35),
		Parent = right,
	})
	local pages = {}
	local function page(index)
		local root = create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = index == 1,
			Parent = content,
		})
		pages[index] = root
		return root
	end
	local page1 = page(1)
	local icon = createIcon(page1, "key-round", 28, Palette.White)
	icon.Position = UDim2.fromOffset(0, 5)
	local title1 = textLabel(page1, "Connect your key", 24, Palette.Text, Enum.FontWeight.Medium)
	title1.Position = UDim2.fromOffset(0, 43)
	title1.Size = UDim2.new(1, 0, 0, 32)
	local body1 = textLabel(page1, "Paste the key you want to use for this session.", 11, Palette.Muted, Enum.FontWeight.Regular)
	body1.Position = UDim2.fromOffset(0, 82)
	body1.Size = UDim2.new(1, -20, 0, 36)
	body1.TextWrapped = true
	local keyInput = create("TextBox", {
		BackgroundColor3 = Palette.Field,
		ClearTextOnFocus = false,
		PlaceholderColor3 = Palette.Muted,
		PlaceholderText = "Access key",
		Text = "",
		TextColor3 = Palette.Text,
		TextSize = 11,
		Size = UDim2.new(1, 0, 0, 38),
		Position = UDim2.fromOffset(0, 135),
		Parent = page1,
	})
	setFont(keyInput, Enum.FontWeight.Regular)
	addCorner(keyInput, 10)
	addPadding(keyInput, 12, 12, 0, 0)
	local page2 = page(2)
	local icon2 = createIcon(page2, "sliders-horizontal", 28, Palette.White)
	icon2.Position = UDim2.fromOffset(0, 5)
	local title2 = textLabel(page2, "Set the feel", 24, Palette.Text, Enum.FontWeight.Medium)
	title2.Position = UDim2.fromOffset(0, 43)
	title2.Size = UDim2.new(1, 0, 0, 32)
	local body2 = textLabel(page2, "Choose how much motion and scale you want in the interface.", 11, Palette.Muted, Enum.FontWeight.Regular)
	body2.Position = UDim2.fromOffset(0, 82)
	body2.Size = UDim2.new(1, -20, 0, 36)
	body2.TextWrapped = true
	local motionTrack = create("Frame", { BackgroundColor3 = Palette.White, Size = UDim2.fromOffset(42, 24), Position = UDim2.new(1, -42, 0, 148), Parent = page2 })
	addCorner(motionTrack, 12)
	local motionKnob = create("Frame", { BackgroundColor3 = Palette.Black, Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(21, 3), Parent = motionTrack })
	addCorner(motionKnob, 9)
	local motionLabel = textLabel(page2, "Interface motion", 13, Palette.Text, Enum.FontWeight.Medium)
	motionLabel.Position = UDim2.fromOffset(0, 145)
	motionLabel.Size = UDim2.new(1, -58, 0, 26)
	local scaleLabel = textLabel(page2, "Interface scale", 13, Palette.Text, Enum.FontWeight.Medium)
	scaleLabel.Position = UDim2.fromOffset(0, 196)
	scaleLabel.Size = UDim2.new(1, -58, 0, 26)
	local scaleValue = textLabel(page2, "100%", 11, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	scaleValue.Position = UDim2.new(1, -60, 0, 196)
	scaleValue.Size = UDim2.fromOffset(60, 26)
	local scaleTrack = create("Frame", { BackgroundColor3 = Palette.Field, Size = UDim2.new(1, 0, 0, 5), Position = UDim2.fromOffset(0, 234), Parent = page2 })
	addCorner(scaleTrack, 4)
	local scaleFill = create("Frame", { BackgroundColor3 = Palette.White, Size = UDim2.new(0.5, 0, 1, 0), Parent = scaleTrack })
	addCorner(scaleFill, 4)
	local page3 = page(3)
	local icon3 = createIcon(page3, "check", 28, Palette.White)
	icon3.Position = UDim2.fromOffset(0, 5)
	local title3 = textLabel(page3, "You are ready", 24, Palette.Text, Enum.FontWeight.Medium)
	title3.Position = UDim2.fromOffset(0, 43)
	title3.Size = UDim2.new(1, 0, 0, 32)
	local body3 = textLabel(page3, "Your preferences are saved locally and can be changed later.", 11, Palette.Muted, Enum.FontWeight.Regular)
	body3.Position = UDim2.fromOffset(0, 82)
	body3.Size = UDim2.new(1, -20, 0, 42)
	body3.TextWrapped = true
	local note = create("Frame", { BackgroundColor3 = Palette.Surface, Size = UDim2.new(1, 0, 0, 64), Position = UDim2.fromOffset(0, 142), Parent = page3 })
	addCorner(note, 11)
	local noteText = textLabel(note, "You can reopen this setup from Settings.", 11, Palette.Subtext, Enum.FontWeight.Regular)
	noteText.Position = UDim2.fromOffset(14, 0)
	noteText.Size = UDim2.new(1, -28, 1, 0)
	local footer = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -80, 0, 42), Position = UDim2.new(0, 40, 1, -58), Parent = right })
	local back = create("TextButton", { AutoButtonColor = false, BackgroundTransparency = 1, Text = "Back", TextColor3 = Palette.Muted, TextSize = 11, Size = UDim2.fromOffset(58, 36), Parent = footer })
	setFont(back, Enum.FontWeight.Medium)
	local nextButton = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.White, Text = "Continue", TextColor3 = Palette.Black, TextSize = 11, Size = UDim2.fromOffset(126, 36), Position = UDim2.new(1, -126, 0, 0), Parent = footer })
	setFont(nextButton, Enum.FontWeight.Medium)
	addCorner(nextButton, 10)
	local step = 1
	local motionEnabled = true
	local function showStep(nextStep)
		step = clamp(nextStep, 1, 3)
		for index, root in ipairs(pages) do
			root.Visible = index == step
		end
		for index, dot in ipairs(dots) do
			tween(dot, Easing.Smooth, { BackgroundColor3 = index == step and Palette.White or Palette.Faint, Size = UDim2.fromOffset(index == step and 28 or 8, 8) })
		end
		back.Visible = step > 1
		nextButton.Text = step == 3 and "Open interface" or "Continue"
	end
	motionTrack.InputBegan:Connect(function(input)
		if inputIsPointer(input) then
			motionEnabled = not motionEnabled
			tween(motionTrack, Easing.Smooth, { BackgroundColor3 = motionEnabled and Palette.White or Palette.Field })
			tween(motionKnob, Easing.Spring, { BackgroundColor3 = motionEnabled and Palette.Black or Palette.Muted, Position = motionEnabled and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3) })
		end
	end)
	local scaleDrag = false
	local onboardingConnections = {}
	scaleTrack.InputBegan:Connect(function(input)
		if inputIsPointer(input) then scaleDrag = true end
	end)
	onboardingConnections[#onboardingConnections + 1] = UserInputService.InputChanged:Connect(function(input)
		if not scaleDrag then return end
		local width = scaleTrack.AbsoluteSize.X
		local progressValue = width <= 0 and 0.5 or clamp((input.Position.X - scaleTrack.AbsolutePosition.X) / width, 0, 1)
		scaleFill.Size = UDim2.new(progressValue, 0, 1, 0)
		scaleValue.Text = tostring(math.floor((0.82 + progressValue * 0.32) * 100 + 0.5)) .. "%"
	end)
	onboardingConnections[#onboardingConnections + 1] = UserInputService.InputEnded:Connect(function(input)
		if inputIsPointer(input) then scaleDrag = false end
	end)
	back.MouseButton1Click:Connect(function() showStep(step - 1) end)
	nextButton.MouseButton1Click:Connect(function()
		if step < 3 then
			showStep(step + 1)
			return
		end
		self.MotionEnabled = motionEnabled
		local scale = tonumber(scaleValue.Text:match("%d+")) or 100
		self:SetScale(scale / 100)
		if options.Callback then safe(options.Callback, keyInput.Text, motionEnabled, self.UserScale) end
		for _, connection in ipairs(onboardingConnections) do
			pcall(function() connection:Disconnect() end)
		end
		self._onboarding = nil
		tween(panel, chooseMotion(self, false, Easing.Smooth), { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.54) })
		tween(veil, chooseMotion(self, false, Easing.Smooth), { BackgroundTransparency = 1 })
		task.delay(0.36, function()
			if panel.Parent then panel:Destroy() end
			if veil.Parent then veil:Destroy() end
		end)
	end)
	panel.Position = UDim2.fromScale(0.5, 0.54)
	tween(panel, chooseMotion(self, false, Easing.Spring), { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) })
	return panel
end

Window.Onboarding = Window.OpenOnboarding

function Window:SaveConfig(name)
	name = tostring(name or "Default"):gsub("[^%w_%-]", "_")
	if name == "" then name = "Default" end
	local path = (self.ConfigFolder or "Affection/configs") .. "/" .. name .. ".json"
	local values = {}
	for _, element in ipairs(self.Elements) do
		if element.Flag then
			values[element.Flag] = saveableValue(element)
		end
	end
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(values)
	end)
	if not ok then
		return false, encoded
	end
	return self.Library.Capabilities:Write(path, encoded)
end

function Window:LoadConfig(name)
	name = tostring(name or "Default"):gsub("[^%w_%-]", "_")
	if name == "" then name = "Default" end
	local path = (self.ConfigFolder or "Affection/configs") .. "/" .. name .. ".json"
	local raw, err = self.Library.Capabilities:Read(path)
	if not raw then
		return false, err or "configuration not found"
	end
	local ok, values = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(values) ~= "table" then
		return false, "invalid configuration"
	end
	for flag, value in pairs(values) do
		local element = self.Flags[flag]
		if element then
			setElementValue(element, value, true)
			safe(element.Options and element.Options.Callback, value, element)
		end
	end
	return true
end

function Window:ResetConfig()
	for _, element in ipairs(self.Elements) do
		if element.Flag and element.DefaultValue ~= nil then
			setElementValue(element, clone(element.DefaultValue), true)
		end
	end
	end

function Window:ExportConfig()
	local values = {}
	for _, element in ipairs(self.Elements) do
		if element.Flag then
			values[element.Flag] = saveableValue(element)
		end
	end
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(values)
	end)
	if ok then
		self.Library.Capabilities:Copy(encoded)
	end
	return ok and encoded or nil
	end

function Window:ImportConfig(raw)
	local ok, values = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(values) ~= "table" then
		return false
	end
	for flag, value in pairs(values) do
		if self.Flags[flag] then
			setElementValue(self.Flags[flag], value, true)
			safe(self.Flags[flag].Options and self.Flags[flag].Options.Callback, value, self.Flags[flag])
		end
	end
	return true
	end

function Window:CreateConfigTab(options)
	options = options or {}
	local tab = self:CreateTab({ Name = options.Name or "Settings", Icon = options.Icon or "settings", Label = true, Width = 96 })
	local section = tab:CreateSection({ Name = "Configuration", Description = "Keep preferences close and easy to change.", Side = "Left" })
	local name = options.FileName or "Default"
	section:CreateInput({ Name = "File name", CurrentValue = name, Placeholder = "Default", Flag = "__config_name", Callback = function(value) name = value end })
	section:CreateButton({ Name = "Save configuration", Description = "Write the current values to the executor folder.", ButtonText = "Save", Icon = "save", Callback = function() local ok, err = self:SaveConfig(name); self:Notify({ Title = ok and "Configuration saved" or "Save failed", Content = ok and name or tostring(err), Type = ok and "Success" or "Danger" }) end })
	section:CreateButton({ Name = "Load configuration", Description = "Restore values from a saved file.", ButtonText = "Load", Icon = "folder-open", Callback = function() local ok, err = self:LoadConfig(name); self:Notify({ Title = ok and "Configuration loaded" or "Load failed", Content = ok and name or tostring(err), Type = ok and "Success" or "Danger" }) end })
	section:CreateButton({ Name = "Reset values", Description = "Return controls to their initial state.", ButtonText = "Reset", Icon = "rotate-ccw", Callback = function() self:ResetConfig(); self:Notify({ Title = "Values reset", Content = "Defaults restored", Type = "Success" }) end })
	local appearance = tab:CreateSection({ Name = "Appearance", Description = "Tune the interface without leaving the page.", Side = "Right" })
	appearance:CreateSlider({ Name = "Interface scale", Range = { 0.82, 1.18 }, Increment = 0.01, CurrentValue = self.UserScale, Flag = "__scale", Callback = function(value) self:SetScale(value) end, Decimals = 2 })
	appearance:CreateToggle({ Name = "Interface motion", CurrentValue = self.MotionEnabled, Flag = "__motion", Callback = function(value) self.MotionEnabled = value end })
	appearance:CreateButton({ Name = "Run setup again", ButtonText = "Open", Icon = "sparkles", Callback = function() self:OpenOnboarding() end })
	return tab
end

function Window:SetTheme(name)
	local previous = clone(Palette)
	if name == "Light" then
		Palette.Canvas = Color3.fromRGB(238, 238, 238)
		Palette.Shell = Color3.fromRGB(248, 248, 248)
		Palette.ShellRaised = Color3.fromRGB(255, 255, 255)
		Palette.Surface = Color3.fromRGB(242, 242, 242)
		Palette.SurfaceRaised = Color3.fromRGB(255, 255, 255)
		Palette.Field = Color3.fromRGB(229, 229, 229)
		Palette.FieldHover = Color3.fromRGB(216, 216, 216)
		Palette.Text = Color3.fromRGB(22, 22, 22)
		Palette.Subtext = Color3.fromRGB(88, 88, 88)
		Palette.Muted = Color3.fromRGB(128, 128, 128)
		Palette.Black = Color3.fromRGB(0, 0, 0)
		Palette.White = Color3.fromRGB(20, 20, 20)
	else
		Palette = clone(DarkPalette)
	end
	self.Theme = name or "Dark"
	self:RefreshTheme(previous)
	end

function Window:RefreshTheme(previous)
	if not self or not self.Gui then
		return
	end
	previous = previous or {}
	local function mapColor(value)
		for key, oldColor in pairs(previous) do
			if typeof(oldColor) == "Color3" and value == oldColor and Palette[key] then
				return Palette[key]
			end
		end
		return value
	end
	local function walk(instance)
		pcall(function() instance.BackgroundColor3 = mapColor(instance.BackgroundColor3) end)
		pcall(function() instance.TextColor3 = mapColor(instance.TextColor3) end)
		pcall(function() instance.ImageColor3 = mapColor(instance.ImageColor3) end)
		if instance:GetAttribute("AffectionSurface") then
			instance.BackgroundColor3 = Palette[instance:GetAttribute("AffectionSurface")] or instance.BackgroundColor3
		end
		for _, child in ipairs(instance:GetChildren()) do
			if child:IsA("GuiObject") then
				walk(child)
			end
		end
	end
	walk(self.Gui)
	end

function Section:CreateNotice(options)
	options = options or {}
	local height = options.Height or 64
	self._order = self._order + 1
	local card = create("Frame", {
		BackgroundColor3 = options.BackgroundColor or Palette.SurfaceRaised,
		LayoutOrder = self._order,
		Size = UDim2.new(1, 0, 0, height),
		Parent = self.Body,
	})
	addCorner(card, 11)
	local icon = createIcon(card, options.Icon or "info", 17, options.IconColor or Palette.White)
	icon.Position = UDim2.fromOffset(15, 15)
	local title = textLabel(card, options.Title or options.Name or "Note", 12, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(42, 10)
	title.Size = UDim2.new(1, -56, 0, 19)
	local body = textLabel(card, options.Content or options.Description or "", 10, Palette.Subtext, Enum.FontWeight.Regular)
	body.Position = UDim2.fromOffset(42, 31)
	body.Size = UDim2.new(1, -56, 0, height - 34)
	body.TextWrapped = true
	local element = self:_mount({
		Type = "Notice",
		Root = card,
		Title = title,
		Content = body,
		Icon = icon,
		Options = options,
		Set = function(target, value)
			setTextAnimated(target.Content, value)
		end,
		GetSaveValue = function() return nil end,
	})
	return element
end

function Section:CreateReadout(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local valueLabel = textLabel(row, tostring(options.CurrentValue or options.Default or "—"), 11, Palette.Text, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	valueLabel.Position = UDim2.new(1, -13, 0, 0)
	valueLabel.Size = UDim2.fromOffset(options.Width or 150, options.Height or 46)
	valueLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local element = self:_mount({
		Type = "Readout",
		Root = row,
		ValueLabel = valueLabel,
		Options = options,
		Value = options.CurrentValue or options.Default,
		Set = function(target, value, silent)
			target.Value = value
			setTextAnimated(valueLabel, formattedValue(options.Format, value, tostring(value or "-")))
			if not silent then
				safe(options.Callback, value, target)
			end
		end,
		Get = function(target) return target.Value end,
		GetSaveValue = function(target) return target.Value end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	return element
end

function Section:CreateTable(options)
	options = options or {}
	local columns = options.Columns or {}
	local rows = options.Rows or {}
	local height = options.Height or math.min(280, 46 + #rows * 33)
	self._order = self._order + 1
	local frame = create("Frame", {
		BackgroundColor3 = options.BackgroundColor or Palette.SurfaceRaised,
		LayoutOrder = self._order,
		Size = UDim2.new(1, 0, 0, height),
		Parent = self.Body,
	})
	addCorner(frame, 12)
	local header = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -26, 0, 34), Position = UDim2.fromOffset(13, 9), Parent = frame })
	local totalWeight = 0
	for _, column in ipairs(columns) do totalWeight = totalWeight + (column.Weight or 1) end
	local function makeCell(parent, text, column, order, color)
		local weight = column.Weight or 1
		local x = 0
		for i = 1, order - 1 do
			x = x + ((columns[i].Weight or 1) / totalWeight)
		end
		local cell = textLabel(parent, text, column.Size or 10, color or Palette.Subtext, Enum.FontWeight.Medium, column.Align or Enum.TextXAlignment.Left)
		cell.Position = UDim2.new(x, 0, 0, 0)
		cell.Size = UDim2.new(weight / totalWeight, -8, 1, 0)
		cell.TextTruncate = Enum.TextTruncate.AtEnd
		return cell
	end
	for index, column in ipairs(columns) do
		makeCell(header, column.Name or column.Title or "", column, index, Palette.Muted)
	end
	local body = create("ScrollingFrame", {
		Active = true,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarImageColor3 = Palette.Muted,
		ScrollBarImageTransparency = 0.7,
		ScrollBarThickness = 2,
		Size = UDim2.new(1, -26, 1, -54),
		Position = UDim2.fromOffset(13, 49),
		Parent = frame,
	})
	addList(body, Enum.FillDirection.Vertical, 1)
	local element
	local function render()
		for _, child in ipairs(body:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
		for index, values in ipairs(rows) do
			local line = create("Frame", { BackgroundColor3 = Palette.Field, BackgroundTransparency = 1, LayoutOrder = index, Size = UDim2.new(1, -2, 0, 31), Parent = body })
			addCorner(line, 8)
			for columnIndex, column in ipairs(columns) do
				local key = column.Key or columnIndex
				makeCell(line, tostring(type(values) == "table" and values[key] or values), column, columnIndex, Palette.Subtext)
			end
			line.MouseEnter:Connect(function() tween(line, Easing.Fast, { BackgroundTransparency = 0 }) end)
			line.MouseLeave:Connect(function() tween(line, Easing.Fast, { BackgroundTransparency = 1 }) end)
			line.InputBegan:Connect(function(input) if inputIsPointer(input) then safe(options.OnRow, values, index, element) end end)
		end
	end
	element = self:_mount({
		Type = "Table",
		Root = frame,
		Body = body,
		Options = options,
		Rows = rows,
		Set = function(target, nextRows)
			rows = nextRows or {}
			target.Rows = rows
			render()
			safe(options.Callback, clone(rows), target)
		end,
		Add = function(target, value)
			rows[#rows + 1] = value
			target.Rows = rows
			render()
		end,
		Get = function(target) return clone(target.Rows) end,
		GetSaveValue = function(target) return clone(target.Rows) end,
		LoadSaveValue = function(target, value) return target:Set(value) end,
	})
	render()
	return element
end

function Section:CreateAccordion(options)
	options = options or {}
	local row = self:_row({ Name = options.Name or "Details", Description = options.Description }, options.Height or 46)
	local arrow = createIcon(row, "chevron-down", 14, Palette.Muted)
	arrow.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Position = UDim2.new(1, -14, 0.5, 0)
	local body = create("Frame", {
		BackgroundColor3 = Palette.Field,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, -26, 0, 0),
		Position = UDim2.fromOffset(13, 0),
		Parent = row,
	})
	addCorner(body, 9)
	local content = textLabel(body, options.Content or "", 11, Palette.Subtext, Enum.FontWeight.Regular)
	content.Position = UDim2.fromOffset(10, 8)
	content.Size = UDim2.new(1, -20, 0, options.ContentHeight or 54)
	content.TextWrapped = true
	local open = options.Open == true
	local element = self:_mount({
		Type = "Accordion",
		Root = row,
		Body = body,
		Content = content,
		Arrow = arrow,
		Options = options,
		Open = open,
		Set = function(target, state, silent)
			open = state == true
			target.Open = open
			body.Visible = true
			tween(body, Easing.Smooth, { Size = UDim2.new(1, -26, 0, open and (options.ContentHeight or 70) or 0), BackgroundTransparency = open and 0 or 1 })
			tween(arrow, Easing.Smooth, { Rotation = open and 180 or 0 })
			if not silent then safe(options.Callback, open, target) end
		end,
		Get = function(target) return target.Open end,
		GetSaveValue = function(target) return target.Open end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	row.InputBegan:Connect(function(input)
		if inputIsPointer(input) then element:Set(not open) end
	end)
	element:Set(open, true)
	return element
end

function Section:CreateKeybindList(options)
	options = options or {}
	local height = options.Height or 170
	local row = self:_row(options, height)
	row.ClipsDescendants = true
	local list = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -26, 1, -(options.Name and 42 or 18)), Position = UDim2.fromOffset(13, options.Name and 37 or 10), Parent = row })
	addList(list, Enum.FillDirection.Vertical, 2)
	local bindings = options.Bindings or {}
	local element
	local function render()
		for _, child in ipairs(list:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
		for index, binding in ipairs(bindings) do
			local line = create("Frame", { BackgroundColor3 = Palette.Field, BackgroundTransparency = 1, LayoutOrder = index, Size = UDim2.new(1, 0, 0, 31), Parent = list })
			addCorner(line, 8)
			local action = textLabel(line, binding.Name or binding.Action or "Action", 11, Palette.Subtext, Enum.FontWeight.Regular)
			action.Position = UDim2.fromOffset(10, 0)
			action.Size = UDim2.new(1, -102, 1, 0)
			local key = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.SurfaceRaised, Text = tostring(binding.Key or "None"), TextColor3 = Palette.Text, TextSize = 10, Size = UDim2.fromOffset(76, 25), Position = UDim2.new(1, -84, 0.5, -12.5), Parent = line })
			setFont(key, Enum.FontWeight.Medium)
			addCorner(key, 7)
			key.MouseButton1Click:Connect(function()
				key.Text = "Press a key"
				local connection
				connection = UserInputService.InputBegan:Connect(function(input, processed)
					if not processed and input.UserInputType == Enum.UserInputType.Keyboard then
						binding.Key = input.KeyCode.Name
						key.Text = binding.Key
						connection:Disconnect()
						safe(options.OnChanged, binding, index, element)
					end
				end)
				self.Window:_track(connection)
			end)
		end
	end
	element = self:_mount({
		Type = "KeybindList",
		Root = row,
		List = list,
		Options = options,
		Bindings = bindings,
		Set = function(target, value)
			bindings = value or {}
			target.Bindings = bindings
			render()
		end,
		Get = function(target) return clone(target.Bindings) end,
		GetSaveValue = function(target) return clone(target.Bindings) end,
		LoadSaveValue = function(target, value) return target:Set(value) end,
	})
	render()
	return element
end

function Section:CreateFilePicker(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local button = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.Field, Text = options.ButtonText or "Choose", TextColor3 = Palette.Subtext, TextSize = 11, Size = UDim2.fromOffset(options.Width or 110, 30), Position = UDim2.new(1, -(options.Width or 110) - 13, 0.5, -15), Parent = row })
	setFont(button, Enum.FontWeight.Medium)
	addCorner(button, 9)
	local path = options.CurrentValue or ""
	local element = self:_mount({
		Type = "FilePicker",
		Root = row,
		Button = button,
		Options = options,
		Value = path,
		Set = function(target, value, silent)
			path = tostring(value or "")
			target.Value = path
			button.Text = path == "" and (options.ButtonText or "Choose") or path:match("[^/\\]+$") or path
			if not silent then safe(options.Callback, path, target) end
		end,
		Get = function(target) return target.Value end,
		GetSaveValue = function(target) return target.Value end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	button.MouseButton1Click:Connect(function()
		local raw = options.DefaultPath or ""
		if options.Resolver then
			safe(options.Resolver, function(value) element:Set(value) end)
		elseif raw ~= "" then
			element:Set(raw)
		else
			self.Window:Notify({ Title = "Choose a file", Content = "Provide a resolver callback for your executor", Type = "Warning" })
		end
	end)
	return element
end

function Section:CreateIconGrid(options)
	options = options or {}
	local names = options.Icons or {}
	local height = options.Height or 120
	self._order = self._order + 1
	local frame = create("Frame", { BackgroundTransparency = 1, LayoutOrder = self._order, Size = UDim2.new(1, 0, 0, height), Parent = self.Body })
	addPadding(frame, 12, 12, 10, 10)
	local grid = create("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 8), CellSize = UDim2.fromOffset(34, 34), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
	for index, name in ipairs(names) do
		local button = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.Field, Text = "", LayoutOrder = index, Parent = frame })
		addCorner(button, 9)
		local icon = createIcon(button, name, 16, Palette.Subtext)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		button.MouseEnter:Connect(function() tween(button, Easing.Fast, { BackgroundColor3 = Palette.White }); tween(icon, Easing.Fast, { ImageColor3 = Palette.Black }) end)
		button.MouseLeave:Connect(function() tween(button, Easing.Fast, { BackgroundColor3 = Palette.Field }); tween(icon, Easing.Fast, { ImageColor3 = Palette.Subtext }) end)
		button.MouseButton1Click:Connect(function() safe(options.Callback, name, index) end)
	end
	return self:_mount({ Type = "IconGrid", Root = frame, Options = options, GetSaveValue = function() return nil end })
end

local function showcaseCallback(window, label, value)
	if type(value) == "table" then
		return
	end
	if value == nil then
		return
	end
	window.LastChange = { Name = label, Value = value, At = os.clock() }
end

function Library:CreateShowcase(options)
	options = options or {}
	local window = self:CreateWindow({
		Name = options.Name or "Affection",
		Title = options.Title or "Affection",
		Subtitle = options.Subtitle or "A quiet control surface",
		Width = options.Width or 1010,
		Height = options.Height or 650,
		Scale = options.Scale or 0.94,
		ToggleKey = options.ToggleKey or Enum.KeyCode.RightShift,
		Animations = options.Animations ~= false,
		OnPageChanged = options.OnPageChanged,
	})
	local function remember(label, value)
		showcaseCallback(window, label, value)
		safe(options.OnChange, label, value)
	end
	local home = window:CreateTab({ Name = "Overview", Icon = "home", Label = true, Width = 96 })
	local visuals = window:CreateTab({ Name = "Visuals", Icon = "scan-eye", Label = true, Width = 90 })
	local players = window:CreateTab({ Name = "Players", Icon = "users", Label = true, Width = 90 })
	local objects = window:CreateTab({ Name = "Objects", Icon = "box", Label = true, Width = 90 })
	local settings = window:CreateTab({ Name = "Settings", Icon = "settings", Label = true, Width = 92 })

	local welcome = home:CreateSection({ Name = "Welcome", Description = "Everything important stays close to the surface.", Side = "Left" })
	welcome:CreateCard({
		Title = options.WelcomeTitle or "A clear place for your controls",
		Content = options.WelcomeContent or "The interface stays spacious so every change is easy to see. Use the pages below to explore the library.",
		Icon = "sparkles",
		Height = 86,
	})
	welcome:CreateNotice({
		Title = "Ready when you are",
		Content = "Callbacks are connected to the controls. Put your own behavior behind them and keep the visual layer clean.",
		Icon = "mouse-pointer-2",
	})
	welcome:CreateButton({ Name = "Show onboarding", Description = "Change your motion and scale preferences.", ButtonText = "Open", Icon = "wand-sparkles", Callback = function() window:OpenOnboarding() end })
	local overview = home:CreateSection({ Name = "At a glance", Description = "A few quiet readouts for the current session.", Side = "Right" })
	local pageReadout = overview:CreateReadout({ Name = "Current page", CurrentValue = "Overview", Flag = "overview_page" })
	window:OnPageChanged(function(tab, previous)
		if pageReadout then
			pageReadout:Set(tab and tab.Name or "Overview", true)
		end
		safe(options.OnPageChanged, tab, previous)
	end)
	overview:CreateReadout({ Name = "Executor", CurrentValue = self.Capabilities:Name(), Flag = "executor_name" })
	overview:CreateProgress({ Name = "Interface loaded", CurrentValue = 100, Max = 100, ShowPercent = true, Flag = "loaded_progress" })
	overview:CreateChart({ Name = "Activity", Data = { 12, 18, 15, 23, 21, 28, 26 }, Height = 142 })
	local quick = home:CreateSection({ Name = "Quick controls", Description = "Small changes without leaving the first page.", Side = "Left" })
	quick:CreateToggle({ Name = "Enabled", Description = "Keep the current profile active.", CurrentValue = true, Flag = "quick_enabled", Callback = function(value) remember("quick_enabled", value) end })
	quick:CreateSlider({ Name = "Opacity", Range = { 0.3, 1 }, Increment = 0.01, CurrentValue = 0.86, Flag = "quick_opacity", Callback = function(value) remember("quick_opacity", value) end, Decimals = 2 })
	quick:CreateToggleNumber({ Name = "Limit", Description = "Use a number only when the toggle is on.", Enabled = true, Min = 1, Max = 100, Increment = 1, CurrentValue = 24, Flag = "quick_limit", Callback = function(value) remember("quick_limit", value) end })
	quick:CreateSegmented({ Name = "Mode", Options = { "Soft", "Balanced", "Direct" }, CurrentValue = "Balanced", Flag = "quick_mode", Callback = function(value) remember("quick_mode", value) end })

	local visualGeneral = visuals:CreateSection({ Name = "Visual focus", Description = "Preview the pieces before wiring them to game behavior.", Side = "Left" })
	visualGeneral:CreateToggle({ Name = "Highlight players", Description = "Show a readable silhouette around a target.", CurrentValue = true, Flag = "visual_highlight", Callback = function(value) remember("visual_highlight", value) end })
	visualGeneral:CreateToggle({ Name = "Names", CurrentValue = true, Flag = "visual_names", Callback = function(value) remember("visual_names", value) end })
	visualGeneral:CreateToggle({ Name = "Distance", CurrentValue = true, Flag = "visual_distance", Callback = function(value) remember("visual_distance", value) end })
	visualGeneral:CreateToggle({ Name = "Health bar", CurrentValue = true, Flag = "visual_health", Callback = function(value) remember("visual_health", value) end })
	visualGeneral:CreateColorPicker({ Name = "Highlight color", CurrentValue = "#FFFFFF", Flag = "visual_color", Callback = function(value) remember("visual_color", colorToHex(value)) end })
	visualGeneral:CreateSlider({ Name = "Max distance", Range = { 10, 5000 }, Increment = 10, CurrentValue = 800, Flag = "visual_distance_limit", Callback = function(value) remember("visual_distance_limit", value) end })
	local esp = visuals:CreateSection({ Name = "Live preview", Description = "The preview responds to the controls on the left.", Side = "Right" })
	local espPreview = esp:CreateESPPreview({ Name = "Player preview", PreviewName = "Example player", DistanceText = "24 studs", Height = 280 })
	visualGeneral:CreateButton({ Name = "Apply preview", ButtonText = "Refresh", Icon = "refresh-cw", Callback = function() espPreview:Set({ Box = true, Name = true, Distance = true, Health = true }) end })
	local modelSection = visuals:CreateSection({ Name = "Position", Description = "Keep offsets explicit and easy to tune.", Side = "Left" })
	modelSection:CreatePosition({ Name = "World offset", CurrentValue = { X = 0, Y = 2, Z = 0 }, Flag = "visual_offset", Callback = function(value) remember("visual_offset", value) end })
	modelSection:CreateRangeSlider({ Name = "Vertical range", Range = { -50, 50 }, CurrentMin = -8, CurrentMax = 18, Increment = 1, Flag = "visual_range", Callback = function(low, high) remember("visual_range", { low, high }) end })
	modelSection:CreateDropdown({ Name = "Preview style", Options = { "Corners", "Full box", "Silhouette" }, CurrentValue = "Corners", Flag = "visual_style", Callback = function(value) remember("visual_style", value) end })

	local playerBasics = players:CreateSection({ Name = "Players", Description = "Organize player-facing controls without crowding the page.", Side = "Left" })
	playerBasics:CreateDropdown({ Name = "Target group", Options = { "Everyone", "Friends", "Opponents", "Custom" }, CurrentValue = "Everyone", Flag = "player_group", Callback = function(value) remember("player_group", value) end })
	playerBasics:CreateMultiDropdown({ Name = "Visible details", Options = { "Name", "Distance", "Health", "Tool", "Team" }, CurrentValue = { "Name", "Distance" }, Flag = "player_details", Callback = function(value) remember("player_details", value) end })
	playerBasics:CreateNumberPicker({ Name = "Update interval", Min = 1, Max = 60, Increment = 1, CurrentValue = 10, Flag = "player_interval", Callback = function(value) remember("player_interval", value) end })
	playerBasics:CreateKeybind({ Name = "Focus key", CurrentValue = "LeftAlt", Flag = "player_focus_key", Callback = function(value) remember("player_focus_key", value) end })
	playerBasics:CreateParagraph({ Name = "A human amount of information", Content = "Every row is optional. The preview is intentionally calm so you can judge spacing before adding more data.", Height = 58 })
	local playerPreview = players:CreateSection({ Name = "Character preview", Description = "Rotate the model with the mouse.", Side = "Right" })
	playerPreview:CreatePreview({ Name = "Viewport", AutoRotate = true, Highlight = true, Height = 310 })
	local playerList = players:CreateSection({ Name = "Tracked list", Description = "A simple list component for your own data source.", Side = "Right" })
	playerList:CreateObjectList({ Name = "Players", Items = { "Example player", "Second player", "Quiet observer" }, Height = 165, OnRemove = function(item) remember("removed_player", item) end })

	local objectSettings = objects:CreateSection({ Name = "Objects", Description = "Keep the list and the display rules side by side.", Side = "Left" })
	objectSettings:CreateToggle({ Name = "Show objects", CurrentValue = true, Flag = "object_enabled", Callback = function(value) remember("object_enabled", value) end })
	objectSettings:CreateToggle({ Name = "Show distance", CurrentValue = true, Flag = "object_distance", Callback = function(value) remember("object_distance", value) end })
	objectSettings:CreateColorPicker({ Name = "Object color", CurrentValue = "#FFFFFF", Flag = "object_color", Callback = function(value) remember("object_color", colorToHex(value)) end })
	objectSettings:CreateSlider({ Name = "Object radius", Range = { 1, 200 }, Increment = 1, CurrentValue = 50, Flag = "object_radius", Callback = function(value) remember("object_radius", value) end })
	local objectList = objects:CreateSection({ Name = "Object list", Description = "Remove or add entries without changing the layout.", Side = "Right" })
	local objectsElement = objectList:CreateObjectList({ Name = "Tracked objects", Items = { "Container", "Marker", "Service object", "Pickup" }, Height = 196, OnRemove = function(item) remember("removed_object", item) end })
	objectList:CreateInput({ Name = "Add object", Placeholder = "Object name", Width = 126, Callback = function(value) if value ~= "" then objectsElement:Add(value) end end })
	objectList:CreateButton({ Name = "Clear object list", ButtonText = "Clear", Icon = "trash-2", Callback = function() objectsElement:Clear() end })
	local objectTable = objects:CreateSection({ Name = "Object readout", Description = "A table stays useful when the data has a stable shape.", Side = "Left" })
	objectTable:CreateTable({ Columns = { { Name = "Name", Key = "Name", Weight = 2 }, { Name = "Distance", Key = "Distance" }, { Name = "State", Key = "State" } }, Rows = { { Name = "Container", Distance = "18", State = "Ready" }, { Name = "Marker", Distance = "42", State = "Hidden" }, { Name = "Pickup", Distance = "76", State = "Ready" } }, Height = 158 })

	local appearance = settings:CreateSection({ Name = "Appearance", Description = "Make the surface fit your screen.", Side = "Left" })
	appearance:CreateSlider({ Name = "Interface scale", Range = { 0.82, 1.18 }, Increment = 0.01, CurrentValue = window.UserScale, Flag = "interface_scale", Decimals = 2, Callback = function(value) window:SetScale(value) end })
	appearance:CreateToggle({ Name = "Interface motion", CurrentValue = window.MotionEnabled, Flag = "interface_motion", Callback = function(value) window.MotionEnabled = value end })
	appearance:CreateDropdown({ Name = "Theme", Options = { "Dark", "Light" }, CurrentValue = "Dark", Flag = "theme", Callback = function(value) window:SetTheme(value) end })
	appearance:CreateButton({ Name = "Run onboarding", ButtonText = "Open", Icon = "sparkles", Callback = function() window:OpenOnboarding() end })
	local config = settings:CreateSection({ Name = "Configuration", Description = "Save the current values when you want to return later.", Side = "Right" })
	local configName = "Default"
	config:CreateInput({ Name = "File name", CurrentValue = configName, Placeholder = "Default", Flag = "config_name", Callback = function(value) configName = value end })
	config:CreateButton({ Name = "Save", ButtonText = "Save", Icon = "save", Callback = function() local ok, err = window:SaveConfig(configName); window:Notify({ Title = ok and "Configuration saved" or "Save failed", Content = ok and configName or tostring(err), Type = ok and "Success" or "Danger" }) end })
	config:CreateButton({ Name = "Load", ButtonText = "Load", Icon = "folder-open", Callback = function() local ok, err = window:LoadConfig(configName); window:Notify({ Title = ok and "Configuration loaded" or "Load failed", Content = ok and configName or tostring(err), Type = ok and "Success" or "Danger" }) end })
	config:CreateButton({ Name = "Copy JSON", ButtonText = "Copy", Icon = "copy", Callback = function() local encoded = window:ExportConfig(); window:Notify({ Title = encoded and "Configuration copied" or "Clipboard unavailable", Content = encoded and "Paste it somewhere safe" or "Use the file save option", Type = encoded and "Success" or "Warning" }) end })
	local capabilities = settings:CreateSection({ Name = "Capabilities", Description = "The interface adapts to what the executor exposes.", Side = "Right" })
	local snapshot = self.Capabilities:Snapshot()
	capabilities:CreateReadout({ Name = "Executor", CurrentValue = snapshot.Executor })
	capabilities:CreateToggle({ Name = "Filesystem", CurrentValue = snapshot.Filesystem, Flag = "cap_filesystem", Callback = function(value) remember("cap_filesystem", value) end })
	capabilities:CreateToggle({ Name = "Custom assets", CurrentValue = snapshot.CustomAssets, Flag = "cap_assets", Callback = function(value) remember("cap_assets", value) end })
	capabilities:CreateToggle({ Name = "Requests", CurrentValue = snapshot.Requests, Flag = "cap_requests", Callback = function(value) remember("cap_requests", value) end })

	if options.Onboarding then
		window:OpenOnboarding({ Callback = options.OnboardingCallback })
	end
	if options.Visible == false then
		window:SetVisible(false, true)
	end
	return window
end

Library.Showcase = Library.CreateShowcase

function Library:RegisterPlugin(name, plugin)
	if type(name) ~= "string" or type(plugin) ~= "table" then
		return false
	end
	self.Plugins[name] = plugin
	if type(plugin.Init) == "function" then
		safe(plugin.Init, self)
	end
	return true
end

function Library:GetPlugin(name)
	return self.Plugins[name]
end

function Library:DestroyAll()
	for index = #self.Windows, 1, -1 do
		local window = self.Windows[index]
		if window and window.Destroy then
			window:Destroy()
		end
	end
	self.Windows = {}
	self.ActiveWindow = nil
end

function Section:CreateStatus(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local dot = create("Frame", {
		BackgroundColor3 = options.Color or Palette.White,
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.new(1, -104, 0.5, -4),
		Parent = row,
	})
	addCorner(dot, 4)
	local valueLabel = textLabel(row, options.Value or "Ready", 11, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	valueLabel.Position = UDim2.new(1, -13, 0, 0)
	valueLabel.Size = UDim2.fromOffset(82, options.Height or 46)
	local element = self:_mount({
		Type = "Status",
		Root = row,
		Dot = dot,
		ValueLabel = valueLabel,
		Options = options,
		Value = options.Value or "Ready",
		Set = function(target, value, color)
			target.Value = tostring(value or "")
			setTextAnimated(valueLabel, target.Value)
			if color then dot.BackgroundColor3 = unpackColor(color, dot.BackgroundColor3) end
			safe(options.Callback, target.Value, target)
		end,
		Get = function(target) return target.Value end,
		GetSaveValue = function(target) return target.Value end,
		LoadSaveValue = function(target, value, silent)
			target.Value = value
			valueLabel.Text = tostring(value or "")
			if not silent then safe(options.Callback, value, target) end
		end,
	})
	return element
end

function Section:CreateFilterBar(options)
	options = options or {}
	local values = options.Filters or options.Options or {}
	local height = options.Height or 42
	self._order = self._order + 1
	local frame = create("Frame", { BackgroundTransparency = 1, LayoutOrder = self._order, Size = UDim2.new(1, 0, 0, height), Parent = self.Body })
	addList(frame, Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local active = options.CurrentValue or values[1]
	local buttons = {}
	local element = self:_mount({
		Type = "FilterBar",
		Root = frame,
		Buttons = buttons,
		Options = options,
		Value = active,
		Set = function(target, value, silent)
			active = value
			target.Value = value
			for option, button in pairs(buttons) do
				local selected = option == value
				tween(button, Easing.Fast, { BackgroundColor3 = selected and Palette.White or Palette.Field, TextColor3 = selected and Palette.Black or Palette.Subtext })
			end
			if not silent then safe(options.Callback, value, target) end
		end,
		Get = function(target) return target.Value end,
		GetSaveValue = function(target) return target.Value end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	for index, value in ipairs(values) do
		local button = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.Field, Text = tostring(value), TextColor3 = Palette.Subtext, TextSize = 10, Size = UDim2.fromOffset(options.ItemWidth or 72, 28), LayoutOrder = index, Parent = frame })
		setFont(button, Enum.FontWeight.Medium)
		addCorner(button, 8)
		buttons[value] = button
		button.MouseButton1Click:Connect(function() element:Set(value) end)
	end
	element:Set(active, true)
	return element
end

function Section:CreateStatGrid(options)
	options = options or {}
	local stats = options.Stats or {}
	local height = options.Height or 78
	self._order = self._order + 1
	local frame = create("Frame", { BackgroundTransparency = 1, LayoutOrder = self._order, Size = UDim2.new(1, 0, 0, height), Parent = self.Body })
	local grid = create("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 0), CellSize = UDim2.new(0.5, -4, 1, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
	for index, stat in ipairs(stats) do
		local card = create("Frame", { BackgroundColor3 = Palette.SurfaceRaised, LayoutOrder = index, Parent = frame })
		addCorner(card, 11)
		local label = textLabel(card, stat.Name or stat.Label or "Value", 10, Palette.Muted, Enum.FontWeight.Regular)
		label.Position = UDim2.fromOffset(12, 10)
		label.Size = UDim2.new(1, -24, 0, 17)
		local value = textLabel(card, tostring(stat.Value or "—"), 18, Palette.Text, Enum.FontWeight.Medium)
		value.Position = UDim2.fromOffset(12, 29)
		value.Size = UDim2.new(1, -24, 0, 27)
		if stat.Icon then
			local icon = createIcon(card, stat.Icon, 14, Palette.Muted)
			icon.AnchorPoint = Vector2.new(1, 0)
			icon.Position = UDim2.new(1, -12, 0, 11)
		end
	end
	return self:_mount({ Type = "StatGrid", Root = frame, Options = options, GetSaveValue = function() return nil end })
end

function Section:CreateTimeline(options)
	options = options or {}
	local items = options.Items or {}
	local height = options.Height or math.min(250, #items * 48 + 16)
	self._order = self._order + 1
	local frame = create("Frame", { BackgroundTransparency = 1, LayoutOrder = self._order, Size = UDim2.new(1, 0, 0, height), Parent = self.Body })
	local rail = create("Frame", { BackgroundColor3 = Palette.Divider, BackgroundTransparency = 0.2, Size = UDim2.fromOffset(1, height - 24), Position = UDim2.fromOffset(19, 12), Parent = frame })
	for index, item in ipairs(items) do
		local y = 9 + (index - 1) * 48
		local dot = create("Frame", { BackgroundColor3 = item.Color and unpackColor(item.Color, Palette.White) or Palette.White, Size = UDim2.fromOffset(9, 9), Position = UDim2.fromOffset(15, y), Parent = frame })
		addCorner(dot, 5)
		local title = textLabel(frame, item.Title or item.Name or "Event", 11, Palette.Text, Enum.FontWeight.Medium)
		title.Position = UDim2.fromOffset(37, y - 4)
		title.Size = UDim2.new(1, -50, 0, 18)
		local subtitle = textLabel(frame, item.Content or item.Description or "", 10, Palette.Muted, Enum.FontWeight.Regular)
		subtitle.Position = UDim2.fromOffset(37, y + 15)
		subtitle.Size = UDim2.new(1, -50, 0, 16)
		subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	end
	return self:_mount({ Type = "Timeline", Root = frame, Options = options, GetSaveValue = function() return nil end })
end

function Section:CreateCommandButton(options)
	options = options or {}
	local row = self:_row(options, options.Height or 46)
	local key = create("TextLabel", { BackgroundColor3 = Palette.Field, Text = options.Shortcut or "⌘K", TextColor3 = Palette.Muted, TextSize = 10, Size = UDim2.fromOffset(42, 24), Position = UDim2.new(1, -55, 0.5, -12), Parent = row })
	setFont(key, Enum.FontWeight.Medium)
	addCorner(key, 7)
	key.TextXAlignment = Enum.TextXAlignment.Center
	local element = self:_mount({ Type = "CommandButton", Root = row, Shortcut = key, Options = options, Invoke = function(target) safe(options.Callback, target) end, GetSaveValue = function() return nil end })
	row.InputBegan:Connect(function(input) if inputIsPointer(input) then element:Invoke() end end)
	return element
end

function Window:PushHistory(tab)
	if self.ActiveTab and self.ActiveTab ~= tab then
		self._history[#self._history + 1] = self.ActiveTab
	end
	return self:SelectTab(tab)
end

function Window:OpenShortcutHelp()
	local entries = {
		{ Name = "Toggle interface", Key = self.ToggleKey and self.ToggleKey.Name or "RightShift" },
		{ Name = "Open search", Key = "Ctrl + K" },
		{ Name = "Scale interface", Key = "Ctrl + mouse wheel" },
	}
	local sheet = modalShell(self, { Title = "Shortcuts", Content = "A few gestures keep the menu out of the way." }, 220)
	local frame = sheet
	for index, entry in ipairs(entries) do
		local y = 92 + (index - 1) * 33
		local name = textLabel(frame, entry.Name, 11, Palette.Subtext, Enum.FontWeight.Regular)
		name.Position = UDim2.fromOffset(22, y)
		name.Size = UDim2.new(1, -126, 0, 22)
		local key = textLabel(frame, entry.Key, 10, Palette.Text, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
		key.Position = UDim2.new(1, -112, 0, y)
		key.Size = UDim2.fromOffset(90, 22)
	end
	return sheet
end

function Window:UpdateStatus(text, connected)
	self.StatusText = tostring(text or "")
	self.StatusConnected = connected ~= false
	if self.StatusLabel then
		setTextAnimated(self.StatusLabel, self.StatusText)
	end
	return self.StatusText
end

function Window:SetMotion(enabled)
	self.MotionEnabled = enabled ~= false
	return self.MotionEnabled
end

function Window:IsVisible()
	return self.Visible == true and self.Gui and self.Gui.Enabled ~= false
end

function Window:AddTab(options)
	return self:CreateTab(options)
end

function Library:Validate()
	local issues = {}
	if not game then issues[#issues + 1] = "game is unavailable" end
	if not Instance then issues[#issues + 1] = "Instance is unavailable" end
	if not UDim2 then issues[#issues + 1] = "UDim2 is unavailable" end
	return #issues == 0, issues
end

function Library:VersionInfo()
	return {
		Version = self.Version,
		Build = self.Build,
		Capabilities = self:GetCapabilities(),
		WindowCount = #self.Windows,
	}
end

function Section:CreateToggleGroup(options)
	options = options or {}
	local values = options.Options or {}
	local height = options.Height or (#values * 44 + 12)
	local row = self:_row(options, height)
	row.ClipsDescendants = true
	local list = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -26, 1, -10), Position = UDim2.fromOffset(13, 5), Parent = row })
	addList(list, Enum.FillDirection.Vertical, 1)
	local states = {}
	local element
	for _, option in ipairs(values) do
		states[option.Name or option] = option.CurrentValue ~= nil and option.CurrentValue == true or option.Default == true
	end
	local function makeLine(option, index)
		local name = option.Name or tostring(option)
		local line = create("Frame", { BackgroundColor3 = Palette.Field, BackgroundTransparency = 1, LayoutOrder = index, Size = UDim2.new(1, 0, 0, 39), Parent = list })
		addCorner(line, 8)
		local label = textLabel(line, name, 11, Palette.Subtext, Enum.FontWeight.Regular)
		label.Position = UDim2.fromOffset(10, 0)
		label.Size = UDim2.new(1, -66, 1, 0)
		local track = create("Frame", { BackgroundColor3 = Palette.Field, Size = UDim2.fromOffset(36, 21), Position = UDim2.new(1, -48, 0.5, -10.5), Parent = line })
		addCorner(track, 11)
		local knob = create("Frame", { BackgroundColor3 = Palette.Muted, Size = UDim2.fromOffset(15, 15), Position = UDim2.fromOffset(3, 3), Parent = track })
		addCorner(knob, 8)
		local function render()
			local on = states[name] == true
			tween(track, Easing.Fast, { BackgroundColor3 = on and Palette.White or Palette.Field })
			tween(knob, Easing.Spring, { BackgroundColor3 = on and Palette.Black or Palette.Muted, Position = on and UDim2.fromOffset(18, 3) or UDim2.fromOffset(3, 3) })
		end
		line.InputBegan:Connect(function(input)
			if inputIsPointer(input) then
				states[name] = not states[name]
				render()
				safe(options.Callback, clone(states), name, states[name], element)
			end
		end)
		render()
	end
	element = self:_mount({
		Type = "ToggleGroup",
		Root = row,
		List = list,
		Options = options,
		Value = states,
		Set = function(target, valuesMap, silent)
			states = valuesMap or {}
			target.Value = states
			for _, child in ipairs(list:GetChildren()) do
				if child:IsA("GuiObject") then child:Destroy() end
			end
			for index, option in ipairs(values) do makeLine(option, index) end
			if not silent then safe(options.Callback, clone(states), nil, nil, target) end
		end,
		Get = function(target) return clone(target.Value) end,
		GetSaveValue = function(target) return clone(target.Value) end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	for index, option in ipairs(values) do makeLine(option, index) end
	element.Value = states
	return element
end

function Window:Resize(width, height)
	if not self.Shell then return end
	width = tonumber(width) or self.Shell.AbsoluteSize.X
	height = tonumber(height) or self.Shell.AbsoluteSize.Y
	tween(self.Shell, Easing.Smooth, { Size = UDim2.fromOffset(width, height) })
	return width, height
end

function Window:SetBackdropTransparency(value)
	self.BackdropTransparency = clamp(tonumber(value) or 0.42, 0, 1)
	if self.Visible then
		self.Backdrop.BackgroundTransparency = self.BackdropTransparency
	end
	return self.BackdropTransparency
end

function Window:SetIconProvider(provider)
	self.IconProvider = provider
	for _, item in ipairs(self.DockItems) do
		if item.Icon and provider and provider.Apply then
			pcall(provider.Apply, item.Icon, item.Tab.IconName, { Size = 96, Color = Palette.Muted })
		end
	end
	return self
end

function Window:OnPageChanged(callback)
	self._onPageChanged = callback
	return self
end

function Window:OnVisibleChanged(callback)
	self._onVisibleChanged = callback
	return self
end

function Window:SetStatus(text, connected)
	return self:UpdateStatus(text, connected)
end

function Window:SetKeybind(key)
	return self:SetToggleKey(key)
end

function Window:GetElement(flag)
	return self.Flags[flag] or Library.Elements[flag]
end

function Window:SetValue(flag, value, silent)
	local element = self:GetElement(flag)
	if not element then
		return false
	end
	setElementValue(element, value, silent)
	return true
end

function Window:GetValue(flag)
	local element = self:GetElement(flag)
	return element and saveableValue(element) or nil
end

Library.Window = Library.CreateWindow
Library.Create = Library.CreateWindow

function Library:SetIconProvider(provider)
	self.IconProvider = provider
	for _, window in ipairs(self.Windows) do
		window.IconProvider = provider
	end
	return self
end

return Library



