-- Affection • 3.2
-- Units are window points. Only Shell carries a UIScale. Read pointer coordinates
-- in pixels, and divide once at the boundary with window-local geometry.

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
	Version = "3.2.0",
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
	local ok = pcall(function()
		instance.FontFace = Font.new("rbxassetid://12187365364", weight or Enum.FontWeight.Regular)
	end)
	if not ok then
		instance.Font = Enum.Font.BuilderSans
	end
end

-- Store the intended role even when a tween is between two colours.
local paletteBindings = setmetatable({}, { __mode = "k" })
local paletteIndex = {}
local channels = {
	BackgroundColor3 = true,
	ImageColor3 = true,
	TextColor3 = true,
	PlaceholderColor3 = true,
	ScrollBarImageColor3 = true,
}
local function colorID(value)
	if typeof(value) ~= "Color3" then return nil end
	return math.floor(value.R * 255 + 0.5) * 65536
		+ math.floor(value.G * 255 + 0.5) * 256
		+ math.floor(value.B * 255 + 0.5)
end
local function indexColors(colors)
	paletteIndex = {}
	for role, value in pairs(colors) do paletteIndex[colorID(value)] = role end
end
local function trackColors(node, properties)
	for field, value in pairs(properties) do
		if channels[field] then
			local key = paletteIndex[colorID(value)]
			local map = paletteBindings[node]
			if key and not map then
				map = {}
				paletteBindings[node] = map
			end
			if map then map[field] = key end
		end
	end
end

local function create(className, properties)
	local instance = Instance.new(className)
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
	end
	-- Parenting last prevents layout observers from measuring Roblox defaults.
	for property, value in pairs(properties or {}) do
		if property ~= "Parent" then
			instance[property] = value
		end
	end
	if properties then trackColors(instance, properties) end
	instance.Parent = properties and properties.Parent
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

local schedulePaint
local function addShadow(parent, inset, transparency, zIndex)
	local shadow = create("ImageLabel", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.5, math.floor(inset / 5)),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(66, 66, 78, 78),
		SliceScale = inset / 36,
		Size = UDim2.new(1, inset * 2, 1, inset * 2),
		ZIndex = zIndex or 1,
		Parent = parent,
	})
	shadow:SetAttribute("KeepColors", true)
	task.defer(function()
		if not shadow.Parent then return end
		local provider = Library.IconProvider
		if not provider or not provider.Paint then return end
		schedulePaint(shadow, function()
			if not shadow.Parent then return end
			local ok, painted = pcall(provider.Paint, shadow, "shadow")
			if ok and painted and shadow.Parent then shadow.ImageTransparency = transparency end
		end)
	end)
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

local owners = setmetatable({}, { __mode = "k" })

local function ownerOf(node)
	while node do
		if owners[node] then return owners[node] end
		node = node.Parent
	end
end

local function tween(instance, info, properties)
	if not instance then return end
	local window = ownerOf(instance)
	if window and window._destroyed then return end
	trackColors(instance, properties)
	-- An immediate tween supersedes any previous tween on the same property.
	local instant = window and not window.MotionEnabled or info.Time == 0
	local ok, animation = pcall(function()
		return TweenService:Create(instance, instant and TweenInfo.new(0) or info, properties)
	end)
	if ok then animation:Play() end
	if not ok or instant then
		for property, value in pairs(properties) do
			setProperty(instance, property, value)
		end
	end
	return ok and animation or nil
end

local Easing = {
	Immediate = TweenInfo.new(0),
	Fast = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Hover = TweenInfo.new(0.22, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Page = TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Spring = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Resize = TweenInfo.new(0.54, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut),
}

local function grey(value)
	return Color3.fromRGB(value, value, value)
end

local Palette = {
	Canvas = grey(8),
	Shell = grey(9),
	ShellRaised = grey(23),
	Surface = grey(18),
	SurfaceRaised = grey(31),
	Field = grey(37),
	FieldHover = grey(49),
	Divider = grey(48),
	Text = grey(237),
	Subtext = grey(194),
	Muted = grey(152),
	Faint = grey(99),
	White = grey(249),
	Black = grey(13),
	Positive = grey(228),
	Negative = grey(164),
}

local DarkPalette = clone(Palette)
local LightPalette = {
	Canvas = grey(242),
	Shell = grey(244),
	ShellRaised = grey(231),
	Surface = grey(255),
	SurfaceRaised = grey(236),
	Field = grey(230),
	FieldHover = grey(216),
	Divider = grey(194),
	Text = grey(27),
	Subtext = grey(69),
	Muted = grey(103),
	Faint = grey(151),
	White = grey(19),
	Black = grey(254),
	Positive = grey(35),
	Negative = grey(86),
}
local activeTheme = "Dark"
indexColors(Palette)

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
	if not label then return end
	local target = tostring(value or "")
	options = options or {}
	if label.Text == target then return end
	local window = ownerOf(label)
	local alpha = options.transparency or 0
	local token = (label:GetAttribute("AffectionTextToken") or 0) + 1
	label:SetAttribute("AffectionTextToken", token)
	label.Text = target
	label.MaxVisibleGraphemes = -1
	if options.instant or (window and not window.MotionEnabled) or target == "" then
		label.TextTransparency = alpha
		return
	end
	-- Layout never sees partial UTF-8 bytes. Long labels keep stable line breaks.
	local length = 0
	for _ in utf8.graphemes(target) do length = length + 1 end
	local duration = options.duration or clamp(length * 0.015, 0.13, 0.39)
	label.TextTransparency = math.max(alpha, 0.48)
	tween(label, Easing.Hover, { TextTransparency = alpha })
	if length <= 3 then return end
	label.MaxVisibleGraphemes = 1
	local elapsed = 0
	local step
	step = RunService.RenderStepped:Connect(function(dt)
		if not label.Parent or label:GetAttribute("AffectionTextToken") ~= token then
			step:Disconnect()
			return
		end
		elapsed = elapsed + dt
		local fraction = math.min(1, elapsed / duration)
		if fraction == 1 or (window and not window.MotionEnabled) then
			label.MaxVisibleGraphemes = -1
			step:Disconnect()
		else
			label.MaxVisibleGraphemes = math.ceil(length * (1 - (1 - fraction)^2))
		end
	end)
end

-- Isle-style single-line editor. Roblox still owns focus, native selection,
-- clipboard and composition. Only the changed graphemes receive entrance motion.
local function smoothBox(window, box, masked)
	if box:GetAttribute("AffectionEditor") then return end
	box:SetAttribute("AffectionEditor", true)
	box.TextTransparency = 1
	box.ClipsDescendants = true
	box.ClearTextOnFocus = false
	local size = box.TextSize
	-- A text box can draw its native insertion point even when the ink is
	-- transparent. A non-interactive backing covers native selection and caret
	-- while retaining platform input, paste, selection and mobile focus.
	local background = box.BackgroundTransparency == 1 and box.Parent or box
	local backing = create("Frame", {
		Name = "Editor backing",
		BackgroundColor3 = background.BackgroundColor3,
		Active = false,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, math.min(29, size + 12)),
		ZIndex = 1,
		Parent = box,
	})
	backing:SetAttribute("KeepColors", true)
	local tint = background:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		backing.BackgroundColor3 = background.BackgroundColor3
	end)
	box.Destroying:Connect(function() tint:Disconnect() end)
	local layer = create("Frame", {
		Name = "Type",
		ZIndex = 2,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = box,
	})
	local hint = textLabel(layer, box.PlaceholderText, size, box.PlaceholderColor3, nil, box.TextXAlignment)
	hint.Size = UDim2.fromScale(1, 1)
	-- Use a single shaped line at rest. Separate graphemes only while
	-- editing so kerning and joined scripts survive a focus change.
	local resting = textLabel(layer, "", size, box.TextColor3, nil, box.TextXAlignment)
	resting.Size = UDim2.fromScale(1, 1)
	resting.FontFace = box.FontFace
	resting.TextTruncate = Enum.TextTruncate.AtEnd
	local holder = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = layer,
	})
	local selection = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Palette.Muted,
		BackgroundTransparency = 0.7,
		Visible = false,
		Parent = holder,
	})
	addCorner(selection, 3)
	local row = create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	local caret = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Palette.White,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(1.6, size + 3),
		Parent = holder,
	})
	addCorner(caret, 1)
	local cells = {}
	local scroll, cursor, blink, goal = 0, 0, 0, -1
	local focused, connection = false, nil
	local hintTarget
	local function showHint(empty, instant)
		local target = empty and 0 or 1
		if target == hintTarget and not instant then return end
		hintTarget = target
		-- Let the placeholder fade in when cleared. The first typed glyph
		-- owns this space immediately, including during fast paste and IME.
		local timing = (instant or not empty) and Easing.Immediate or Easing.Fast
		tween(hint, timing, { TextTransparency = target })
	end
	local function edge(byte)
		local x = 0
		for _, cell in ipairs(cells) do
			if byte >= 1 and cell.start >= byte then break end
			x = cell.right
		end
		return x
	end
	local function step(dt)
		local width = layer.AbsoluteSize.X / math.max(window.Scale.Scale, 0.01)
		local total = edge(-1)
		local x = edge(box.CursorPosition)
		local limit = math.max(0, total + 3 - width)
		if focused then
			scroll = clamp(scroll, math.max(0, x + 3 - width), math.min(x, limit))
		else
			scroll = 0
		end
		local space = math.max(0, width - total - 2)
		local base = box.TextXAlignment == Enum.TextXAlignment.Right and space
			or (box.TextXAlignment == Enum.TextXAlignment.Center and space * 0.5 or 0)
		holder.Position = UDim2.fromOffset(base - scroll, 0)
		if x ~= goal then goal, blink = x, 0 end
		blink = blink + dt
		local k = window.MotionEnabled and 1 - math.exp(-32 * dt) or 1
		cursor = cursor + (goal - cursor) * k
		local extension = math.min(2.4, math.abs(cursor - goal) * 0.12)
		caret.Size = UDim2.fromOffset(1.6 + extension, size + 4 - extension * 0.28)
		caret.Position = UDim2.new(0, cursor - (cursor > goal and extension or 0), 0.5, 0)
		local opacity = focused and (blink < 0.46 and 0 or 0.46 - 0.46 * math.cos((blink - 0.46) * 6)) or 1
		caret.BackgroundTransparency = caret.BackgroundTransparency + (opacity - caret.BackgroundTransparency) * k
		local start = box.SelectionStart
		selection.Visible = focused and start > 0 and start ~= box.CursorPosition
		if selection.Visible then
			local a = edge(start)
			selection.Position = UDim2.new(0, math.min(a, x), 0.5, 0)
			selection.Size = UDim2.fromOffset(math.abs(a - x), size + 6)
		end
	end
	-- Measure outside the scaled window. Re-measuring a label inside UIScale
	-- would space the letters twice on non-default zoom levels.
	local function advanceWidth(grapheme, label)
		if grapheme == " " then return size * 0.28 end
		if not window._ruler then
			local probe = textLabel(window.Gui, "", size, Palette.Text)
			probe.Name = "Measure"
			probe.Size = UDim2.fromOffset(16384, 64)
			probe.Visible = false
			window._ruler = probe
		end
		local probe = window._ruler
		probe.FontFace, probe.TextSize, probe.Text = box.FontFace, size, grapheme
		local width = probe.TextBounds.X
		probe.Text = ""
		if width > 0 then return width end
		local scale = math.max(window.Scale.Scale, 0.01)
		width = label.TextBounds.X / scale
		if width > 0 then return width end
		return TextService:GetTextSize(grapheme, size, Enum.Font.BuilderSans, Vector2.new(65536, 100)).X
	end
	local function refresh(instant)
		local fresh = {}
		local value = box.Text
		local count = utf8.len(value) or 0
		resting.Visible = not focused
		holder.Visible = focused
		if not focused then
			resting.Text = masked and string.rep("•", math.min(count, 192)) or value
			hint.Text = box.PlaceholderText
			showHint(value == "", true)
			for _, cell in ipairs(cells) do cell.label:Destroy() end
			table.clear(cells)
			return
		end
		resting.Text = ""
		-- Large pastes use one label. Cap the number of live GUI instances.
		if count > 192 then
			-- Keep the caret editable in a long paste without allocating one GUI
			-- object per code point. Never split the middle of a UTF-8 character.
			local cursorAt = utf8.offset(value, 0, clamp(box.CursorPosition, 1, #value + 1)) or 1
			local before = utf8.offset(value, -90, cursorAt) or 1
			local after = utf8.offset(value, 91, cursorAt) or (#value + 1)
			local part = value:sub(before, after - 1)
			for i, j in utf8.graphemes(part) do
				table.insert(fresh, { start = i + before - 1, text = masked and "•" or part:sub(i, j) })
			end
		else
			for i, j in utf8.graphemes(value) do
				table.insert(fresh, { start = i, text = masked and "•" or value:sub(i, j) })
			end
		end
		local head, tail = 0, 0
		while fresh[head + 1] and cells[head + 1] and fresh[head + 1].text == cells[head + 1].text do
			head = head + 1
		end
		while tail < math.min(#fresh, #cells) - head and fresh[#fresh - tail].text == cells[#cells - tail].text do
			tail = tail + 1
		end
		local animate = focused and not instant and window.MotionEnabled
		for i = head + 1, #cells - tail do
			local old = cells[i].label
			if animate then
				tween(old, Easing.Fast, { TextTransparency = 1, Position = old.Position + UDim2.fromOffset(0, 3) })
				task.delay(0.15, function() old:Destroy() end)
			else
				old:Destroy()
			end
		end
		local x = 0
		for i, cell in ipairs(fresh) do
			local previous = i <= head and cells[i] or (i > #fresh - tail and cells[i - #fresh + #cells])
			local glyph = previous and previous.label
			if not glyph then
				glyph = textLabel(row, cell.text, size, box.TextColor3)
				glyph.FontFace = box.FontFace
				glyph.Size = UDim2.new(0, 0, 1, 0)
				glyph.AutomaticSize = Enum.AutomaticSize.X
				glyph.Position = UDim2.fromOffset(x, animate and 5 or 0)
				glyph.TextTransparency = animate and 1 or 0
			end
			cell.label = glyph
			local width = previous and previous.width or advanceWidth(cell.text, glyph)
			cell.width = width
			local position = UDim2.fromOffset(x, 0)
			if animate and (not previous or previous.right ~= x + width) then
				tween(glyph, Easing.Hover, { Position = position, TextTransparency = 0 })
			elseif animate and previous then
				-- A prior glyph may still be fading in. Preserve its original clock.
			else
				glyph.Position = position
				glyph.TextTransparency = 0
			end
			x = x + width
			cell.right = x
		end
		cells = fresh
		hint.Text = box.PlaceholderText
		showHint(value == "", not animate)
		step(0)
	end
	local function stop()
		if connection then connection:Disconnect() end
		connection = nil
	end
	box:GetPropertyChangedSignal("Text"):Connect(function() refresh(false) end)
	box:GetPropertyChangedSignal("CursorPosition"):Connect(function()
		if focused and #box.Text > 192 and (utf8.len(box.Text) or 0) > 192 then refresh(true) end
	end)
	box:GetPropertyChangedSignal("PlaceholderText"):Connect(function() hint.Text = box.PlaceholderText end)
	layer:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() step(0) end)
	box.Focused:Connect(function()
		stop()
		focused, blink = true, 0
		refresh(true)
		cursor = edge(box.CursorPosition)
		connection = RunService.RenderStepped:Connect(step)
	end)
	box.FocusLost:Connect(function()
		stop()
		focused = false
		refresh(true)
		step(1)
		caret.BackgroundTransparency = 1
	end)
	box.Destroying:Connect(stop)
	refresh(true)
	return function(hide)
		masked = hide
		refresh(true)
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
		return Enum.KeyCode.RightShift
	end
	return key or Enum.KeyCode.RightShift
end

local function keyCaption(key)
	local name = typeof(key) == "EnumItem" and key.Name or tostring(key or "None")
	return (name:gsub("(%l)(%u)", "%1 %2"))
end

local function pointInside(gui, point)
	if not gui or not gui.Parent or not point then
		return false
	end
	local position = gui.AbsolutePosition
	local size = gui.AbsoluteSize
	return point.X >= position.X and point.X <= position.X + size.X and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

-- A showcase can prepare its masks in short batches. Outside startup, new
-- controls remain independent and never wait on another window's resources.
schedulePaint = function(node, job)
	local window = ownerOf(node)
	if window and window._paintQueue then
		table.insert(window._paintQueue, job)
	else
		task.defer(job)
	end
end

local function applyIcon(icon, provider, name)
	icon:SetAttribute("AffectionIcon", name)
	local mark = icon:FindFirstChild("Glyph")
	if not mark then
		mark = textLabel(icon, "", math.max(12, icon.Size.X.Offset - 1), icon.ImageColor3, nil, Enum.TextXAlignment.Center)
		mark.Name = "Glyph"
		mark.Size = UDim2.fromScale(1, 1)
		icon:GetPropertyChangedSignal("ImageColor3"):Connect(function()
			mark.TextColor3 = icon.ImageColor3
		end)
		icon:GetPropertyChangedSignal("ImageTransparency"):Connect(function()
			mark.TextTransparency = icon.ImageTransparency
		end)
	end
	mark.Visible = true
	mark.Text = provider and provider.FallbackGlyph and provider.FallbackGlyph(name) or "·"
	if not provider then return end
	schedulePaint(icon, function()
		if not icon.Parent or icon:GetAttribute("AffectionIcon") ~= name then return end
		local settings = { Size = 56, Color = "#ffffff", StrokeWidth = 1.85, Supersampling = 2 }
		-- Render a white mask once. Any number of hover states can tint it.
		local proxy = create("ImageLabel", {})
		local ok, _, bitmap = pcall(provider.Apply, proxy, name, settings)
		if not ok and provider.Icon then
			ok = pcall(function() proxy.Image = provider.Icon(name, settings) end)
		end
		if ok and icon.Parent and icon:GetAttribute("AffectionIcon") == name then
			if bitmap then
				icon.ImageContent = proxy.ImageContent
				icon.Destroying:Connect(function() bitmap:Destroy() end)
			else
				icon.Image = proxy.Image
			end
			mark.Visible = not bitmap and icon.Image == ""
		elseif bitmap then
			bitmap:Destroy()
		end
		proxy:Destroy()
	end)
end

local function createIcon(parent, name, size, color, className)
	local icon = create(className or "ImageLabel", {
		Active = false,
		BackgroundTransparency = 1,
		ImageColor3 = color or Palette.Subtext,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(size or 18, size or 18),
		Parent = parent,
	})
	if className == "ImageButton" then icon.AutoButtonColor = false end
	local owner = ownerOf(parent)
	applyIcon(icon, owner and owner.IconProvider or Library.IconProvider or env.AffectionIcons, name)
	return icon
end

local function frame(parent, name, pos, size, color, radius, z)
	local view = create("Frame", {
		Name = name,
		BackgroundTransparency = color and 0 or 1,
		BackgroundColor3 = color or Palette.Surface,
		Position = pos,
		Size = size,
		ZIndex = z or 1,
		Parent = parent,
	})
	if radius then addCorner(view, radius) end
	return view
end

local function hit(parent, name, pos, size, z)
	return create("TextButton", {
		Name = name,
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
		Position = pos,
		Size = size,
		ZIndex = z or 3,
		Parent = parent,
	})
end

local function caption(parent, text, size, color, pos, bounds, alignment, weight)
	local label = textLabel(parent, text, size, color, weight, alignment)
	label.Position = pos
	label.Size = bounds
	label.TextTruncate = Enum.TextTruncate.AtEnd
	return label
end

local xy = UDim2.fromOffset
local rect = UDim2.new
local fillParent = UDim2.fromScale(1, 1)
local center = Vector2.new(0.5, 0.5)
local middle = Enum.TextXAlignment.Center
local alignRight = Enum.TextXAlignment.Right
local medium = Enum.FontWeight.Medium

local function iconAt(parent, name, size, position, color)
	local icon = createIcon(parent, name, size, color)
	icon.AnchorPoint = center
	icon.Position = position
	return icon
end

local function iconButton(parent, name, position, iconSize, action)
	local target = hit(parent, name, position, xy(32, 32))
	target.AnchorPoint = center
	target.BackgroundColor3 = Palette.Field
	addCorner(target, 10)
	local icon = iconAt(target, name, iconSize, UDim2.fromScale(0.5, 0.5), Palette.Muted)
	target.MouseEnter:Connect(function()
		tween(target, Easing.Hover, { BackgroundTransparency = 0.25 })
		tween(icon, Easing.Hover, { ImageColor3 = Palette.White })
	end)
	target.MouseLeave:Connect(function()
		tween(target, Easing.Hover, { BackgroundTransparency = 1 })
		tween(icon, Easing.Hover, { ImageColor3 = Palette.Muted, Size = xy(iconSize, iconSize) })
	end)
	target.MouseButton1Down:Connect(function()
		tween(icon, Easing.Fast, { Size = xy(iconSize - 3, iconSize - 3) })
	end)
	target.MouseButton1Up:Connect(function()
		tween(icon, Easing.Spring, { Size = xy(iconSize, iconSize) })
	end)
	target.Activated:Connect(action)
	return target, icon
end

local function actionButton(parent, text, iconName, primary, position, size, click)
	local button = hit(parent, text, position, size)
	button.BackgroundColor3 = primary and Palette.White or Palette.Field
	button.BackgroundTransparency = 0
	addCorner(button, 10)
	local face = frame(button, "Face", xy(0, 0), fillParent)
	local ink = primary and Palette.Black or Palette.Text
	local label = caption(face, text, 16, ink, xy(0, 0), fillParent, middle, medium)
	local symbol
	if iconName then
		symbol = iconAt(face, iconName, 17, rect(1, -21, 0.5, 0), ink)
	end
	button.MouseEnter:Connect(function()
		if button:GetAttribute("Waiting") then return end
		tween(button, Easing.Hover, { BackgroundColor3 = primary and Palette.Text or Palette.FieldHover })
	end)
	button.MouseLeave:Connect(function()
		if not button:GetAttribute("Waiting") then
			tween(button, Easing.Hover, { BackgroundColor3 = primary and Palette.White or Palette.Field })
		end
		tween(face, Easing.Hover, { Position = xy(0, 0) })
	end)
	button.MouseButton1Down:Connect(function()
		tween(face, Easing.Fast, { Position = xy(0, 1.5) })
	end)
	button.MouseButton1Up:Connect(function()
		tween(face, Easing.Hover, { Position = xy(0, 0) })
	end)
	button.Activated:Connect(click)
	return button, label, symbol
end

-- Capture only the initiating touch. Dragging a thumb never steals a second finger.
local function dragOn(target, begin, move, finish)
	local active, change, ended
	local function release(cancel)
		if not active then return end
		active = nil
		change:Disconnect()
		ended:Disconnect()
		if finish then finish(cancel) end
	end
	target.InputBegan:Connect(function(input)
		if active or not inputIsPointer(input) then return end
		if begin(input.Position) == false then return end
		active = input
		local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
		change = UserInputService.InputChanged:Connect(function(nextInput)
			if nextInput == active or (mouse and nextInput.UserInputType == Enum.UserInputType.MouseMovement) then
				move(nextInput.Position)
			end
		end)
		ended = UserInputService.InputEnded:Connect(function(nextInput)
			if nextInput == active or (mouse and nextInput.UserInputType == Enum.UserInputType.MouseButton1) then
				release(false)
			end
		end)
	end)
	target.Destroying:Connect(function() release(true) end)
	return release
end

local function switch(parent, position, value, callback)
	local button = hit(parent, "Switch", position, xy(44, 25), 5)
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.BackgroundTransparency = 0
	addCorner(button, 13)
	local knob = frame(button, "Thumb", xy(3, 3), xy(19, 19), Palette.Faint, 12)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	local pressed, hovered = false, false
	local function update(nextValue, instant)
		value = nextValue
		local timing = instant and Easing.Immediate or Easing.Hover
		local length = pressed and 24 or 19
		tween(button, timing, {
			BackgroundColor3 = value and Palette.White or (hovered and Palette.FieldHover or Palette.Field)
		})
		tween(knob, instant and Easing.Immediate or Easing.Smooth, {
			Size = xy(length, 19),
			Position = rect(0, value and 41 - length or 3, 0.5, 0),
			BackgroundColor3 = value and Palette.Black or (hovered and Palette.Muted or Palette.Faint),
		})
	end
	button.MouseEnter:Connect(function() hovered = true update(value) end)
	button.MouseLeave:Connect(function() hovered, pressed = false, false update(value) end)
	button.MouseButton1Down:Connect(function() pressed = true update(value) end)
	button.MouseButton1Up:Connect(function() pressed = false update(value) end)
	button.Activated:Connect(function() callback(not value) end)
	update(value, true)
	return update, button, knob
end

local function lightStudy(parent, kind, radius)
	local image = create("ImageLabel", {
		Name = kind,
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		Size = fillParent,
		ZIndex = 0,
		Parent = parent,
	})
	addCorner(image, radius or 15)
	local provider = Library.IconProvider
	if provider and provider.Paint then
		schedulePaint(image, function()
			local ok, painted = pcall(provider.Paint, image, kind)
			if ok and painted and image.Parent then tween(image, Easing.Slow, { ImageTransparency = 0 }) end
		end)
	end
	return image
end

local function wordmark(parent, y, width)
	width = width or 164
	local mark = create("ImageLabel", {
		Name = "Affection",
		AnchorPoint = center,
		BackgroundTransparency = 1,
		Image = "rbxassetid://111980683530475",
		ScaleType = Enum.ScaleType.Fit,
		Position = rect(0.5, 0, 0, y),
		Size = xy(width, math.floor(width * 59 / 164 + 0.5)),
		Parent = parent,
	})
	-- Render a single wordmark, including on clients that never signal IsLoaded.
	local fallback
	local function sync()
		if not mark.Parent then return end
		if mark.IsLoaded then
			if fallback then fallback.Visible = false end
			mark.Visible = true
		elseif fallback then
			mark.Visible = false
			fallback.Visible = true
		end
	end
	mark:GetPropertyChangedSignal("IsLoaded"):Connect(sync)
	task.delay(2.4, function()
		if not mark.Parent or mark.IsLoaded then return end
		fallback = caption(parent, "affection", math.floor(width * 0.193), grey(252),
			mark.Position, xy(width + 16, 46), middle, Enum.FontWeight.SemiBold)
		fallback.AnchorPoint = center
		sync()
	end)
	return mark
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
			assert(game:GetService("AssetService").CreateEditableImage)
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
	table.insert(self.Elements, element)
	registerElement(self.Window, element)
	self:_measure()
	return element
end

function Section:_row(options, height)
	options = options or {}
	self._order = self._order + 1
	height = height or 46
	local row = frame(self.Body, options.Name or "Row", xy(0, 0), rect(1, 0, 0, height))
	row.LayoutOrder = self._order
	local hover = frame(row, "Hover", xy(2, 0), rect(1, -4, 1, 0), Palette.SurfaceRaised, 10, 0)
	hover.BackgroundTransparency = 1
	local y = options.Description and -9 or 0
	local title = caption(row, options.Name or "", options.TitleSize or 17, Palette.Text,
		rect(0, 12, 0.5, y - 12), rect(1, -(options.Reserve or 164), 0, 24))
	title.Name = "Title"
	local description
	if options.Description then
		description = caption(row, options.Description, 13, Palette.Muted,
			rect(0, 12, 0.5, 3), rect(1, -(options.Reserve or 164), 0, 19))
		description.Name = "Description"
	end
	row.MouseEnter:Connect(function()
		tween(hover, Easing.Hover, { BackgroundTransparency = options.NoHover and 1 or 0.44 })
		tween(title, Easing.Hover, { TextColor3 = Palette.White })
	end)
	row.MouseLeave:Connect(function()
		tween(hover, Easing.Hover, { BackgroundTransparency = 1 })
		tween(title, Easing.Hover, { TextColor3 = Palette.Text })
	end)
	return row, title, hover, description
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
	local config = table.clone(options)
	config.Reserve = options.Reserve or (options.OnSettings and 112 or 83)
	local row = self:_row(config, options.Height or (options.Description and 58 or 45))
	local initial = options.CurrentValue
	if initial == nil then initial = options.Default end
	local element
	local paint, track, knob = switch(row, rect(1, -12, 0.5, 0), initial == true, function(v)
		element:Set(v)
	end)
	element = self:_mount({
		Type = "Toggle",
		Root = row,
		Track = track,
		Knob = knob,
		Options = options,
		Flag = options.Flag,
		Value = initial == true,
		Set = function(target, value, silent)
			value = value == true
			self:_setFlag(target, value)
			paint(value)
			if not silent then safe(options.Callback, value, target) end
			return value
		end,
		Get = function(target) return target.Value end,
		GetSaveValue = function(target) return target.Value end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	local zone = hit(row, "Toggle", xy(0, 0), rect(1, options.OnSettings and -94 or -56, 1, 0))
	zone.Activated:Connect(function() element:Set(not element.Value) end)
	if options.OnSettings then
		local _, cog = iconButton(row, "settings", rect(1, -77, 0.5, 0), 16, function()
			safe(options.OnSettings, element)
		end)
		cog.ImageTransparency = UserInputService.TouchEnabled and 0.4 or 1
		row.MouseEnter:Connect(function() tween(cog, Easing.Smooth, { ImageTransparency = 0, Rotation = 42 }) end)
		row.MouseLeave:Connect(function() tween(cog, Easing.Smooth, { ImageTransparency = UserInputService.TouchEnabled and 0.4 or 1, Rotation = 0 }) end)
	end
	return element
end

function Section:CreateButton(options)
	options = options or {}
	local name = options.Name or options.Label or options.ButtonText or "Open"
	local full = options.FullWidth or not options.ButtonText
	local config = table.clone(options)
	if full then
		config.Name, config.Description, config.NoHover = "", nil, true
	end
	local row = self:_row(config, options.Height or (options.Description and not full and 58 or 46))
	local width = options.Width or 114
	local size = full and rect(1, -24, 0, 37) or xy(width, 32)
	local pos = full and rect(0, 12, 0.5, -18.5) or rect(1, -width - 12, 0.5, -16)
	local element
	local button, title = actionButton(row, options.ButtonText or name, options.Icon, options.Primary, pos, size, function()
		element:Invoke()
	end)
	element = self:_mount({
		Type = "Button",
		Root = row,
		Button = button,
		Title = title,
		Options = options,
		Invoke = function(target, ...)
			safe(options.Callback, ...)
			return target
		end,
		Set = function(target) return target:Invoke() end,
		SetTitle = function(_, value) setTextAnimated(title, value) end,
		GetSaveValue = function() return nil end,
	})
	return element
end

-- A first-order response evaluated once per frame. A mouse event only changes
-- the destination. Responding to 1000 Hz mice does not allocate 1000 tweens.
local function follow(window, node, initial, render)
	local current, goal = initial, initial
	local clock
	local function stop()
		if clock then clock:Disconnect() end
		clock = nil
	end
	node.Destroying:Connect(stop)
	local function tick(dt)
		current = current + (goal - current) * (1 - math.exp(-32 * dt))
		if math.abs(current - goal) < 0.0004 or not window.MotionEnabled then
			current = goal
			stop()
		end
		render(current)
	end
	return function(value, instant)
		goal = value
		if instant or not window.MotionEnabled then
			stop()
			current = goal
			render(current)
		elseif not clock then
			clock = RunService.RenderStepped:Connect(tick)
		end
	end
end

local function buildSlider(section, options, dual)
	local range = options.Range or { options.Min or 0, options.Max or 100 }
	local a, b = tonumber(range[1]) or 0, tonumber(range[2]) or 100
	local minimum, maximum = math.min(a, b), math.max(a, b)
	local increment = math.abs(tonumber(options.Increment) or 1)
	local decimals = options.Decimals or (increment < 1 and 2 or 0)
	local window = section.Window
	local config = table.clone(options)
	config.Reserve = dual and 147 or 104
	local height = options.Height or (options.Description and 82 or 57)
	local row, title, _, description = section:_row(config, height)
	title.Position = xy(12, 5)
	if description then description.Position = xy(12, 28) end
	local readout = caption(row, "", 15, Palette.Subtext, rect(1, -145, 0, 6), xy(133, 23), alignRight)
	local track = frame(row, "Track", rect(0, 12, 1, -16), rect(1, -24, 0, 7), Palette.Field, 12)
	track.AnchorPoint = Vector2.new(0, 0.5)
	local fill = frame(track, "Value", xy(0, 0), rect(0, 0, 1, 0), Palette.White, 12)
	local left, right
	if dual then
		left = frame(track, "Minimum", xy(0, 0), xy(12, 12), Palette.White, 8, 2)
		right = frame(track, "Maximum", xy(0, 0), xy(12, 12), Palette.White, 8, 2)
		left.AnchorPoint, right.AnchorPoint = center, center
	end
	local zone = hit(row, "Scrub", rect(0, 6, 1, -34), rect(1, -12, 0, 34))
	local function snap(x)
		x = clamp(tonumber(x) or minimum, minimum, maximum)
		if x == maximum or increment == 0 then return x end
		return clamp(minimum + roundTo(x - minimum, increment), minimum, maximum)
	end
	local function fraction(n)
		return maximum == minimum and 0 or (n - minimum) / (maximum - minimum)
	end
	local function format(n)
		return formattedValue(options.Format, n, formatNumber(n, decimals) .. (options.Suffix or ""))
	end
	local low, high = minimum, maximum
	local initial = options.CurrentValue or options.Default
	if dual then
		local values = type(initial) == "table" and initial or {}
		low = snap(options.CurrentMin or values[1] or minimum)
		high = snap(options.CurrentMax or values[2] or maximum)
		if high < low then low, high = high, low end
	else
		high = snap(initial or minimum)
	end
	local isHover, dragging = false, nil
	local function expand()
		local open = dragging or isHover
		tween(track, Easing.Smooth, {
			Size = rect(1, -24, 0, open and (dual and 12 or 19) or 7),
			BackgroundColor3 = open and Palette.FieldHover or Palette.Field,
		})
		tween(readout, Easing.Hover, { TextColor3 = open and Palette.White or Palette.Subtext })
		if dual then
			local size = open and 18 or 12
			tween(left, Easing.Smooth, { Size = xy(size, size) })
			tween(right, Easing.Smooth, { Size = xy(size, size) })
		end
	end
	local displayedLow, displayedHigh = fraction(low), fraction(high)
	local function updateBar()
		fill.Position = rect(displayedLow, 0, 0, 0)
		fill.Size = rect(math.max(0, displayedHigh - displayedLow), 0, 1, 0)
		if dual then
			left.Position = rect(displayedLow, 0, 0.5, 0)
			right.Position = rect(displayedHigh, 0, 0.5, 0)
		end
	end
	local glideLow = follow(window, row, displayedLow, function(t) displayedLow = t updateBar() end)
	local glideHigh = follow(window, row, displayedHigh, function(t) displayedHigh = t updateBar() end)
	local function paint(instant)
		glideLow(fraction(low), instant)
		glideHigh(fraction(high), instant)
		readout.Text = dual and (format(low) .. "  –  " .. format(high)) or format(high)
	end
	local function value()
		if dual then return { low, high } end
		return high
	end
	local element = section:_mount({
		Type = dual and "RangeSlider" or "Slider",
		Options = options,
		Flag = options.Flag,
		Root = row,
		ValueLabel = readout,
		Track = track,
		Fill = fill,
		Min = minimum,
		Max = maximum,
		Increment = increment,
		LeftKnob = left,
		RightKnob = right,
		Value = value(),
		Set = function(target, first, second, silent)
			if dual then
				if type(first) == "table" then
					if type(second) == "boolean" then silent = second end
					first, second = first[1], first[2]
				end
				low, high = snap(first or low), snap(second or high)
				if high < low then low, high = high, low end
			else
				high, silent = snap(first), second
			end
			section:_setFlag(target, value())
			paint(false)
			if not silent then
				if dual then safe(options.Callback, low, high, target)
				else safe(options.Callback, high, target) end
			end
			return value()
		end,
		Get = value,
		GetSaveValue = value,
		LoadSaveValue = function(target, nextValue, silent) return target:Set(nextValue, silent) end,
	})
	local dragStart, dragLength
	local function pointer(p)
		local t = clamp((p.X - (dragStart or track.AbsolutePosition.X)) / math.max(dragLength or track.AbsoluteSize.X, 1), 0, 1)
		return snap(minimum + t * (maximum - minimum))
	end
	local function move(p)
		local n = pointer(p)
		if dragging == "both" and n ~= low then dragging = n < low and "left" or "right" end
		if not dual then
			if n ~= high then element:Set(n) end
		elseif dragging == "left" then
			if n ~= low then element:Set(math.min(high, n), high) end
		elseif n ~= high then
			element:Set(low, math.max(low, n))
		end
	end
	row.MouseEnter:Connect(function() isHover = true expand() end)
	row.MouseLeave:Connect(function() isHover = false expand() end)
	dragOn(zone, function(p)
		-- A zoom slider changes its own screen-space width during a drag.
		-- Sample in the frame that was visible at pointer down.
		dragStart, dragLength = track.AbsolutePosition.X, track.AbsoluteSize.X
		element.Dragging = true
		local n = pointer(p)
		dragging = dual and (low == high and "both" or (math.abs(n - low) < math.abs(n - high) and "left" or "right")) or "right"
		expand()
		move(p)
	end, move, function(cancelled)
		element.Dragging = false
		dragging, dragStart, dragLength = nil, nil, nil
		if cancelled then return end
		expand()
		safe(options.OnCommit, value(), element)
	end)
	paint(true)
	return element
end

function Section:CreateSlider(options)
	return buildSlider(self, options or {}, false)
end

function Section:CreateRangeSlider(options)
	return buildSlider(self, options or {}, true)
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
	local valueLabel = create("TextBox", {
		Name = "Amount",
		Text = "",
		TextSize = 14,
		TextColor3 = Palette.Text,
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = holder,
	})
	setFont(valueLabel, Enum.FontWeight.Medium)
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
	local function stepper(button, direction)
		local downAt, lastStep, repeated
		local function step()
			local candidate = normalizeNumber(element.Value + direction * increment, minimum, maximum, increment)
			if candidate ~= element.Value then element:Set(candidate) end
		end
		local function stop()
			if lastStep then lastStep:Disconnect() end
			lastStep = nil
			tween(button, Easing.Hover, { TextSize = 18, TextColor3 = Palette.Subtext })
		end
		button.MouseEnter:Connect(function()
			tween(button, Easing.Hover, { TextColor3 = Palette.White })
		end)
		button.MouseButton1Down:Connect(function()
			stop()
			downAt, repeated = os.clock(), false
			local nextAt = downAt + 0.41
			tween(button, Easing.Fast, { TextSize = 15, TextColor3 = Palette.White })
			lastStep = RunService.RenderStepped:Connect(function()
				local now = os.clock()
				if not self.Window.Visible or self.Window.ActiveTab ~= self.Tab or self.Window._onboarding then
					stop()
				elseif now >= nextAt then
					repeated = true
					step()
					nextAt = now + (now - downAt > 1.3 and 0.055 or 0.112)
				end
			end)
		end)
		button.MouseButton1Up:Connect(stop)
		button.MouseLeave:Connect(stop)
		button.Activated:Connect(function()
			stop()
			if not repeated then step() end
			repeated = false
		end)
		button.Destroying:Connect(function()
			if lastStep then lastStep:Disconnect() end
		end)
	end
	stepper(minus, -1)
	stepper(plus, 1)
	valueLabel.Focused:Connect(function()
		valueLabel.Text = formatNumber(element.Value, options.Decimals or (increment < 1 and 2 or 0))
		tween(holder, Easing.Hover, { BackgroundColor3 = Palette.FieldHover })
	end)
	valueLabel.FocusLost:Connect(function()
		local raw = valueLabel.Text:gsub(",", ".")
		local number = tonumber(raw)
		local valid = number and number == number and math.abs(number) < math.huge
		element:Set(valid and number or element.Value, not valid or number == element.Value)
		tween(holder, Easing.Hover, { BackgroundColor3 = Palette.Field })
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
		TextSize = options.TextSize or 13,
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
		Text = keyCaption(options.CurrentValue or options.Default),
		TextColor3 = Palette.Subtext,
		TextSize = 14,
		Size = UDim2.fromOffset(width, 30),
		Position = UDim2.new(1, -width - 13, 0.5, -15),
		ZIndex = 3,
		Parent = row,
	})
	setFont(chip, Enum.FontWeight.Medium)
	addCorner(chip, 9)
	local value = tostring(options.CurrentValue or options.Default or "None")
	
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
			chip.Text = keyCaption(value)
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
	chip.Activated:Connect(function()
		self.Window:_listenKey(chip, value, function(name)
			element:Set(name)
			safe(options.OnBind, normalizeKeyCode(name), element)
		end)
	end)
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
	local valueLabel = textLabel(row, "", 14, Palette.Subtext, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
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
		window._popupAnchor = nil
		safe(window._popupReset)
		window._popupReset = nil
	end
end

local function popoverPoint(window, anchor, width, height)
	local scale = window.Scale.Scale
	local origin = window.PopupLayer.AbsolutePosition
	local x = (anchor.AbsolutePosition.X - origin.X + anchor.AbsoluteSize.X) / scale - width
	local y = (anchor.AbsolutePosition.Y - origin.Y) / scale
	local below = y + anchor.AbsoluteSize.Y / scale + 7
	local top = below + height > window.LayoutHeight - 10 and y - height - 7 or below
	return xy(clamp(x, 10, window.LayoutWidth - width - 10), clamp(top, 10, window.LayoutHeight - height - 10))
end

local function dropdown(section, options, many)
	local w = section.Window
	local items = options.Options or options.Values or {}
	local width = options.Width or 136
	local config = table.clone(options)
	config.Reserve = width + 34
	local row = section:_row(config, options.Height or 46)
	local button = hit(row, "Select", rect(1, -width - 12, 0.5, -16), xy(width, 32))
	button.BackgroundColor3, button.BackgroundTransparency = Palette.Field, 0
	addCorner(button, 9)
	local label = caption(button, "", 14, Palette.Text, xy(11, 0), rect(1, -35, 1, 0))
	local arrow = iconAt(button, "chevron-down", 15, rect(1, -15, 0.5, 0), Palette.Muted)
	local menu, selected
	local function normal(input)
		if not many then return input end
		local out = {}
		for _, option in ipairs(items) do
			if type(input) == "table" and table.find(input, option) then table.insert(out, option) end
		end
		return out
	end
	selected = normal(options.CurrentValue or options.Default or (many and {} or items[1]))
	local function update()
		local display = many and table.concat(selected, ", ") or tostring(selected or "")
		if many and #selected > 1 then
			if #selected == #items then
				display = options.AllText or "All selected"
			else
				display = string.format("%d selected", #selected)
			end
		end
		label.Text = display ~= "" and display or options.Placeholder or "Select"
	end
	local element = section:_mount({
		Type = many and "MultiDropdown" or "Dropdown",
		Root = row,
		Button = button,
		Label = label,
		Options = options,
		Flag = options.Flag,
		Value = selected,
		Get = function() return clone(selected) end,
		GetSaveValue = function() return clone(selected) end,
		Set = function(target, value, silent)
			selected = normal(value)
			section:_setFlag(target, clone(selected))
			update()
			if not silent then safe(options.Callback, clone(selected), target) end
			return clone(selected)
		end,
		SetOptions = function(target, nextOptions)
			if menu and menu.Parent then closePopup(w, menu) end
			items = nextOptions
			options.Options = nextOptions
			if not many and not table.find(items, selected) then selected = items[1] end
			target:Set(selected, true)
		end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	local function open()
		if menu and w._popup == menu then closePopup(w, menu) return end
		if w._popup then closePopup(w, w._popup) end
		local height = math.min(249, math.max(45, #items * 35 + 10))
		local anchor = popoverPoint(w, button, width, height)
		menu = create("CanvasGroup", {
			BackgroundColor3 = Palette.SurfaceRaised,
			GroupTransparency = 1,
			Position = anchor,
			Size = xy(width, height),
			ZIndex = 95,
			Parent = w.PopupLayer,
		})
		addCorner(menu, 12)
		w._popup, w._popupAnchor = menu, button
		w._popupReset = function() tween(arrow, Easing.Hover, { Rotation = 0 }) end
		tween(arrow, Easing.Smooth, { Rotation = 180 })
		local scroll = create("ScrollingFrame", {
			BackgroundTransparency = 1,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = Palette.Faint,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Size = rect(1, -10, 1, -10),
			Position = xy(5, 5),
			CanvasSize = xy(0, #items * 35),
			Parent = menu,
		})
		local ticks = {}
		local function chosen(item)
			return many and table.find(selected, item) ~= nil or selected == item
		end
		for i, item in ipairs(items) do
			local option = hit(scroll, tostring(item), xy(0, (i - 1) * 35), rect(1, -2, 0, 34))
			option.BackgroundColor3 = Palette.FieldHover
			addCorner(option, 8)
			caption(option, tostring(item), 13, Palette.Text, xy(7, 0), rect(1, -27, 1, 0))
			local tick = iconAt(option, "check", 13, rect(1, -12, 0.5, 0), Palette.Text)
			tick.ImageTransparency = chosen(item) and 0 or 1
			ticks[item] = tick
			option.MouseEnter:Connect(function() tween(option, Easing.Fast, { BackgroundTransparency = 0 }) end)
			option.MouseLeave:Connect(function() tween(option, Easing.Fast, { BackgroundTransparency = 1 }) end)
			option.Activated:Connect(function()
				if many then
					local nextValue = clone(selected)
					local at = table.find(nextValue, item)
					if at then table.remove(nextValue, at) else table.insert(nextValue, item) end
					element:Set(nextValue)
					tween(tick, Easing.Hover, { ImageTransparency = chosen(item) and 0 or 1 })
				else
					element:Set(item)
					closePopup(w, menu)
				end
			end)
		end
		tween(menu, Easing.Hover, { GroupTransparency = 0 })
	end
	button.Activated:Connect(open)
	button.MouseEnter:Connect(function() tween(button, Easing.Hover, { BackgroundColor3 = Palette.FieldHover }) end)
	button.MouseLeave:Connect(function() tween(button, Easing.Hover, { BackgroundColor3 = Palette.Field }) end)
	update()
	return element
end

function Section:CreateDropdown(options)
	return dropdown(self, options or {}, false)
end

function Section:CreateMultiDropdown(options)
	return dropdown(self, options or {}, true)
end

Section.CreateSelector = Section.CreateDropdown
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
	preview:SetAttribute("KeepColors", true)
	local hexReadout = caption(row, colorToHex(preview.BackgroundColor3), 13, Palette.Muted, rect(1, -138, 0.5, -12), xy(80, 24), alignRight)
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
			hexReadout.Text = colorToHex(value)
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
		popup = create("CanvasGroup", {
			BackgroundColor3 = Palette.SurfaceRaised,
			GroupTransparency = 1,
			Position = popoverPoint(self.Window, preview, 202, 222),
			Size = UDim2.fromOffset(202, 222),
			ZIndex = 90,
			Parent = popupLayer,
		})
		addCorner(popup, 12)
		addPadding(popup, 12, 12, 12, 12)
		self.Window._popup = popup
		self.Window._popupAnchor = preview
		local hue, saturation, brightness = rgbToHsv(value)
		local map = create("Frame", {
			BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
			Size = UDim2.new(1, 0, 0, 130),
			Parent = popup,
		})
		addCorner(map, 9)
		local white = frame(map, "White", xy(0, 0), fillParent, grey(255), 9)
		local whiteGradient = addGradient(white, ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1)), NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }), 0)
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
			TextSize = 14,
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
			TextSize = 14,
			Size = UDim2.fromOffset(58, 29),
			Position = UDim2.new(1, -58, 1, -29),
			Parent = popup,
		})
		setFont(close, Enum.FontWeight.Medium)
		addCorner(close, 8)
		local function update()
			local color = Color3.fromHSV(hue, saturation, brightness)
			preview.BackgroundColor3 = color
			tween(marker, Easing.Fast, { Position = UDim2.new(saturation, 0, 1 - brightness, 0) })
			tween(hueMarker, Easing.Fast, { Position = UDim2.new(hue, 0, 0.5, 0) })
			hex.Text = colorToHex(color)
			element:Set(color)
		end
		local function dragMap(p)
			saturation = clamp((p.X - map.AbsolutePosition.X) / math.max(1, map.AbsoluteSize.X), 0, 1)
			brightness = 1 - clamp((p.Y - map.AbsolutePosition.Y) / math.max(1, map.AbsoluteSize.Y), 0, 1)
			update()
		end
		local function dragHue(p)
			hue = clamp((p.X - hueBar.AbsolutePosition.X) / math.max(1, hueBar.AbsoluteSize.X), 0, 1)
			map.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
			update()
		end
		local sv = hit(map, "Saturation", xy(0, 0), fillParent, 8)
		local hueHit = hit(hueBar, "Hue", xy(0, -6), rect(1, 0, 1, 12), 8)
		dragOn(sv, dragMap, dragMap)
		dragOn(hueHit, dragHue, dragHue)

		hex.FocusLost:Connect(function()
			local nextColor = unpackColor(hex.Text, value)
			hue, saturation, brightness = rgbToHsv(nextColor)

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
			TextSize = 13,
			Size = UDim2.fromOffset(56, 30),
			Parent = holder,
		})
		setFont(box, Enum.FontWeight.Regular)
		addCorner(box, 8)

		local axisLabel = textLabel(box, axis, 9, Palette.Muted, Enum.FontWeight.Medium, Enum.TextXAlignment.Left)
		axisLabel.Size = UDim2.fromOffset(10, 30)
		axisLabel.Position = UDim2.fromOffset(-10, 0)
		addPadding(box, 15, 6, 0, 0)
		box.TextXAlignment = Enum.TextXAlignment.Right
		axisLabel.ZIndex = 3
		box:GetPropertyChangedSignal("Text"):Connect(function()
			local number = tonumber((box.Text:gsub(",", ".")))
			if number and number == number and math.abs(number) <= 100000 then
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
			local n = tonumber((boxes[axis].Text:gsub(",", ".")))
			if n and n == n and math.abs(n) <= 100000 then current[axis] = n end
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
				tween(button, Easing.Hover, { BackgroundTransparency = option == value and 0 or 1, BackgroundColor3 = Palette.White, TextColor3 = option == value and Palette.Black or Palette.Muted })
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
			TextSize = 13,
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
	local numberWidth = options.NumberWidth or 72
	local element
	local paint, track, knob = switch(row, rect(1, -numberWidth - 27, 0.5, 0), options.Enabled ~= false, function(on)
		element:Set(on)
	end)
	local number = create("TextBox", {
		BackgroundColor3 = Palette.Field,
		ClearTextOnFocus = false,
		TextColor3 = Palette.Text,
		TextSize = 14,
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
	element = self:_mount({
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
			paint(enabled)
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
	local height = options.Height or 185
	local row, title, hover = self:_row({ Name = options.Name, NoHover = true }, height)
	title.Position, title.Size = xy(12, 0), rect(1, -24, 0, 32)
	local top = options.Name and 36 or 4
	local list = create("ScrollingFrame", {
		Active = true,
		BackgroundTransparency = 1,
		CanvasSize = xy(0, 0),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarImageColor3 = Palette.Muted,
		ScrollBarImageTransparency = 0.62,
		ScrollBarThickness = 2,
		Size = rect(1, -6, 1, -top - 4),
		Position = xy(3, top),
		Parent = row,
	})
	local items = clone(options.Items or {})
	local cells = {}
	local query = ""
	local element
	local empty = caption(list, "No objects", 15, Palette.Muted, xy(0, 0), fillParent, middle)
	local function label(item)
		if type(item) == "table" then return tostring(item.Name or item.Label or item.Id or "Object") end
		return tostring(item)
	end
	local function arrange(instant)
		local y = 0
		for i, cell in ipairs(cells) do
			local show = string.find(label(items[i]):lower(), query, 1, true) ~= nil
			cell.Visible = show
			if show then
				tween(cell, instant and Easing.Immediate or Easing.Smooth, { Position = xy(0, y) })
				y = y + 41
			end
		end
		if options.CountLabel then
			local count = math.floor(y / 41)
			local captionText = query == "" and tostring(#items) or tostring(count) .. " / " .. tostring(#items)
			setTextAnimated(options.CountLabel, captionText)
		end
		empty.Visible = y == 0
		empty.Text = query == "" and "No objects" or "No matches"
		list.CanvasSize = xy(0, y)
	end
	local function insert(item, initial)
		local line = frame(list, label(item), xy(0, #cells * 41), rect(1, -5, 0, 39), Palette.Field, 9)
		line.BackgroundTransparency = 1
		table.insert(cells, line)
		local name = caption(line, label(item), 16, Palette.Subtext, xy(10, 0), rect(1, -56, 1, 0))
		local remove = iconButton(line, "x", rect(1, -19, 0.5, 0), 15, function()
			local index = table.find(cells, line)
			if index then element:RemoveAt(index) end
		end)
		line.MouseEnter:Connect(function()
			tween(line, Easing.Hover, { BackgroundTransparency = 0.37 })
			tween(name, Easing.Hover, { TextColor3 = Palette.White })
		end)
		line.MouseLeave:Connect(function()
			tween(line, Easing.Hover, { BackgroundTransparency = 1 })
			tween(name, Easing.Hover, { TextColor3 = Palette.Subtext })
		end)
		local choose = hit(line, "Choose", xy(0, 0), rect(1, -38, 1, 0))
		choose.Activated:Connect(function() safe(options.OnSelect, item, element) end)
		if not initial then
			name.TextTransparency = 1
			tween(name, Easing.Smooth, { TextTransparency = 0 })
		end
	end
	element = self:_mount({
		Type = "ObjectList",
		Root = row,
		List = list,
		Name = options.Name or self.Name,
		Options = options,
		Flag = options.Flag,
		Value = items,
		Set = function(target, values, silent)
			for _, cell in ipairs(cells) do cell:Destroy() end
			cells, items = {}, clone(values or {})
			for _, item in ipairs(items) do insert(item, true) end
			arrange(true)
			self:_setFlag(target, items)
			if not silent then safe(options.Callback, clone(items), target) end
		end,
		Filter = function(_, text)
			query = string.lower(tostring(text or ""))
			list.CanvasPosition = Vector2.zero
			arrange(false)
		end,
		Add = function(target, item)
			table.insert(items, clone(item))
			insert(item, false)
			arrange(false)
			tween(list, Easing.Smooth, { CanvasPosition = Vector2.new(0, math.max(0, list.CanvasSize.Y.Offset - row.Size.Y.Offset + 23)) })
			safe(options.OnAdd, item, target)
			safe(options.Callback, clone(items), target)
		end,
		RemoveAt = function(target, index)
			if not cells[index] then return false end
			local removed = table.remove(items, index)
			local old = table.remove(cells, index)
			old:Destroy()
			arrange(false)
			safe(options.OnRemove, removed, target)
			safe(options.Callback, clone(items), target)
			return true
		end,
		Remove = function(target, item)
			for i, old in ipairs(items) do
				if label(old) == label(item) then return target:RemoveAt(i) end
			end
			return false
		end,
		Sort = function(target)
			local sorted = clone(items)
			table.sort(sorted, function(a, b) return label(a):lower() < label(b):lower() end)
			target:Set(sorted)
		end,
		Clear = function(target) return target:Set({}) end,
		Get = function() return clone(items) end,
		GetSaveValue = function() return clone(items) end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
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

local function mannequin()
	local model = Instance.new("Model")
	model.Name = "Classic"
	local function piece(name, size, pos, color)
		return create("Part", {
			Name = name,
			Size = size,
			CFrame = CFrame.new(pos),
			Anchored = true,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
			CastShadow = false,
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end
	local v = Vector3.new
	local head = piece("Head", v(1.25, 1.25, 1.25), v(0, 1.65, 0), grey(229))
	create("SpecialMesh", { MeshType = Enum.MeshType.Head, Scale = v(1.1, 1, 1.1), Parent = head })
	local body = piece("Torso", v(2, 2, 1), v(0, 0, 0), grey(114))
	model.PrimaryPart = body
	for _, side in ipairs({ -1, 1 }) do
		local prefix = side < 0 and "Right" or "Left"
		piece(prefix .. " Arm", v(0.99, 2, 1), v(side * 1.51, 0, 0), grey(203))
		piece(prefix .. " Leg", v(0.99, 2, 1), v(side * 0.506, -2, 0), grey(69))
		local eye = piece("Eye", v(0.085, 0.14, 0.048), v(side * 0.18, 1.75, -0.65), grey(27))
		eye.Shape = Enum.PartType.Ball
	end
	for i = -5, 5 do
		local x = i / 5
		local bit = piece("Smile", v(0.066, 0.041, 0.043), v(x * 0.23, 1.45 + x * x * 0.09, -0.68 + x * x * 0.045), grey(27))
		bit.CFrame = bit.CFrame * CFrame.Angles(0, 0, x * 0.64)
	end
	return model
end

local function stageViewport(section, options, overlay)
	options = options or {}
	section._order = section._order + 1
	local row = frame(section.Body, "Stage", xy(0, 0), rect(1, 0, 0, options.Height or 365))
	row.LayoutOrder = section._order
	local art = lightStudy(row, "stage", 14)
	local viewport = create("ViewportFrame", {
		Ambient = grey(161),
		LightColor = grey(250),
		LightDirection = Vector3.new(0.65, -0.92, 0.65),
		BackgroundTransparency = 1,
		Size = fillParent,
		Parent = row,
	})
	local world = create("WorldModel", { Name = "Stage", Parent = viewport })
	local camera = create("Camera", { FieldOfView = options.FieldOfView or 28, Parent = viewport })
	viewport.CurrentCamera = camera
	local overlayRoot = frame(row, "Guides", xy(0, 0), fillParent, nil, nil, 2)
	overlayRoot.ClipsDescendants = true
	local bounds = frame(overlayRoot, "Bounds", xy(0, 0), fillParent)
	local lines = {}
	for i = 0, 3 do
		local x, y = i % 2, math.floor(i / 2)
		for j = 1, 2 do
			local line = frame(bounds, "Corner", rect(x, 0, y, 0), xy(0, 0), Palette.White, 2)
			line.AnchorPoint = Vector2.new(x, y)
			table.insert(lines, line)
		end
	end
	local name = caption(bounds, options.PreviewName or "Player", 14, Palette.White,
		rect(0.5, -118, 0, -27), xy(236, 21), middle, medium)
	local distance = caption(bounds, options.DistanceText or "24 studs", 13, Palette.Subtext,
		rect(0.5, -100, 1, 8), xy(200, 21), middle)
	local health = frame(bounds, "Health", xy(-10, 0), rect(0, 3, 1, 0), grey(56), 3)
	local hp = frame(health, "Amount", UDim2.fromScale(0, 1), rect(1, 0, 0.8, 0), grey(239), 3)
	hp.AnchorPoint = Vector2.new(0, 1)
	local hitbox = create("Part", {
		Name = "Guide",
		Anchored = true,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
		Parent = world,
	})
	local state = {
		Box = overlay,
		Name = overlay,
		Distance = overlay,
		Health = overlay,
		HealthValue = 80,
		Style = "Corners",
		Color = grey(243),
		Opacity = 0.93,
		Hitbox = false,
		Part = "Torso",
		Expansion = 0.2,
		Offset = { X = 0, Y = 0, Z = 0 },
		AutoRotate = options.AutoRotate == true,
		Zoom = 1,
		Light = 1,
	}
	local model, pivot, size
	local cameraZoom = 1
	local pad, desiredPad = 0, 0
	local yaw, pitch = math.rad(-14), 0.065
	local desiredYaw, desiredPitch = yaw, pitch
	local active, moving = true, false
	local initial, startYaw, startPitch
	local element
	local original = {}
	local function loadModel(input)
		local copy
		if typeof(input) == "Instance" and input:IsA("Model") then
			pcall(function() copy = input:Clone() end)
		end
		if copy and not copy:FindFirstChildWhichIsA("BasePart", true) then copy:Destroy() copy = nil end
		copy = copy or mannequin()
		prepareViewportModel(copy)
		if model then model:Destroy() end
		model = copy
		model.Parent = world
		pivot, size = model:GetBoundingBox()
		original = {}
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") then original[part] = part.Color end
		end
		if element then element.Model = model end
	end
	local function placeHitbox(timing)
		local part = model:FindFirstChild(state.Part, true)
		if not part or not part:IsA("BasePart") then
			part = model:FindFirstChild("UpperTorso") or model.PrimaryPart
		end
		local pos = state.Offset
		local d = math.max(0, state.Expansion)
		local offset = Vector3.new(pos.X or 0, pos.Y or 0, pos.Z or 0)
		tween(hitbox, timing, {
			CFrame = (part and part.CFrame or pivot) * CFrame.new(offset),
			Size = (part and part.Size or size) + Vector3.new(d, d, d) * 2,
		})
		local distance = math.sqrt(offset.X * offset.X + offset.Y * offset.Y + offset.Z * offset.Z)
		desiredPad = state.Hitbox and math.max(0, distance - 0.25) * 2 or 0
	end
	-- Project the actual eight model bounds into the ViewportFrame. No dependence
	-- on workspace.CurrentCamera, other players or local screen resolution.
	local function draw()
		local width, height = viewport.AbsoluteSize.X, viewport.AbsoluteSize.Y
		if width < 1 or height < 1 then return end
		local aspect = width / height
		local lens = math.tan(math.rad(camera.FieldOfView * 0.5))
		local extent = math.max(size.Y + pad, (size.X + pad) / aspect, 0.5)
		local radius = extent / (1.29 * lens * cameraZoom) + size.Z * 0.5
		local rotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
		local look = pivot.Position
		local pos = look + rotation:VectorToWorldSpace(Vector3.new(0, 0, -radius))
		camera.CFrame = CFrame.lookAt(pos, look)
		if not overlay then return end
		local x0, x1, y0, y1 = 1, 0, 1, 0
		local projection = camera.CFrame:ToObjectSpace(pivot)
		for i = 0, 7 do
			local sx, sy, sz = i % 2 - 0.5, math.floor(i / 2) % 2 - 0.5, math.floor(i / 4) - 0.5
			local p = projection:PointToWorldSpace(Vector3.new(sx * size.X, sy * size.Y, sz * size.Z))
			local z = math.max(0.01, -p.Z * 2 * lens)
			local x, y = 0.5 + p.X / (z * aspect), 0.5 - p.Y / z
			x0, x1, y0, y1 = math.min(x, x0), math.max(x, x1), math.min(y, y0), math.max(y, y1)
		end
		bounds.Position = rect(x0, -9, y0, -7)
		bounds.Size = rect(x1 - x0, 18, y1 - y0, 14)
	end
	local function paint(instant)
		local timing = instant and Easing.Immediate or Easing.Hover
		local color = unpackColor(state.Color, grey(245))
		local alpha = clamp(1 - state.Opacity, 0, 1)
		local full = state.Style == "Full"
		for index, line in ipairs(lines) do
			local length = full and 0.505 or 0
			local stop = full and 0 or 15
			local extent = index % 2 == 1 and rect(length, stop, 0, 2) or rect(0, 2, length, stop)
			tween(line, timing, {
				Size = extent,
				BackgroundTransparency = state.Box and alpha or 1,
				BackgroundColor3 = color,
			})
		end
		tween(name, timing, { TextColor3 = color, TextTransparency = state.Name and alpha or 1 })
		tween(distance, timing, { TextTransparency = state.Distance and alpha or 1 })
		tween(health, timing, { BackgroundTransparency = state.Health and (alpha + (1 - alpha) * 0.2) or 1 })
		tween(hp, timing, {
			Size = rect(1, 0, clamp(state.HealthValue / 100, 0, 1), 0),
			BackgroundTransparency = state.Health and alpha or 1,
			BackgroundColor3 = color,
		})
		if state.PreviewName then setTextAnimated(name, state.PreviewName, { transparency = state.Name and alpha or 1 }) end
		if state.DistanceText then setTextAnimated(distance, state.DistanceText, { transparency = state.Distance and alpha or 1 }) end
		tween(hitbox, timing, { Transparency = state.Hitbox and 0.56 or 1, Color = color })
		tween(viewport, timing, { Ambient = grey(clamp(math.floor(state.Light * 161), 20, 255)) })
		for part, originalColor in pairs(original) do
			tween(part, timing, { Color = state.Tint and originalColor:Lerp(state.TintColor or color, 0.38) or originalColor })
		end
		placeHitbox(timing)
		draw()
	end
	loadModel(options.Model)
	local zone = hit(row, "Rotate", xy(0, 0), fillParent, 4)
	dragOn(zone, function(p)
		moving = true
		initial, startYaw, startPitch = p, desiredYaw, desiredPitch
	end, function(p)
		local delta = p - initial
		desiredYaw = startYaw + delta.X * 0.013
		desiredPitch = clamp(startPitch + delta.Y * 0.007, -0.48, 0.55)
	end, function(cancelled)
		moving = false
		if not cancelled then safe(options.OnOrbit, desiredYaw, desiredPitch) end
	end)
	zone.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel
			and not UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			and not UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
			state.Zoom = clamp(state.Zoom + input.Position.Z * 0.04, 0.7, 1.12)
			safe(options.OnZoom, state.Zoom)
		end
	end)
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	local function dispose()
		if active then active:Disconnect() active = nil end
	end
	active = RunService.RenderStepped:Connect(function(dt)
		local w = section.Window
		if w._destroyed or not w.Visible or w._onboarding or w.DisplayedTab ~= section.Tab then return end
		if state.AutoRotate and not moving and w.MotionEnabled then desiredYaw = desiredYaw + dt * 0.43 end
		local dy, dp = desiredYaw - yaw, desiredPitch - pitch
		local dz, extra = state.Zoom - cameraZoom, desiredPad - pad
		if math.abs(dy) + math.abs(dp) + math.abs(dz) + math.abs(extra) < 0.00005 then return end
		local factor = w.MotionEnabled and 1 - math.exp(-17 * dt) or 1
		yaw, pitch = yaw + dy * factor, pitch + dp * factor
		cameraZoom, pad = cameraZoom + dz * factor, pad + extra * factor
		draw()
	end)
	row.Destroying:Connect(dispose)
	element = section:_mount({
		Type = overlay and "ESPPreview" or "Preview",
		Root = row,
		Viewport = viewport,
		World = world,
		Camera = camera,
		Model = model,
		Options = options,
		State = state,
		Artwork = art,
		_destroy = dispose,
		Set = function(target, values, silent)
			if typeof(values) == "Instance" then
				loadModel(values)
			elseif type(values) == "table" then
				local cameraOnly = true
				for key, v in pairs(values) do
					if key == "Zoom" then
						state.Zoom = clamp(tonumber(v) or 1, 0.2, 2.5)
					else
						state[key] = v
						if key ~= "AutoRotate" then cameraOnly = false end
					end
				end
				if cameraOnly then
					if not silent then safe(options.Callback, clone(state), target) end
					return
				end
			end
			paint(false)
			if not silent then safe(options.Callback, clone(state), target) end
		end,
		SetModel = function(_, source) loadModel(source) paint(true) end,
		SetRotation = function(_, angle, elevation)
			desiredYaw = yaw + ((angle - yaw + math.pi) % (2 * math.pi) - math.pi)
			if elevation then desiredPitch = clamp(elevation, -0.48, 0.55) end
		end,
		Reset = function(target) target:SetRotation(math.rad(-14), 0.065) end,
		Get = function() return clone(state) end,
		GetSaveValue = function() return nil end,
	})
	if options.State then element:Set(options.State, true) end
	paint(true)
	return element
end

function Section:CreatePreview(options)
	return stageViewport(self, options, false)
end

function Section:CreateESPPreview(options)
	return stageViewport(self, options, true)
end

Section.CreateViewport = Section.CreatePreview
Section.CreateESP = Section.CreateESPPreview

function Section:CreateChart(options)
	options = options or {}
	local height = options.Height or 150
	local row, title = self:_row({ Name = options.Name, NoHover = true }, height)
	title.Position, title.Size = xy(12, 4), rect(1, -24, 0, 30)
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
			local chartWidth = math.max(chart.AbsoluteSize.X / self.Window.Scale.Scale - 24, 1)
			local chartHeight = math.max(chart.AbsoluteSize.Y / self.Window.Scale.Scale - 24, 1)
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
					AnchorPoint = center,
					Position = UDim2.fromOffset(start.X + dx * 0.5, start.Y + dy * 0.5),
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

-- Content height comes from point sizes. It is independent of UIScale,
-- first-frame AbsoluteSize and offscreen AutomaticCanvasSize measurement.
function Page:_arrange()
	if self._cleared or not self.Root.Parent then return end
	local l, r = 0, 0
	for _, section in ipairs(self.Sections) do
		local right = section.Side == "Right"
		local y = right and r or l
		local height = section.Root.Visible and section.Root.Size.Y.Offset or 0
		section.Root.Position = xy(0, y)
		section.Top = y
		if height > 0 then y = y + height + 16 end
		if right then r = y else l = y end
	end
	self.Left.Size = rect(0.5, -16, 0, math.max(0, l - 16))
	self.Right.Size = rect(0.5, self.Pinned and -64 or -16, 0, math.max(0, r - 16))
	local extent = math.max(l, self.Pinned and 0 or r)
	self.Content.Size = rect(self.Pinned and 2 or 1, -96, 0, extent)
	self.Scroll.CanvasSize = rect(0, 0, 0, extent + 26)
end

function Section:_measure()
	if not self.Root.Parent then return end
	local size = 0
	for _, item in ipairs(self.Body:GetChildren()) do
		if item:IsA("GuiObject") and item.Visible then
			if size > 0 then size = size + self.Gap end
			size = size + item.Size.Y.Offset
		end
	end
	self.Body.Size = rect(1, -2 * self.Inset, 0, size)
	local target = self.HeaderHeight + (self.Collapsed and 0 or size + self.Bottom)
	self.Root.Size = rect(1, 0, 0, target)
	self.Tab:_arrange()
end

function Page:CreateSection(options)
	options = options or {}
	local right = string.lower(options.Side or "left") == "right"
	local parent = right and self.Right or self.Left
	self._sectionOrder = self._sectionOrder + 1
	local section = setmetatable({
		Tab = self,
		Window = self.Window,
		Name = options.Name or "",
		Description = options.Description,
		Side = right and "Right" or "Left",
		Elements = {},
		Gap = options.Gap or 3,
		Inset = options.Inset or 10,
		Bottom = options.Bottom or 13,
		HeaderHeight = options.HeaderHeight or (not options.Name and 0 or (options.Description and 80 or 59)),
		Collapsed = options.Collapsed == true,
		_order = 0,
	}, Section)
	local card = frame(parent, section.Name, xy(0, 0), rect(1, 0, 0, 0), options.BackgroundColor or Palette.Surface, options.Radius or 16)
	card.BackgroundTransparency = options.Flat and 1 or 0
	card.LayoutOrder = self._sectionOrder
	section.Root = card
	local header = frame(card, "Heading", xy(0, 0), rect(1, 0, 0, section.HeaderHeight))
	section.Header = header
	local offset = section.Inset + 12
	local textStart = offset + (options.Icon and 30 or 0)
	if options.Icon then
		section.Icon = iconAt(header, options.Icon, 22, xy(offset + 11, 31), Palette.Subtext)
	end
	section.Title = caption(header, section.Name, options.TitleSize or 21, Palette.Text,
		xy(textStart, 16), rect(1, -textStart - 33, 0, 30))
	if options.Description then
		section.DescriptionLabel = caption(header, options.Description, 14, Palette.Muted,
			xy(offset, 48), rect(1, -offset * 2, 0, 20))
	end
	header.Visible = section.HeaderHeight > 0
	local body = frame(card, "Rows", xy(section.Inset, section.HeaderHeight), rect(1, -2 * section.Inset, 0, 0))
	body.ClipsDescendants = true
	section.Body = body
	section.ElementsHolder = body
	addList(body, Enum.FillDirection.Vertical, section.Gap)
	function section:SetTitle(value)
		self.Name = tostring(value)
		setTextAnimated(self.Title, value)
	end
	function section:SetDescription(value)
		self.Description = tostring(value)
		if self.DescriptionLabel then setTextAnimated(self.DescriptionLabel, value) end
	end
	function section:SetCollapsed(state, instant)
		local changed = self.Collapsed ~= (state == true)
		self.Collapsed = state == true
		if self.CollapseIcon then
			tween(self.CollapseIcon, instant and Easing.Immediate or Easing.Smooth, { Rotation = self.Collapsed and -90 or 0 })
		end
		self._phase = (self._phase or 0) + 1
		local phase = self._phase
		if not changed or instant or not self.Window.MotionEnabled then
			body.Visible = not self.Collapsed
			self:_measure()
			return
		end
		body.Visible = true
		local target = self.HeaderHeight + (self.Collapsed and 0 or self.Bottom + body.Size.Y.Offset)
		card.ClipsDescendants = true
		tween(card, Easing.Smooth, { Size = rect(1, 0, 0, target) })
		task.delay(0.33, function()
			if card.Parent and phase == self._phase then
				card.ClipsDescendants = false
				body.Visible = not self.Collapsed
				self:_measure()
			end
		end)
	end
	if options.Collapsible then
		section.CollapseIcon = iconAt(header, "chevron-down", 16, rect(1, -26, 0, 31), Palette.Muted)
		local cover = hit(header, "Collapse", xy(0, 0), fillParent)
		cover.Activated:Connect(function() section:SetCollapsed(not section.Collapsed) end)
	end
	table.insert(self.Sections, section)
	local function layout() section:_measure() end
	local watchers = {}
	body.ChildAdded:Connect(function(node)
		if not node:IsA("GuiObject") then return end
		watchers[node] = {
			node:GetPropertyChangedSignal("Size"):Connect(layout),
			node:GetPropertyChangedSignal("Visible"):Connect(layout),
		}
		layout()
	end)
	body.ChildRemoved:Connect(function(node)
		for _, listener in ipairs(watchers[node] or {}) do listener:Disconnect() end
		watchers[node] = nil
		if card.Parent then layout() end
	end)
	card:GetPropertyChangedSignal("Size"):Connect(function() self:_arrange() end)
	card:GetPropertyChangedSignal("Visible"):Connect(function() self:_arrange() end)
	section:SetCollapsed(section.Collapsed, true)
	return section
end

Page.Section = Page.CreateSection

function Page:Clear()
	self._cleared = true
	for _, section in ipairs(self.Sections) do section.Root:Destroy() end
	local window = self.Window
	for i = #window.Elements, 1, -1 do
		local item = window.Elements[i]
		if item.Section and item.Section.Tab == self then
			if item.Flag then
				if window.Flags[item.Flag] == item then window.Flags[item.Flag] = nil end
				if Library.Elements[item.Flag] == item then Library.Elements[item.Flag] = nil end
			end
			safe(item._destroy)
			table.remove(window.Elements, i)
		end
	end
	self.Sections, self._sectionOrder, self._cleared = {}, 0, false
	self:_arrange()
end

function Page:SetTitle(value)
	self.Name = tostring(value or self.Name)
	self.DockWidth = math.max(96, 50 + #self.Name * 8)
	setTextAnimated(self.DockLabel, self.Name)
	self.Window:_dock(false)
end

function Page:SetIcon(name)
	self.IconName = name
	applyIcon(self.DockIcon, self.Window.IconProvider, name)
end

local Window = {}
Window.__index = Window

function Window:_track(connection)
	if connection then
		self._connections[#self._connections + 1] = connection
	end
	return connection
end

function Window:_listenKey(chip, old, onChange)
	if self._bindingChip == chip and self._binding then self._binding() return end
	if self._binding then self._binding() end
	local listener, destroyed
	local function stop()
		if listener then listener:Disconnect() end
		if destroyed then destroyed:Disconnect() end
		self._binding = nil
		self._bindingChip = nil
		if chip.Parent then
			chip.Text = keyCaption(old)
			tween(chip, Easing.Hover, { BackgroundColor3 = Palette.Field, TextColor3 = Palette.Text })
		end
	end
	self._binding = stop
	self._bindingChip = chip
	destroyed = chip.Destroying:Connect(stop)
	chip.Text = "Press a key"
	tween(chip, Easing.Hover, { BackgroundColor3 = Palette.FieldHover, TextColor3 = Palette.White })
	listener = UserInputService.InputBegan:Connect(function(input)
		if inputIsPointer(input) and not pointInside(chip, input.Position) then stop() return end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		local key = input.KeyCode
		stop()
		if key ~= Enum.KeyCode.Escape and key ~= Enum.KeyCode.Unknown then
			chip.Text = keyCaption(key)
			onChange(key.Name)
		end
	end)
end

function Window:_closePopupIfOutside(position)
	if self._searchOpen and not pointInside(self.SearchField, position) and not pointInside(self.SearchPanel, position) then self:CloseSearch() end
	if self._popup and not pointInside(self._popup, position) and not pointInside(self._popupAnchor, position) then closePopup(self, self._popup) end
end

function Window:_screen()
	local size = self.Gui.AbsoluteSize
	if size.X < 1 and workspace.CurrentCamera then size = workspace.CurrentCamera.ViewportSize end
	if size.X < 1 or size.Y < 1 then return Vector2.new(1280, 800) end
	return size
end

function Window:_stopDrag()
	if self._dragClock then self._dragClock:Disconnect() end
	self._dragClock = nil
end

function Window:_dragTo(destination)
	self._dragTarget = destination
	if not self.MotionEnabled then
		self:_stopDrag()
		self.Shell.Position = destination
		return
	end
	if self._dragClock then return end
	self._dragClock = RunService.RenderStepped:Connect(function(dt)
		if self._destroyed or self.Fullscreen or not self.Visible then self:_stopDrag() return end
		local now, target = self.Shell.Position, self._dragTarget
		local dx = target.X.Offset - now.X.Offset
		local dy = target.Y.Offset - now.Y.Offset
		if math.abs(dx) + math.abs(dy) < 0.65 or not self.MotionEnabled then
			self.Shell.Position = target
			self:_stopDrag()
			return
		end
		local response = 1 - math.exp(-26 * dt)
		self.Shell.Position = rect(0.5, now.X.Offset + dx * response, 0.5, now.Y.Offset + dy * response)
	end)
end

function Window:_fit(instant)
	self:_stopDrag()
	local size = self:_screen()
	local width, height = self.Width, self.Height
	local scale = math.min(self.UserScale, (size.X - 44) / width, (size.Y - 32) / height)
	scale = math.max(0.1, scale)
	if self.Fullscreen then
		scale = math.max(0.1, math.min(1.35 * self.UserScale, (size.X - 18) / 850, (size.Y - 12) / 566))
		width, height = size.X / scale, size.Y / scale
	end
	local x = math.max(0, (size.X - width * scale) / 2)
	local y = math.max(0, (size.Y - height * scale) / 2)
	local pos = self.Fullscreen and UDim2.fromScale(0.5, 0.5)
		or rect(0.5, clamp(self.DragX, -x, x), 0.5, clamp(self.DragY, -y, y))
	local scaleOnly = not self.Fullscreen and not self._lastFullscreen
		and width == self.LayoutWidth and height == self.LayoutHeight and not instant
	self._lastFullscreen = self.Fullscreen
	self._openPosition = pos
	if scaleOnly then
		self.LayoutScale = scale
		tween(self.Shell, Easing.Smooth, { Position = pos, Size = xy(width, height) })
		tween(self.Scale, Easing.Smooth, { Scale = scale })
		return
	end
	self.LayoutWidth, self.LayoutHeight, self.LayoutScale = width, height, scale
	local ease = instant and Easing.Immediate or Easing.Resize
	tween(self.Shell, ease, { Size = xy(width, height), Position = pos })
	tween(self.Corner, ease, { CornerRadius = UDim.new(0, self.Fullscreen and 0 or self.Radius) })
	tween(self.Scale, ease, { Scale = scale })
	if #self.Tabs > 0 then self:_dock(instant) end
	-- Keep the reading measure bounded on ultrawide monitors. Navigation and
	-- chrome still fill the screen. The content, forms and previews share a grid.
	local bodyWidth = math.min(width, 1030)
	local bodyHeight = math.min(height, 844)
	self.ContentWidth, self.ContentHeight = bodyWidth, bodyHeight
	tween(self.PageLayer, ease, {
		Size = xy(bodyWidth, bodyHeight - 110),
		Position = rect(0.5, 0, 0.5, -bodyHeight * 0.5 + 46),
	})
	if self._layoutSetup then self._layoutSetup(width, height, ease) end
	for _, page in ipairs(self.Tabs) do
		if page.ResizeStage then page:ResizeStage(bodyHeight, ease) end
	end
end

function Window:SetFullscreen(value, instant)
	self.Fullscreen = value == true
	if self.Flags.fullscreen then self.Flags.fullscreen:Set(self.Fullscreen, true) end
	self:CloseMenu()
	self:_fit(instant)
	return self.Fullscreen
end

function Window:Resize(width, height, instant)
	self.Width = math.max(800, tonumber(width) or self.Width)
	self.Height = math.max(550, tonumber(height) or self.Height)
	self:_fit(instant)
	return self.Width, self.Height
end

function Window:SetVisible(visible, instant)
	if self._destroyed then return end
	visible = visible == true
	self._visibilityToken = (self._visibilityToken or 0) + 1
	local stamp = self._visibilityToken
	self.Visible = visible
	if visible then
		self.Gui.Enabled = true
		self.Shell.Visible = true
		self.Restore.Visible = false
	else
		self:CloseMenu()
	end
	local immediate = instant or not self.MotionEnabled
	local timing = immediate and Easing.Immediate or (visible and Easing.Spring or Easing.Hover)
	tween(self.Backdrop, timing, { BackgroundTransparency = visible and self.BackdropTransparency or 1 })
	tween(self.Scale, timing, { Scale = self.LayoutScale * (visible and 1 or 0.895) })
	self.Blind.Visible = true
	tween(self.Blind, timing, { BackgroundTransparency = visible and 1 or 0 })
	if not visible then
		local function hide()
			if self._destroyed or self._visibilityToken ~= stamp then return end
			self.Shell.Visible = false
			self.Restore.Visible = self.Minimized or UserInputService.TouchEnabled
			self.Gui.Enabled = self.Restore.Visible
		end
		if immediate then hide() else task.delay(0.22, hide) end
	else
		self.Minimized = false
		task.delay(immediate and 0 or timing.Time, function()
			if not self._destroyed and self._visibilityToken == stamp and not self.Blind.Active then
				self.Blind.Visible = false
			end
		end)
	end
	safe(self._onVisibleChanged, visible, self)
end

function Window:Toggle()
	self:SetVisible(not self.Visible)
end

function Window:SetScale(value, instant)
	self.UserScale = clamp(tonumber(value) or 1, self.MinScale, self.MaxScale)
	self:_fit(instant)
	return self.UserScale
end

function Window:SetTitle(title, subtitle)
	if title then self.Title = tostring(title) end
	if subtitle then self.Subtitle = tostring(subtitle) end
	self.TitleLabel.Text = self.Title
	self.SubtitleLabel.Text = self.Subtitle
	self.Restore.Text = self.Title
end

function Window:SetToggleKey(key)
	self.ToggleKey = normalizeKeyCode(key)
end

function Window:_dock(instant)
	local count = #self.Tabs
	local timing = instant and Easing.Immediate or Easing.Smooth
	local widths = {}
	local available = (self.LayoutWidth or self.Width) - 92
	local total = 12
	for i, page in ipairs(self.Tabs) do
		local selected = self.ActiveTab == page
		local show = page.ShowName and (selected or not self.DockCompact)
		widths[i] = show and page.DockWidth or 42
		total = total + widths[i] + (i == 1 and 0 or 4)
		if page.BreakBefore then total = total + 11 end
	end
	local x = 6
	-- A ScrollingFrame keeps overflow reachable even in a custom ten-tab window.
	tween(self.Dock, timing, { Size = xy(math.min(available, total), 48) })
	self.DockRail.CanvasSize = xy(total, 0)
	self.DockRail.ScrollingEnabled = total > available
	self.Dock.Visible = count > 0 and not self._onboarding
	for i, page in ipairs(self.Tabs) do
		local selected = self.ActiveTab == page
		local show = page.ShowName and (selected or not self.DockCompact)
		local width = widths[i]
		if page.BreakBefore then
			tween(page.BreakBefore, timing, { Position = xy(x + 3, 15) })
			x = x + 11
		end
		local position = xy(x, 6)
		tween(page.DockButton, timing, { Position = position, Size = xy(width, 36) })
		tween(page.DockIcon, timing, {
			Position = rect(0, show and 22 or 21, 0.5, 0),
			ImageColor3 = selected and Palette.White or Palette.Muted,
		})
		tween(page.DockLabel, timing, { TextTransparency = show and 0 or 1 })
		if selected then
			tween(self.Indicator, timing, { Position = position, Size = xy(width, 36) })
			local start = clamp(x - available * 0.5 + width * 0.5, 0, math.max(0, total - available))
			tween(self.DockRail, timing, { CanvasPosition = Vector2.new(start, 0) })
		end
		x = x + width + 4
	end
	if self._onboarding then return end
	tween(self.BackIcon, timing, { ImageTransparency = #self._history > 0 and 0 or 0.52 })
	tween(self.NextIcon, timing, { ImageTransparency = #self._future > 0 and 0 or 0.52 })
end

-- Fade through the actual backing colour. Pages stay ordinary frames, so a large
-- viewport never needs a full-window offscreen texture to display at rest.
function Window:_change(layer, shield, commit, direction, instant)
	local turn = (layer:GetAttribute("Turn") or 0) + 1
	layer:SetAttribute("Turn", turn)
	local function swap()
		if not layer.Parent or layer:GetAttribute("Turn") ~= turn then return end
		-- A deferred frame can reach the swap before TweenService has applied
		-- the last sample. Commit only behind the fully opaque layer.
		if not instant and self.MotionEnabled then shield.BackgroundTransparency = 0 end
		commit()
		if not shield.Parent or layer:GetAttribute("Turn") ~= turn then return end
		shield.Active = false
		shield.Visible = true
		tween(shield, instant and Easing.Immediate or Easing.Page, { BackgroundTransparency = 1 })
		if instant or not self.MotionEnabled then
			shield.Visible = false
		else
			task.delay(0.39, function()
				if shield.Parent and layer:GetAttribute("Turn") == turn then shield.Visible = false end
			end)
		end
	end
	if instant or not self.MotionEnabled then swap() return end
	shield.Visible, shield.Active = true, true
	local duration = 0.156 * shield.BackgroundTransparency
	tween(shield, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { BackgroundTransparency = 0 })
	task.delay(duration, swap)
end

function Window:SelectTab(tab, instant, browsing)
	if type(tab) == "string" then
		for _, page in ipairs(self.Tabs) do if page.Name == tab then tab = page break end end
	end
	if type(tab) ~= "table" or tab.Window ~= self then return end
	local previous = self.ActiveTab
	if previous == tab and not instant then return tab end
	if previous and tab ~= previous and not browsing then
		table.insert(self._history, previous)
		if #self._history > 64 then table.remove(self._history, 1) end
		self._future = {}
	end
	if self._popup then closePopup(self, self._popup) end
	self.ActiveTab = tab
	self:_dock(instant)
	local direction = previous and (previous.Index < tab.Index and 1 or -1) or 1
	if self.DisplayedTab and self.DisplayedTab ~= tab and not instant and self.MotionEnabled then
		local exit = TweenInfo.new(0.165, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		tween(self.DisplayedTab.Root, exit, { Position = xy(-direction * 11, 0) })
	end
	self:_change(self.PageLayer, self.Curtain, function()
		for _, other in ipairs(self.Tabs) do other.Root.Visible = other == tab end
		if not instant and self.MotionEnabled then tab.Root.Position = xy(direction * 13, 0) end
		tween(tab.Root, instant and Easing.Immediate or Easing.Page, { Position = xy(0, 0) })
		tab:_arrange()
		self.DisplayedTab = tab
		if tab ~= previous then safe(self._onPageChanged, tab, previous) end
	end, direction, instant)
	return tab
end

function Page:ScrollTo(y, instant)
	local viewportHeight = self.Window.ContentHeight - 110
	local limit = math.max(0, self.Scroll.CanvasSize.Y.Offset - viewportHeight)
	local goal = clamp(tonumber(y) or 0, 0, limit)
	self._scrollGoal = goal
	if instant or not self.Window.MotionEnabled then
		self.Scroll.CanvasPosition = Vector2.new(0, goal)
		self._scrollGoal = nil
		if self._wheelClock then self._wheelClock:Disconnect() self._wheelClock = nil end
		return
	end
	if self._wheelClock then return end
	local offset = self.Scroll.CanvasPosition.Y
	local function stop()
		if self._wheelClock then self._wheelClock:Disconnect() end
		self._wheelClock, self._scrollGoal = nil, nil
	end
	self._wheelClock = RunService.RenderStepped:Connect(function(dt)
		if self.Window._destroyed or not self.Scroll.Parent or not self.Root.Visible then
			stop()
			return
		end
		local cap = math.max(0, self.Scroll.CanvasSize.Y.Offset - self.Window.ContentHeight + 110)
		local dest = math.min(cap, self._scrollGoal)
		local delta = dest - offset
		if math.abs(delta) < 0.3 or not self.Window.MotionEnabled then
			self.Scroll.CanvasPosition = Vector2.new(0, dest)
			stop()
		else
			offset = offset + delta * (1 - math.exp(-20 * dt))
			self.Scroll.CanvasPosition = Vector2.new(0, offset)
		end
	end)
end

function Page:_wheel(delta)
	if not self.SmoothWheel or not self.Root.Visible then return end
	local base = self._scrollGoal or self.Scroll.CanvasPosition.Y
	self:ScrollTo(base - delta * 76)
end

function Window:CreateTab(options)
	options = options or {}
	local page = setmetatable({
		Window = self,
		Index = #self.Tabs + 1,
		Name = options.Name or "Page",
		IconName = options.Icon or "layout-grid",
		Sections = {},
		Elements = {},
		_sectionOrder = 0,
		Pinned = options.PinRight == true,
		ShowName = options.Label ~= false,
	}, Page)
	page.DockWidth = options.Width or math.max(96, 50 + #page.Name * 8)
	page.Root = frame(self.PageLayer, page.Name, xy(0, 0), fillParent)
	page.Root.Visible = false
	page.SmoothWheel = options.SmoothWheel ~= false and UserInputService.MouseEnabled and not UserInputService.TouchEnabled
	page.Scroll = create("ScrollingFrame", {
		Name = "Content",
		ScrollingEnabled = not page.SmoothWheel,
		Active = true,
		BackgroundTransparency = 1,
		CanvasSize = xy(0, 0),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarImageColor3 = Palette.Faint,
		ScrollBarImageTransparency = 1,
		ScrollBarThickness = 2,
		Size = page.Pinned and rect(0.5, 0, 1, 0) or fillParent,
		Parent = page.Root,
	})
	local content = frame(page.Scroll, "Columns", xy(48, 23), rect(1, -96, 0, 0))
	page.Content = content
	page.Left = frame(content, "Left", xy(0, 0), rect(0.5, -16, 0, 0))
	page.Right = frame(content, "Right", rect(0.5, 16, 0, 0), rect(0.5, -16, 0, 0))
	if page.Pinned then
		page.Right.Parent = page.Root
		page.Right.Position = rect(0.5, 16, 0, 23)
		-- Use a separate sibling for the stage. Its absolute position cannot
		-- depend on the input column's scroll offset.
		page.Scroll.Size = rect(0.5, 0, 1, 0)
	end
	local lastScroll, showing = 0, false
	local function fadeRail()
		if not page.Scroll.Parent then return end
		local pause = 0.48 - (os.clock() - lastScroll)
		if pause > 0.03 then
			task.delay(pause, fadeRail)
			return
		end
		showing = false
		tween(page.Scroll, Easing.Smooth, { ScrollBarImageTransparency = 1 })
	end
	page.Scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if self._popup then closePopup(self, self._popup) end
		lastScroll = os.clock()
		if showing then return end
		showing = true
		tween(page.Scroll, Easing.Fast, { ScrollBarImageTransparency = 0.4 })
		task.delay(0.5, fadeRail)
	end)

	local item = hit(self.DockRail, page.Name, xy(6, 6), xy(42, 36))
	addCorner(item, 16)
	item.ClipsDescendants = true
	item.BackgroundColor3 = Palette.FieldHover
	page.DockButton = item
	page.DockIcon = iconAt(item, page.IconName, 19, xy(21, 18), Palette.Muted)
	page.DockLabel = caption(item, page.Name, 15, Palette.White, xy(38, 0), xy(page.DockWidth - 48, 36))
	page.DockLabel.TextTransparency = 1
	if options.Divider then
		page.BreakBefore = frame(self.DockRail, "Divider", xy(0, 15), xy(1, 18), Palette.Divider)
	end
	item.MouseEnter:Connect(function()
		if self.ActiveTab ~= page then
			tween(item, Easing.Hover, { BackgroundTransparency = 0.66 })
			tween(page.DockIcon, Easing.Hover, { ImageColor3 = Palette.Text, Size = xy(21, 21) })
		end
	end)
	item.MouseLeave:Connect(function()
		tween(item, Easing.Hover, { BackgroundTransparency = 1 })
		tween(page.DockIcon, Easing.Hover, {
			ImageColor3 = self.ActiveTab == page and Palette.White or Palette.Muted,
			Size = xy(19, 19),
		})
	end)
	item.Activated:Connect(function()
		tween(item, Easing.Fast, { BackgroundTransparency = 1 })
		if self.ActiveTab == page then page:ScrollTo(0) else self:SelectTab(page) end
	end)
	table.insert(self.Tabs, page)
	table.insert(self.DockItems, { Tab = page, Button = item, Icon = page.DockIcon, Label = page.DockLabel })
	if not self.ActiveTab then self:SelectTab(page, true) else self:_dock(true) end
	return page
end

Window.CreatePage = Window.CreateTab

function Window:Back()
	if #self._history == 0 then return false end
	table.insert(self._future, self.ActiveTab)
	return self:SelectTab(table.remove(self._history), false, true)
end

function Window:Forward()
	if #self._future == 0 then return false end
	table.insert(self._history, self.ActiveTab)
	return self:SelectTab(table.remove(self._future), false, true)
end

function Window:CloseMenu()
	if self._binding then self._binding() end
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
	self:_stopDrag()
	if self._destroyed then
		return
	end
	self._destroyed = true
	if self._binding then self._binding() end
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
		Enabled = false,
	})
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
		gui.ClipToDeviceSafeArea = false
	end)
	local player = Players.LocalPlayer
	gui.Parent = options.Parent or (player and player:FindFirstChildOfClass("PlayerGui")) or game:GetService("CoreGui")
	local backdrop = frame(gui, "Dim", xy(0, 0), fillParent, grey(0))
	backdrop.BackgroundTransparency = 1
	local shell = frame(gui, "Window", UDim2.fromScale(0.5, 0.5), xy(options.Width or 850, options.Height or 566), nil, nil, 5)
	shell.AnchorPoint, shell.Active = center, true
	local windowShadow = addShadow(shell, 36, 0.18, 1)
	local inner = frame(shell, "Paper", xy(0, 0), fillParent, Palette.Shell, nil, 2)
	local corner = addCorner(inner, options.Radius or 16)
	local header = frame(shell, "Titlebar", xy(0, 0), rect(1, 0, 0, 46), nil, nil, 8)
	local content = frame(shell, "Pages", rect(0.5, 0, 0, 46), xy(850, 456), nil, nil, 4)
	content.AnchorPoint = Vector2.new(0.5, 0)
	content.ClipsDescendants = true
	-- Leave the full dock footprint free. Two short opacity masks soften
	-- clipped rows at the edge of the scroll view without tinting the cards.
	local function edge(name, y, height, rotation)
		local mask = frame(content, name, y, rect(1, 0, 0, height), Palette.Shell, nil, 56)
		addGradient(mask, nil, NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.52, 0.68),
			NumberSequenceKeypoint.new(1, 0),
		}), rotation)
	end
	edge("Top edge", xy(0, 0), 13, -90)
	edge("Bottom edge", rect(0, 0, 1, -15), 15, 90)
	local dock = frame(shell, "Dock", rect(0.5, 0, 1, -16), xy(304, 48), nil, nil, 20)
	dock.AnchorPoint = Vector2.new(0.5, 1)
	addShadow(dock, 16, 0.31, 1)
	local dockFace = frame(dock, "Glass", xy(0, 0), fillParent, Palette.ShellRaised, 24, 2)
	dockFace.BackgroundTransparency = 0.025
	local rail = create("ScrollingFrame", {
		Name = "Tabs",
		Size = fillParent,
		CanvasSize = xy(0, 0),
		ScrollingDirection = Enum.ScrollingDirection.X,
		BackgroundTransparency = 1,
		ScrollBarThickness = 0,
		ZIndex = 3,
		Parent = dock,
	})
	local indicator = frame(rail, "Selection", xy(6, 6), xy(96, 36), Palette.FieldHover, 18)
	local window = setmetatable({
		Library = Library,
		IconProvider = Library.IconProvider,
		Gui = gui,
		Backdrop = backdrop,
		Shell = shell,
		Inner = inner,
		Shadow = windowShadow,
		_onThemeChanged = options.OnThemeChanged,
		Corner = corner,
		Header = header,
		PageLayer = content,
		Dock = dock,
		DockRail = rail,
		Indicator = indicator,
		PopupLayer = frame(shell, "Popovers", xy(0, 0), fillParent, nil, nil, 70),
		ModalLayer = frame(shell, "Dialogs", xy(0, 0), fillParent, nil, nil, 120),
		ToastLayer = frame(shell, "Toasts", xy(0, 0), fillParent, nil, nil, 150),
		Curtain = frame(content, "Page fade", xy(0, 0), fillParent, Palette.Shell, nil, 60),
		Blind = frame(shell, "Window fade", xy(0, 0), fillParent, Palette.Shell, 16, 200),
		Scale = create("UIScale", { Scale = 1, Parent = shell }),
		Width = math.max(800, options.Width or 850),
		Height = math.max(550, options.Height or 566),
		Radius = options.Radius or 16,
		DragX = 0,
		DragY = 0,
		Tabs = {},
		DockItems = {},
		Elements = {},
		Flags = {},
		_connections = {},
		_popupClosers = {},
		_history = {},
		_future = {},
		Visible = options.Visible ~= false,
		MotionEnabled = options.Animations ~= false,
		DockCompact = options.DockCompact ~= false,
		MinScale = options.MinScale or 0.72,
		MaxScale = options.MaxScale or 1.24,
		UserScale = clamp(tonumber(options.Scale) or 1, options.MinScale or 0.72, options.MaxScale or 1.24),
		ToggleKey = normalizeKeyCode(options.ToggleKey),
		BackdropTransparency = options.BackdropTransparency or 0.92,
		Title = options.Title or options.Name or "Affection",
		Subtitle = options.Subtitle or "",
		Theme = activeTheme,
		_onPageChanged = options.OnPageChanged,
		_onVisibleChanged = options.OnVisibleChanged,
		_searchOpen = false,
		_searchToken = 0,
	}, Window)
	owners[gui] = window
	window.Blind.Visible = false
	window.Blind.BackgroundTransparency = 1
	window.Curtain.Visible = false
	window.Curtain.BackgroundTransparency = 1
	return window
end

local function buildTitleBar(w, options)
	local header = w.Header
	local drag = hit(header, "Drag", xy(0, 0), fillParent, 1)
	local start, origin, last
	dragOn(drag, function(p)
		start, origin = p, w.Shell.Position
		local now = os.clock()
		if last and now - last < 0.28 then
			last = nil
			w:SetFullscreen(not w.Fullscreen)
			return false
		end
		last = now
		if w.Fullscreen then return false end
	end, function(p)
		if w.Fullscreen then return end
		last = nil
		local screen = w:_screen()
		local size = w.Shell.AbsoluteSize
		local mx = math.max(0, (screen.X - size.X) / 2)
		local my = math.max(0, (screen.Y - size.Y) / 2)
		w.DragX = clamp(origin.X.Offset + p.X - start.X, -mx, mx)
		w.DragY = clamp(origin.Y.Offset + p.Y - start.Y, -my, my)
		w._openPosition = rect(0.5, w.DragX, 0.5, w.DragY)
		w:_dragTo(w._openPosition)
	end)
	local actions = {
		{ "Close", "x", Color3.fromRGB(228, 98, 86), function() w:SetVisible(false) end },
		{ "Minimize", "minus", Color3.fromRGB(231, 207, 97), function() w.Minimized = true w:SetVisible(false) end },
		{ "Zoom", "maximize-2", Color3.fromRGB(127, 207, 111), function() w:SetFullscreen(not w.Fullscreen) end },
	}
	local lights = frame(header, "Window controls", xy(13, 11), xy(60, 22), nil, nil, 4)
	local symbols = {}
	for index, spec in ipairs(actions) do
		local button = hit(lights, spec[1], xy((index - 1) * 20, 0), xy(20, 22))
		local dot = frame(button, "Light", xy(10, 11), xy(13, 13), spec[3], 8)
		dot.AnchorPoint = center
		local symbol = iconAt(dot, spec[2], 9, UDim2.fromScale(0.5, 0.5), grey(23))
		symbol.ImageTransparency = 1
		table.insert(symbols, symbol)
		button.Activated:Connect(spec[4])
		button.MouseButton1Down:Connect(function() tween(dot, Easing.Fast, { Size = xy(10, 10) }) end)
		local function release() tween(dot, Easing.Hover, { Size = xy(13, 13) }) end
		button.MouseButton1Up:Connect(release)
		button.MouseLeave:Connect(release)
	end
	local function lightsHover(alpha)
		for _, glyph in ipairs(symbols) do tween(glyph, Easing.Hover, { ImageTransparency = alpha }) end
	end
	lights.MouseEnter:Connect(function() lightsHover(0.23) end)
	lights.MouseLeave:Connect(function() lightsHover(1) end)
	local back, backIcon = iconButton(header, "chevron-left", xy(94, 22), 19, function()
		if w._setupBack then w._setupBack() else w:Back() end
	end)
	local nextButton, nextIcon = iconButton(header, "chevron-right", xy(124, 22), 19, function()
		if w._setupForward then w._setupForward() else w:Forward() end
	end)
	w.BackIcon, w.NextIcon = backIcon, nextIcon
	w.BackButton, w.NextButton = back, nextButton
	w.TitleLabel = caption(header, w.Title, 14, Palette.Subtext, rect(1, -168, 0, 2), xy(148, 40), alignRight)
	w.TitleLabel.Visible = options.ShowTitle == true
	local themeButton, themeIcon = iconButton(header, "moon", rect(1, -22, 0, 22), 18, function()
		w:SetTheme(w.Theme == "Light" and "Dark" or "Light")
	end)
	themeButton.Name = "Appearance"
	themeButton.Visible = not options.ShowTitle
	local function paintThemeIcon()
		local sun = w.Theme == "Light"
		tween(themeIcon, Easing.Smooth, { Rotation = sun and 45 or 0 })
		applyIcon(themeIcon, w.IconProvider, sun and "sun" or "moon")
	end
	w._updateThemeIcon = paintThemeIcon
	if w.Theme == "Light" then paintThemeIcon() end
	w.SubtitleLabel = caption(header, w.Subtitle, 11, Palette.Muted, rect(1, -168, 0, 25), xy(148, 16), alignRight)
	w.SubtitleLabel.Visible = false
	local width = options.SearchWidth or 280
	local field = frame(header, "Search", rect(0.5, 0, 0, 22), xy(width, 32), Palette.SurfaceRaised, 10, 5)
	field.AnchorPoint = center
	local glass = iconAt(field, "search", 16, xy(17, 16), Palette.Muted)
	local search = create("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		PlaceholderText = "Search",
		PlaceholderColor3 = Palette.Muted,
		TextColor3 = Palette.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Position = xy(32, 0),
		Size = rect(1, -67, 1, 0),
		Parent = field,
	})
	setFont(search)
	smoothBox(w, search)
	w.Search = search
	w.SearchField = field
	w.SearchPanel = create("CanvasGroup", {
		Name = "Matches",
		BackgroundColor3 = Palette.ShellRaised,
		GroupTransparency = 1,
		Position = rect(0.5, -168, 0, 45),
		Size = xy(336, 50),
		Visible = false,
		Parent = w.PopupLayer,
	})
	addCorner(w.SearchPanel, 14)
	w.SearchResults = frame(w.SearchPanel, "Results", xy(6, 6), rect(1, -12, 1, -12))
	local function submit()
		if w._loading then return end
		if w._searchOpen then
			if w._firstResult then w:_jump(w._currentResult or w._firstResult) else w:CloseSearch() end
		else
			w:FocusSearch()
		end
	end
	local go, arrow = iconButton(field, "arrow-right", rect(1, -17, 0.5, 0), 16, submit)
	w.SearchGo = go
	search.Focused:Connect(function()
		if w._loading or w._modal then search:ReleaseFocus() return end
		tween(field, Easing.Smooth, { Size = xy(width + 56, 32), BackgroundColor3 = Palette.Field })
		tween(glass, Easing.Hover, { ImageColor3 = Palette.White })
		w:ApplySearch(search.Text)
	end)
	search.FocusLost:Connect(function(enter)
		if enter then submit() end
		tween(field, Easing.Smooth, { Size = xy(width, 32), BackgroundColor3 = Palette.SurfaceRaised })
		tween(glass, Easing.Hover, { ImageColor3 = Palette.Muted })
	end)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		if w._searchOpen then w:ApplySearch(search.Text) end
		tween(arrow, Easing.Hover, { ImageColor3 = search.Text == "" and Palette.Muted or Palette.White })
	end)
	w.Restore = buttonLabel(w.Gui, w.Title, 15, Palette.White, medium, middle)
	w.Restore.Position = rect(0.5, -65, 1, -65)
	w.Restore.Size = xy(130, 41)
	w.Restore.BackgroundColor3 = Palette.ShellRaised
	w.Restore.BackgroundTransparency = 0
	w.Restore.Visible = false
	w.Restore.ZIndex = 10
	addCorner(w.Restore, 20)
	w.Restore.Activated:Connect(function() w:SetVisible(true) end)
end

function Window:_present()
	local jobs = self._paintQueue
	if not jobs then return end
	self._paintQueue = nil
	local sheet = frame(self.Shell, "Loading", xy(0, 45), rect(1, 0, 1, -45), Palette.Shell, self.Radius, 176)
	sheet.Active = true
	local status = frame(sheet, "Progress", rect(0.5, 0, 0.5, -12), xy(318, 113))
	status.AnchorPoint = center
	caption(status, "Just a moment…", 29, Palette.White, xy(0, 0), rect(1, 0, 0, 41), middle, medium)
	local track = frame(status, "Track", xy(53, 65), xy(212, 7), Palette.Field, 4)
	local bar = frame(track, "Loaded", xy(0, 0), rect(0, 0, 1, 0), Palette.White, 4)
	local value = caption(status, "0%", 13, Palette.Muted, xy(0, 80), rect(1, 0, 0, 23), middle)
	if self.Visible and self.MotionEnabled then
		self.Scale.Scale = self.LayoutScale * 0.89
		self.Backdrop.BackgroundTransparency = 1
		tween(self.Scale, Easing.Spring, { Scale = self.LayoutScale })
		tween(self.Backdrop, Easing.Smooth, { BackgroundTransparency = self.BackdropTransparency })
	end
	-- Progress counts completed paint operations including fallback icons.
	-- The scheduler yields after a few milliseconds, also on a cold cache.
	local total = #jobs
	local last = os.clock()
	for i, job in ipairs(jobs) do
		if self._destroyed then return end
		local ok, why = pcall(job)
		if not ok then warn("Affection image: " .. tostring(why)) end
		if os.clock() - last > 0.004 or i == total then
			if self._destroyed then return end
			value.Text = tostring(math.floor(i / total * 100)) .. "%"
			tween(bar, Easing.Fast, { Size = rect(i / total, 0, 1, 0) })
			if i < total then task.wait() end
			last = os.clock()
		end
	end
	table.clear(jobs)
	if self._destroyed then return end
	local function reveal()
		if not sheet.Parent then return end
		local veil = frame(self.Shell, "Reveal", sheet.Position, sheet.Size, Palette.Shell, self.Radius, 177)
		veil.BackgroundTransparency = 1
		self:_change(sheet.Parent, veil, function() self._loading = false sheet:Destroy() end, 1, not self.MotionEnabled)
		task.delay(0.65, function() veil:Destroy() end)
	end
	if self.MotionEnabled then task.delay(Easing.Fast.Time, reveal) else reveal() end
end

function Library:CreateWindow(options)
	options = options or {}
	local w = createWindowShell(options)
	w.Cover = options.Cover == "Violet" and "Violet" or "Silver"
	w._onCoverChanged = options.OnCoverChanged
	if options.Loading then w._paintQueue = {} w._loading = true end
	buildTitleBar(w, options)
	w:_fit(true)
	w:_track(w.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not w._destroyed then w:_fit(true) end
	end))
	local function control()
		return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
	end
	w:_track(UserInputService.InputBegan:Connect(function(input, processed)
		if w.Visible and inputIsPointer(input) then w:_closePopupIfOutside(input.Position) end
		if w._binding then return end
		if w._searchOpen and (input.KeyCode == Enum.KeyCode.Up or input.KeyCode == Enum.KeyCode.Down) then
			w:_moveSearch(input.KeyCode == Enum.KeyCode.Up and -1 or 1)
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape and w.Visible then
			if w._searchOpen or w._popup or w._modal then w:CloseMenu()
			elseif w.Fullscreen then w:SetFullscreen(false) end
			return
		end
		if w._modal or processed or UserInputService:GetFocusedTextBox() or w._binding then return end
		if input.KeyCode == w.ToggleKey then
			w:Toggle()
		elseif w.Visible and input.KeyCode == Enum.KeyCode.K and control() and not w._loading then
			w:FocusSearch()
		end
	end))
	w:_track(UserInputService.InputChanged:Connect(function(input)
		if not w.Visible or w._loading or w._modal or w._searchOpen or w._popup then return end
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		local cursor = UserInputService:GetMouseLocation()
		if not pointInside(w.Shell, cursor) then return end
		if not control() then
			local page = w.DisplayedTab
			if page and not w._onboarding and page.SmoothWheel and pointInside(page.Scroll, cursor) then
				page:_wheel(input.Position.Z)
			end
			return
		end

		local scale = w.UserScale + input.Position.Z * 0.03
		local slider = w.Flags.interface_scale
		if slider then slider:Set(scale) else w:SetScale(scale) end
	end))
	w:_track(w.Gui.AncestryChanged:Connect(function(_, parent)
		if not parent and not w._destroyed then w:Destroy() end
	end))
	w.Gui.DescendantAdded:Connect(function(node)
		if node:IsA("TextBox") then
			task.defer(function()
				if node.Parent and not node:GetAttribute("AffectionEditor") then smoothBox(w, node) end
			end)
		end
	end)
	table.insert(self.Windows, w)
	self.ActiveWindow = w
	if options.Theme and options.Theme ~= w.Theme then w:SetTheme(options.Theme) end
	w.Backdrop.BackgroundTransparency = w.BackdropTransparency
	w.Gui.Enabled = w.Visible
	if w._paintQueue then task.defer(function() w:_present() end) end
	return w
end

function Window:OpenSearch()
	if self._loading then return end
	self._searchOpen = true
	self.SearchPanel.Visible = true
	tween(self.SearchPanel, Easing.Hover, { GroupTransparency = 0 })
end

function Window:CloseSearch()
	if not self._searchOpen then return end
	self._searchOpen = false
	self.Search:ReleaseFocus()
	self.Search.Text = ""
	self._firstResult, self._currentResult = nil, nil
	self._searchIndex = 0
	tween(self.SearchPanel, Easing.Fast, { GroupTransparency = 1 })
	task.delay(self.MotionEnabled and 0.15 or 0, function()
		if not self._destroyed and not self._searchOpen then self.SearchPanel.Visible = false end
	end)
end

function Window:FocusSearch()
	if self._loading or self._modal then return end
	if not self.Visible then self:SetVisible(true) end
	self.Search:CaptureFocus()
end

function Window:_collectSearchResults(query)
	query = string.lower(tostring(query or "")):gsub("^%s+", ""):gsub("%s+$", "")
	local results = {}
	if self._setupSearch then return self._setupSearch(query) end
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

function Window:_jump(result)
	if result.Action then self:CloseSearch() result.Action() return end
	local page = result.Tab
	self:CloseSearch()
	self:SelectTab(page)
	local section = result.Section
	if not section then return end
	section:SetCollapsed(false, true)
	task.delay(self.MotionEnabled and 0.17 or 0, function()
		if self.ActiveTab ~= page or self._destroyed then return end
		local item = result.Element and result.Element.Root or section.Header
		if not item.Parent then return end
		if not (section.Side == "Right" and page.Pinned) then
			local y = (item.AbsolutePosition.Y - page.Content.AbsolutePosition.Y) / self.Scale.Scale
			page:ScrollTo(y - 64)
		end
		local glow = frame(item, "Found", xy(0, 0), fillParent, Palette.White, 9, 9)
		glow.BackgroundTransparency = 1
		tween(glow, Easing.Hover, { BackgroundTransparency = 0.91 })
		task.delay(0.35, function()
			if glow.Parent then tween(glow, Easing.Slow, { BackgroundTransparency = 1 }) end
			task.delay(0.72, function() glow:Destroy() end)
		end)
	end)
end

function Window:_moveSearch(delta)
	local count = math.min(#(self._matches or {}), 6)
	if count < 1 then return end
	local previous = self._searchIndex or 0
	local index = previous + delta
	if index > count then index = 1 elseif index < 1 then index = count end
	self._searchIndex = index
	self._currentResult = self._matches[index]
	for i, entry in ipairs(self._resultRows) do
		local alpha = i == index and 0.26 or 1
		tween(entry.Button, Easing.Fast, { BackgroundTransparency = alpha })
	end
end

function Window:ApplySearch(query)
	if self._loading then return end
	local wasOpen = self._searchOpen
	if not wasOpen then self:OpenSearch() end
	local results = self:_collectSearchResults(query)
	local count = math.min(#results, 6)
	self._matches = results
	self._firstResult, self._currentResult, self._searchIndex = results[1], nil, 0
	self._resultRows = self._resultRows or {}
	local target = xy(336, math.max(1, count) * 40 + 12)
	tween(self.SearchPanel, wasOpen and Easing.Hover or Easing.Immediate, { Size = target })
	if not self._emptySearch then
		self._emptySearch = caption(self.SearchResults, "No matches", 14, Palette.Muted, xy(0, 0), fillParent, middle)
	end
	self._emptySearch.Visible = count == 0
	-- Keep the rows alive while typing. The callbacks always resolve against
	-- the most recent result set, never an old closure from an earlier query.
	for i = 1, math.max(count, #self._resultRows) do
		local result = results[i]
		local view = self._resultRows[i]
		if not view then
			local row = hit(self.SearchResults, "Go", xy(0, (i - 1) * 40), rect(1, 0, 0, 40))
			addCorner(row, 10)
			row.BackgroundColor3 = Palette.FieldHover
			view = {
				Button = row,
				Icon = iconAt(row, result.Icon, 17, xy(20, 20), Palette.Subtext),
				Title = caption(row, "", 14, Palette.Text, xy(40, 0), xy(182, 40)),
				Page = caption(row, "", 12, Palette.Muted, rect(1, -101, 0, 0), xy(87, 40), alignRight),
			}
			self._resultRows[i] = view
			row.MouseEnter:Connect(function() self:_moveSearch(i - (self._searchIndex or 0)) end)
			row.Activated:Connect(function()
				local selected = self._matches[i]
				if selected and self._searchOpen then self:_jump(selected) end
			end)
		end
		view.Button.Visible = result ~= nil
		tween(view.Button, Easing.Fast, { BackgroundTransparency = 1 })
		if result then
			if view.Icon:GetAttribute("AffectionIcon") ~= result.Icon then applyIcon(view.Icon, self.IconProvider, result.Icon) end
			view.Title.Text = result.Title
			view.Page.Text = result.Section and result.Tab.Name or ""
		end
	end
end

local ToastKinds = {
	Default = "info",
	Success = "check",
	Warning = "triangle-alert",
	Danger = "x",
}

function Window:_reflowToasts()
	local y = 78
	for i, entry in ipairs(self._toasts) do
		local item = entry.Root
		local target = rect(1, -22, 1, -y)
		if i == 1 and not entry.Shown then
			item.Position = target + xy(9, 0)
			entry.Shown = true
		end
		tween(item, Easing.Smooth, { Position = target, GroupTransparency = 0 })
		y = y + item.Size.Y.Offset + 8
	end
end

function Window:Notify(options)
	if type(options) == "string" then options = { Title = options } end
	options = options or {}
	if self._destroyed then return end
	local message = tostring(options.Content or options.Description or "")
	local full = message ~= ""
	local h = math.max(full and 60 or 44, options.Height or 0)
	local width = clamp(options.Width or (full and 248 or 218), 164, 430)
	local toast = create("CanvasGroup", {
		Name = "Notification",
		BackgroundColor3 = Palette.SurfaceRaised,
		GroupTransparency = 1,
		Size = xy(width, h),
		ZIndex = 151,
		AnchorPoint = Vector2.new(1, 1),
		Parent = self.ToastLayer,
	})
	addCorner(toast, 14)
	local symbol = options.Icon or ToastKinds[options.Type or "Default"] or "info"
	iconAt(toast, symbol, 18, rect(0, 23, 0.5, 0), Palette.Text)
	caption(toast, options.Title or self.Title, 15, Palette.Text,
		rect(0, 42, 0.5, full and -21 or -12), xy(width - 55, 24), nil, medium)
	if full then
		caption(toast, message, 13, Palette.Subtext, rect(0, 42, 0.5, 1), xy(width - 55, 20))
	end
	local list = self._toasts or {}
	self._toasts = list
	local entry = { Root = toast }
	local function dismiss(immediate)
		local index = table.find(list, entry)
		if not index then return end
		table.remove(list, index)
		if toast.Parent then
			if immediate or not self.MotionEnabled then
				toast:Destroy()
			else
				tween(toast, Easing.Hover, { Position = toast.Position + xy(11, 0), GroupTransparency = 1 })
				task.delay(0.24, function() if toast.Parent then toast:Destroy() end end)
			end
		end
		if not self._destroyed then self:_reflowToasts() end
	end
	entry.Dismiss = dismiss
	while #list >= 3 do list[#list].Dismiss(true) end
	table.insert(list, 1, entry)
	local close = hit(toast, "Dismiss", xy(0, 0), fillParent, 4)
	close.Activated:Connect(function() dismiss(false) end)
	self:_reflowToasts()
	task.delay(options.Duration or 2.8, function() dismiss(false) end)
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
		Position = UDim2.fromOffset(self.LayoutWidth - width - 18, 46),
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
		local label = textLabel(button, item.Name or item.Label or "Action", 14, Palette.Subtext, Enum.FontWeight.Medium)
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
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 121,
		Parent = window.ModalLayer,
	})
	local sheet = create("CanvasGroup", {
		BackgroundColor3 = Palette.SurfaceRaised,
		GroupTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(options.Width or 360, height or 250),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 122,
		Parent = window.ModalLayer,
	})
	addCorner(sheet, 16)
	veil.Active = true
	addCorner(veil, window.Fullscreen and 0 or window.Radius)
	tween(veil, Easing.Hover, { BackgroundTransparency = 0.34 })
	sheet.Destroying:Connect(function() if veil.Parent then veil:Destroy() end end)
	window._modal = sheet
	local title = textLabel(sheet, options.Title or "", 16, Palette.Text, Enum.FontWeight.Medium)
	title.Position = UDim2.fromOffset(22, 18)
	title.Size = UDim2.new(1, -44, 0, 24)
	local body = textLabel(sheet, options.Content or options.Description or "", 14, Palette.Subtext, Enum.FontWeight.Regular)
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
		TextSize = 14,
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
		TextSize = 14,
		Size = UDim2.fromOffset(108, 34),
		Position = UDim2.new(1, -116, 1, -52),
		Parent = sheet,
	})
	setFont(confirm, Enum.FontWeight.Medium)
	addCorner(confirm, 9)
	local closed = false
	local function finish(result)
		if closed or not sheet.Parent then return end
		closed = true
		if sheet.Parent then
			tween(sheet, chooseMotion(self, false, Easing.Fast), { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.5) })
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
		TextSize = 14,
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
		TextSize = 14,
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
		TextSize = 14,
		Size = UDim2.fromOffset(108, 34),
		Position = UDim2.new(1, -116, 1, -52),
		Parent = sheet,
	})
	setFont(confirm, Enum.FontWeight.Medium)
	addCorner(confirm, 9)
	local closed = false
	local function finish(value, accepted)
		if closed or not sheet.Parent then return end
		closed = true
		if sheet.Parent then
			tween(sheet, chooseMotion(self, false, Easing.Fast), { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.5) })
			tween(veil, Easing.Fast, { BackgroundTransparency = 1 })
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
	input.FocusLost:Connect(function(enter) if enter then finish(input.Text, true) end end)
	return { Input = input, Close = function() finish(nil, false) end, Submit = function() finish(input.Text, true) end }
end

local function themeSamples(parent, y, selected, change)
	local strip = frame(parent, "Appearance", xy(0, y), rect(1, 0, 0, 94))
	local views = {}
	local function paint(theme, instant)
		for name, view in pairs(views) do
			local timing = instant and Easing.Immediate or Easing.Hover
			local active = name == theme
			tween(view.Button, timing, { BackgroundColor3 = active and Palette.FieldHover or Palette.Surface })
			tween(view.Tick, timing, { ImageTransparency = active and 0 or 1 })
			tween(view.Label, timing, { TextColor3 = active and Palette.White or Palette.Muted })
		end
	end
	for i, name in ipairs({ "Dark", "Light" }) do
		local dark = i == 1
		local btn = hit(strip, name, rect((i - 1) / 2, dark and 0 or 5, 0, 0), rect(0.5, -5, 1, 0))
		btn.BackgroundTransparency = 0
		addCorner(btn, 11)
		local paper = frame(btn, "Sample", xy(7, 7), rect(1, -14, 0, 55), grey(dark and 8 or 241), 6)
		paper:SetAttribute("KeepColors", true)
		local ink = grey(dark and 40 or 205)
		for j, dot in ipairs({ Color3.fromRGB(226, 95, 85), Color3.fromRGB(239, 209, 98), Color3.fromRGB(127, 207, 111) }) do
			frame(paper, "Light", xy(7 + (j - 1) * 5, 5), xy(3, 3), dot, 2)
		end
		frame(paper, "Search", rect(0.5, -17, 0, 5), xy(34, 4), ink, 2)
		for j = 0, 1 do
			local card = frame(paper, "Column", rect(0.5 * j, j == 0 and 7 or 2, 0, 14), rect(0.5, -9, 0, 34), grey(dark and 23 or 226), 4)
			for k = 0, 2 do
				frame(card, "Line", xy(5, 6 + k * 9), rect(k == 2 and 0.6 or 1, -10, 0, 4), ink, 2)
			end
		end
		local label = caption(btn, name, 13, Palette.Text, xy(10, 64), rect(1, -34, 0, 26))
		local tick = iconAt(btn, "circle-check", 15, rect(1, -17, 0, 77), Palette.White)
		views[name] = { Button = btn, Tick = tick, Label = label }
		btn.Activated:Connect(function()
			change(name)
			paint(name)
		end)
		btn.MouseEnter:Connect(function() tween(paper, Easing.Hover, { Position = xy(7, 5) }) end)
		btn.MouseLeave:Connect(function() tween(paper, Easing.Hover, { Position = xy(7, 7) }) end)
	end
	paint(selected, true)
	return paint
end

function Window:OpenOnboarding(options)
	if self._onboarding and self._onboarding.Parent then return self._onboarding end
	options = options or self.SetupOptions or {}
	self.SetupOptions = options
	self:CloseMenu()
	self.PageLayer.Visible = false
	self.Dock.Visible = false
	self.Search.TextEditable = true
	local panel = frame(self.Shell, "Setup", rect(0.5, 0, 0.5, 19.5), xy(836, 513), nil, nil, 40)
	panel.AnchorPoint = center
	self._onboarding = panel
	local left = frame(panel, "Brand", xy(0, 0), xy(410, 513), grey(9), 15)
	left:SetAttribute("KeepColors", true)
	local cover = lightStudy(left, "silver", 15)
	if self.Cover == "Violet" then
		local original = create("ImageLabel", {
			Name = "Original",
			BackgroundTransparency = 1,
			Image = "rbxassetid://128516535074128",
			Size = rect(1, 29, 1, 41),
			Position = xy(-14, -24),
			ZIndex = 0,
			Parent = left,
		})
		local function update()
			cover.Visible = not original.IsLoaded
		end
		original:GetPropertyChangedSignal("IsLoaded"):Connect(update)
		update()
	end
	local brand = frame(left, "Steps", rect(0.5, 0, 0.5, 59), xy(274, 334), nil, nil, 3)
	brand.AnchorPoint = center
	wordmark(brand, 33)
	caption(brand, "Get started with us", 26, grey(251), xy(0, 62), rect(1, 0, 0, 37), middle, medium)
	caption(brand, "Set up Affection in three steps.", 15, grey(173), xy(0, 106), rect(1, 0, 0, 24), middle)
	local steps = {}
	local step, busy, reached = 1, false, 1
	local show
	local stepNames = { "Redeem your key", "Customize Affection", "Final steps" }
	for i, name in ipairs(stepNames) do
		local item = hit(brand, name, xy(25, 167 + (i - 1) * 58), xy(224, 48))
		item.BackgroundTransparency = 0
		addCorner(item, 12)
		local number = frame(item, "Number", xy(17, 15), xy(18, 18), grey(50), 9)
		local digit = caption(number, tostring(i), 11, grey(187), xy(0, 0), fillParent, middle, medium)
		local tick = iconAt(number, "check", 12, UDim2.fromScale(0.5, 0.5), grey(231))
		tick.ImageTransparency = 1
		local title = caption(item, name, 15, grey(165), xy(51, 0), xy(165, 48))
		steps[i] = { item, number, digit, title, tick }
		item.Activated:Connect(function()
			if i <= reached and i ~= step and not busy then show(i) end
		end)
		item.MouseEnter:Connect(function()
			if i < step then tween(item, Easing.Hover, { BackgroundColor3 = grey(53) }) end
		end)
		item.MouseLeave:Connect(function()
			if i < step then tween(item, Easing.Hover, { BackgroundColor3 = grey(40) }) end
		end)
	end
	local right = frame(panel, "Form", rect(0.49, 12, 0, 0), rect(0.51, -12, 1, 0))
	local formCenter = 0
	self._layoutSetup = function(width, height, timing)
		local h = math.min(height - 53, 618)
		local w = math.min(width - 14, 1008, h * 1.74)
		local artWidth = math.min(w * 0.491, h * 410 / 513)
		local artHeight = math.min(h, artWidth * 513 / 410)
		formCenter = (artWidth + 12) * 0.5
		tween(panel, timing, { Size = xy(w, h) })
		tween(left, timing, { Size = xy(artWidth, artHeight), Position = xy(0, (h - artHeight) / 2) })
		tween(right, timing, {
			Size = xy(w - artWidth - 12, h),
			Position = rect(0.5, step == 3 and 0 or formCenter, 0.5, 0),
		})
	end
	right.AnchorPoint = center
	self._layoutSetup(self.LayoutWidth, self.LayoutHeight, Easing.Immediate)

	local pages = {}
	local function form(index, height, symbol, title)
		local page = frame(right, title, rect(0.5, 0, 0.5, index == 3 and -7 or -19), xy(index == 1 and 304 or 280, height))
		page.AnchorPoint = center
		page.Visible = index == 1
		iconAt(page, symbol, 40, rect(0.5, 0, 0, 22), Palette.Text)
		caption(page, title, 27, Palette.Text, xy(0, 48), rect(1, 0, 0, 40), middle, medium)
		pages[index] = page
		return page
	end
	local access = form(1, 338, "key-round", "Redeem your key")
	local message = caption(access, "Enter your access key to continue.", 14, Palette.Muted,
		xy(0, 89), rect(1, 0, 0, 22), middle)
	caption(access, "Access key", 14, Palette.Subtext, xy(0, 133), rect(1, 0, 0, 21))
	local keyHolder = frame(access, "Key", xy(0, 158), rect(1, 0, 0, 39), Palette.SurfaceRaised, 11)

	local key = create("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Text = "",
		PlaceholderText = "Enter your key",
		TextColor3 = Palette.Text,
		PlaceholderColor3 = Palette.Muted,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = xy(14, 0),
		Size = rect(1, -55, 1, 0),
		Parent = keyHolder,
	})
	setFont(key)
	local hide = smoothBox(self, key, true)
	local secret = true
	local eye
	local _, toggleIcon = iconButton(keyHolder, "eye", rect(1, -21, 0.5, 0), 16, function()
		secret = not secret
		hide(secret)
		applyIcon(eye, self.IconProvider, secret and "eye" or "eye-off")
	end)
	eye = toggleIcon
	local verify = options.ValidateKey
	local function advance(skip)
		if busy or step ~= 1 then return end
		key:ReleaseFocus()
		if not key.Text:find("%S") and (verify or (skip ~= true and not options.GetKey)) then
			key:CaptureFocus()
			return
		end
		if verify then
			busy = true
			key.TextEditable = false
			setTextAnimated(message, "Checking key…")
			local ok, valid, why = pcall(verify, key.Text)
			if not panel.Parent then return end
			busy = false
			key.TextEditable = true
			if not ok or valid ~= true then
				setTextAnimated(message, ok and (why or "Check your key") or "Couldn’t check your key")
				return
			end
		end
		message.Text = "Enter your access key to continue."
		show(2)
	end
	key.Focused:Connect(function() tween(keyHolder, Easing.Hover, { BackgroundColor3 = Palette.Field }) end)
	key.FocusLost:Connect(function(enter)
		tween(keyHolder, Easing.Hover, { BackgroundColor3 = Palette.SurfaceRaised })
		if enter then advance() end
	end)
	local enter, enterLabel, enterArrow = actionButton(access, verify and "Activate key" or "Continue",
		"arrow-right", true, xy(0, 211), rect(1, 0, 0, 40), advance)
	local function updateAction(instant)
		local pending = (verify ~= nil or not options.GetKey) and not key.Text:find("%S")
		if pending == enter:GetAttribute("Waiting") then return end
		enter:SetAttribute("Waiting", pending)
		local timing = instant and Easing.Immediate or Easing.Hover
		tween(enter, timing, { BackgroundColor3 = pending and Palette.ShellRaised or Palette.White })
		tween(enterLabel, timing, { TextColor3 = pending and Palette.Muted or Palette.Black })
		tween(enterArrow, timing, { ImageColor3 = pending and Palette.Muted or Palette.Black })
	end
	updateAction(true)
	key:GetPropertyChangedSignal("Text"):Connect(function() updateAction(false) end)
	if options.GetKey then
		actionButton(access, "Get a key", "external-link", false, xy(0, 262), rect(1, 0, 0, 40), function() safe(options.GetKey) end)
	elseif not verify then
		local skip = buttonLabel(access, "Skip", 14, Palette.Muted, nil, middle)
		skip.Size, skip.Position = rect(1, 0, 0, 38), xy(0, 259)
		skip.Activated:Connect(function() key.Text = "" advance(true) end)
	end
	if type(options.Help) == "function" then
		local help = buttonLabel(access, "Need help?", 13, Palette.Muted, nil, middle)
		help.Position, help.Size = xy(0, 308), rect(1, 0, 0, 28)
		help.Activated:Connect(function() safe(options.Help) end)
	end
	local prefs = form(2, 421, "settings", "Make it yours")
	caption(prefs, "Customize Affection to suit your preferences.", 13, Palette.Muted,
		xy(0, 89), rect(1, 0, 0, 21), middle)
	caption(prefs, "Appearance", 14, Palette.Subtext, xy(0, 126), rect(1, 0, 0, 22))
	self._themeSamples = themeSamples(prefs, 151, self.Theme, function(name)
		self:SetTheme(name)
	end)
	caption(prefs, "Menu keybind", 15, Palette.Text, xy(0, 258), xy(163, 22), nil, medium)
	caption(prefs, "Show or hide the menu.", 13, Palette.Muted, xy(0, 278), xy(182, 19))
	local bind = buttonLabel(prefs, keyCaption(self.ToggleKey), 13, Palette.Text, nil, middle)
	bind.Size, bind.Position = xy(86, 30), xy(194, 262)

	bind.BackgroundColor3, bind.BackgroundTransparency = Palette.Field, 0
	addCorner(bind, 8)
	bind.Activated:Connect(function()
		self:_listenKey(bind, self.ToggleKey.Name, function(keyName)
			self:SetToggleKey(keyName)
			if self.Flags.menu_key then self.Flags.menu_key:Set(keyName, true) end
		end)
	end)
	caption(prefs, "Interface animations", 15, Palette.Text, xy(0, 309), xy(220, 22), nil, medium)
	caption(prefs, "Smooth motion between views.", 13, Palette.Muted, xy(0, 329), xy(226, 19))
	local paint
	paint = switch(prefs, rect(1, 0, 0, 328), self.MotionEnabled, function(enabled)
		paint(enabled)
		self:SetMotion(enabled)
		if self.Flags.interface_motion then self.Flags.interface_motion:Set(enabled, true) end
	end)
	actionButton(prefs, "Continue", "arrow-right", true, xy(0, 370), rect(1, 0, 0, 40), function() show(3) end)
	local finish = form(3, 180, "check", "You’re all set.")
	caption(finish, "Welcome to Affection.", 14, Palette.Muted, xy(0, 92), rect(1, 0, 0, 21), middle)
	local curtain = frame(panel, "Transition", xy(0, 0), fillParent, Palette.Shell, nil, 25)
	curtain.BackgroundTransparency, curtain.Visible = 1, false
	local socials = frame(right, "Links", rect(0.5, 0, 1, -21), xy(0, 32))
	socials.AnchorPoint = center
	local linkCount = 0
	for _, entry in ipairs({
		{ "Discord", "122829741481584" },
		{ "YouTube", "85592901124329" },
		{ "Telegram", "80810391923936" },
	}) do
		local callback = options.Links and options.Links[entry[1]]
		if type(callback) == "function" then
			local button = hit(socials, entry[1], xy(linkCount * 38, 0), xy(35, 32))
			local glyph = create("ImageLabel", {
				Name = entry[1],
				BackgroundTransparency = 1,
				Image = "rbxassetid://" .. entry[2],
				ScaleType = Enum.ScaleType.Fit,
				ImageColor3 = Palette.Muted,
				ImageTransparency = 0.4,
				Size = xy(23, 23),
				AnchorPoint = center,
				Position = UDim2.fromScale(0.5, 0.5),
				Parent = button,
			})
			button.MouseEnter:Connect(function()
				tween(glyph, Easing.Hover, { ImageTransparency = 0, Size = xy(26, 26) })
			end)
			button.MouseLeave:Connect(function()
				tween(glyph, Easing.Hover, { ImageTransparency = 0.4, Size = xy(23, 23) })
			end)
			button.Activated:Connect(function() safe(callback) end)
			linkCount = linkCount + 1
		end
	end
	socials.Size = xy(linkCount * 38, 32)
	local function done()
		if step ~= 3 or busy then return end
		self:CloseMenu()
		busy = true
		local submitted = key.Text
		key.Text = ""
		self:_change(self.Shell, self.Blind, function()
			self._setupBack, self._setupForward, self._setupSearch = nil, nil, nil
			self._layoutSetup, self._themeSamples, self._onboarding = nil, nil, nil
			panel:Destroy()
			self.Search.TextEditable = true
			self.PageLayer.Visible = true
			self:_dock(true)
			safe(options.Callback, submitted, self.MotionEnabled, self.UserScale, self.ToggleKey.Name)
			submitted = nil
		end, 1, false)
	end
	actionButton(finish, "Get started", "arrow-right", true, xy(0, 138), rect(1, 0, 0, 42), done)
	local function arrows(timing)
		tween(self.BackIcon, timing, { ImageTransparency = step > 1 and 0 or 0.52 })
		tween(self.NextIcon, timing, { ImageTransparency = step < reached and 0 or 0.52 })
	end
	key:GetPropertyChangedSignal("Text"):Connect(function()
		if step == 1 then
			reached = 1
			arrows(Easing.Fast)
		end
	end)
	show = function(index, instant)
		if busy or not panel.Parent then return end
		if self._binding then self._binding() end
		self:CloseSearch()
		index = clamp(index, 1, 3)
		local sign = index > step and 1 or -1
		step = index
		reached = math.max(step, reached)
		local timing = instant and Easing.Immediate or Easing.Smooth
		arrows(timing)
		for i, entry in ipairs(steps) do
			local current, complete = i == step, i < step
			tween(entry[1], timing, { BackgroundColor3 = current and grey(247) or grey(40) })
			tween(entry[2], timing, { BackgroundColor3 = current and grey(12) or grey(64) })
			tween(entry[3], timing, {
				TextTransparency = complete and 1 or 0,
				TextColor3 = current and grey(250) or grey(198),
			})
			tween(entry[4], timing, { TextColor3 = current and grey(14) or grey(159) })
			tween(entry[5], timing, { ImageTransparency = complete and 0 or 1 })
		end
		-- The cover is stationary between key and preferences. Only the final
		-- step releases both columns and recentres the form.
		local wide = index == 3 or not left.Visible
		curtain.Size = wide and fillParent or right.Size
		curtain.AnchorPoint = center
		curtain.Position = wide and UDim2.fromScale(0.5, 0.5) or right.Position
		if not instant and self.MotionEnabled then
			for _, oldPage in ipairs(pages) do
				if oldPage.Visible then
					tween(oldPage, Easing.Fast, { Position = rect(0.5, -sign * 9, 0.5, oldPage.Position.Y.Offset) })
				end
			end
		end
		self:_change(right, curtain, function()
			for i, page in ipairs(pages) do page.Visible = i == index end
			left.Visible = index ~= 3
			local target = index == 3 and 0 or formCenter
			right.Position = rect(0.5, target, 0.5, 0)
			local page = pages[index]
			local y = index == 3 and -7 or -19
			if not instant and self.MotionEnabled then page.Position = rect(0.5, sign * 11, 0.5, y) end
			tween(page, timing, { Position = rect(0.5, 0, 0.5, y) })
		end, sign, instant)
	end
	self._setupBack = function()
		if step > 1 then show(step - 1) end
	end
	self._setupForward = function()
		if step < reached then show(step + 1) end
	end
	self._setupSearch = function(query)
		local results = {}
		local function entry(title, icon, action)
			if title:lower():find(query, 1, true) then
				table.insert(results, { Title = title, Icon = icon, Action = action })
			end
		end
		entry("Access key", "key-round", function()
			if step ~= 1 then show(1) end
			task.delay(self.MotionEnabled and 0.19 or 0, function()
				if key.Parent and step == 1 then key:CaptureFocus() end
			end)
		end)
		entry(self.Theme == "Light" and "Dark mode" or "Light mode", "sun", function()
			self:SetTheme(self.Theme == "Light" and "Dark" or "Light")
		end)
		if reached >= 2 then
			entry("Appearance", "settings", function() show(2) end)
			entry("Menu keybind", "keyboard", function()
				show(2)
				task.delay(self.MotionEnabled and 0.19 or 0, function()
					if bind.Parent and step == 2 then
						self:_listenKey(bind, self.ToggleKey.Name, function(name)
							self:SetToggleKey(name)
							if self.Flags.menu_key then self.Flags.menu_key:Set(name, true) end
						end)
					end
				end)
			end)
		end
		return results
	end

	show(1, true)
	return panel
end

Window.Onboarding = Window.OpenOnboarding

local function configName(raw)
	-- Escape disallowed path characters, preserving non-Latin profile names.
	local name = tostring(raw or ""):match("^%s*(.-)%s*$")
	if name == "" then return "Default" end
	name = name:gsub('[%z\1-\31/\\:*?"<>|%.]', "_")
	local upper = name:upper()
	if upper == "CON" or upper == "PRN" or upper == "AUX" or upper == "NUL"
		or upper:match("^COM%d$") or upper:match("^LPT%d$") then
		name = "_" .. name
	end
	return name
end

function Window:SaveConfig(name)
	name = configName(name)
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
	name = configName(name)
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
	return self:_restore(values)
end

function Window:_restore(values)
	if type(values) ~= "table" then return false, "Invalid profile" end
	-- Accept old profiles with either name for a previously duplicated field.
	if not values.frame_style and values.style then values.frame_style = values.style end
	if not values.visual_color and values.guide_color then values.visual_color = values.guide_color end
	local previous = {}
	local pending = {}
	for _, item in ipairs(self.Elements) do
		local flag = item.Flag
		if flag and values[flag] ~= nil then
			local original = saveableValue(item)
			local incoming = values[flag]
			if type(incoming) ~= type(original) then return false, "Invalid " .. flag end
			if type(incoming) == "number" and (incoming ~= incoming or math.abs(incoming) == math.huge) then
				return false, "Invalid " .. flag
			end
			if item.Type == "Position" then
				for _, axis in ipairs({ "X", "Y", "Z" }) do
					if type(incoming[axis]) ~= "number" or math.abs(incoming[axis]) > 100000 then
						return false, "Invalid coordinate"
					end
				end
			elseif item.Type == "ToggleNumber" then
				if type(incoming.Enabled) ~= "boolean" or type(incoming.Number) ~= "number" then
					return false, "Invalid " .. flag
				end
			elseif item.Type == "RangeSlider" then
				if type(incoming[1]) ~= "number" or type(incoming[2]) ~= "number" then return false, "Invalid range" end
			elseif item.Type == "Keybind" then
				local ok, code = pcall(function() return Enum.KeyCode[incoming] end)
				if not ok or not code then return false, "Invalid key" end
			elseif item.Type == "Dropdown" or item.Type == "Segmented" then
				local options = item.Options.Options or item.Options.Values or {}
				if not table.find(options, incoming) then return false, "Unknown choice" end
			end
			previous[flag] = clone(original)
			table.insert(pending, item)
		end
	end
	if #pending == 0 then return false, "No matching settings" end
	for i, item in ipairs(pending) do
		if not setElementValue(item, clone(values[item.Flag]), true) then
			for j = 1, i do
				local undo = pending[j]
				setElementValue(undo, previous[undo.Flag], true)
			end
			return false, "Couldn’t load " .. item.Name
		end
	end
	-- Restore callbacks use the same value types as interactive changes.
	self._restoring = true
	for _, item in ipairs(pending) do
		local callback = item.Options and item.Options.Callback
		local value = item.Get and item:Get()
		if item.Type == "RangeSlider" then
			safe(callback, value[1], value[2], item)
		else
			safe(callback, value, item)
		end
	end
	self._restoring = nil
	return true
end

function Window:ResetConfig()
	local defaults = {}
	for _, item in ipairs(self.Elements) do
		if item.Flag and item.DefaultValue ~= nil then defaults[item.Flag] = clone(item.DefaultValue) end
	end
	return self:_restore(defaults)
end

function Window:ExportConfig()
	local values = {}
	for _, element in ipairs(self.Elements) do
		if element.Flag then values[element.Flag] = saveableValue(element) end
	end
	local ok, encoded = pcall(function() return HttpService:JSONEncode(values) end)
	if not ok then return nil, false end
	return encoded, self.Library.Capabilities:Copy(encoded)
end

function Window:ImportConfig(raw)
	local ok, values = pcall(function() return HttpService:JSONDecode(raw) end)
	if not ok then return false, "Invalid profile" end
	return self:_restore(values)
end

function Window:CreateConfigTab(options)
	options = options or {}
	local tab = self:CreateTab({ Name = options.Name or "Settings", Icon = options.Icon or "settings" })
	local section = tab:CreateSection({ Name = "Profiles", Icon = "folder" })
	local input = section:CreateInput({ Name = "Name", CurrentValue = options.FileName or "Default" })
	local function profileButton(save)
		section:CreateButton({
			Name = save and "Save profile" or "Load profile",
			Icon = save and "save" or "folder-open",
			Callback = function()
				local name = configName(input.Input.Text)
				local operation = save and self.SaveConfig or self.LoadConfig
				local ok, err = operation(self, name)
				self:Notify({
					Title = ok and (save and "Saved" or "Loaded") or (save and "Save failed" or "Load failed"),
					Content = ok and name or tostring(err),
				})
			end,
		})
	end
	profileButton(true)
	profileButton(false)
	section:CreateButton({
		Name = "Reset defaults",
		Icon = "rotate-ccw",
		Callback = function()
			self:Confirm({ Title = "Reset settings?", ConfirmText = "Reset", Callback = function(yes)
				if yes then self:ResetConfig() end
			end })
		end,
	})
	local appearance = tab:CreateSection({ Name = "Appearance", Icon = "monitor", Side = "Right" })
	appearance:CreateSlider({
		Name = "Interface scale",
		Range = { self.MinScale, self.MaxScale },
		Increment = 0.01,
		CurrentValue = self.UserScale,
		Flag = "__scale",
		Format = function(n) return tostring(math.floor(n * 100 + 0.5)) .. "%" end,
		Callback = function(value) self:SetScale(value) end,
	})
	appearance:CreateToggle({
		Name = "Interface motion",
		CurrentValue = self.MotionEnabled,
		Flag = "__motion",
		Callback = function(value) self:SetMotion(value) end,
	})
	appearance:CreateButton({ Name = "Run setup", Icon = "arrow-right", Callback = function() self:OpenOnboarding() end })
	return tab
end

function Window:SetTheme(name)
	local nextTheme = name == "Light" and "Light" or "Dark"
	if activeTheme == nextTheme then return end
	local previous = Palette
	Palette = clone(nextTheme == "Light" and LightPalette or DarkPalette)
	indexColors(Palette)
	activeTheme = nextTheme
	for _, window in ipairs(self.Library.Windows) do
		window.Theme = nextTheme
		window:RefreshTheme(previous)
		if window.Flags.theme then window.Flags.theme:Set(nextTheme, true) end
		if window._themeSamples then window._themeSamples(nextTheme) end
		if window._updateThemeIcon then window._updateThemeIcon() end
		safe(window._onThemeChanged, nextTheme, window)
	end
end

function Window:RefreshTheme(previous)
	local oldKeys = {}
	for role, value in pairs(previous or {}) do oldKeys[colorID(value)] = role end
	local function visit(node, visible)
		if node:GetAttribute("KeepColors") then return end
		if node:IsA("GuiObject") then
			visible = visible and node.Visible
			local bindings = paletteBindings[node]
			local goals = {}
			local function resolve(field)
				local role = bindings and bindings[field] or oldKeys[colorID(node[field])]
				if role and Palette[role] then goals[field] = Palette[role] end
			end
			resolve("BackgroundColor3")
			if isText(node) then resolve("TextColor3") end
			if node:IsA("ImageLabel") or node:IsA("ImageButton") then resolve("ImageColor3") end
			if node:IsA("TextBox") then resolve("PlaceholderColor3") end
			if node:IsA("ScrollingFrame") then resolve("ScrollBarImageColor3") end
			-- A hover must not cancel an unrelated text colour tween.
			for field, target in pairs(goals) do
				tween(node, visible and Easing.Hover or Easing.Immediate, { [field] = target })
			end
		end
		for _, child in ipairs(node:GetChildren()) do
			if child:IsA("GuiObject") then visit(child, visible) end
		end
	end
	visit(self.Gui, self.Visible)
	if not self._onboarding then self:_dock(true) end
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
	local body = textLabel(card, options.Content or options.Description or "", 13, Palette.Subtext, Enum.FontWeight.Regular)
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
	local valueLabel = textLabel(row, tostring(options.CurrentValue or options.Default or "—"), 14, Palette.Text, Enum.FontWeight.Medium, Enum.TextXAlignment.Right)
	valueLabel.AnchorPoint = Vector2.new(1, 0)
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
	local head = options.Height or (options.Description and 58 or 46)
	local bodyHeight = options.ContentHeight or 72
	local row, title, hover, sub = self:_row({
		Name = options.Name or "Details",
		Description = options.Description,
		Reserve = 54,
	}, head)
	row.ClipsDescendants = true
	hover.Size = rect(1, -4, 0, head)
	title.Position = xy(12, head * 0.5 - (sub and 21 or 12))
	if sub then sub.Position = xy(12, head * 0.5 + 3) end
	local press = hit(row, "Expand", xy(0, 0), rect(1, 0, 0, head), 5)
	local arrow = iconAt(row, "chevron-down", 16, rect(1, -20, 0, head * 0.5), Palette.Muted)
	local body = frame(row, "Body", xy(3, head), rect(1, -6, 0, bodyHeight), Palette.SurfaceRaised, 10)
	local content = caption(body, options.Content or "", 14, Palette.Subtext, xy(11, 6), rect(1, -22, 1, -12))
	content.TextWrapped = true
	local open = options.Open == true
	local function paint(now)
		local timing = now and Easing.Immediate or Easing.Smooth
		tween(row, timing, { Size = rect(1, 0, 0, head + (open and bodyHeight + 4 or 0)) })
		tween(arrow, timing, { Rotation = open and 180 or 0 })
		tween(content, timing, { TextTransparency = open and 0 or 1 })
		tween(body, timing, { BackgroundTransparency = open and 0 or 1 })
	end
	row:GetPropertyChangedSignal("Size"):Connect(function() self:_measure() end)
	local element = self:_mount({
		Type = "Accordion",
		Root = row,
		Body = body,
		Content = content,
		Arrow = arrow,
		Options = options,
		Flag = options.Flag,
		Open = open,
		Set = function(target, state, silent)
			open = state == true
			target.Open = open
			self:_setFlag(target, open)
			paint(false)
			if not silent then safe(options.Callback, open, target) end
			return open
		end,
		Get = function() return open end,
		GetSaveValue = function() return open end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	press.Activated:Connect(function() element:Set(not open) end)
	paint(true)
	return element
end

function Section:CreateKeybindList(options)
	options = options or {}
	local height = options.Height or 170
	local row, title = self:_row({ Name = options.Name, NoHover = true }, height)
	title.Position, title.Size = xy(12, 4), rect(1, -24, 0, 30)
	local top = options.Name and 37 or 8
	local list = create("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = rect(1, -16, 1, -top - 4),
		Position = xy(8, top),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 2,
		Parent = row,
	})
	addList(list, Enum.FillDirection.Vertical, 2)
	local bindings = options.Bindings or {}
	local element
	local function render()
		for _, child in ipairs(list:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
		list.CanvasSize = xy(0, #bindings * 33)
		for index, binding in ipairs(bindings) do
			local line = create("Frame", { BackgroundColor3 = Palette.Field, BackgroundTransparency = 1, LayoutOrder = index, Size = UDim2.new(1, 0, 0, 31), Parent = list })
			addCorner(line, 8)
			local action = textLabel(line, binding.Name or binding.Action or "Action", 14, Palette.Subtext, Enum.FontWeight.Regular)
			action.Position = UDim2.fromOffset(10, 0)
			action.TextTruncate = Enum.TextTruncate.AtEnd
			action.Size = UDim2.new(1, -124, 1, 0)
			local key = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.SurfaceRaised, Text = keyCaption(binding.Key), TextColor3 = Palette.Text, TextSize = 13, Size = UDim2.fromOffset(98, 25), Position = UDim2.new(1, -106, 0.5, -12.5), Parent = line })
			setFont(key, Enum.FontWeight.Medium)
			addCorner(key, 7)
			key.Activated:Connect(function()
				self.Window:_listenKey(key, binding.Key, function(value)
					binding.Key = value
					safe(options.OnChanged, binding, index, element)
				end)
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
	local button = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.Field, Text = options.ButtonText or "Choose", TextColor3 = Palette.Subtext, TextSize = 14, Size = UDim2.fromOffset(options.Width or 110, 30), Position = UDim2.new(1, -(options.Width or 110) - 13, 0.5, -15), Parent = row })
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
	local height = options.Height or math.max(54, math.ceil(#names / 6) * 42 + 12)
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

-- The first screen is a useful group of settings with real connections to the
-- stage, the window and the saved profile. The other pages edit the same state.
function Library:CreateShowcase(options)
	options = options or {}
	local spec = table.clone(options)
	spec.Name = options.Name or "Affection"
	local w = self:CreateWindow(spec)
	w.ConfigFolder = options.ConfigFolder or "Affection/configs"
	local avatar = w:CreateTab({ Name = "Avatar", Icon = "user", PinRight = true })
	local objects = w:CreateTab({ Name = "Objects", Icon = "box", Divider = true, PinRight = true })
	local main = w:CreateTab({ Name = "Library", Icon = "folder", Width = 99 })
	local visuals = w:CreateTab({ Name = "Visuals", Icon = "sliders-horizontal", PinRight = true })
	local settings = w:CreateTab({ Name = "Settings", Icon = "settings", Divider = true })
	local function section(page, title, icon, right)
		return page:CreateSection({ Name = title, Icon = icon, Side = right and "Right" or "Left" })
	end
	local function report(flag, value)
		w.LastChange = { Name = flag, Value = value, At = os.clock() }
		safe(options.OnChange, flag, value)
	end
	local function bind(flag, action)
		return function(value)
			if action then action(value) end
			report(flag, value)
		end
	end
	local resetStage
	local function stage(page, overlay)
		local group = page:CreateSection({ Side = "Right", Inset = 0, Bottom = 0, Gap = 0, Flat = true })
		local props = {
			Name = "Preview",
			Height = w.Height - 153,
			Model = options.Model,
			PreviewName = options.PreviewName or "Player",
			OnZoom = function(n)
				if w.Flags.zoom then w.Flags.zoom:Set(n * 100) end
			end,
			OnOrbit = function(yaw, pitch)
				if not w.Previews then return end
				local degrees = (math.deg(yaw) + 180) % 360 - 180
				if w.Flags.angle then w.Flags.angle:Set(degrees, true) end
				local other = overlay and w.Previews.Avatar or w.Previews.Visuals
				other:SetRotation(yaw, pitch)
			end,
		}
		local view = overlay and group:CreateESPPreview(props) or group:CreatePreview(props)
		view.Root:SetAttribute("KeepColors", true)
		local reset = iconButton(view.Root, "rotate-ccw", rect(1, -28, 1, -28), 18, function() if resetStage then resetStage() else view:Reset() end end)
		reset.ZIndex = 8
		function page:ResizeStage(height, timing)
			local goal = rect(1, 0, 0, height - 153)
			if not timing or timing.Time == 0 then
				view.Root.Size = goal
				group:_measure()
			else
				tween(view.Root, timing, { Size = goal })
				tween(group.Body, timing, { Size = goal })
				tween(group.Root, timing, { Size = goal })
				tween(page.Right, timing, { Size = rect(0.5, -64, 0, height - 153) })
			end
		end
		return view
	end
	local figure = stage(avatar, false)
	local guides = stage(visuals, true)
	w.Previews = { Avatar = figure, Visuals = guides }
	local function project(key)
		return function(value)
			figure:Set({ [key] = value }, true)
			guides:Set({ [key] = value }, true)
		end
	end
	local function singlePreview(key)
		return function(value) guides:Set({ [key] = value }, true) end
	end
	local function toggle(group, title, flag, initial, changed, more)
		return group:CreateToggle({
			Name = title,
			Flag = flag,
			CurrentValue = initial,
			Callback = bind(flag, changed),
			OnSettings = more,
		})
	end
	local function slider(group, title, flag, low, high, value, suffix, fn)
		return group:CreateSlider({
			Name = title,
			Range = { low, high },
			CurrentValue = value,
			Increment = 1,
			Flag = flag,
			Suffix = suffix,
			Callback = bind(flag, fn),
		})
	end
	local function go(page)
		return function() w:SelectTab(page) end
	end
	-- Controls on Library and Visuals edit one set of preview properties.
	-- Mirror the other editor silently to avoid a second change event.
	local function detail(key)
		return function(value)
			guides:Set({ [key] = value }, true)
			local picker = w.Flags.details
			if not picker then return end
			local selected = picker:Get()
			local wanted = {}
			if w.Flags.visual_names:Get() then table.insert(wanted, "Name") end
			if w.Flags.visual_health:Get() then table.insert(wanted, "Health") end
			if table.find(selected, "Distance") then table.insert(wanted, "Distance") end
			picker:Set(wanted, true)
		end
	end
	local function mirror(other, change)
		return function(value)
			if w.Flags[other] then w.Flags[other]:Set(value, true) end
			change(value)
		end
	end
	-- A single spread: the left column owns window behaviour and the right
	-- column edits the pinned model. No second stack of cut-off controls.
	local toggles = main:CreateSection({
		Name = "Interface",
		Icon = "monitor",
		HeaderHeight = 189,
		Gap = 6,
		Bottom = 13,
	})
	local artwork = frame(toggles.Header, "Cover", xy(0, 0), rect(1, 0, 0, 130), grey(18), 16)
	artwork:SetAttribute("KeepColors", true)
	lightStudy(artwork, "ribbon", 16)
	wordmark(artwork, 78, 142)
	toggles.Title.Position = xy(52, 144)
	toggles.Icon.Position = xy(33, 159)
	local settingsLink = iconButton(toggles.Header, "settings", rect(1, -33, 0, 159), 17, go(settings))
	settingsLink.Name = "Open settings"
	toggle(toggles, "Interface animations", "interface_motion", w.MotionEnabled, function(value)
		w:SetMotion(value)
	end)
	toggle(toggles, "Full screen", "fullscreen", false, function(value)
		if w.Fullscreen ~= value then w:SetFullscreen(value) end
	end)
	toggles:CreateKeybind({
		Name = "Menu keybind",
		Flag = "menu_key",
		CurrentValue = w.ToggleKey.Name,
		Callback = bind("menu_key", function(key) w:SetToggleKey(key) end),
	})
	slider(toggles, "Background dim", "dim", 0, 80, 8, "%", function(n)
		w:SetBackdropTransparency(1 - n / 100)
	end)
	local sliders = main:CreateSection({
		Name = "Preview",
		Icon = "scan-eye",
		Side = "Right",
		HeaderHeight = 64,
		Gap = 8,
		Bottom = 14,
	})
	toggle(sliders, "Player names", "visual_names", true, detail("Name"), go(visuals))
	toggle(sliders, "Auto rotation", "rotation", false, project("AutoRotate"), go(avatar))
	toggle(sliders, "Health bar", "visual_health", true, detail("Health"), go(visuals))

	slider(sliders, "Preview light", "light", 20, 150, 100, "%", function(n)
		project("Light")(n / 100)
	end)
	slider(sliders, "Label opacity", "opacity", 0, 100, 93, "%", function(n)
		guides:Set({ Opacity = n / 100 }, true)
	end)
	sliders:CreateButton({ Name = "Open preview", Icon = "arrow-right", Callback = go(visuals) })

	local motion = avatar:CreateSection({ Name = "Camera", Icon = "eye", Gap = 2, Bottom = 11 })
	slider(motion, "Zoom", "zoom", 70, 112, 100, "%", function(n) project("Zoom")(n / 100) end)
	motion:CreateSlider({
		Name = "Rotation",
		Range = { -180, 180 },
		Suffix = "°",
		CurrentValue = -14,
		Flag = "angle",
		Callback = bind("angle", function(n)
			figure:SetRotation(math.rad(n))
			guides:SetRotation(math.rad(n))
		end),
	})
	resetStage = function()
		w.Flags.angle:Set(-14)
		w.Flags.zoom:Set(100)
		w.Flags.rotation:Set(false)
		figure:Reset()
		guides:Reset()
	end
	motion:CreateButton({ Name = "Reset camera", Icon = "rotate-ccw", Callback = resetStage })
	local surface = avatar:CreateSection({ Name = "Character", Icon = "user", Gap = 2, Bottom = 11 })
	toggle(surface, "Tint", "tint", false, project("Tint"))
	surface:CreateColorPicker({
		Name = "Body colour",
		CurrentValue = "#D2D2D2",
		Flag = "body_color",
		Callback = bind("body_color", function(color)
			project("TintColor")(color)
			if not w._restoring then w.Flags.tint:Set(true) end
		end),
	})
	local overlay = visuals:CreateSection({ Name = "Player", Icon = "scan-eye", Gap = 3, Bottom = 14 })
	toggle(overlay, "Frame", "visual_box", true, singlePreview("Box"))
	overlay:CreateColorPicker({
		Name = "Accent",
		Flag = "visual_color",
		CurrentValue = "#F3F3F3",
		Callback = bind("visual_color", project("Color")),
	})
	overlay:CreateNumberPicker({
		Name = "Health",
		Min = 0,
		Max = 100,
		CurrentValue = 80,
		Flag = "health",
		Callback = bind("health", mirror("hp", singlePreview("HealthValue"))),
	})
	overlay:CreateDropdown({
		Name = "Frame style",
		Options = { "Corners", "Full" },
		CurrentValue = "Corners",
		Flag = "frame_style",
		Callback = bind("frame_style", singlePreview("Style")),
	})
	overlay:CreateInput({
		Name = "Display name",
		CurrentValue = options.PreviewName or "Player",
		Flag = "display_name",
		Callback = bind("display_name", singlePreview("PreviewName")),
	})

	-- Legacy references resolve to the same editor. One field is serialized,
	-- so restoring an old profile cannot overwrite a change with a stale twin.
	w.Flags.style = w.Flags.frame_style
	w.Flags.guide_color = w.Flags.visual_color

	overlay:CreateNumberPicker({
		Name = "Distance",
		Flag = "studs",
		Min = 0,
		Max = 120,
		CurrentValue = 24,
		Callback = bind("studs", function() w.Flags.distance_range:Set(w.Flags.distance_range:Get()) end),
	})
	overlay:CreateMultiDropdown({
		Name = "Details",
		Options = { "Name", "Health", "Distance" },
		CurrentValue = { "Name", "Health", "Distance" },
		Flag = "details",
		AllText = "All details",
		Callback = bind("details", function(values)
			local names = table.find(values, "Name") ~= nil
			local health = table.find(values, "Health") ~= nil
			w.Flags.visual_names:Set(names, true)
			w.Flags.visual_health:Set(health, true)
			guides:Set({ Name = names, Health = health }, true)
			w.Flags.distance_range:Set(w.Flags.distance_range:Get())
		end),
	})
	-- The next section starts just below the fold on a standard window.

	local volume = section(visuals, "Hitbox", "box")
	local more = iconButton(overlay.Header, "chevron-down", rect(1, -33, 0, 31), 18, function()
		visuals:ScrollTo(volume.Top)
	end)
	more.Name = "Show hitbox controls"
	volume:CreateToggleNumber({
		Name = "Padding",
		Enabled = false,
		CurrentValue = 0.2,
		Min = 0,
		Max = 1,
		Increment = 0.05,
		Flag = "hitbox",
		Callback = bind("hitbox", function(value)
			guides:Set({ Hitbox = value.Enabled, Expansion = value.Number }, true)
		end),
	})
	volume:CreateDropdown({
		Name = "Part",
		Options = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" },
		Flag = "body_part",
		Callback = bind("body_part", singlePreview("Part")),
	})
	volume:CreatePosition({
		Name = "Offset",
		Flag = "offset",
		Callback = bind("offset", singlePreview("Offset")),
	})
	local bars = section(visuals, "Status", "sliders-horizontal")
	bars:CreateRangeSlider({
		Name = "Visible distance",
		Range = { 0, 120 },
		CurrentMin = 12,
		CurrentMax = 84,
		Flag = "distance_range",
		Callback = function(low, high)
			local d = w.Flags.studs and w.Flags.studs:Get() or 24
			local show = not w.Flags.details or table.find(w.Flags.details:Get(), "Distance") ~= nil
			guides:Set({
				Distance = show and d >= low and d <= high,
				DistanceText = tostring(d) .. " studs",
			}, true)
			report("distance_range", { low, high })
		end,
	})
	slider(bars, "Health", "hp", 0, 100, 80, "%", function(n) w.Flags.health:Set(n) end)
	bars:CreateButton({ Name = "Reset camera", Icon = "rotate-ccw", Callback = resetStage })

	local listGroup = section(objects, "Object list", "list", true)
	local tally = caption(listGroup.Header, "", 14, Palette.Muted, rect(1, -92, 0, 17), xy(70, 28), alignRight)
	local list = listGroup:CreateObjectList({
		Items = clone(options.Objects or { "Backpack", "Lantern", "Compass", "Key", "Map", "Radio", "Chest", "Notebook" }),
		Flag = "objects",
		CountLabel = tally,
		Height = w.Height - 225,
		Callback = bind("objects"),
	})
	function objects:ResizeStage(height)
		list.Root.Size = rect(1, 0, 0, height - 225)
		listGroup:_measure()
	end
	local edit = objects:CreateSection({ Name = "Add object", Icon = "box", Gap = 5 })
	local function submit(text)
		local clean = text:match("^%s*(.-)%s*$")
		if clean == "" then return end
		for _, item in ipairs(list:Get()) do
			if type(item) == "string" and string.lower(item) == string.lower(clean) then
				w:Notify({ Title = "Already in list", Content = clean })
				return
			end
		end
		list:Add(clean)
		w.ObjectName:Set("", true)
	end
	w.ObjectName = edit:CreateInput({
		Name = "Name",
		Placeholder = "Object name",
		Width = 178,
		OnFocusLost = function(text, enter) if enter then submit(text) end end,
	})
	edit:CreateButton({ Name = "Add to list", Primary = true, Icon = "plus", Callback = function() submit(w.ObjectName.Input.Text) end })
	local manage = objects:CreateSection({ Name = "Organize", Icon = "layers-2", Gap = 9 })
	local filter = manage:CreateInput({
		Name = "Filter",
		Placeholder = "Find an object",
		Width = 178,
	})
	filter.Input:GetPropertyChangedSignal("Text"):Connect(function() list:Filter(filter.Input.Text) end)
	manage:CreateButton({ Name = "Sort by name", Icon = "list", Callback = function() list:Sort() end })
	manage:CreateButton({ Name = "Clear list", Icon = "trash-2", Callback = function()
		w:Confirm({
			Title = "Clear object list?",
			Content = "Remove all entries from this profile.",
			ConfirmText = "Clear",
			Callback = function(confirmed) if confirmed then list:Clear() end end,
		})
	end })

	local layout = section(settings, "Appearance", "monitor")
	layout:CreateDropdown({
		Name = "Theme",
		Options = { "Dark", "Light" },
		CurrentValue = w.Theme,
		Flag = "theme",
		Callback = bind("theme", function(value) w:SetTheme(value) end),
	})
	layout:CreateSlider({
		Name = "Interface scale",
		Range = { 0.72, 1.24 },
		Increment = 0.01,
		Decimals = 2,
		CurrentValue = w.UserScale,
		Flag = "interface_scale",
		Format = function(n) return tostring(math.floor(n * 100 + 0.5)) .. "%" end,
		-- The rail stays still under the pointer. The fill and value update live,
		-- then the window eases into the chosen size after release.
		Callback = function(n, editor)
			if not editor or not editor.Dragging then w:SetScale(n) end
			report("interface_scale", n)
		end,
		OnCommit = function(n) w:SetScale(n) end,
	})


	layout:CreateSegmented({
		Name = "Cover",
		Options = { "Silver", "Violet" },
		CurrentValue = w.Cover,
		Flag = "cover",
		Callback = bind("cover", function(name)
			w.Cover = name
			safe(w._onCoverChanged, name)
		end),
	})
	layout:CreateButton({ Name = "Run setup", Icon = "arrow-right", Callback = function()
		w:_change(w.Shell, w.Blind, function() w:OpenOnboarding() end, -1, false)
	end })
	local shortcuts = settings:CreateSection({ Name = "Shortcuts", Icon = "keyboard", HeaderHeight = 53, Gap = 2, Bottom = 8 })
	shortcuts:CreateReadout({ Name = "Search", CurrentValue = "Ctrl + K", Height = 28 })
	shortcuts:CreateReadout({ Name = "Window size", CurrentValue = "Ctrl + wheel", Height = 28 })

	local profiles = settings:CreateSection({ Name = "Profiles", Icon = "folder", Side = "Right", Gap = 13, Bottom = 13 })
	local profile = profiles:CreateInput({ Name = "Name", CurrentValue = options.Profile or "Default" })
	local function profileName()
		return configName(profile.Input.Text)
	end
	function w:SaveProfile()
		local name = profileName()
		local ok, why = self:SaveConfig(name)
		self:Notify({ Title = ok and "Saved" or "Couldn’t save", Content = ok and name or tostring(why) })
		return ok
	end
	profiles:CreateButton({ Name = "Save profile", Primary = true, Icon = "save", Callback = function() w:SaveProfile() end })
	profiles:CreateButton({ Name = "Load profile", Icon = "folder-open", Callback = function()
		local name = profileName()
		local ok, why = w:LoadConfig(name)
		w:Notify({ Title = ok and "Loaded" or "Couldn’t open", Content = ok and name or tostring(why) })
	end })
	profiles:CreateButton({ Name = "Copy settings", Icon = "copy", Callback = function()
		local _, copied = w:ExportConfig()
		w:Notify({ Title = copied and "Settings copied" or "Clipboard unavailable" })
	end })
	profiles:CreateButton({ Name = "Import settings", Icon = "external-link", Callback = function()
		local dialog = w:Prompt({
			Title = "Import settings",
			Content = "Paste the settings you copied from Affection.",
			Placeholder = "Paste here",
			ConfirmText = "Import",
			Callback = function(raw, accepted)
				if not accepted then return end
				local ok, message = w:ImportConfig(raw)
				w:Notify({ Title = ok and "Settings imported" or "Couldn’t import", Content = message })
			end,
		})
		dialog.Input:CaptureFocus()
	end })
	profiles:CreateButton({ Name = "Reset defaults", Icon = "rotate-ccw", Callback = function()
		w:Confirm({ Title = "Reset settings?", Content = "Your saved files will stay as they are.", ConfirmText = "Reset",
			Callback = function(confirmed) if confirmed then w:ResetConfig() end end })
	end })
	w.SetupOptions = {
		ValidateKey = options.ValidateKey,
		GetKey = options.GetKey,
		Links = options.Links,
		Help = options.Help,
		Callback = options.OnboardingCallback,
	}
	w:SelectTab(main, true, true)
	for _, page in ipairs(w.Tabs) do
		for _, group in ipairs(page.Sections) do group:_measure() end
	end
	if options.Onboarding then w:OpenOnboarding() end
	return w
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
	valueLabel.AnchorPoint = Vector2.new(1, 0)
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
	local frame = create("ScrollingFrame", {
		BackgroundTransparency = 1,
		LayoutOrder = self._order,
		Size = rect(1, 0, 0, height),
		CanvasSize = xy(math.max(0, #values * ((options.ItemWidth or 82) + 5) - 5), 0),
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		Parent = self.Body,
	})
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
		local button = create("TextButton", { AutoButtonColor = false, BackgroundColor3 = Palette.Field, Text = tostring(value), TextColor3 = Palette.Subtext, TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.fromOffset(options.ItemWidth or 82, 30), LayoutOrder = index, Parent = frame })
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
	local rows = math.max(1, math.ceil(#stats / 2))
	local height = options.Height or (rows * 78 + (rows - 1) * 8)
	self._order = self._order + 1
	local frame = create("Frame", { BackgroundTransparency = 1, LayoutOrder = self._order, Size = UDim2.new(1, 0, 0, height), Parent = self.Body })
	local grid = create("UIGridLayout", { CellPadding = xy(8, 8), CellSize = rect(0.5, -4, 0, (height + 8) / rows - 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
	for index, stat in ipairs(stats) do
		local card = create("Frame", { BackgroundColor3 = Palette.SurfaceRaised, LayoutOrder = index, Parent = frame })
		addCorner(card, 11)
		local label = textLabel(card, stat.Name or stat.Label or "Value", 13, Palette.Muted, Enum.FontWeight.Regular)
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
	local height = options.Height or math.max(24, #items * 48 + 16)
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
	return self:SelectTab(tab)
end

function Window:OpenShortcutHelp()
	local entries = {
		{ Name = "Toggle interface", Key = self.ToggleKey and self.ToggleKey.Name or "RightShift" },
		{ Name = "Open search", Key = "Ctrl + K" },
		{ Name = "Scale interface", Key = "Ctrl + mouse wheel" },
	}
	local sheet = modalShell(self, { Title = "Shortcuts" }, 220)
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
	local top = options.Name and 39 or 4
	local height = options.Height or (top + #values * 44 + 4)
	local row, title = self:_row({ Name = options.Name, NoHover = true }, height)
	title.Position, title.Size = xy(12, 4), rect(1, -24, 0, 30)
	local list = create("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = rect(1, 0, 1, -top),
		Position = xy(0, top),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 2,
		CanvasSize = xy(0, #values * 44),
		Parent = row,
	})
	local states, switches = {}, {}
	local element
	for index, option in ipairs(values) do
		local item = type(option) == "table" and option or { Name = tostring(option) }
		local name = item.Name or tostring(index)
		local initial = item.CurrentValue
		if initial == nil then initial = item.Default end
		states[name] = initial == true
		local line = frame(list, name, xy(0, (index - 1) * 44), rect(1, 0, 0, 44))
		caption(line, name, 16, Palette.Text, xy(12, 0), rect(1, -84, 1, 0))
		switches[name] = switch(line, rect(1, -12, 0.5, 0), states[name], function(enabled)
			states[name] = enabled
			switches[name](enabled)
			self:_setFlag(element, clone(states))
			safe(item.Callback, enabled, element)
			safe(options.Callback, clone(states), name, enabled, element)
		end)
	end
	element = self:_mount({
		Type = "ToggleGroup",
		Root = row,
		List = list,
		Options = options,
		Flag = options.Flag,
		Value = clone(states),
		Set = function(target, input, silent)
			for name, paint in pairs(switches) do
				states[name] = input and input[name] == true or false
				paint(states[name])
			end
			self:_setFlag(target, clone(states))
			if not silent then safe(options.Callback, clone(states), nil, nil, target) end
			return clone(states)
		end,
		Get = function() return clone(states) end,
		GetSaveValue = function() return clone(states) end,
		LoadSaveValue = function(target, value, silent) return target:Set(value, silent) end,
	})
	return element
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
			pcall(provider.Apply, item.Icon, item.Tab.IconName, { Size = 56, Color = "#FFFFFF" })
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
	return setElementValue(element, value, silent)
end

function Window:GetValue(flag)
	local element = self:GetElement(flag)
	if element then return saveableValue(element) end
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
