-- UI Pack Installer — execute este arquivo inteiro na Command Bar do Roblox Studio.
-- Ele instala/atualiza o LocalScript que executa a interface quando o jogador entrar.
-- A interface é criada em PlayerGui durante o Play; o código de execução fica em StarterPlayerScripts.

local StarterPlayer = game:GetService("StarterPlayer")
local scripts = StarterPlayer:WaitForChild("StarterPlayerScripts")

local old = scripts:FindFirstChild("UIPackClient")
if old then
	old:Destroy()
end

local client = Instance.new("LocalScript")
client.Name = "UIPackClient"
client.Source = [==[
-- UI Pack client (UI by UIverse): HUD + every screen, built at runtime.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local Folder = game.ReplicatedStorage:WaitForChild("UIPack")
local C = require(Folder:WaitForChild("Config"))
local Remotes = Folder:WaitForChild("Remotes")
local Action, Push = Remotes:WaitForChild("Action"), Remotes:WaitForChild("Push")

local STUDS = "rbxassetid://6927295847"
local SHAPES = "rbxassetid://82809838565324"
local SHAPE = { Wheel = { 0, 0, 512, 512 }, Hex = { 512, 0, 256, 256 }, Arrow = { 512, 256, 128, 128 }, Glow = { 768, 0, 256, 256 } }
local HEAVY = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local BOLD = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local CLOSE_RED = { Color3.fromRGB(255, 90, 120), Color3.fromRGB(225, 25, 60) }
local GLOW = "rbxassetid://131090264316783"          -- rotating card glow (user's shop)
local HEADER_STRIPES = "rbxassetid://107162305967952" -- header deco (user's shop)
local BODY_TILE = "rbxassetid://112234904981076"      -- window body tile (user's shop)
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local P = {
	red = { rgb(255, 110, 110), rgb(200, 20, 30) },
	green = { rgb(150, 255, 110), rgb(30, 175, 60) },
	lime = { rgb(220, 255, 90), rgb(90, 200, 40) },
	blue = { rgb(104, 218, 255), rgb(20, 90, 210) },
	purple = { rgb(200, 150, 255), rgb(110, 40, 200) },
	gold = { rgb(255, 240, 150), rgb(255, 160, 0) },
	orange = { rgb(255, 190, 120), rgb(225, 95, 35) },
	pink = { rgb(255, 140, 230), rgb(200, 30, 150) },
	grey = { rgb(200, 205, 215), rgb(110, 115, 130) },
	steel = { rgb(150, 175, 230), rgb(60, 80, 150) },
	dark = { rgb(56, 58, 70), rgb(30, 31, 38) },
	card = { rgb(70, 73, 88), rgb(40, 42, 52) },
	navy = { rgb(60, 66, 104), rgb(30, 33, 58) },
}

local D = {}            -- latest player data from the server
local timeOffset = 0    -- server os.time() - client os.time()
local function now() return os.time() + timeOffset end
local onData = {}       -- callbacks when data changes

-- helpers ---------------------------------------------------------------------------
local function new(class, props, parent)
	local i = Instance.new(class)
	for k, v in props or {} do i[k] = v end
	if parent then i.Parent = parent end
	return i
end
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function grad(p, a, b, rot) return new("UIGradient", { Rotation = rot or 90, Color = ColorSequence.new(a, b) }, p) end
local function outline(p, t) return new("UIStroke", { Color = BLACK, Thickness = t or 3, LineJoinMode = Enum.LineJoinMode.Round, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p) end
local function corner(p, r) return new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, p) end
local function commas(n) return (tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) end
local function short(n)
	n = math.floor(n)
	for _, s in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if n >= s[1] then
			local v = n / s[1]
			return (v >= 100 and string.format("%d", v) or string.format("%.1f", v):gsub("%.0$", "")) .. s[2]
		end
	end
	return tostring(n)
end
local function money(n) return "$" .. short(n) end

-- user's Shop Cart FX pieces ------------------------------------------------------
-- everything that moves every frame is registered here and driven by one loop further down
-- (plain tables: Roblox drops Instances from weak tables, which froze these; destroyed ones are pruned in the loop)
local spinGrads = {} -- inner-stroke gradients that rotate
local spinImgs = {}  -- glows that turn slowly
local fallers = {}   -- little icons falling inside HUD buttons
local sweeps = {}                                    -- text shines
local SWEEP = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 1), NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.65, 1), NumberSequenceKeypoint.new(1, 1) })

-- white inner stroke whose colour gradient spins (sits just inside the black outline)
local function innerRing(p, color, thick)
	thick = thick or 2.5
	-- the stroke is drawn outside the ring frame, so inset by its thickness: it sits flush inside the black outline (one edge, not two)
	local r = new("Frame", { Name = "InnerRing", BackgroundTransparency = 1, Size = UDim2.new(1, -thick * 2, 1, -thick * 2), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), ZIndex = p.ZIndex }, p)
	local pc = p:FindFirstChildOfClass("UICorner")
	corner(r, math.max(0, (pc and pc.CornerRadius.Offset or 6) - thick))
	local st = new("UIStroke", { Color = WHITE, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, r)
	-- light tint -> white only, so no dark band reads as a second outline
	local g = new("UIGradient", { Rotation = math.random(0, 359), Color = ColorSequence.new(color:Lerp(WHITE, 0.55), WHITE) }, st)
	spinGrads[g] = true
	return r
end

-- hover sweep band (no static stripes: the user removed the double shine)
local function highlights(face)
	local hl = new("CanvasGroup", { Name = "Highlights", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = face.ZIndex }, face)
	corner(hl, 6)
	new("Frame", { Name = "Sweep", BackgroundColor3 = WHITE, BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.new(0, 16, 2, 0), Position = UDim2.new(-0.25, 0, -0.5, 0),
		Rotation = 20, Visible = false, ZIndex = face.ZIndex }, hl)
	return hl
end
local function sweepPass(hl)
	local band = hl and hl:FindFirstChild("Sweep")
	if not band or band.Visible then return end
	band.Visible = true
	band.Position = UDim2.new(-0.25, 0, -0.5, 0)
	local t = tween(band, 0.45, { Position = UDim2.new(1.15, 0, -0.5, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	t.Completed:Once(function() band.Visible = false end)
end

-- white shine copy of a label that a narrow band slides across every few seconds
local function addSweep(label)
	local sh = new("TextLabel", { Name = "Shine", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = label.Text, FontFace = label.FontFace, TextSize = label.TextSize,
		TextScaled = label.TextScaled, TextColor3 = WHITE, TextXAlignment = label.TextXAlignment, TextYAlignment = label.TextYAlignment, ZIndex = label.ZIndex + 1 }, label)
	local band = new("UIGradient", { Rotation = 12, Offset = Vector2.new(-1, 0), Transparency = SWEEP }, sh)
	local st = label:FindFirstChildOfClass("UIStroke")
	local band2
	if st then
		local gs = new("UIStroke", { Color = WHITE, Thickness = st.Thickness, LineJoinMode = Enum.LineJoinMode.Round }, sh)
		band2 = new("UIGradient", { Rotation = 12, Offset = Vector2.new(-1, 0), Transparency = SWEEP }, gs)
	end
	label:GetPropertyChangedSignal("Text"):Connect(function() sh.Text = label.Text end)
	table.insert(sweeps, { sh, band, band2 })
end
local burst -- icon burst on click, defined once the effect layer exists

local function text(parent, str, ts, props)
	local l = new("TextLabel", { Text = str, BackgroundTransparency = 1, FontFace = HEAVY, TextColor3 = WHITE, TextSize = ts or 20,
		Size = UDim2.fromScale(1, 1) }, parent)
	for k, v in props or {} do l[k] = v end
	new("UIStroke", { Color = BLACK, Thickness = (ts or 20) >= 28 and 3.5 or ((ts or 20) >= 16 and 2.5 or 1.6), LineJoinMode = Enum.LineJoinMode.Round }, l)
	return l
end

local function icon(parent, name, size, props)
	local i = C.IconIndex[name] or C.IconIndex.question
	local l = new("ImageLabel", { BackgroundTransparency = 1, Image = C.IconSheet, ImageRectOffset = Vector2.new((i % 8) * 128, math.floor(i / 8) * 128),
		ImageRectSize = Vector2.new(128, 128), Size = UDim2.fromOffset(size, size), ScaleType = Enum.ScaleType.Fit }, parent)
	for k, v in props or {} do l[k] = v end
	return l
end
-- icons that gently hover up and down; each starts at its own point so they don't move together
local floaters = {}
local function float(im)
	floaters[im] = { base = im.Position, phase = math.random() * math.pi * 2 }
	return im
end
-- slowly turning glow behind an item (user's shop cards)
local function rays(parent, size, pos, color, z)
	local g = new("ImageLabel", { Name = "Glow", BackgroundTransparency = 1, Image = GLOW, ImageTransparency = 0.45, ImageColor3 = color or WHITE, Size = UDim2.fromOffset(size, size),
		AnchorPoint = Vector2.new(0.5, 0.5), Position = pos or UDim2.fromScale(0.5, 0.5), Rotation = math.random(0, 359), ZIndex = z or 1 }, parent)
	spinImgs[g] = true
	return g
end
local function shape(parent, name, props)
	local r = SHAPE[name]
	local l = new("ImageLabel", { BackgroundTransparency = 1, Image = SHAPES, ImageRectOffset = Vector2.new(r[1], r[2]), ImageRectSize = Vector2.new(r[3], r[4]) }, parent)
	for k, v in props or {} do l[k] = v end
	return l
end

-- stud panel with gradient + black outline
local function panel(parent, colors, props, o)
	o = o or {}
	local p = new(o.button and "ImageButton" or "ImageLabel", { Image = STUDS, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(o.tile or 36, o.tile or 36),
		ImageTransparency = o.studs or 0.62, BackgroundColor3 = WHITE, BorderSizePixel = 0 }, parent)
	if o.button then p.AutoButtonColor = false end
	for k, v in props or {} do p[k] = v end
	local c = type(colors) == "string" and P[colors] or colors
	grad(p, c[1], c[2])
	outline(p, o.stroke or 3)
	corner(p, o.radius or 6)
	local small = p.Size.Y.Scale == 0 and p.Size.Y.Offset > 0 and p.Size.Y.Offset < 34
	if o.inner ~= false and not small and c ~= P.dark and c ~= P.card and c ~= P.navy then innerRing(p, c[2], o.ring or 2.5) end
	return p
end

-- sounds
local SFX = { Popper = "rbxassetid://6335911565", Hover = "rbxassetid://139800881181209", Click = "rbxassetid://88442833509532", Tick = "rbxassetid://134329097481839", Reward = "rbxassetid://1840076509",
	Open = "rbxassetid://80984744279155", Close = "rbxassetid://138409154614452", Press = "rbxassetid://106984966606682" }
local soundVol = 0.8
local lastHover = 0
local function sound(id, vol, pitch)
	if soundVol <= 0 then return end
	local s = new("Sound", { SoundId = id, Volume = (vol or 0.5) * soundVol, PlaybackSpeed = pitch or 1 }, workspace.CurrentCamera)
	s:Play()
	s.Ended:Once(function() s:Destroy() end)
end

-- grow from the middle on hover, click sound
local function hoverable(b, amount, ic, hl)
	local sc = b:FindFirstChildOfClass("UIScale") or new("UIScale", {}, b)
	amount = amount or 1.07
	local baseRot = ic and ic.Rotation or 0
	b.MouseEnter:Connect(function()
		tween(sc, 0.18, { Scale = amount })
		if ic then tween(ic, 0.18, { Rotation = baseRot - 10 }) end
		sweepPass(hl)
		if os.clock() - lastHover > 0.06 then lastHover = os.clock() sound(SFX.Hover, 0.35, 1.4 + math.random() * 0.08) end
	end)
	b.MouseLeave:Connect(function()
		tween(sc, 0.18, { Scale = 1 })
		if ic then tween(ic, 0.18, { Rotation = baseRot }) end
	end)
	b.MouseButton1Down:Connect(function() tween(sc, 0.08, { Scale = 0.93 }) sound(SFX.Press, 0.45, 1 + (math.random() - 0.5) * 0.08) end)
	b.MouseButton1Up:Connect(function() tween(sc, 0.12, { Scale = amount }) end)
	return b
end

-- 3D button: dark lip under a stud face, gloss band, black outline. o: icon, robux (price), ts, iconSize
local function btn(parent, colors, size, pos, label, o)
	o = o or {}
	local c = type(colors) == "string" and P[colors] or colors
	local root = new("TextButton", { Text = "", AutoButtonColor = false, Size = size, Position = pos, AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = c[2]:Lerp(BLACK, 0.5), BorderSizePixel = 0 }, parent)
	corner(root, 6)
	outline(root, o.stroke or 2.5)
	local face = new("ImageLabel", { Name = "Face", Image = STUDS, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(30, 30), ImageTransparency = 0.5,
		BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -4) }, root)
	corner(face, 6)
	grad(face, c[1], c[2])
	innerRing(face, c[2], 2)
	local hl = highlights(face)
	local row = new("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, face)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local h = size.Y.Offset
	local ic
	if o.icon then ic = icon(row, o.icon, o.iconSize or math.floor(h * 0.62), { LayoutOrder = 1 }) end
	if o.robux then
		local px = math.floor(h * 0.52)
		local rb = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(px, px), LayoutOrder = 2 }, row)
		new("ImageLabel", { BackgroundTransparency = 1, Image = "rbxasset://textures/ui/common/robux@3x.png", ImageColor3 = BLACK, Size = UDim2.new(1, 4, 1, 4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, rb)
		new("ImageLabel", { Name = "Robux", BackgroundTransparency = 1, Image = "rbxasset://textures/ui/common/robux@3x.png", Size = UDim2.fromScale(1, 1) }, rb)
	end
	local l
	if label then
		l = text(row, label, o.ts or math.floor(h * 0.44), { Name = "Label", Size = UDim2.fromOffset(0, h - 4), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 3 })
		if h >= 44 or o.sweep then addSweep(l) end
	end
	hoverable(root, o.hover, ic, hl)
	if o.icon and o.icon ~= "cross_white" then root.MouseButton1Click:Connect(function() if burst then burst(root, o.icon, 8) end end) end
	return root, l
end
local function setBtnColor(b, colors)
	local c = type(colors) == "string" and P[colors] or colors
	b.BackgroundColor3 = c[2]:Lerp(BLACK, 0.5)
	b.Face.UIGradient.Color = ColorSequence.new(c[1], c[2])
end

local function scroll(parent, props)
	local s = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = rgb(20, 20, 26),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }, parent)
	for k, v in props or {} do s[k] = v end
	return s
end
local function list(parent, pad, horiz)
	return new("UIListLayout", { Padding = UDim.new(0, pad or 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		FillDirection = horiz and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical }, parent)
end
local function grid(parent, cell, pad)
	parent.ChildAdded:Connect(function(c) if c:IsA("GuiObject") then c.AnchorPoint = Vector2.new(0.5, 0.5) end end)
	return new("UIGridLayout", { CellSize = cell, CellPadding = UDim2.fromOffset(pad or 8, pad or 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, parent)
end
local function clear(f)
	for _, ch in f:GetChildren() do
		if not ch:IsA("UIListLayout") and not ch:IsA("UIGridLayout") and not ch:IsA("UIPadding") then ch:Destroy() end
	end
end
-- rebuild a list only when what it shows changed (cash ticks every second)
local sigs = {}
local function changed(key, value)
	local sig = HttpService:JSONEncode(value)
	if sigs[key] == sig then return false end
	sigs[key] = sig
	return true
end

local function section(parent, str, order)
	local f = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order }, parent)
	text(f, "- " .. str .. " -", 22)
	return f
end

local headshots = {}
local function headshot(userId)
	if headshots[userId] then return headshots[userId] end
	local ok, img = pcall(Players.GetUserThumbnailAsync, Players, userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	headshots[userId] = ok and img or ""
	return headshots[userId]
end

-- root: everything is laid out in a 1600x900 design space and scaled to the screen
local gui = new("ScreenGui", { Name = "UIPack", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 10 }, player:WaitForChild("PlayerGui"))
local root = new("Frame", { Name = "Root", BackgroundTransparency = 1 }, gui)
local rootScale = new("UIScale", {}, root)
local function fit()
	local vp = workspace.CurrentCamera.ViewportSize
	local s = math.clamp(math.min(vp.X / 1600, vp.Y / 900), 0.4, 1.6)
	rootScale.Scale = s
	root.Size = UDim2.fromOffset(vp.X / s, vp.Y / s)
end
fit()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

-- toast + confetti ------------------------------------------------------------------
local toastHolder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(600, 200), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84), ZIndex = 200 }, root)
new("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Top, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6) }, toastHolder)
local settings = { Music = 0.5, Sounds = 0.8, Popups = true, LowQuality = false }
local W, current = nil, nil -- windows (filled further down); toasts check which one is open
-- which icon goes in front of a message: first keyword found wins
local TOAST_ICONS = {
	{ "gift", "gift" }, { "trade", "trade" }, { "spin", "wheel" }, { "rebirth", "rebirth" }, { "pack", "crate" }, { "stock", "crate" },
	{ "2x", "potion_green" }, { "boost", "potion_green" }, { "luck", "potion_green" }, { "active", "potion_green" },
	{ "cash", "cash" }, { "$", "cash" }, { "sold", "cash" }, { "upgrade", "upgrade" }, { "sword", "sword" }, { "equip", "backpack" },
	{ "daily", "calendar" }, { "won", "trophy" }, { "you got", "gift" }, { "unlocked", "crown" }, { "own", "check" },
}
local function toastIcon(msg, good)
	if good == false then return "cross" end
	-- a skill unlock shows that skill's own icon, same as its hex in the tree
	local unlockedName = msg:match("^(.-) unlocked")
	if unlockedName then
		for _, s in C.Skills do
			if s.Name == unlockedName then return s.Icon end
		end
	end
	local lower = string.lower(msg)
	for _, e in TOAST_ICONS do
		if lower:find(e[1], 1, true) then return e[2] end
	end
	return good and "check" or "star"
end
-- the part of a message that gets the colour
local TOAST_PARTS = {
	{ "^(.-)( active for .+)$", 1 }, { "^(.-)( unlocked.*)$", 1 }, { "^(.-)( gifted you .+)$", 1 }, { "^(%+%S+)(.*)$", 1 }, { "^(Rebirth %d+)(.*)$", 1 },
	{ "^(You got )(.+)$", 2 }, { "^(You won )(.+)$", 2 }, { "^(Gift sent to )(.+)$", 2 }, { "^(You already own )(.+)$", 2 },
}
local function toastText(msg, good)
	local hex = good == false and "#FF6E6E" or "#DCFF5A"
	local function esc(x) return (string.upper(x):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
	local function col(x) return '<font color="' .. hex .. '">' .. esc(x) .. "</font>" end
	if good == false then return col(msg) end
	for _, p in TOAST_PARTS do
		local a, b = msg:match(p[1])
		if a then return p[2] == 1 and (col(a) .. esc(b)) or (esc(a) .. col(b)) end
	end
	return esc(msg)
end
local function toast(msg, good)
	if not msg or msg == "" then return end
	-- the same message again just bumps the one already showing instead of stacking
	for _, c in toastHolder:GetChildren() do
		if c:IsA("GuiObject") and c:GetAttribute("Msg") == msg and not c:GetAttribute("Fading") then
			local sc = c:FindFirstChildOfClass("UIScale") or new("UIScale", {}, c)
			sc.Scale = 1.15
			tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			c:SetAttribute("Until", os.clock() + 2.4)
			return
		end
	end
	local shown = {}
	for _, c in toastHolder:GetChildren() do if c:IsA("GuiObject") then table.insert(shown, c) end end
	if #shown >= 3 then shown[1]:Destroy() end
	-- full-screen screens have their own title at the top, so messages go lower there
	toastHolder.Position = (current and W[current] and W[current].Fullscreen) and UDim2.new(0.5, 0, 0, 96) or UDim2.new(0.5, 0, 0, 84)
	-- no background: an icon saying what happened, then bold outlined text
	local t = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 48), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 200 }, toastHolder)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, t)
	icon(t, toastIcon(msg, good), 44, { ZIndex = 201, LayoutOrder = 1 })
	text(t, toastText(msg, good), 28, { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, RichText = true, ZIndex = 201, LayoutOrder = 2 })
	local tsc = new("UIScale", { Scale = 0.4 }, t)
	tween(tsc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	t:SetAttribute("Msg", msg)
	t:SetAttribute("Until", os.clock() + 2.4)
	task.spawn(function()
		while t.Parent and os.clock() < t:GetAttribute("Until") do task.wait(0.1) end
		if not t.Parent then return end
		t:SetAttribute("Fading", true)
		for _, d in t:GetDescendants() do
			if d:IsA("TextLabel") then tween(d, 0.3, { TextTransparency = 1 }) end
			if d:IsA("UIStroke") then tween(d, 0.3, { Transparency = 1 }) end
			if d:IsA("ImageLabel") then tween(d, 0.3, { ImageTransparency = 1 }) end
		end
		task.wait(0.32)
		t:Destroy()
	end)
end
-- other UI (MainHUD) sends its messages here so everything shares one stack
local stackToast = Instance.new("BindableEvent")
stackToast.Name = "StackToast"
stackToast.Event:Connect(function(msg, good) if settings.Popups then toast(msg, good) end end)
stackToast.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local confettiLayer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 300 }, root)
local CONFETTI = { rgb(255, 80, 90), rgb(255, 210, 50), rgb(80, 220, 120), rgb(70, 170, 255), rgb(190, 100, 255), rgb(255, 130, 200) }
-- load the pop ahead of time so it lands with the confetti, even the first time
task.spawn(function()
	local pre = Instance.new("Sound")
	pre.SoundId = SFX.Popper
	game:GetService("ContentProvider"):PreloadAsync({ pre })
end)
local function confetti()
	sound(SFX.Popper, 0.9)
	if settings.LowQuality then return end
	local size = root.AbsoluteSize / rootScale.Scale
	for _ = 1, 90 do
		local f = new("Frame", { BorderSizePixel = 0, BackgroundColor3 = CONFETTI[math.random(#CONFETTI)], Size = UDim2.fromOffset(math.random(8, 14), math.random(14, 24)),
			Position = UDim2.fromOffset(math.random(0, size.X), -math.random(20, 300)), Rotation = math.random(0, 360), ZIndex = 300 }, confettiLayer)
		local t = math.random(22, 38) / 10
		tween(f, t, { Position = UDim2.fromOffset(f.Position.X.Offset + math.random(-150, 150), size.Y + 40), Rotation = f.Rotation + math.random(-540, 540) }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		task.delay(t, function() f:Destroy() end)
	end
end

local fxLayer = new("Frame", { Name = "FX", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 250 }, root)
local function toLayer(obj)
	return (obj.AbsolutePosition + obj.AbsoluteSize / 2 - fxLayer.AbsolutePosition) / rootScale.Scale
end
-- click burst: copies of the button's icon fly out, spin, shrink and fade (CartClickParticles)
burst = function(from, iconName, n)
	if settings.LowQuality then return end
	n = n or 10
	local c = toLayer(from)
	for i = 1, n do
		local a = math.rad(-90 + ((i - 0.5) / n - 0.5) * 360 + math.random(-12, 12))
		local dist, sz = math.random(70, 125), math.random(22, 30)
		local im = icon(fxLayer, iconName, sz, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(c.X, c.Y), ZIndex = 250 })
		local life = math.random(55, 80) / 100
		tween(im, life, { Position = UDim2.fromOffset(c.X + math.cos(a) * dist, c.Y + math.sin(a) * dist), Rotation = math.random(-200, 200),
			Size = UDim2.fromOffset(sz * 0.45, sz * 0.45), ImageTransparency = 1 })
		task.delay(life, function() im:Destroy() end)
	end
end

-- white flash (rebirth)
local flash = new("Frame", { Name = "Flash", BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 450, Visible = false }, root)
local function whiteFlash()
	flash.Visible = true
	flash.BackgroundTransparency = 1
	tween(flash, 0.3, { BackgroundTransparency = 0 })
	task.delay(0.7, function()
		local t = tween(flash, 0.9, { BackgroundTransparency = 1 })
		t.Completed:Once(function() flash.Visible = false end)
	end)
end

-- checkerboard wipe: squares grow corner to corner, the teleport happens under them, then they shrink away
local wipeLayer = new("Frame", { Name = "Wipe", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 500, Visible = false }, root)
local wiping = false
local function wipe(midway)
	if wiping then return end
	if settings.LowQuality then midway() return end
	wiping = true
	local size = root.AbsoluteSize / rootScale.Scale
	local cell = 90
	local cols, rows = math.ceil(size.X / cell) + 1, math.ceil(size.Y / cell) + 1
	local squares = {}
	for x = 0, cols - 1 do
		for y = 0, rows - 1 do
			local f = new("Frame", { BackgroundColor3 = rgb(18, 18, 26), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45,
				Position = UDim2.fromOffset(x * cell + cell / 2, y * cell + cell / 2), Size = UDim2.fromOffset(0, 0), ZIndex = 500 }, wipeLayer)
			table.insert(squares, { f, x + y })
		end
	end
	wipeLayer.Visible = true
	local step, total = 0.02, (cols + rows) * 0.02 + 0.25
	for _, sq in squares do
		task.delay(sq[2] * step, function() tween(sq[1], 0.22, { Size = UDim2.fromOffset(cell * 1.45, cell * 1.45), Rotation = 0 }) end)
	end
	task.wait(total)
	midway()
	task.wait(0.2)
	for _, sq in squares do
		task.delay(sq[2] * step, function() tween(sq[1], 0.22, { Size = UDim2.fromOffset(0, 0), Rotation = 45 }) end)
	end
	task.wait(total)
	clear(wipeLayer)
	wipeLayer.Visible = false
	wiping = false
end

-- one loop: spinning inner strokes + glows, falling HUD icons
RunService.RenderStepped:Connect(function(dt)
	for g in spinGrads do
		if g.Parent then g.Rotation = (g.Rotation + dt * 70) % 360 else spinGrads[g] = nil end
	end
	for im in spinImgs do
		if im.Parent then im.Rotation = (im.Rotation + dt * 25) % 360 else spinImgs[im] = nil end
	end
	local floatTime = os.clock()
	for im, f in floaters do
		if im.Parent then
			-- scale, not offset: offset only moves in whole pixels. The slight tilt keeps it from snapping to pixels too
			im.Position = f.base + UDim2.fromScale(0, math.sin(floatTime * 2 + f.phase) * 0.03)
			im.Rotation = math.sin(floatTime * 1.3 + f.phase) * 2
		else floaters[im] = nil end
	end
	local sc = rootScale.Scale
	for im, f in fallers do
		local layer = im.Parent
		if not layer then fallers[im] = nil
		else
			local h = layer.AbsoluteSize.Y / sc
			if h > 0 then
				local travel = h + f.sz
				f.phase = (f.phase + dt * 24 * f.speed / travel) % 1
				im.Position = UDim2.new(f.x, 0, 0, f.phase * travel - f.sz / 2)
			end
		end
	end
end)
-- text shines every 2.6 s
task.spawn(function()
	while true do
		task.wait(2.6)
		if not settings.LowQuality then
			for i = #sweeps, 1, -1 do
				local sw = sweeps[i]
				if not sw[1].Parent then table.remove(sweeps, i)
				else
					sw[2].Offset = Vector2.new(-1, 0)
					tween(sw[2], 1.1, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Linear)
					if sw[3] then sw[3].Offset = Vector2.new(-1, 0) tween(sw[3], 1.1, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Linear) end
				end
			end
		end
	end
end)

-- server actions + purchases -----------------------------------------------------------
local function act(name, ...)
	local res = table.pack(pcall(Action.InvokeServer, Action, name, ...))
	if not res[1] then toast("Connection error", false) return false end
	return table.unpack(res, 2, res.n)
end
local function actToast(name, ...)
	local ok, msg = act(name, ...)
	if type(msg) == "string" then toast(msg, ok == true) end
	return ok, msg
end
local function buyProduct(key, giftTo)
	local pr = C.Products[key]
	if giftTo then act("GiftTarget", giftTo) end
	if pr.Id ~= 0 then MarketplaceService:PromptProductPurchase(player, pr.Id)
	elseif RunService:IsStudio() and C.StudioFreePurchases then actToast("TestBuy", "Product", key, giftTo)
	else toast("Not set up yet", false) end
end
local function buyPass(key)
	local pa = C.Passes[key]
	if D.Passes and D.Passes[key] then toast("You already own " .. pa.Title, true) return end
	if pa.Id ~= 0 then MarketplaceService:PromptGamePassPurchase(player, pa.Id)
	elseif RunService:IsStudio() and C.StudioFreePurchases then actToast("TestBuy", "Pass", key)
	else toast("Not set up yet", false) end
end

-- windows -------------------------------------------------------------------------------
W = {}         -- [id] = { Frame, Body, Render }
local overlays = {}  -- full screen screens (spin, skill tree) hide the HUD
local hud = new("Frame", { Name = "HUD", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, root)

local Lighting = game:GetService("Lighting")
local blurFx = Lighting:FindFirstChild("UIPackBlur") or new("BlurEffect", { Name = "UIPackBlur", Size = 0 }, Lighting)
local function setBlur(on) tween(blurFx, 0.25, { Size = on and 14 or 0 }) end

-- make an item grow from its own middle when scaled (hover + pop-in)
--   grid cells: the grid honours AnchorPoint, so just centre it
--   list rows: lists ignore AnchorPoint, so the row moves into a same-size holder and is centred inside it
--   free-placed items: move the anchor to the middle without moving the item
local CENTER = Vector2.new(0.5, 0.5)
local function centered(d)
	local p = d.Parent
	if p:FindFirstChildOfClass("UIGridLayout") then
		d.AnchorPoint = CENTER
		return d
	end
	if p:FindFirstChildOfClass("UIListLayout") then
		if d.AutomaticSize ~= Enum.AutomaticSize.None then return nil end
		local slot = new("Frame", { Name = d.Name .. "Slot", BackgroundTransparency = 1, Size = d.Size, LayoutOrder = d.LayoutOrder }, p)
		slot:SetAttribute("Slot", true)
		d.AnchorPoint, d.Position, d.Size = CENTER, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
		d.Parent = slot
		return d
	end
	if d.AnchorPoint ~= CENTER then
		local a, sz = d.AnchorPoint, d.Size
		d.Position += UDim2.new(sz.X.Scale * (0.5 - a.X), sz.X.Offset * (0.5 - a.X), sz.Y.Scale * (0.5 - a.Y), sz.Y.Offset * (0.5 - a.Y))
		d.AnchorPoint = CENTER
	end
	return d
end

-- items pop in one after another, each from its middle, when a window opens (like the video)
local function stagger(w)
	if settings.LowQuality then return end
	local items = {}
	for _, d in w.Frame:GetDescendants() do
		local p = d.Parent
		if d:IsA("GuiObject") and not d:IsA("ScrollingFrame") and d.Visible and p and p.Name ~= "Row"
			and (p:IsA("ScrollingFrame") or p:FindFirstChildOfClass("UIGridLayout") or (w.Body and p == w.Body)) then
			if d:GetAttribute("Slot") then d = d:FindFirstChildWhichIsA("GuiObject") end
			if d then table.insert(items, d) end
			if #items >= 26 then break end
		end
	end
	for n, d in items do
		if d.Parent and not d.Parent:GetAttribute("Slot") then d = centered(d) end
		if d then
			local sc = d:FindFirstChildOfClass("UIScale") or new("UIScale", {}, d)
			sc.Scale = 0
			task.delay(0.06 + n * 0.03, function() tween(sc, 0.28, { Scale = 1 }, Enum.EasingStyle.Back) end)
		end
	end
end

local function hideNow(w)
	w.Frame.Visible = false
	if w.Extra then w.Extra.Visible = false end
end
local function closeAll()
	for _, w in W do hideNow(w) end
	current = nil
	hud.Visible = true
	setBlur(false)
end
-- pop out (Back In) then hide; force skips the "just opened" guard
local function close(id, force)
	local w = W[id]
	if not w then return end
	if not force and os.clock() - (w.openedAt or 0) < 0.3 then return end -- the click that opened it can't close it
	if current == id then current = nil end
	hud.Visible = true
	setBlur(false)
	local pop = w.Frame:FindFirstChild("Pop")
	if pop and w.Frame.Visible then
		sound(SFX.Close, 0.45)
		local t = tween(pop, 0.18, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		t.Completed:Once(function() if current ~= id then hideNow(w) end end)
	else
		hideNow(w)
	end
end
local function open(id, ...)
	local w = W[id]
	if not w then return end
	if current == id and w.Frame.Visible then close(id, true) return end -- same button toggles
	for oid, o in W do if oid ~= id then hideNow(o) end end
	current = id
	w.Frame.Visible = true
	if w.Extra then w.Extra.Visible = true end
	w.openedAt = os.clock()
	hud.Visible = not w.Fullscreen
	setBlur(not w.NoBlur)
	sound(SFX.Open, 0.25, 1.35)
	local pop = w.Frame:FindFirstChild("Pop")
	if pop then
		pop.Scale = 0.6
		tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	if w.Render then w.Render(...) end
	task.defer(stagger, w)
end

-- window: colored stud header with icon + title + big faded icon, dark body, red X
local function window(id, title, iconName, colors, w, h)
	local f = new("Frame", { Name = id, BackgroundTransparency = 1, Size = UDim2.fromOffset(w, h + 64), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 10), Visible = false, ZIndex = 50 }, root)
	new("UIScale", { Name = "Pop" }, f)
	-- body: the user's dark tiled shop body with a slate edge line inside the black outline
	local body = new("ImageLabel", { Name = "Body", Image = BODY_TILE, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(75, 75), ImageTransparency = 0.75,
		BackgroundColor3 = rgb(50, 50, 65), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, h + 10), Position = UDim2.fromOffset(0, 54), ZIndex = 50 }, f)
	corner(body, 6)
	outline(body, 4.5)
	local edge = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 1, -8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 50 }, body)
	corner(edge, 4)
	new("UIStroke", { Color = rgb(82, 82, 107), Thickness = 3 }, edge)
	-- header: stud gradient, spinning inner stroke, stripe deco, icon, shadowed title
	local head = panel(f, colors, { Name = "Header", Size = UDim2.new(1, 0, 0, 68), ZIndex = 52, ClipsDescendants = true }, { studs = 0.5, tile = 52, stroke = 4, ring = 3.5 })
	new("ImageLabel", { Name = "Stripes", BackgroundTransparency = 1, Image = HEADER_STRIPES, Size = UDim2.new(0.44, 0, 1, 0), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.6, 0.5), ZIndex = 53 }, head)
	icon(head, iconName, 54, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(40, 34), Rotation = -8, ZIndex = 56 })
	text(head, title, 34, { Size = UDim2.new(1, -150, 1, 0), Position = UDim2.fromOffset(76, 4), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = BLACK, ZIndex = 54 })
	local titleL = text(head, title, 34, { Size = UDim2.new(1, -150, 1, 0), Position = UDim2.fromOffset(76, 0), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 55 })
	addSweep(titleL)
	-- header shine
	local shine = new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 53 }, head)
	local sg = new("UIGradient", { Rotation = 20, Offset = Vector2.new(-1, 0), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.7), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) }) }, shine)
	task.spawn(function()
		while f.Parent do
			if f.Visible and not settings.LowQuality then sg.Offset = Vector2.new(-1, 0) tween(sg, 0.9, { Offset = Vector2.new(1, 0) }) end
			task.wait(2.8)
		end
	end)
	local x = btn(f, CLOSE_RED, UDim2.fromOffset(50, 50), UDim2.new(1, -34, 0, 34), "X", { ts = 30, hover = 1.1 })
	x.ZIndex = 60
	x.MouseButton1Click:Connect(function() close(id) end)
	local content = new("Frame", { Name = "Content", BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, h - 14), Position = UDim2.fromOffset(14, 78), ZIndex = 51 }, f)
	W[id] = { Frame = f, Body = content, Header = head }
	return W[id]
end

-- a dark card row
local function cardRow(parent, h, order)
	return panel(parent, P.card, { Size = UDim2.new(1, -8, 0, h), LayoutOrder = order }, { studs = 0.85 })
end

-- Shop Cart FX tile (HUD): stud face, falling icons, spinning inner stroke, highlights, icon lean, click burst
local function fxTile(parent, colors, size, pos, iconName, label, o)
	o = o or {}
	local c = type(colors) == "string" and P[colors] or colors
	local b = new("TextButton", { Text = "", AutoButtonColor = false, Size = size, Position = pos, AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = c[2]:Lerp(BLACK, 0.55), BorderSizePixel = 0 }, parent)
	corner(b, 8)
	outline(b, 3)
	local face = new("ImageLabel", { Name = "Face", Image = STUDS, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(50, 50), ImageTransparency = 0.46,
		BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -6) }, b)
	corner(face, 8)
	grad(face, c[1], c[2])
	local layer = new("Frame", { Name = "Falling", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), ClipsDescendants = true }, face)
	for _ = 1, o.fall or 6 do
		local sz = math.random(10, 18)
		local im = icon(layer, iconName, sz, { AnchorPoint = Vector2.new(0.5, 0.5), ImageTransparency = 0.65, Position = UDim2.fromScale(math.random(), math.random()) })
		fallers[im] = { x = math.random(), phase = math.random(), speed = math.random(80, 120) / 100, sz = sz }
	end
	innerRing(face, c[2], 3)
	local hl = highlights(face)
	local h = size.Y.Offset
	local ic = icon(face, iconName, o.iconSize or math.floor(h * 0.6), { AnchorPoint = Vector2.new(0.5, 0.5), Position = label and UDim2.new(0.5, 0, 0.42, 0) or UDim2.fromScale(0.5, 0.5) })
	local l
	if label then l = text(face, label, o.ts or 15, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -21) }) end
	hoverable(b, o.hover or 1.08, ic, hl)
	b.MouseButton1Click:Connect(function() burst(b, iconName, 10) end)
	return b, l
end

-- HUD ------------------------------------------------------------------------------------
-- top tabs
local tabs = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(520, 56), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14) }, hud)
local tabDefs = { { "Shop", "red", "bag" }, { "Spawn", "lime", "home" }, { "Plot", "gold", "flag" } }
for i, t in tabDefs do
	-- the middle Spawn tab is a bit bigger than Shop and Plot
	local big = i == 2
	local b = btn(tabs, t[2], big and UDim2.fromOffset(192, 62) or UDim2.fromOffset(160, 52), UDim2.fromOffset(({ 70, 260, 450 })[i], big and 32 or 28), t[1],
		{ icon = t[3], ts = big and 31 or 26, hover = big and 1.04 or 1.07 })
	b.MouseButton1Click:Connect(function()
		if t[1] == "Shop" then open("Store")
		elseif t[1] == "Spawn" then wipe(function() act("Goto", "Spawn") end)
		else wipe(function() act("Goto", "PlotSpot") end) end
	end)
end

-- left menu grid
local left = new("Frame", { Name = "Menu", BackgroundTransparency = 1, Size = UDim2.fromOffset(186, 380), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, -10) }, hud)
local menu = { { "Store", "gift", "Store" }, { "Rebirth", "rebirth", "Rebirth" }, { "Index", "book", "Index" }, { "Inventory", "backpack", "Inventory" },
	{ "Spin", "wheel", "Spin" }, { "Daily", "calendar", "Daily" }, { "Settings", "gear", "Settings" }, { "Teleport", "teleport", "Teleport" } }
local menuButtons = {}
local MENU_COLORS = { Store = "red", Rebirth = "pink", Index = "blue", Inventory = "orange", Spin = "purple", Daily = "gold", Settings = "grey", Teleport = "steel" }
for i, m in menu do
	local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
	local b = fxTile(left, MENU_COLORS[m[1]], UDim2.fromOffset(82, 84), UDim2.fromOffset(43 + col * 95, 44 + row * 95), m[2], m[1], { iconSize = 50, hover = 1.06 })
	b.Name = m[1]
	b.MouseButton1Click:Connect(function() open(m[3]) end)
	menuButtons[m[1]] = b
	if m[1] == "Store" then
		local tag = panel(b, P.red, { Size = UDim2.fromOffset(40, 20), Position = UDim2.fromOffset(-10, -8), Rotation = -12 }, { studs = 0.7, stroke = 2 })
		text(tag, "OP!", 14)
	end
end
-- notification dots (claimable daily / spin tokens)
local function dot(b)
	local d = panel(b, P.red, { Size = UDim2.fromOffset(24, 24), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Visible = false }, { studs = 0.8, stroke = 2, radius = 12 })
	local l = text(d, "!", 15)
	return d, l
end
local dailyDot = dot(menuButtons.Daily)
local spinDot, spinDotText = dot(menuButtons.Spin)

-- right: potions
local right = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(90, 330), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, -10) }, hud)
local potions = { { "PotionCash", "potion_purple" }, { "PotionLuck", "potion_green" }, { "PotionSpeed", "potion_orange" } }
local potionTimers = {}
for i, p in potions do
	local pr = C.Products[p[1]]
	local b = fxTile(right, ({ "purple", "green", "orange" })[i], UDim2.fromOffset(84, 92), UDim2.fromOffset(45, 50 + (i - 1) * 108), p[2], pr.Title, { iconSize = 56, ts = 14, hover = 1.06 })
	local tag = panel(b, P.green, { Size = UDim2.fromOffset(52, 20), Position = UDim2.new(1, -36, 0, -9), Rotation = 8 }, { studs = 0.7, stroke = 2 })
	potionTimers[pr.Boost] = text(tag, "R$" .. pr.Price, 13)
	b.MouseButton1Click:Connect(function() buyProduct(p[1]) end)
end

-- bottom left: cash
local cashBox = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(360, 90), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -14) }, hud)
icon(cashBox, "cash", 54, { Position = UDim2.fromOffset(0, 4) })
local cashText = text(cashBox, "$0", 46, { Size = UDim2.new(1, -62, 0, 52), Position = UDim2.fromOffset(62, 4), TextXAlignment = Enum.TextXAlignment.Left })
grad(cashText, rgb(220, 255, 170), rgb(70, 210, 70))
local boostText = text(cashBox, "Friend Boost +0%", 18, { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(4, 62), TextXAlignment = Enum.TextXAlignment.Left })
local cashIcon = cashBox:FindFirstChildOfClass("ImageLabel")
local cashIconScale = new("UIScale", {}, cashIcon)
local cashVal = new("NumberValue", { Value = 0 }, cashBox)
cashVal.Changed:Connect(function(v) cashText.Text = money(v) end)
local firstCash = true
-- the counter counts up to the new amount; bigger gains float a "+$X" above it
local function setCash(v)
	if firstCash then firstCash = false cashVal.Value = v return end
	local diff = v - cashVal.Value
	if math.abs(diff) < 1 then return end
	if diff >= 100 then
		local pop = text(cashBox, "+" .. money(diff), 26, { Size = UDim2.fromOffset(220, 30), Position = UDim2.fromOffset(66, -18), TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = rgb(150, 255, 120) })
		tween(pop, 1, { Position = UDim2.fromOffset(66, -60), TextTransparency = 1 })
		tween(pop:FindFirstChildOfClass("UIStroke"), 1, { Transparency = 1 })
		task.delay(1, function() pop:Destroy() end)
		cashIconScale.Scale = 1.25
		tween(cashIconScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	tween(cashVal, diff > 0 and 0.6 or 0.25, { Value = v })
end
-- cash picked up in the world flies from where it was into the counter
local function cashBurst(worldPos, n)
	local cam = workspace.CurrentCamera
	local vp, onScreen = cam:WorldToViewportPoint(worldPos)
	local start = onScreen and (Vector2.new(vp.X, vp.Y) - fxLayer.AbsolutePosition) / rootScale.Scale or (root.AbsoluteSize / rootScale.Scale) / 2
	local target = toLayer(cashIcon)
	for i = 1, n or 16 do
		local sz = math.random(26, 36)
		local im = icon(fxLayer, "cash", sz, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(start.X, start.Y), Rotation = math.random(-40, 40), ZIndex = 260 })
		local mid = start + Vector2.new(math.random(-110, 110), math.random(-120, 20))
		task.delay(i * 0.03, function()
			local t1 = tween(im, 0.28, { Position = UDim2.fromOffset(mid.X, mid.Y) }, Enum.EasingStyle.Quad)
			t1.Completed:Wait()
			local t2 = tween(im, 0.45, { Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(18, 18), Rotation = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			t2.Completed:Wait()
			im:Destroy()
			cashIconScale.Scale = 1.2
			tween(cashIconScale, 0.15, { Scale = 1 })
			sound(SFX.Tick, 0.25, 1.4 + math.random() * 0.2)
		end)
	end
end

-- bottom right: gamepasses
local passBar = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 80), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -12) }, hud)
local PASS_COLORS = { VIP = "gold", Cash2x = "lime", Exp2x = "blue", Magnet = "pink" }
local passMarks = {}
for i, key in C.PassOrder do
	local pa = C.Passes[key]
	local b = fxTile(passBar, PASS_COLORS[key], UDim2.fromOffset(64, 66), UDim2.fromOffset(36 + (i - 1) * 74, 34), pa.Icon, nil, { iconSize = 44, fall = 4, hover = 1.06 })
	local lbl = text(b, "R$" .. pa.Price, 13, { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -6), ZIndex = 5 })
	passMarks[key] = lbl
	b.MouseButton1Click:Connect(function() buyPass(key) end)
end

table.insert(onData, function()
	setCash(D.Cash or 0)
	boostText.Text = "Friend Boost +" .. (player:GetAttribute("FriendBoost") or 0) .. "%"
	for key, lbl in passMarks do lbl.Text = (D.Passes and D.Passes[key]) and "OWNED" or ("R$" .. C.Passes[key].Price) end
	for boost, lbl in potionTimers do
		local left = (D.Boosts and D.Boosts[boost] or 0) - now()
		lbl.Text = left > 0 and string.format("%d:%02d", left // 60, left % 60) or ("R$" .. C.Products["Potion" .. boost].Price)
	end
	local canDaily = now() - (D.Daily and D.Daily.Last or 0) >= C.DailyCooldown
	dailyDot.Visible = canDaily
	spinDot.Visible = (D.Spins or 0) > 0
	spinDotText.Text = tostring(D.Spins or 0)
end)

-- STORE ------------------------------------------------------------------------------------
do
	local w = window("Store", "Store", "gift", P.red, 660, 560)
	local sc = scroll(w.Body, { Size = UDim2.fromScale(1, 1) })
	list(sc, 10)
	new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, sc)
	local order = 0
	local function o() order += 1 return order end

	section(sc, "Packs", o())
	for _, pk in C.Packs do
		local pr = C.Products[pk.Product]
		local card = panel(sc, { pk.Top, pk.Bottom }, { Size = UDim2.new(1, -14, 0, 190), LayoutOrder = o() }, { studs = 0.6 })
		-- banner art fills the card once C.Packs has an Image; until then a glowing icon stands in for the hero object
		if pk.Image and pk.Image ~= "" then
			local art = new("ImageLabel", { Name = "Art", BackgroundTransparency = 1, Image = pk.Image, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1) }, card)
			corner(art, 6)
		else
			rays(card, 180, UDim2.fromOffset(104, 104))
			float(icon(card, pk.Icon or "gift", 124, { Position = UDim2.fromOffset(42, 42) }))
		end
		text(card, pk.Title, 30, { Size = UDim2.fromOffset(300, 36), Position = UDim2.fromOffset(14, 8), TextXAlignment = Enum.TextXAlignment.Left })
		text(card, string.upper(pk.Lines[3]), 18, { Size = UDim2.fromOffset(200, 24), Position = UDim2.fromOffset(4, 160), TextColor3 = rgb(255, 240, 90) })
		for i, id in pr.Items do
			local it = C.ItemById[id]
			local tile = panel(card, P.card, { Size = UDim2.fromOffset(86, 92), Position = UDim2.new(1, -(#pr.Items - i + 1) * 94 - 6, 0, 10), BackgroundTransparency = 0.25 }, { studs = 0.85, stroke = 2.5 })
			if it.Rarity == "Legendary" or it.Rarity == "Mythic" then rays(tile, 84, UDim2.fromScale(0.5, 0.42), C.RarityColor(it.Rarity)) end
			float(icon(tile, it.Icon, 62, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4) }))
			text(tile, it.Rarity, 12, { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -20), TextColor3 = C.RarityColor(it.Rarity) })
		end
		text(card, pk.Lines[1], 18, { Size = UDim2.fromOffset(240, 24), Position = UDim2.fromOffset(214, 118), TextXAlignment = Enum.TextXAlignment.Left })
		text(card, pk.Lines[2], 18, { Size = UDim2.fromOffset(240, 24), Position = UDim2.fromOffset(214, 146), TextXAlignment = Enum.TextXAlignment.Left })
		local b = btn(card, "green", UDim2.fromOffset(160, 58), UDim2.new(1, -92, 1, -44), tostring(pr.Price), { robux = true, ts = 28 })
		b.MouseButton1Click:Connect(function() buyProduct(pk.Product) end)
	end

	section(sc, "Gamepass", o())
	local passGrid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -14, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = o() }, sc)
	grid(passGrid, UDim2.fromOffset(298, 160), 10)
	local PASS_GRADS = { VIP = { rgb(255, 210, 60), rgb(255, 120, 20) }, Cash2x = { rgb(220, 255, 80), rgb(80, 200, 40) }, Exp2x = { rgb(90, 200, 255), rgb(40, 90, 230) }, Magnet = { rgb(255, 110, 170), rgb(200, 30, 90) } }
	local ownedLabels = {}
	for _, key in C.PassOrder do
		local pa = C.Passes[key]
		local card = panel(passGrid, PASS_GRADS[key], {}, { studs = 0.6 })
		rays(card, 150, UDim2.fromOffset(58, 62))
		float(icon(card, pa.Icon, 96, { Position = UDim2.fromOffset(10, 14) }))
		text(card, pa.Title, 24, { Size = UDim2.new(1, -120, 0, 30), Position = UDim2.fromOffset(112, 12), TextXAlignment = Enum.TextXAlignment.Left })
		text(card, pa.Desc, 15, { Size = UDim2.new(1, -124, 0, 50), Position = UDim2.fromOffset(112, 44), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
		local gift = btn(card, "purple", UDim2.fromOffset(46, 40), UDim2.new(1, -168, 1, -28), nil, { icon = "gift", iconSize = 30 })
		local buy, lbl = btn(card, "green", UDim2.fromOffset(110, 40), UDim2.new(1, -66, 1, -28), tostring(pa.Price), { robux = true, ts = 20 })
		ownedLabels[key] = { buy, lbl }
		buy.MouseButton1Click:Connect(function() buyPass(key) end)
		gift.MouseButton1Click:Connect(function()
			if C.Products["Gift" .. key] then open("Gift", key) else toast("This pass can't be gifted yet", false) end
		end)
	end

	section(sc, "Buy Cash", o())
	local cashGrid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -14, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = o() }, sc)
	grid(cashGrid, UDim2.fromOffset(194, 128), 10)
	for i = 1, 5 do
		local key = "Cash" .. i
		local pr = C.Products[key]
		local card = panel(cashGrid, P.lime, { LayoutOrder = i }, { studs = 0.6 })
		text(card, pr.Title, 24, { Size = UDim2.new(1, -12, 0, 30), Position = UDim2.fromOffset(10, 6), TextXAlignment = Enum.TextXAlignment.Left })
		rays(card, 120, UDim2.fromOffset(8 + (58 + i * 4) / 2, 36 + (58 + i * 4) / 2))
		float(icon(card, "cash", 58 + i * 4, { Position = UDim2.fromOffset(8, 36) }))
		text(card, "Adds " .. pr.Title .. " to your balance", 12, { Size = UDim2.new(0.5, 0, 0, 40), Position = UDim2.new(0.48, 0, 0, 38), TextWrapped = true })
		local b = btn(card, "purple", UDim2.fromOffset(92, 34), UDim2.new(1, -54, 1, -24), tostring(pr.Price), { robux = true, ts = 18 })
		b.MouseButton1Click:Connect(function() buyProduct(key) end)
	end

	section(sc, "Codes", o())
	local codes = panel(sc, P.purple, { Size = UDim2.new(1, -14, 0, 150), LayoutOrder = o() }, { studs = 0.6 })
	icon(codes, "gift", 110, { Position = UDim2.fromOffset(-10, 40), ImageTransparency = 0.6, Rotation = -12 })
	icon(codes, "gift", 110, { Position = UDim2.new(1, -100, 0, 40), ImageTransparency = 0.6, Rotation = 12 })
	local title = text(codes, "Redeem a special code!", 26, { Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 8) })
	grad(title, rgb(220, 255, 120), rgb(70, 210, 70))
	local boxBg = panel(codes, P.card, { Size = UDim2.fromOffset(330, 42), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50) }, { studs = 0.9 })
	local box = new("TextBox", { BackgroundTransparency = 1, Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), FontFace = BOLD, TextSize = 20, TextColor3 = WHITE,
		PlaceholderText = "Enter a code...", PlaceholderColor3 = rgb(170, 170, 185), Text = "", TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false }, boxBg)
	local redeem = btn(codes, "green", UDim2.fromOffset(150, 40), UDim2.new(0.5, 0, 0, 120), "Redeem", { ts = 22 })
	redeem.MouseButton1Click:Connect(function()
		local ok, msg = act("Redeem", box.Text)
		box.Text = ""
		box.PlaceholderText = msg or ""
		box.PlaceholderColor3 = ok and rgb(120, 255, 120) or rgb(255, 120, 120)
		task.delay(2.5, function() box.PlaceholderText = "Enter a code..." box.PlaceholderColor3 = rgb(170, 170, 185) end)
	end)

	w.Render = function(jump)
		for key, b in ownedLabels do
			local owned = D.Passes and D.Passes[key]
			b[2].Text = owned and "OWNED" or tostring(C.Passes[key].Price)
			b[1].Face.Row:FindFirstChildWhichIsA("Frame").Visible = not owned
		end
		if jump == "Cash" then sc.CanvasPosition = Vector2.new(0, 640) else sc.CanvasPosition = Vector2.zero end
	end
	table.insert(onData, function() if w.Frame.Visible then for key, b in ownedLabels do
		local owned = D.Passes and D.Passes[key]
		b[2].Text = owned and "OWNED" or tostring(C.Passes[key].Price)
		b[1].Face.Row:FindFirstChildWhichIsA("Frame").Visible = not owned
	end end end)
end

-- GIFT ------------------------------------------------------------------------------------
do
	local w = window("Gift", "Gift", "gift", P.purple, 440, 440)
	local head = text(w.Body, "", 22, { Size = UDim2.new(1, 0, 0, 30) })
	local sc = scroll(w.Body, { Size = UDim2.new(1, 0, 1, -40), Position = UDim2.fromOffset(0, 40) })
	list(sc, 8)
	local passKey = "VIP"
	w.Render = function(key)
		passKey = key or passKey
		head.Text = "- Gift \"" .. C.Passes[passKey].Title .. "\" To -"
		clear(sc)
		local any = false
		for _, p in Players:GetPlayers() do
			if p ~= player then
				any = true
				local row = panel(sc, P.blue, { Size = UDim2.new(1, -10, 0, 70) }, { studs = 0.6 })
				local av = new("ImageLabel", { BackgroundColor3 = rgb(30, 30, 40), Size = UDim2.fromOffset(56, 56), Position = UDim2.fromOffset(8, 7), Image = headshot(p.UserId) }, row)
				outline(av, 2) corner(av, 6)
				text(row, p.DisplayName, 22, { Size = UDim2.new(1, -150, 0, 28), Position = UDim2.fromOffset(74, 8), TextXAlignment = Enum.TextXAlignment.Left })
				text(row, "@" .. p.Name, 14, { Size = UDim2.new(1, -150, 0, 20), Position = UDim2.fromOffset(74, 38), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(210, 225, 255) })
				local g = btn(row, "gold", UDim2.fromOffset(54, 48), UDim2.new(1, -36, 0.5, 0), nil, { icon = "gift", iconSize = 34 })
				g.MouseButton1Click:Connect(function() buyProduct("Gift" .. passKey, p.UserId) end)
			end
		end
		if not any then text(sc, "No other players in this server", 18, { Size = UDim2.new(1, 0, 0, 60) }) end
	end
end

-- REBIRTH ----------------------------------------------------------------------------------
do
	local w = window("Rebirth", "Rebirth", "rebirth", P.pink, 580, 330)
	local b = w.Body
	local fromT = text(b, "Rebirth 1", 22, { Size = UDim2.fromOffset(220, 28), Position = UDim2.fromOffset(20, 0) })
	local toT = text(b, "Rebirth 2", 22, { Size = UDim2.fromOffset(220, 28), Position = UDim2.new(1, -240, 0, 0) })
	local rows = {}
	for i, r in { { "cash", "Cash" }, { "star", "Luck" } } do
		local y = 36 + (i - 1) * 56
		local a = panel(b, P.green, { Size = UDim2.fromOffset(180, 46), Position = UDim2.fromOffset(40, y) }, { studs = 0.6 })
		icon(a, r[1], 36, { Position = UDim2.fromOffset(10, 5) })
		local at = text(a, "x1.0", 26, { Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(52, 0) })
		icon(b, "upgrade", 40, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y + 3), Rotation = 90 })
		local c = panel(b, P.blue, { Size = UDim2.fromOffset(180, 46), Position = UDim2.new(1, -220, 0, y) }, { studs = 0.6 })
		icon(c, r[1], 36, { Position = UDim2.fromOffset(10, 5) })
		local ct = text(c, "x1.5", 26, { Size = UDim2.new(1, -56, 1, 0), Position = UDim2.fromOffset(52, 0) })
		rows[i] = { at, ct }
	end
	local box = panel(b, P.card, { Size = UDim2.new(1, -20, 0, 74), Position = UDim2.fromOffset(10, 156) }, { studs = 0.85 })
	text(box, "Rebirth resets your cash!", 20, { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 4) })
	local bar = new("Frame", { BackgroundColor3 = rgb(20, 20, 28), BorderSizePixel = 0, Size = UDim2.new(1, -40, 0, 28), Position = UDim2.fromOffset(20, 36) }, box)
	corner(bar, 6) outline(bar, 2)
	local fill = new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromScale(0.3, 1) }, bar)
	corner(fill, 6) grad(fill, rgb(120, 220, 255), rgb(40, 110, 230))
	local barT = text(bar, "$0 / $5K", 16, { ZIndex = 5 })
	local reb = btn(b, "green", UDim2.fromOffset(200, 56), UDim2.new(0.5, -150, 1, -34), "Rebirth", { ts = 28 })
	text(b, "OR", 26, { Size = UDim2.fromOffset(60, 40), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -34) })
	local skip = btn(b, "red", UDim2.fromOffset(200, 56), UDim2.new(0.5, 150, 1, -34), "Skip Rebirth", { ts = 22 })
	reb.MouseButton1Click:Connect(function()
		local ok = actToast("Rebirth")
		if ok then close("Rebirth", true) end
	end)
	skip.MouseButton1Click:Connect(function() buyProduct("SkipRebirth") end)
	w.Render = function()
		local r = D.Rebirths or 0
		fromT.Text, toT.Text = "Rebirth " .. r, "Rebirth " .. (r + 1)
		for _, row in rows do
			row[1].Text = string.format("x%.1f", C.RebirthMult(r))
			row[2].Text = string.format("x%.1f", C.RebirthMult(r + 1))
		end
		local cost = C.RebirthCost(r)
		fill.Size = UDim2.fromScale(math.clamp((D.Cash or 0) / cost, 0.02, 1), 1)
		barT.Text = money(math.min(D.Cash or 0, cost)) .. " / " .. money(cost)
	end
	table.insert(onData, function() if w.Frame.Visible then w.Render() end end)
end

-- shared item card (index / inventory / sell / trade)
local function itemCard(parent, it, o)
	o = o or {}
	local known = o.known ~= false
	local card = panel(parent, o.colors or P.card, { LayoutOrder = o.order or 0 }, { studs = 0.85, button = o.button })
	text(card, known and it.Rarity or "???", 12, { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 4), TextColor3 = known and C.RarityColor(it.Rarity) or rgb(150, 150, 160) })
	if known and (it.Rarity == "Legendary" or it.Rarity == "Mythic") then rays(card, (o.iconSize or 56) * 1.7, UDim2.fromScale(0.5, 0.5), C.RarityColor(it.Rarity)) end
	local ic = icon(card, it.Icon, o.iconSize or 56, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	if not known then ic.ImageColor3 = BLACK ic.ImageTransparency = 0.2 end
	text(card, known and it.Name or "???", 11, { Size = UDim2.new(1, -4, 0, 14), Position = UDim2.new(0, 2, 1, -18) })
	if o.count and o.count > 1 then
		text(card, "x" .. o.count, 14, { Size = UDim2.fromOffset(36, 16), Position = UDim2.new(1, -38, 0, 18), TextXAlignment = Enum.TextXAlignment.Right })
	end
	if o.button then hoverable(card, 1.06) end
	return card
end

-- INDEX ------------------------------------------------------------------------------------
do
	local w = window("Index", "Index", "book", P.blue, 860, 500)
	local RARITY_FACE = { Common = "grey", Uncommon = "green", Rare = "blue", Epic = "purple", Legendary = "gold", Mythic = "pink" }
	local SET_EGG = { Common = "egg_basic", Uncommon = "egg_spotted", Rare = "egg_ice", Epic = "egg_dragon", Legendary = "egg_legendary", Mythic = "egg_rainbow" }
	local filter, picked, pickedCard = "All", nil, nil
	local foundAll = text(w.Header, "", 22, { Size = UDim2.fromOffset(220, 30), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -74, 0.5, 0), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 56 })
	local sc = scroll(w.Body, { Size = UDim2.new(1, -244, 1, -14) })
	list(sc, 26)
	new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, sc)

	-- optional art from C.IndexArt fills a panel from behind; empty keeps the plain colour
	local function indexArt(parent, key)
		local id = C.IndexArt and C.IndexArt[key]
		if not id or id == "" then return false end
		local art = new("ImageLabel", { Name = "Art", BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1) }, parent)
		corner(art, 6)
		return true
	end
	-- right side: where the selected item comes from, then what it gives
	local side = panel(w.Body, P.grey, { Size = UDim2.fromOffset(232, 290), Position = UDim2.new(1, -232, 0, 0) }, { studs = 0.7, inner = false, stroke = 4 })
	indexArt(side, "FoundIn")
	text(side, "Found in -", 22, { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 6) })
	local selIcon = icon(side, "search", 70, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 36) })
	local selName = text(side, "Select an item", 20, { Size = UDim2.new(1, -12, 0, 26), Position = UDim2.fromOffset(6, 106) })
	local selRarity = text(side, "", 15, { Size = UDim2.new(1, -12, 0, 18), Position = UDim2.fromOffset(6, 132) })
	local sources = scroll(side, { Size = UDim2.new(1, -16, 1, -162), Position = UDim2.fromOffset(8, 154), ScrollBarThickness = 4 })
	list(sources, 3)
	local bonus = panel(w.Body, P.green, { Size = UDim2.fromOffset(232, 168), Position = UDim2.new(1, -232, 0, 304) }, { studs = 0.6, inner = false, stroke = 4 })
	indexArt(bonus, "Bonus")
	text(bonus, "Bonus:", 22, { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 6) })
	local bonusHint = text(bonus, "Select an item", 17, { Size = UDim2.new(1, -20, 0, 80), Position = UDim2.fromOffset(10, 44), TextWrapped = true })
	local boostIcon = icon(bonus, "cash", 40, { Position = UDim2.fromOffset(12, 42), Visible = false })
	local boostText = text(bonus, "", 20, { Size = UDim2.new(1, -66, 0, 40), Position = UDim2.fromOffset(58, 42), TextXAlignment = Enum.TextXAlignment.Left })
	local valueIcon = icon(bonus, "coin", 40, { Position = UDim2.fromOffset(12, 94), Visible = false })
	local valueText = text(bonus, "", 17, { Size = UDim2.new(1, -66, 0, 40), Position = UDim2.fromOffset(58, 94), TextXAlignment = Enum.TextXAlignment.Left })

	local function setIcon(l, name)
		local i = C.IconIndex[name] or C.IconIndex.question
		l.ImageRectOffset = Vector2.new((i % 8) * 128, math.floor(i / 8) * 128)
	end
	local function isFound(it) return D.Discovered ~= nil and D.Discovered[it.Id] == true end
	local function sourceRow(ic, label, chance)
		local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 22) }, sources)
		icon(row, ic, 22)
		text(row, label, 13, { Size = UDim2.new(1, -66, 1, 0), Position = UDim2.fromOffset(26, 0), TextXAlignment = Enum.TextXAlignment.Left })
		if chance then text(row, chance, 13, { Size = UDim2.fromOffset(38, 22), Position = UDim2.new(1, -38, 0, 0), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = rgb(255, 245, 190) }) end
	end
	-- only places that can really give this item
	local function showSources(it)
		clear(sources)
		for _, crate in C.Crates do
			local odds = crate.Odds[it.Rarity]
			if odds then sourceRow(crate.Icon, crate.Name, odds .. "%") end
		end
		for _, slice in C.Wheel do
			if slice.Kind == "Item" and slice.Rarity == it.Rarity then sourceRow("wheel", "Lucky Wheel", slice.Chance .. "%") end
		end
		for _, day in C.Daily do
			if day.Kind == "Item" and day.Rarity == it.Rarity then sourceRow("calendar", "Daily Rewards") break end
		end
		for _, pk in C.Packs do
			local pr = C.Products[pk.Product]
			if table.find(pr.Items, it.Id) then sourceRow(pk.Icon or "gift", pk.Title) end
		end
	end
	local function pick(it)
		picked = it
		local found = isFound(it)
		setIcon(selIcon, it.Icon)
		selIcon.ImageColor3 = found and WHITE or BLACK
		selName.Text = found and it.Name or "???"
		selRarity.Text = it.Rarity
		selRarity.TextColor3 = C.RarityColor(it.Rarity)
		showSources(it)
		bonusHint.Text = "Find it to see its bonus"
		bonusHint.Visible = not found
		boostIcon.Visible, boostText.Visible, valueIcon.Visible, valueText.Visible = found, found, found, found
		boostText.Text = "+" .. it.Boost .. "% Cash"
		valueText.Text = "Sells for " .. money(it.Value)
	end
	local function setStroke(card, on)
		local st = card and card:FindFirstChildOfClass("UIStroke")
		if st then st.Color = on and rgb(255, 225, 70) or BLACK end
	end

	-- one set per rarity: egg banner on the left, item cards, progress bar
	local function buildSet(r, order)
		local all, shown, have = {}, {}, 0
		for _, it in C.Items do
			if it.Rarity == r.Name then
				table.insert(all, it)
				local found = isFound(it)
				if found then have += 1 end
				if filter == "All" or (filter == "Found") == found then table.insert(shown, it) end
			end
		end
		if #shown == 0 then return false end
		local face = P[RARITY_FACE[r.Name]]
		local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(566, 146), LayoutOrder = order }, sc)
		local banner = panel(row, face, { Size = UDim2.fromOffset(124, 146) }, { studs = 0.6, inner = false, stroke = 4 })
		if not indexArt(banner, r.Name) then rays(banner, 118, UDim2.fromScale(0.5, 0.6)) end
		local eggArt = C.IndexEgg and C.IndexEgg[r.Name]
		if eggArt and eggArt ~= "" then
			float(new("ImageLabel", { Name = "Egg", BackgroundTransparency = 1, Image = eggArt, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(108, 108), Position = UDim2.fromOffset(8, 34) }, banner))
		else
			float(icon(banner, SET_EGG[r.Name], 84, { Position = UDim2.fromOffset(20, 46) }))
		end
		text(banner, r.Name, 19, { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 6) })
		local cardW = (432 - 8 * (#shown - 1)) / #shown
		for i, it in shown do
			local found = isFound(it)
			local card = panel(row, face, { Size = UDim2.fromOffset(cardW, 100), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(134 + (i - 1) * (cardW + 8) + cardW / 2, 50) }, { studs = 0.6, button = true, inner = false, stroke = 4 })
			if found and (it.Rarity == "Legendary" or it.Rarity == "Mythic") then rays(card, 96, UDim2.fromScale(0.5, 0.5)) end
			local ic = icon(card, it.Icon, 72, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52) })
			if not found then ic.ImageColor3 = BLACK end
			text(card, r.Name, 13, { Size = UDim2.new(1, -12, 0, 18), Position = UDim2.fromOffset(7, 4), TextXAlignment = Enum.TextXAlignment.Left })
			text(card, found and it.Name or "???", 13, { Size = UDim2.new(1, -12, 0, 18), Position = UDim2.new(0, 5, 1, -22), TextXAlignment = Enum.TextXAlignment.Right })
			-- grows by the same few pixels on any card width, so it stays inside the gap
			hoverable(card, 1 + 6 / cardW)
			card.MouseButton1Click:Connect(function()
				setStroke(pickedCard, false)
				pickedCard = card
				setStroke(card, true)
				pick(it)
			end)
			if picked == it then pickedCard = card setStroke(card, true) end
		end
		local bar = panel(row, P.dark, { Size = UDim2.fromOffset(432, 36), Position = UDim2.fromOffset(134, 110) }, { studs = 0.85, stroke = 4 })
		if have > 0 then
			local fill = panel(bar, P.lime, { Size = UDim2.new(0, 0, 1, 0) }, { studs = 0.55, stroke = 0, inner = false, radius = 5 })
			tween(fill, 0.5, { Size = UDim2.new(have / #all, 0, 1, 0) }, Enum.EasingStyle.Quint)
		end
		text(bar, have .. "/" .. #all, 20)
		if have == #all then icon(bar, "check", 30, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0) }) end
		return true
	end
	local function render()
		pickedCard = nil
		clear(sc)
		local total, have = #C.Items, 0
		for _, it in C.Items do if isFound(it) then have += 1 end end
		foundAll.Text = "Found " .. have .. "/" .. total
		local any = false
		for i, r in C.Rarities do
			if buildSet(r, i) then any = true end
		end
		if not any then
			text(sc, filter == "Found" and "Nothing found yet!" or "You found everything!", 24, { Size = UDim2.new(1, 0, 0, 60) })
		end
		if picked then pick(picked) end
	end

	-- filter tiles on the left of the window
	local tabsF = new("Frame", { Name = "Tabs", BackgroundTransparency = 1, Size = UDim2.fromOffset(120, 360), Position = UDim2.new(0, -134, 0, 70) }, w.Frame)
	list(tabsF, 10)
	local tabs = {}
	for i, t in { { "All", "blue", "book" }, { "Found", "green", "check" }, { "Missing", "purple", "question" } } do
		local b = fxTile(tabsF, t[2], UDim2.fromOffset(120, 110), UDim2.new(), t[3], t[1], { ts = 18 })
		b.LayoutOrder = i
		b.Name = t[1]
		local dim = new("Frame", { Name = "Dim", BackgroundColor3 = BLACK, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 5, Visible = i ~= 1 }, b)
		corner(dim, 8)
		tabs[t[1]] = b
		b.MouseButton1Click:Connect(function()
			filter = t[1]
			for name, tab in tabs do tab.Dim.Visible = name ~= filter end
			render()
		end)
	end
	w.Render = render
	table.insert(onData, function()
		if w.Frame.Visible and changed("IndexFound", D.Discovered or {}) then render() end
	end)
end

-- INVENTORY --------------------------------------------------------------------------------
do
	local w = window("Inventory", "Inventory", "backpack", P.orange, 860, 500)
	local FACE = { Common = "grey", Uncommon = "green", Rare = "blue", Epic = "purple", Legendary = "gold", Mythic = "pink" }
	local picked, pickedCard = nil, nil
	local function art(parent, key)
		local id = C.IndexArt and C.IndexArt[key]
		if not id or id == "" then return end
		corner(new("ImageLabel", { Name = "Art", BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1) }, parent), 6)
	end
	local function setIcon(l, name)
		local i = C.IconIndex[name] or C.IconIndex.question
		l.ImageRectOffset = Vector2.new((i % 8) * 128, math.floor(i / 8) * 128)
	end

	-- left: search, storage count, and one slot for every free space in the bag
	local top = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(588, 40) }, w.Body)
	local sb = panel(top, P.card, { Size = UDim2.fromOffset(414, 38) }, { studs = 0.9, stroke = 4 })
	icon(sb, "search", 26, { Position = UDim2.fromOffset(8, 6) })
	local search = new("TextBox", { BackgroundTransparency = 1, Size = UDim2.new(1, -44, 1, 0), Position = UDim2.fromOffset(40, 0), FontFace = BOLD, TextSize = 18, TextColor3 = WHITE,
		PlaceholderText = "Search...", PlaceholderColor3 = rgb(170, 170, 185), Text = "", TextXAlignment = Enum.TextXAlignment.Left }, sb)
	local st = panel(top, P.card, { Size = UDim2.fromOffset(162, 38), Position = UDim2.fromOffset(426, 0) }, { studs = 0.9, stroke = 4 })
	icon(st, "backpack", 28, { Position = UDim2.fromOffset(8, 5) })
	local stT = text(st, "0/25", 20, { Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(38, 0) })
	local sc = scroll(w.Body, { Size = UDim2.fromOffset(588, 426), Position = UDim2.fromOffset(0, 46) })
	grid(sc, UDim2.fromOffset(106, 106), 8)
	new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, sc)

	-- right top: what is equipped and what it adds up to
	local eqP = panel(w.Body, P.purple, { Size = UDim2.fromOffset(232, 168), Position = UDim2.new(1, -232, 0, 0) }, { studs = 0.6, inner = false, stroke = 4 })
	art(eqP, "Epic")
	local eqT = text(eqP, "Equipped 0/" .. C.MaxEquipped, 20, { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 6) })
	local eqSlots = {}
	for i = 1, C.MaxEquipped do
		local slot = panel(eqP, P.card, { Size = UDim2.fromOffset(48, 48), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(32 + (i - 1) * 56, 64) }, { studs = 0.9, stroke = 3, button = true })
		local ic = icon(slot, "question", 40, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Visible = false })
		hoverable(slot, 1.08)
		slot.MouseButton1Click:Connect(function()
			local id = D.Equipped and D.Equipped[i]
			if id then actToast("Equip", id) end
		end)
		eqSlots[i] = ic
	end
	icon(eqP, "cash", 38, { Position = UDim2.fromOffset(10, 104) })
	local boostT = text(eqP, "+0% Cash", 22, { Size = UDim2.new(1, -60, 0, 26), Position = UDim2.fromOffset(52, 100), TextXAlignment = Enum.TextXAlignment.Left })
	text(eqP, "from equipped items", 13, { Size = UDim2.new(1, -60, 0, 16), Position = UDim2.fromOffset(52, 126), TextXAlignment = Enum.TextXAlignment.Left })

	-- right bottom: the picked item, or what to do when there is nothing to pick
	local de = panel(w.Body, P.steel, { Size = UDim2.fromOffset(232, 294), Position = UDim2.new(1, -232, 0, 178) }, { studs = 0.7, inner = false, stroke = 4 })
	art(de, "FoundIn")
	local deIcon = icon(de, "gift", 92, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10) })
	local deName = text(de, "", 20, { Size = UDim2.new(1, -12, 0, 26), Position = UDim2.fromOffset(6, 104), TextWrapped = true })
	local deSub = text(de, "", 15, { Size = UDim2.new(1, -20, 0, 42), Position = UDim2.fromOffset(10, 130), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	local boostIc = icon(de, "cash", 30, { Position = UDim2.fromOffset(14, 156) })
	local boostL = text(de, "", 18, { Size = UDim2.new(1, -60, 0, 30), Position = UDim2.fromOffset(52, 156), TextXAlignment = Enum.TextXAlignment.Left })
	local valueIc = icon(de, "coin", 30, { Position = UDim2.fromOffset(14, 190) })
	local valueL = text(de, "", 16, { Size = UDim2.new(1, -60, 0, 30), Position = UDim2.fromOffset(52, 190), TextXAlignment = Enum.TextXAlignment.Left })
	local action, actionL = btn(de, "green", UDim2.fromOffset(204, 46), UDim2.new(0.5, 0, 1, -34), "Equip", { ts = 22 })
	action.MouseButton1Click:Connect(function() if picked then actToast("Equip", picked.Id) end end)
	local goSpin = btn(de, "blue", UDim2.fromOffset(204, 42), UDim2.new(0.5, 0, 1, -84), "Spin the Wheel", { ts = 20 })
	goSpin.MouseButton1Click:Connect(function() open("Spin") end)
	local goEggs = btn(de, "gold", UDim2.fromOffset(204, 42), UDim2.new(0.5, 0, 1, -34), "Egg Shop", { ts = 20 })
	goEggs.MouseButton1Click:Connect(function() open("StockShop") end)

	local function showDetail(total)
		local it = picked
		local isItem = it ~= nil
		boostIc.Visible, boostL.Visible, valueIc.Visible, valueL.Visible, action.Visible = isItem, isItem, isItem, isItem, isItem
		goSpin.Visible, goEggs.Visible = total == 0, total == 0
		if it then
			setIcon(deIcon, it.Icon)
			deName.Text = it.Name
			deSub.Text = it.Rarity
			deSub.TextColor3 = C.RarityColor(it.Rarity)
			boostL.Text = "+" .. it.Boost .. "% Cash"
			valueL.Text = "Sells for " .. money(it.Value)
			local on = D.Equipped and table.find(D.Equipped, it.Id) ~= nil
			setBtnColor(action, on and "red" or "green")
			actionL.Text = on and "Unequip" or "Equip"
		elseif total == 0 then
			setIcon(deIcon, "gift")
			deName.Text = "Your bag is empty!"
			deSub.Text = "Spin or hatch eggs to get items"
			deSub.TextColor3 = WHITE
		else
			setIcon(deIcon, "search")
			deName.Text = "Select an item"
			deSub.Text = "Equip items to boost your cash"
			deSub.TextColor3 = WHITE
		end
	end

	local bagTotal = 0
	local function render(force)
		if not changed("inv", { D.Inv or {}, D.Equipped or {}, D.Storage or 0, search.Text }) and not force then return end
		pickedCard = nil
		clear(sc)
		local eqCount, boost = {}, 0
		for _, e in D.Equipped or {} do
			eqCount[e] = (eqCount[e] or 0) + 1
			local it = C.ItemById[e]
			if it then boost += it.Boost end
		end
		local q = search.Text:lower()
		local n, shown = 0, 0
		for idx, it in C.Items do
			local count = D.Inv and D.Inv[it.Id] or 0
			n += count
			if count > 0 and (q == "" or it.Name:lower():find(q, 1, true)) then
				shown += 1
				local equipped = eqCount[it.Id]
				-- equipped first, then the rarest
				local card = panel(sc, P[FACE[it.Rarity]], { LayoutOrder = (equipped and -1000 or 0) - idx }, { studs = 0.6, button = true, inner = false, stroke = 4 })
				if it.Rarity == "Legendary" or it.Rarity == "Mythic" then rays(card, 100, UDim2.fromScale(0.5, 0.46)) end
				icon(card, it.Icon, 68, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46) })
				text(card, it.Name, 12, { Size = UDim2.new(1, -6, 0, 16), Position = UDim2.new(0, 3, 1, -20) })
				if count > 1 then text(card, "x" .. count, 15, { Size = UDim2.fromOffset(40, 18), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -5, 0, 4), TextXAlignment = Enum.TextXAlignment.Right }) end
				if equipped then icon(card, "check", 28, { Position = UDim2.fromOffset(2, 2) }) end
				hoverable(card, 1.04)
				card.MouseButton1Click:Connect(function()
					local old = pickedCard and pickedCard:FindFirstChildOfClass("UIStroke")
					if old then old.Color = BLACK end
					picked, pickedCard = it, card
					local stroke = card:FindFirstChildOfClass("UIStroke")
					if stroke then stroke.Color = rgb(255, 225, 70) end
					showDetail(bagTotal)
				end)
				if picked == it then
					pickedCard = card
					local stroke = card:FindFirstChildOfClass("UIStroke")
					if stroke then stroke.Color = rgb(255, 225, 70) end
				end
			end
		end
		bagTotal = n
		local cap = D.Storage or C.BaseStorage
		if q == "" then
			for i = 1, math.max(cap - n, 0) do
				panel(sc, P.card, { LayoutOrder = 1000 + i, BackgroundTransparency = 0.45 }, { studs = 0.92, stroke = 3 })
			end
		elseif shown == 0 then
			text(sc, "None", 22, { LayoutOrder = 1 })
		end
		if picked and not (D.Inv and (D.Inv[picked.Id] or 0) > 0) then picked = nil end
		local equippedList = D.Equipped or {}
		for i, ic in eqSlots do
			local it = equippedList[i] and C.ItemById[equippedList[i]]
			ic.Visible = it ~= nil
			if it then setIcon(ic, it.Icon) end
		end
		eqT.Text = "Equipped " .. #equippedList .. "/" .. C.MaxEquipped
		boostT.Text = "+" .. boost .. "% Cash"
		stT.Text = n .. "/" .. cap
		showDetail(n)
	end
	search:GetPropertyChangedSignal("Text"):Connect(function() if w.Frame.Visible then render() end end)
	w.Render = function() render(true) end
	table.insert(onData, function() if w.Frame.Visible then render() end end)
end

-- SPIN (full screen) ----------------------------------------------------------------------
do
	local f = new("Frame", { Name = "Spin", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Visible = false, ZIndex = 80 }, root)
	new("UIScale", { Name = "Pop" }, f)
	W.Spin = { Frame = f }
	local title = text(f, "SPIN THE LUCKY WHEEL", 40, { Size = UDim2.fromOffset(700, 50), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, -370) })
	grad(title, rgb(255, 240, 140), rgb(255, 150, 20))
	local spinner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(470, 470), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -20) }, f)
	shape(spinner, "Wheel", { Size = UDim2.fromScale(1, 1) })
	for k, s in C.Wheel do
		local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Rotation = (k - 1) * 60 }, spinner)
		local ic = s.Kind == "Cash" and "cash" or (s.Kind == "Spins" and "wheel" or (s.Rarity == "Legendary" and "crown" or (s.Rarity == "Epic" and "potion_purple" or "star")))
		icon(holder, ic, 58, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.16) })
		text(holder, s.Label, 17, { Size = UDim2.fromOffset(140, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.27) })
		text(holder, s.Chance .. "%", 14, { Size = UDim2.fromOffset(80, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.33), TextColor3 = rgb(255, 245, 190) })
	end
	-- a frame rotates around its centre, so the arrow swings from its middle
	local arrowPivot = new("Frame", { Name = "WheelArrowPivot", BackgroundTransparency = 1, Size = UDim2.fromOffset(100, 100), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -267) }, f)
	new("ImageLabel", { Name = "WheelArrow", BackgroundTransparency = 1, Image = "rbxassetid://138607415074650", ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(1, 1) }, arrowPivot)
	local tokens = text(f, "Spin token left: 1", 26, { Size = UDim2.fromOffset(400, 34), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 228) })
	local hide = btn(f, "red", UDim2.fromOffset(150, 52), UDim2.new(0.5, -170, 0.5, 300), "Hide", { ts = 26 })
	local spinB = btn(f, "blue", UDim2.fromOffset(150, 52), UDim2.new(0.5, 0, 0.5, 300), "SPIN", { ts = 26 })
	local buy = btn(f, "green", UDim2.fromOffset(150, 52), UDim2.new(0.5, 170, 0.5, 300), "Buy x1", { ts = 24 })
	text(buy, money(C.SpinCost), 14, { Size = UDim2.fromOffset(150, 16), Position = UDim2.new(0, 0, 1, 2) })
	hide.Name, spinB.Name, buy.Name = "Hide", "SpinButton", "BuyX1"
	local spinning = false
	-- each black divider that reaches the top knocks the arrow's tip along with the wheel, then a spring swings it back
	local lastRot = spinner.Rotation
	local lastSeg = math.floor((lastRot + 30) / 60)
	local flick, flickVel = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local rot = spinner.Rotation
		local seg = math.floor((rot + 30) / 60)
		if f.Visible then
			if seg ~= lastSeg and rot > lastRot then
				local speed = (rot - lastRot) / math.max(dt, 1 / 240)
				flickVel = -math.clamp(380 + speed * 0.25, 380, 900)
				if spinning then sound(SFX.Tick, 0.4, 0.95 + math.random() * 0.1) end
			end
			local step = math.min(dt, 1 / 30)
			flickVel += (-320 * flick - 14 * flickVel) * step
			flick += flickVel * step
			if flick < -32 then flick, flickVel = -32, 0 elseif flick > 12 then flick, flickVel = 12, 0 end
			arrowPivot.Rotation = flick
		end
		lastRot, lastSeg = rot, seg
	end)
	hide.MouseButton1Click:Connect(function() if not spinning then close("Spin", true) end end)
	buy.MouseButton1Click:Connect(function() if not spinning then actToast("BuySpin") end end)
	spinB.MouseButton1Click:Connect(function()
		if spinning then return end
		local ok, pick, rewardText = act("Spin")
		if not ok then toast(pick or "No spin tokens", false) return end
		spinning = true
		local base = spinner.Rotation % 360
		spinner.Rotation = base
		local target = base + 360 * 6 + ((-(pick - 1) * 60 - base) % 360) + math.random(-20, 20)
		tween(spinner, 5, { Rotation = target }, Enum.EasingStyle.Quint)
		task.wait(5.05)
		spinning = false
		toast("You won " .. tostring(rewardText) .. "!", true)
		confetti()
	end)
	W.Spin.Render = function()
		tokens.Text = "Spin token left: " .. (D.Spins or 0)
		if not spinning then
			local r = spinner.Rotation
			spinner.Rotation = r - 120
			tween(spinner, 0.7, { Rotation = r }, Enum.EasingStyle.Quint)
		end
	end
	-- data arrives about once a second: only the token count changes here, the opening roll stays in Render
	table.insert(onData, function() if f.Visible then tokens.Text = "Spin token left: " .. (D.Spins or 0) end end)
end

-- DAILY ------------------------------------------------------------------------------------
do
	local w = window("Daily", "Daily Rewards", "calendar", P.pink, 640, 300)
	local cells = {}
	local function dayIcon(r) return r.Kind == "Cash" and "cash" or (r.Kind == "Spins" and "wheel" or (r.Rarity == "Legendary" and "egg_legendary" or "egg_spotted")) end
	for i = 1, 7 do
		local r = C.Daily[i]
		local big = i == 7
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local card = panel(w.Body, big and { rgb(255, 120, 200), rgb(110, 90, 255) } or P.lime, {
			Size = big and UDim2.fromOffset(170, 278) or UDim2.fromOffset(134, 134), Position = big and UDim2.fromOffset(436, 0) or UDim2.fromOffset(col * 144, row * 144) }, { studs = 0.6 })
		text(card, "DAY " .. i, big and 30 or 20, { Size = UDim2.new(1, 0, 0, big and 38 or 24), Position = UDim2.fromOffset(0, 4) })
		if big then rays(card, 200, UDim2.fromScale(0.5, 0.4)) end
		icon(card, dayIcon(r), big and 110 or 46, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, big and 0.4 or 0.39) })
		text(card, r.Label, big and 18 or 14, { Size = UDim2.new(1, -6, 0, big and 36 or 18), Position = UDim2.new(0, 3, 1, big and -100 or -58), TextWrapped = true })
		local status, sl = btn(card, "red", UDim2.fromOffset(big and 140 or 110, 30), UDim2.new(0.5, 0, 1, -20), "LOCKED", { ts = 16 })
		status.MouseButton1Click:Connect(function() actToast("Daily") end)
		if big then
			local tag = panel(card, P.red, { Size = UDim2.fromOffset(46, 22), Position = UDim2.new(1, -30, 0, -10), Rotation = 10 }, { studs = 0.7, stroke = 2 })
			text(tag, "OP!", 14)
		end
		cells[i] = { status, sl }
	end
	local function render()
		local last = D.Daily and D.Daily.Last or 0
		local day = D.Daily and D.Daily.Day or 1
		if last > 0 and now() - last > C.DailyCooldown * 2 then day = 1 end
		local ready = now() - last >= C.DailyCooldown
		for i, c in cells do
			if i < day then setBtnColor(c[1], "grey") c[2].Text = "Claimed"
			elseif i == day then
				if ready then setBtnColor(c[1], "green") c[2].Text = "Claim"
				else
					local left = C.DailyCooldown - (now() - last)
					setBtnColor(c[1], "blue") c[2].Text = string.format("%dh %02dm", left // 3600, (left % 3600) // 60)
				end
			else setBtnColor(c[1], "red") c[2].Text = "LOCKED" end
		end
	end
	w.Render = render
	table.insert(onData, function() if w.Frame.Visible then render() end end)
end

-- SETTINGS -----------------------------------------------------------------------------------
local applySettings
do
	local w = window("Settings", "Settings", "gear", P.grey, 540, 360)
	list(w.Body, 10)
	local controls = {}
	local function row(name, sub, order)
		local r = cardRow(w.Body, 74, order)
		text(r, name, 22, { Size = UDim2.new(0.5, 0, 0, 28), Position = UDim2.fromOffset(16, 10), TextXAlignment = Enum.TextXAlignment.Left })
		text(r, sub, 13, { Size = UDim2.new(0.5, 0, 0, 18), Position = UDim2.fromOffset(16, 42), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(190, 195, 210) })
		return r
	end
	local function slider(key, name, sub, colors, order)
		local r = row(name, sub, order)
		local track = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromOffset(220, 18), Position = UDim2.new(1, -240, 0, 40) }, r)
		corner(track, 9) outline(track, 2)
		local fill = new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromScale(0.5, 1) }, track)
		corner(fill, 9) grad(fill, colors[1], colors[2])
		local knob = new("Frame", { BackgroundColor3 = WHITE, Size = UDim2.fromOffset(12, 28), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, track)
		corner(knob, 4) outline(knob, 2)
		local pctT = text(r, "%50", 16, { Size = UDim2.fromOffset(60, 20), Position = UDim2.new(1, -80, 0, 12), TextXAlignment = Enum.TextXAlignment.Right })
		local function set(v)
			v = math.clamp(v, 0, 1)
			settings[key] = v
			fill.Size = UDim2.fromScale(v, 1)
			knob.Position = UDim2.fromScale(v, 0.5)
			pctT.Text = "%" .. math.floor(v * 100 + 0.5)
		end
		local dragging = false
		local function at(x) set((x - track.AbsolutePosition.X) / track.AbsoluteSize.X) end
		track.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true at(i.Position.X) end
		end)
		UIS.InputChanged:Connect(function(i)
			if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then at(i.Position.X) end
		end)
		UIS.InputEnded:Connect(function(i)
			if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				applySettings(true)
			end
		end)
		controls[key] = set
	end
	local function toggle(key, name, sub, order)
		local r = row(name, sub, order)
		local b, l = btn(r, "green", UDim2.fromOffset(110, 40), UDim2.new(1, -75, 0.5, 0), "ON", { ts = 22 })
		local function set(v)
			settings[key] = v
			setBtnColor(b, v and "green" or "red")
			l.Text = v and "ON" or "OFF"
		end
		b.MouseButton1Click:Connect(function() set(not settings[key]) applySettings(true) end)
		controls[key] = set
	end
	slider("Music", "Music", "Background music volume", P.green, 1)
	slider("Sounds", "Sounds", "Button and effect sounds", P.red, 2)
	toggle("Popups", "Popups", "Show reward messages", 3)
	toggle("LowQuality", "Low Quality", "Turns off confetti and shines", 4)
	applySettings = function(save)
		soundVol = settings.Sounds
		local music = game:GetService("SoundService"):FindFirstChild("UIPackMusic")
		if music then music.Volume = 0.35 * settings.Music end
		if save then act("Settings", settings) end
	end
	w.Render = function()
		for k, set in controls do set(settings[k]) end
	end
end

-- TELEPORT --------------------------------------------------------------------------------
do
	local w = window("Teleport", "Teleport", "teleport", P.purple, 540, 430)
	list(w.Body, 12)
	local cards = {}
	for i, a in C.Areas do
		local card = panel(w.Body, { a.Top, a.Bottom }, { Size = UDim2.new(1, -8, 0, 124), LayoutOrder = i }, { studs = 0.55 })
		icon(card, i == 1 and "tree" or (i == 2 and "wave" or "volcano"), 120, { Position = UDim2.new(1, -230, 0, 2), ImageTransparency = 0.55, Rotation = 10 })
		text(card, "Area : " .. a.Name, 24, { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(14, 8), TextXAlignment = Enum.TextXAlignment.Left })
		text(card, a.Title, 16, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(16, 38), TextXAlignment = Enum.TextXAlignment.Left })
		local lock = icon(card, "lock", 64, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55) })
		local b, l = btn(card, "green", UDim2.fromOffset(150, 40), UDim2.new(1, -90, 1, -28), "TELEPORT", { ts = 18 })
		b.MouseButton1Click:Connect(function()
			if D.Areas and D.Areas[a.Name] then
				close("Teleport", true)
				wipe(function() act("Area", a.Name) end)
				return
			end
			local ok, msg = act("Area", a.Name)
			toast(msg, ok == true)
			if ok then confetti() end
		end)
		cards[a.Name] = { lock, b, l, a }
	end
	w.Render = function()
		for name, c in cards do
			local open_ = D.Areas and D.Areas[name]
			c[1].Visible = not open_
			c[3].Text = open_ and "TELEPORT" or ("UNLOCK " .. money(c[4].Cost))
			setBtnColor(c[2], open_ and "green" or "gold")
		end
	end
	table.insert(onData, function() if w.Frame.Visible then w.Render() end end)
end

-- SKILL TREE (full screen) -------------------------------------------------------------------
do
	-- the world stays visible behind the tree: blurred (setBlur) and dimmed by this frame
	local f = new("Frame", { Name = "SkillTree", BackgroundColor3 = rgb(10, 14, 26), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 90, Active = true }, root)
	W.SkillTree = { Frame = f, Fullscreen = true }
	local canvas = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 91 }, f)
	local zoom = new("UIScale", { Scale = 1 }, canvas)
	text(f, "DRAG TO MOVE  -  SCROLL TO ZOOM  -  CLICK TO UNLOCK  -  E TO GO BACK", 16, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 1, -40), ZIndex = 99 })
	local title = text(f, "SKILL TREE", 40, { Size = UDim2.new(1, 0, 0, 50), Position = UDim2.fromOffset(0, 24), ZIndex = 99 })
	grad(title, rgb(140, 230, 255), rgb(60, 120, 255))
	local x = btn(f, "red", UDim2.fromOffset(52, 52), UDim2.new(1, -50, 0, 50), nil, { icon = "cross_white", iconSize = 28, hover = 1.12 })
	x.ZIndex = 99
	x.MouseButton1Click:Connect(function() close("SkillTree") end)
	-- tooltip: icon, coloured title, status, level bar, then NOW / NEXT / COST lines
	local tip = panel(f, { rgb(24, 30, 48), rgb(12, 16, 28) }, { Size = UDim2.fromOffset(350, 176), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -30, 0.5, 0), Visible = false, ZIndex = 99 }, { studs = 0.88, stroke = 3, inner = false, radius = 8 })
	local tipStroke = tip:FindFirstChildOfClass("UIStroke")
	local tipIcon = icon(tip, "question", 68, { Position = UDim2.fromOffset(12, 12) })
	local tipTitle = text(tip, "", 24, { Size = UDim2.new(1, -96, 0, 28), Position = UDim2.fromOffset(88, 8), TextXAlignment = Enum.TextXAlignment.Left })
	local tipState = text(tip, "", 12, { Size = UDim2.new(1, -96, 0, 16), Position = UDim2.fromOffset(88, 36), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(175, 185, 205) })
	local tipBar = new("Frame", { BackgroundColor3 = rgb(8, 10, 18), BorderSizePixel = 0, Size = UDim2.fromOffset(248, 24), Position = UDim2.fromOffset(88, 56) }, tip)
	corner(tipBar, 5)
	new("UIStroke", { Color = rgb(70, 80, 105), Thickness = 2 }, tipBar)
	local tipFill = new("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, tipBar)
	corner(tipFill, 5)
	local tipLevel = text(tipBar, "", 13, {})
	local tipLines = {}
	for i = 1, 3 do
		tipLines[i] = text(tip, "", 16, { Size = UDim2.new(1, -28, 0, 22), Position = UDim2.fromOffset(14, 66 + i * 24), TextXAlignment = Enum.TextXAlignment.Left, RichText = true })
	end
	-- the HUD is hidden on this screen, so the player's cash shows here while buying
	icon(f, "cash", 48, { Position = UDim2.new(0, 24, 1, -74), ZIndex = 99 })
	local cashT = text(f, "$0", 34, { Size = UDim2.fromOffset(300, 48), Position = UDim2.new(0, 80, 1, -74), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 99 })

	local HEX_FILL, HEX_FRAME, HEX_GLOW = "rbxassetid://130534830722839", "rbxassetid://98383813775797", "rbxassetid://108544379512232"
	local L = 66 -- spacing radius between hex centres (design px)
	local OWNED_COLOR = rgb(255, 190, 40)
	local LOCKED_COLOR = rgb(38, 42, 58)
	local BRANCH = { rgb(90, 220, 90), rgb(60, 170, 255), rgb(170, 90, 255), rgb(255, 80, 90), rgb(255, 140, 40), rgb(40, 210, 190) }
	local nodes = {}
	local at = {}
	for _, s in C.Skills do at[s.Q .. "," .. s.R] = s end
	local DIRS = { { 1, 0 }, { 1, -1 }, { 0, -1 }, { -1, 0 }, { -1, 1 }, { 0, 1 } }
	local function linked(s)
		for _, d in DIRS do
			local n = at[(s.Q + d[1]) .. "," .. (s.R + d[2])]
			if n and D.Skills and D.Skills[n.Id] then return true end
		end
		return false
	end
	-- only one hex can be hovered: taking the hover always shrinks the previous one
	local hoverId = nil
	local mouse = game:GetService("Players").LocalPlayer:GetMouse()
	local hoverMouse = Vector2.zero
	local function line(label, hex, value) return '<font color="' .. hex .. '">' .. label .. "</font> " .. value end
	local function fillTip(n)
		local s = n.s
		local isRoot = s.Id == "root"
		local owned = isRoot or (D.Skills and D.Skills[s.Id])
		local buyable = not owned and linked(s)
		local color = owned and OWNED_COLOR or (buyable and n.branch or rgb(150, 158, 178))
		tipStroke.Color = color
		tipTitle.TextColor3 = color
		tipTitle.Text = string.upper(s.Name)
		local i = C.IconIndex[s.Icon] or C.IconIndex.question
		tipIcon.ImageRectOffset = Vector2.new((i % 8) * 128, math.floor(i / 8) * 128)
		tipIcon.ImageTransparency = (owned or buyable) and 0 or 0.45
		tipFill.BackgroundColor3 = color
		local lines
		if isRoot then
			local have, total, boost = 0, 0, 0
			for _, k in C.Skills do
				if k.Id ~= "root" then
					total += 1
					if D.Skills and D.Skills[k.Id] then have += 1 boost += k.Boost end
				end
			end
			tipState.Text = "YOUR SKILL TREE"
			tipLevel.Text = "SKILLS " .. have .. "/" .. total
			tipFill.Size = UDim2.fromScale(have / total, 1)
			lines = { line("NOW:", "#FFFFFF", "+" .. boost .. "% Cash from skills"), line("NEXT:", "#7CFF6B", "Unlock a skill next to it") }
		elseif owned then
			tipState.Text = "UNLOCKED"
			tipLevel.Text = "LEVEL 1/1"
			tipFill.Size = UDim2.fromScale(1, 1)
			lines = { line("NOW:", "#FFFFFF", "+" .. s.Boost .. "% Cash"), line("NEXT:", "#FFD23C", "Max level") }
		else
			tipState.Text = buyable and "READY TO UNLOCK" or "LOCKED"
			tipLevel.Text = "LEVEL 0/1"
			tipFill.Size = UDim2.fromScale(0, 1)
			lines = { line("NOW:", "#FFFFFF", "Not learned yet"), line("NEXT:", "#7CFF6B", "+" .. s.Boost .. "% Cash") }
			if buyable then
				local short = (D.Cash or 0) < s.Cost
				table.insert(lines, line("COST:", short and "#FF6E6E" or "#FFB347", money(s.Cost) .. (short and " (not enough)" or "")))
			else
				local need = "the skill before it"
				for _, d in DIRS do
					local k = at[(s.Q + d[1]) .. "," .. (s.R + d[2])]
					if k and k.Arm == s.Arm and k.Cost < s.Cost then need = k.Name break end
				end
				table.insert(lines, line("NEEDS:", "#FFB347", need))
			end
		end
		for li, l in tipLines do
			l.Visible = lines[li] ~= nil
			l.Text = lines[li] or ""
		end
		tip.Size = UDim2.fromOffset(350, 90 + #lines * 24 + 12)
	end
	local function restScale(id) return hoverId == id and 1.1 or 1 end
	local function setHover(id)
		if hoverId == id then return end
		local old = hoverId and nodes[hoverId]
		if old then
			old.holder.ZIndex = 92
			tween(old.vsc, 0.16, { Scale = 1 })
		end
		hoverId = id
		local n = id and nodes[id]
		tip.Visible = n ~= nil
		if not n then return end
		hoverMouse = Vector2.new(mouse.X, mouse.Y)
		n.holder.ZIndex = 96
		tween(n.vsc, 0.16, { Scale = 1.1 }, Enum.EasingStyle.Back)
		if os.clock() - lastHover > 0.06 then lastHover = os.clock() sound(SFX.Hover, 0.35, 1.4 + math.random() * 0.08) end
		fillTip(n)
	end
	-- a fast mouse can skip MouseLeave, so once the mouse moves the hover is checked against it every frame
	RunService.RenderStepped:Connect(function()
		local n = hoverId and nodes[hoverId]
		if not n then return end
		local p, sz = n.hit.AbsolutePosition, n.hit.AbsoluteSize
		local moved = mouse.X ~= hoverMouse.X or mouse.Y ~= hoverMouse.Y
		local inside = mouse.X >= p.X and mouse.X <= p.X + sz.X and mouse.Y >= p.Y and mouse.Y <= p.Y + sz.Y
		if (moved and not inside) or not f.Visible or not n.holder.Visible then setHover(nil) end
	end)
	for _, s in C.Skills do
		-- pointy-top layout: rows are offset by half a hex
		local px, py = math.sqrt(3) * L * (s.Q + s.R / 2), 1.5 * L * s.R
		local branch = BRANCH[s.Arm or 1]
		local holder = new("Frame", { Name = s.Id, BackgroundTransparency = 1, Size = UDim2.fromOffset(136, 136), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(px, py), ZIndex = 92 }, canvas)
		-- everything you see sits in this frame, which grows on hover; the hit area below never changes size
		local vis = new("Frame", { Name = "Visual", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 1 }, holder)
		local vsc = new("UIScale", { Scale = 1 }, vis)
		local function layer(image, z, scale)
			return new("ImageLabel", { BackgroundTransparency = 1, Image = image, Size = UDim2.fromScale(scale, scale), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = z }, vis)
		end
		local glow = layer(HEX_GLOW, 1, 1.5)
		local fill = layer(HEX_FILL, 2, 1)
		layer(HEX_FRAME, 3, 1)
		local ic = icon(vis, s.Icon, 62, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.49), ZIndex = 4 })
		local lock = icon(vis, "lock", 34, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 5 })
		local top = text(vis, "", 13, { Size = UDim2.new(1, -24, 0, 16), Position = UDim2.new(0, 12, 0, 22), ZIndex = 6 })
		local bottom = text(vis, "", 14, { Size = UDim2.new(1, -24, 0, 18), Position = UDim2.new(0, 12, 1, -40), ZIndex = 6 })
		-- these rectangles tile the grid exactly, so the mouse is only ever on one hex
		local hit = new("ImageButton", { Name = "Hit", BackgroundTransparency = 1, Image = "", Size = UDim2.fromOffset(math.sqrt(3) * L, 1.5 * L), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 10 }, holder)
		hit.MouseEnter:Connect(function() setHover(s.Id) end)
		hit.MouseLeave:Connect(function() if hoverId == s.Id then setHover(nil) end end)
		hit.MouseButton1Down:Connect(function() tween(vsc, 0.08, { Scale = 0.95 }) sound(SFX.Press, 0.45, 1 + (math.random() - 0.5) * 0.08) end)
		hit.MouseButton1Up:Connect(function() tween(vsc, 0.12, { Scale = restScale(s.Id) }) end)
		hit.MouseButton1Click:Connect(function()
			if s.Id == "root" or (D.Skills and D.Skills[s.Id]) then return end
			local ok, msg = act("Skill", s.Id)
			toast(msg, ok == true)
			if ok then
				sound(SFX.Reward, 0.5, 1.2)
				vsc.Scale = 1.4
				tween(vsc, 0.45, { Scale = restScale(s.Id) }, Enum.EasingStyle.Back)
				burst(holder, s.Icon, 12)
			end
		end)
		nodes[s.Id] = { s = s, branch = branch, glow = glow, fill = fill, ic = ic, lock = lock, top = top, bottom = bottom, vsc = vsc, holder = holder, hit = hit, shown = false }
	end
	-- a hex shows once it is owned, buyable, or the very next step after a buyable one
	local function nextToBuyable(s)
		for _, d in DIRS do
			local n = at[(s.Q + d[1]) .. "," .. (s.R + d[2])]
			if n and not (D.Skills and D.Skills[n.Id]) and n.Id ~= "root" and linked(n) then return true end
		end
		return false
	end
	local function render(silent)
		cashT.Text = money(D.Cash or 0)
		local owned, total = 0, 0
		for _, s in C.Skills do
			if s.Id ~= "root" then total += 1 if D.Skills and D.Skills[s.Id] then owned += 1 end end
		end
		for id, n in nodes do
			local s = n.s
			local isOwned = id == "root" or (D.Skills and D.Skills[id])
			local canBuy = not isOwned and linked(s)
			local color = isOwned and OWNED_COLOR or (canBuy and n.branch or LOCKED_COLOR)
			n.fill.ImageColor3 = color
			n.glow.Visible = isOwned or canBuy
			n.glow.ImageColor3 = color
			n.glow.ImageTransparency = isOwned and 0.35 or 0.45
			local locked = not isOwned and not canBuy
			local show = not locked or nextToBuyable(s)
			n.holder.Visible = show
			if show and not n.shown and not silent then
				-- newly revealed by a purchase: it pops in
				n.vsc.Scale = 0
				tween(n.vsc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			end
			n.shown = show
			n.lock.Visible = locked
			n.ic.ImageColor3 = locked and rgb(120, 125, 145) or WHITE
			n.ic.ImageTransparency = locked and 0.45 or 0
			if hoverId == id and tip.Visible then fillTip(n) end
			n.top.TextColor3 = locked and rgb(165, 170, 185) or WHITE
			n.bottom.TextColor3 = WHITE
			if id == "root" then
				n.top.Text, n.bottom.Text = owned .. "/" .. total, "CORE"
			elseif isOwned then
				n.top.Text, n.bottom.Text = "OWNED", s.Name
			elseif canBuy then
				n.top.Text, n.bottom.Text = s.Name, money(s.Cost)
			else
				n.top.Text, n.bottom.Text = s.Name, ""
			end
		end
	end
	W.SkillTree.Render = function()
		canvas.Position = UDim2.fromScale(0.5, 0.52)
		zoom.Scale = 1
		setHover(nil)
		render(true)
		-- rings pop in from the centre outwards
		for _, n in nodes do
			local ring = (math.abs(n.s.Q) + math.abs(n.s.R) + math.abs(n.s.Q + n.s.R)) / 2
			n.vsc.Scale = 0
			task.delay(0.1 + ring * 0.14 + math.random() * 0.05, function() tween(n.vsc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back) end)
		end
	end
	table.insert(onData, function() if f.Visible then render() end end)
	-- pan + zoom
	local dragging, startPos, startCanvas
	f.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, startPos, startCanvas = true, i.Position, canvas.Position
		end
	end)
	UIS.InputChanged:Connect(function(i)
		if not f.Visible then return end
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = (i.Position - startPos) / rootScale.Scale
			canvas.Position = startCanvas + UDim2.fromOffset(d.X, d.Y)
		elseif i.UserInputType == Enum.UserInputType.MouseWheel then
			zoom.Scale = math.clamp(zoom.Scale + i.Position.Z * 0.1, 0.5, 1.8)
		end
	end)
	UIS.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end)
	UIS.InputBegan:Connect(function(i, gp)
		if not gp and i.KeyCode == Enum.KeyCode.E and f.Visible then close("SkillTree") end
	end)
end

-- STOCK SHOP ---------------------------------------------------------------------------------
do
	local w = window("StockShop", "Stock Shop", "crate", P.red, 640, 400)
	local restock, rl = btn(w.Header, "gold", UDim2.fromOffset(120, 38), UDim2.new(1, -140, 0.5, 0), "Restock", { ts = 18 })
	restock.ZIndex = 58
	restock.MouseButton1Click:Connect(function() buyProduct("Restock") end)
	local timer = text(w.Header, "", 15, { Size = UDim2.fromOffset(160, 20), Position = UDim2.new(1, -370, 0.5, -10), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 58 })
	local sc = scroll(w.Body, { Size = UDim2.fromScale(1, 1) })
	list(sc, 10)
	new("UIPadding", { PaddingTop = UDim.new(0, 4) }, sc)
	local rows = {}
	for i, c in ipairs(C.Crates) do
		local r = cardRow(sc, 104, i)
		icon(r, c.Icon or "crate", 80, { Position = UDim2.fromOffset(12, 12) })
		text(r, c.Name, 24, { Size = UDim2.new(0.5, 0, 0, 30), Position = UDim2.fromOffset(104, 12), TextXAlignment = Enum.TextXAlignment.Left })
		text(r, c.Rarity, 15, { Size = UDim2.new(0.5, 0, 0, 20), Position = UDim2.fromOffset(106, 42), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.RarityColor(c.Rarity) })
		local stock = text(r, "Stock : " .. c.Stock, 18, { Size = UDim2.new(0.5, 0, 0, 24), Position = UDim2.fromOffset(106, 68), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(255, 220, 90) })
		local rb = btn(r, "purple", UDim2.fromOffset(100, 40), UDim2.new(1, -184, 0.5, 0), tostring(C.Products[c.Product].Price), { robux = true, ts = 20 })
		local cb = btn(r, "green", UDim2.fromOffset(110, 40), UDim2.new(1, -66, 0.5, 0), money(c.Cash), { ts = 20 })
		rb.MouseButton1Click:Connect(function() buyProduct(c.Product) end)
		cb.MouseButton1Click:Connect(function() actToast("BuyCrate", c.Id) end)
		rows[c.Id] = { stock, c }
	end
	local function render()
		for _, r in rows do
			local left = r[2].Stock - ((D.Stock and D.Stock[r[2].Id]) or 0)
			r[1].Text = left > 0 and ("Stock : " .. left) or "SOLD OUT"
		end
	end
	task.spawn(function()
		while true do
			if w.Frame.Visible then
				local left = C.RestockMinutes * 60 - (now() - (D.StockAt or 0))
				if left <= 0 then act("Stock") left = C.RestockMinutes * 60 end
				timer.Text = string.format("Restock in %d:%02d", left // 60, left % 60)
			end
			task.wait(1)
		end
	end)
	w.Render = function() act("Stock") render() end
	table.insert(onData, function() if w.Frame.Visible then render() end end)
end

-- SELL ITEMS ---------------------------------------------------------------------------------
do
	local w = window("SellItems", "Sell Items", "trash", P.green, 580, 400)
	local all = btn(w.Header, "gold", UDim2.fromOffset(120, 38), UDim2.new(1, -140, 0.5, 0), "Sell All", { ts = 18 })
	all.ZIndex = 58
	all.MouseButton1Click:Connect(function() actToast("SellAll") end)
	local sc = scroll(w.Body, { Size = UDim2.fromScale(1, 1) })
	list(sc, 8)
	new("UIPadding", { PaddingTop = UDim.new(0, 4) }, sc)
	local function render(force)
		if not changed("sell", D.Inv or {}) and not force then return end
		clear(sc)
		local any = false
		for i, it in C.Items do
			local c = D.Inv and D.Inv[it.Id] or 0
			if c > 0 then
				any = true
				local r = cardRow(sc, 64, -i)
				icon(r, it.Icon, 50, { Position = UDim2.fromOffset(8, 7) })
				text(r, it.Rarity, 14, { Size = UDim2.new(0.5, 0, 0, 18), Position = UDim2.fromOffset(68, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.RarityColor(it.Rarity) })
				text(r, it.Name .. "  x" .. c, 19, { Size = UDim2.new(0.6, 0, 0, 24), Position = UDim2.fromOffset(68, 28), TextXAlignment = Enum.TextXAlignment.Left })
				local b = btn(r, "green", UDim2.fromOffset(120, 40), UDim2.new(1, -72, 0.5, 0), money(it.Value), { ts = 20 })
				b.MouseButton1Click:Connect(function() actToast("Sell", it.Id) end)
			end
		end
		if not any then text(sc, "Nothing to sell yet", 18, { Size = UDim2.new(1, 0, 0, 60) }) end
	end
	w.Render = function() render(true) end
	table.insert(onData, function() if w.Frame.Visible then render() end end)
end

-- TRADE ----------------------------------------------------------------------------------------
do
	-- player list
	local w = window("Trade", "Trade", "trade", P.gold, 460, 420)
	local sb = panel(w.Body, P.card, { Size = UDim2.new(1, 0, 0, 38) }, { studs = 0.9 })
	icon(sb, "search", 26, { Position = UDim2.fromOffset(8, 6) })
	local search = new("TextBox", { BackgroundTransparency = 1, Size = UDim2.new(1, -44, 1, 0), Position = UDim2.fromOffset(40, 0), FontFace = BOLD, TextSize = 18, TextColor3 = WHITE,
		PlaceholderText = "Search...", PlaceholderColor3 = rgb(170, 170, 185), Text = "", TextXAlignment = Enum.TextXAlignment.Left }, sb)
	local sc = scroll(w.Body, { Size = UDim2.new(1, 0, 1, -48), Position = UDim2.fromOffset(0, 48) })
	list(sc, 8)
	local function render()
		clear(sc)
		local q, any = search.Text:lower(), false
		for _, p in Players:GetPlayers() do
			if p ~= player and (q == "" or p.Name:lower():find(q, 1, true) or p.DisplayName:lower():find(q, 1, true)) then
				any = true
				local r = panel(sc, P.gold, { Size = UDim2.new(1, -10, 0, 66) }, { studs = 0.6 })
				local av = new("ImageLabel", { BackgroundColor3 = rgb(30, 30, 40), Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset(8, 7), Image = headshot(p.UserId) }, r)
				outline(av, 2) corner(av, 26)
				text(r, p.DisplayName, 20, { Size = UDim2.new(1, -170, 0, 26), Position = UDim2.fromOffset(70, 8), TextXAlignment = Enum.TextXAlignment.Left })
				text(r, "@" .. p.Name, 14, { Size = UDim2.new(1, -170, 0, 18), Position = UDim2.fromOffset(70, 36), TextXAlignment = Enum.TextXAlignment.Left })
				local b = btn(r, "green", UDim2.fromOffset(100, 40), UDim2.new(1, -62, 0.5, 0), "Trade", { ts = 20 })
				b.MouseButton1Click:Connect(function() actToast("TradeRequest", p.UserId) end)
			end
		end
		if not any then text(sc, "No other players to trade with", 18, { Size = UDim2.new(1, 0, 0, 60) }) end
	end
	search:GetPropertyChangedSignal("Text"):Connect(function() if w.Frame.Visible then render() end end)
	w.Render = render

	-- trade window
	local t = window("TradeWindow", "Trade", "trade", P.gold, 780, 420)
	local sides = {}
	for i = 1, 2 do
		local side = panel(t.Body, P.card, { Size = UDim2.new(0.5, -8, 1, -56), Position = UDim2.new((i - 1) * 0.5, (i - 1) * 8, 0, 0) }, { studs = 0.85 })
		local av = new("ImageLabel", { BackgroundColor3 = rgb(30, 30, 40), Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(8, 8) }, side)
		outline(av, 2) corner(av, 22)
		local name = text(side, "@Username", 20, { Size = UDim2.new(1, -70, 0, 44), Position = UDim2.fromOffset(60, 8), TextXAlignment = Enum.TextXAlignment.Left })
		local ready = text(side, "READY", 20, { Size = UDim2.fromOffset(90, 44), Position = UDim2.new(1, -96, 0, 8), TextColor3 = rgb(120, 255, 120), Visible = false })
		local g = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 1, -66), Position = UDim2.fromOffset(8, 60) }, side)
		grid(g, UDim2.fromOffset(84, 96), 8)
		sides[i] = { av = av, name = name, ready = ready, grid = g }
	end
	local accept = btn(t.Body, "green", UDim2.fromOffset(150, 46), UDim2.new(1, -250, 1, -24), "Accept", { ts = 22 })
	local decline = btn(t.Body, "red", UDim2.fromOffset(150, 46), UDim2.new(1, -84, 1, -24), "Decline", { ts = 22 })
	text(t.Body, "Click + to add your items. Click an item to take it back.", 14, { Size = UDim2.new(0.5, 0, 0, 46), Position = UDim2.new(0, 0, 1, -46), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left })
	accept.MouseButton1Click:Connect(function() act("TradeAccept") end)
	decline.MouseButton1Click:Connect(function() act("TradeDecline") end)
	-- item picker (your inventory) next to the trade window
	local picker = panel(t.Frame, P.dark, { Size = UDim2.fromOffset(250, 420), Position = UDim2.new(1, 14, 0, 54), Visible = false }, { studs = 0.82, stroke = 4 })
	text(picker, "Your items", 20, { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 6) })
	local pick = scroll(picker, { Size = UDim2.new(1, -16, 1, -46), Position = UDim2.fromOffset(8, 40) })
	grid(pick, UDim2.fromOffset(104, 118), 8)
	t.Extra = nil
	local state
	local function renderTrade()
		if not state then return end
		for i, who in { { state.Me, state.MyName, state.Mine, state.MyReady }, { state.Them, state.TheirName, state.Theirs, state.TheirReady } } do
			local s = sides[i]
			s.av.Image = headshot(who[1])
			s.name.Text = "@" .. who[2]
			s.ready.Visible = who[4]
			clear(s.grid)
			if i == 1 then
				local plus = panel(s.grid, P.card, { LayoutOrder = -1 }, { studs = 0.85, button = true })
				icon(plus, "plus", 44, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
				hoverable(plus, 1.06)
				plus.MouseButton1Click:Connect(function() picker.Visible = not picker.Visible end)
			end
			for id, n in who[3] do
				local card = itemCard(s.grid, C.ItemById[id], { count = n, button = i == 1, iconSize = 44 })
				if i == 1 then card.MouseButton1Click:Connect(function() act("TradeOffer", id, false) end) end
			end
		end
		accept.Face.Row.Label.Text = state.MyReady and "Waiting..." or "Accept"
		clear(pick)
		for _, it in C.Items do
			local have = (D.Inv and D.Inv[it.Id] or 0) - (state.Mine[it.Id] or 0)
			if have > 0 then
				local card = itemCard(pick, it, { count = have, button = true })
				card.MouseButton1Click:Connect(function() act("TradeOffer", it.Id, true) end)
			end
		end
	end
	t.Render = renderTrade
	-- closing the trade window declines
	t.Frame.Changed:Connect(function(p) if p == "Visible" and not t.Frame.Visible and state then state = nil act("TradeDecline") end end)
	W.TradeWindow.OnTrade = function(v) state = v if current ~= "TradeWindow" then open("TradeWindow") else renderTrade() end end
	W.TradeWindow.OnClosed = function(msg) state = nil picker.Visible = false if current == "TradeWindow" then closeAll() end toast(msg, msg == "Trade complete!") end

	-- invite popup
	local inv = panel(root, P.gold, { Size = UDim2.fromOffset(380, 130), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90), Visible = false, ZIndex = 150 }, { studs = 0.6, stroke = 4 })
	local invT = text(inv, "", 22, { Size = UDim2.new(1, -20, 0, 50), Position = UDim2.fromOffset(10, 8), TextWrapped = true, ZIndex = 151 })
	local ya = btn(inv, "green", UDim2.fromOffset(140, 42), UDim2.new(0.5, -80, 1, -30), "Accept", { ts = 20 })
	local na = btn(inv, "red", UDim2.fromOffset(140, 42), UDim2.new(0.5, 80, 1, -30), "Decline", { ts = 20 })
	ya.ZIndex, na.ZIndex = 152, 152
	local fromId
	ya.MouseButton1Click:Connect(function() inv.Visible = false actToast("TradeRespond", fromId, true) end)
	na.MouseButton1Click:Connect(function() inv.Visible = false act("TradeRespond", fromId, false) end)
	W.TradeWindow.OnInvite = function(id, name)
		fromId = id
		invT.Text = name .. " wants to trade with you!"
		inv.Visible = true
		sound(SFX.Reward, 0.4, 1.3)
		task.delay(15, function() if fromId == id then inv.Visible = false end end)
	end
end

-- UPGRADE ------------------------------------------------------------------------------------
do
	local w = window("Upgrade", "Upgrade", "upgrade", P.green, 680, 340)
	list(w.Body, 10)
	local rows = {}
	for i, u in C.Upgrades do
		local r = cardRow(w.Body, 96, i)
		icon(r, u.Icon, 70, { Position = UDim2.fromOffset(10, 13) })
		text(r, u.Name, 22, { Size = UDim2.fromOffset(220, 28), Position = UDim2.fromOffset(92, 12), TextXAlignment = Enum.TextXAlignment.Left })
		text(r, u.Desc, 13, { Size = UDim2.fromOffset(220, 18), Position = UDim2.fromOffset(92, 42), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(200, 205, 220) })
		local lvl = text(r, "Lv 0/" .. u.Max, 16, { Size = UDim2.fromOffset(220, 20), Position = UDim2.fromOffset(92, 64), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(255, 220, 90) })
		local cols = { { "+1", 1, "green" }, { "+5", 5, "blue" }, { "MAX", "MAX", "red" } }
		local btns = {}
		for k, c in cols do
			local x = 360 + (k - 1) * 98
			text(r, c[1] == "MAX" and "MAX" or (c[1] .. " " .. (u.Id == "Storage" and "Storage" or "Level")), 12, { Size = UDim2.fromOffset(92, 16), Position = UDim2.fromOffset(x - 46, 10) })
			local b, l = btn(r, c[3], UDim2.fromOffset(92, 40), UDim2.fromOffset(x, 54), "", { ts = 16 })
			b.MouseButton1Click:Connect(function() actToast("Upgrade", u.Id, c[2]) end)
			btns[k] = { l, c[2] }
		end
		rows[u.Id] = { lvl, btns, u }
	end
	w.Render = function()
		for id, r in rows do
			local u, l = r[3], (D.Upgrades and D.Upgrades[id]) or 0
			r[1].Text = "Lv " .. l .. "/" .. u.Max
			for _, b in r[2] do
				local n = b[2] == "MAX" and (u.Max - l) or math.min(b[2], u.Max - l)
				b[1].Text = l >= u.Max and "MAXED" or money(n * u.Cost)
			end
		end
	end
	table.insert(onData, function() if w.Frame.Visible then w.Render() end end)
end

-- ITEM SHOP ------------------------------------------------------------------------------------
do
	local w = window("ItemShop", "Item Shop", "sword", P.steel, 620, 380)
	list(w.Body, 10)
	local rows = {}
	for i, s in C.Swords do
		local r = cardRow(w.Body, 106, i)
		icon(r, "sword", 82, { Position = UDim2.fromOffset(10, 12) })
		text(r, s.Name, 22, { Size = UDim2.fromOffset(300, 28), Position = UDim2.fromOffset(104, 10), TextXAlignment = Enum.TextXAlignment.Left })
		text(r, s.Rarity, 14, { Size = UDim2.fromOffset(300, 18), Position = UDim2.fromOffset(106, 38), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.RarityColor(s.Rarity) })
		local stats = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 28), Position = UDim2.fromOffset(104, 64) }, r)
		local sl = list(stats, 6, true)
		sl.HorizontalAlignment, sl.VerticalAlignment = Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center
		for k, st in { { "fire", tostring(s.Damage) }, { "cash", string.format("x%.2f", s.Mult) }, { "tree", s.Chance .. "%" } } do
			icon(stats, st[1], 24, { LayoutOrder = k * 2 })
			text(stats, st[2], 16, { Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = k * 2 + 1 })
		end
		local b, l = btn(r, "green", UDim2.fromOffset(140, 42), UDim2.new(1, -84, 0.5, 0), money(s.Cash), { ts = 20 })
		b.MouseButton1Click:Connect(function() actToast("Sword", s.Id) end)
		rows[s.Id] = { b, l, s }
	end
	w.Render = function()
		for id, r in rows do
			local owned = D.Swords and D.Swords[id]
			if not owned then setBtnColor(r[1], "green") r[2].Text = money(r[3].Cash)
			elseif D.Sword == id then setBtnColor(r[1], "red") r[2].Text = "Unequip"
			else setBtnColor(r[1], "blue") r[2].Text = "Equip" end
		end
	end
	table.insert(onData, function() if w.Frame.Visible then w.Render() end end)
end

-- world: pads open screens, Top Cash board -------------------------------------------------------
task.spawn(function()
	local world = workspace:WaitForChild("UIPackWorld", 30)
	if not world then return end
	local pads = world:WaitForChild("Pads", 10)
	local onPad
	if pads then
		local function bind(pad)
			if not pad:IsA("BasePart") then return end
			pad.Touched:Connect(function(hit)
				local char = player.Character
				if not char or not hit:IsDescendantOf(char) or onPad == pad then return end
				onPad = pad
				local id = pad:GetAttribute("Opens")
				if id and W[id] and current ~= id then open(id) end
			end)
		end
		for _, pad in pads:GetChildren() do bind(pad) end
		pads.ChildAdded:Connect(bind)
		-- leaving the pad lets it open again next time
		task.spawn(function()
			while true do
				task.wait(0.3)
				local root_ = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if onPad and root_ then
					local rel = onPad.CFrame:PointToObjectSpace(root_.Position)
					if math.abs(rel.X) > onPad.Size.X / 2 + 2 or math.abs(rel.Z) > onPad.Size.Z / 2 + 2 then onPad = nil end
				end
			end
		end)
	end
	-- a big icon floats over each stall roof, bobbing and swaying with a spinning glow behind it
	local shops = workspace:FindFirstChild("Shops")
	if pads and shops then
		local STALL_ICON = { SkillTree = "star", StockShop = "egg_golden", SellItems = "cash", Trade = "trade", Upgrade = "upgrade", ItemShop = "sword" }
		local floating = {}
		for _, pad in pads:GetChildren() do
			local iconName = pad:IsA("BasePart") and STALL_ICON[pad:GetAttribute("Opens") or pad.Name]
			if iconName then
				-- the stall nearest to this pad
				local best, bestDist = nil, math.huge
				for _, stall in shops:GetChildren() do
					if stall:IsA("Model") then
						local dist = (stall:GetPivot().Position - pad.Position).Magnitude
						if dist < bestDist then best, bestDist = stall, dist end
					end
				end
				if best then
					local function aboveRoof()
						local cf, size = best:GetBoundingBox()
						return cf.Position + Vector3.new(0, size.Y / 2 + 3.6, 0) - pad.Position
					end
					local base = aboveRoof()
					local bb = new("BillboardGui", { Name = "StallIcon", Adornee = pad, Size = UDim2.fromScale(7, 7), StudsOffsetWorldSpace = base, LightInfluence = 0, MaxDistance = 250, ResetOnSpawn = false }, pad)
					local glow = rays(bb, 10, UDim2.fromScale(0.5, 0.5))
					glow.Size = UDim2.fromScale(1, 1)
					glow.ImageTransparency = 0.35
					local ic = icon(bb, iconName, 10, { Size = UDim2.fromScale(0.72, 0.72), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 2 })
					table.insert(floating, { bb = bb, ic = ic, base = base, aboveRoof = aboveRoof, phase = #floating * 0.9 })
				end
			end
		end
		RunService.RenderStepped:Connect(function()
			local t = os.clock()
			for _, s in floating do
				s.bb.StudsOffsetWorldSpace = s.base + Vector3.new(0, math.sin(t * 1.8 + s.phase) * 0.45, 0)
				s.ic.Rotation = math.sin(t * 1.2 + s.phase) * 8
			end
		end)
		-- stall parts can still be loading when this first runs, so the highest roof measured wins
		task.spawn(function()
			while true do
				task.wait(1)
				for _, s in floating do
					local now_ = s.aboveRoof()
					if now_.Y > s.base.Y then s.base = now_ end
				end
			end
		end)
	end
	-- Top Cash board
	local board = world:WaitForChild("TopCash", 10)
	local listF = board and board:WaitForChild("Screen"):WaitForChild("SurfaceGui"):WaitForChild("List")
	if not listF then return end
	local names = {}
	local function nameOf(id)
		if not names[id] then
			local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, id)
			names[id] = ok and n or ("Player" .. id)
		end
		return names[id]
	end
	local function draw()
		local ok, top = pcall(HttpService.JSONDecode, HttpService, board:GetAttribute("Top") or "[]")
		if not ok then return end
		clear(listF)
		for i, e in top do
			local medal = i == 1 and P.gold or (i == 2 and P.grey or (i == 3 and P.orange or P.card))
			local r = panel(listF, medal, { Size = UDim2.new(1, -16, 0, 58), LayoutOrder = i }, { studs = 0.75 })
			text(r, "#" .. i, 26, { Size = UDim2.fromOffset(60, 58) })
			local av = new("ImageLabel", { BackgroundColor3 = rgb(30, 30, 40), Size = UDim2.fromOffset(46, 46), Position = UDim2.fromOffset(62, 6), Image = headshot(e[1]) }, r)
			outline(av, 2) corner(av, 23)
			text(r, "@" .. nameOf(e[1]), 22, { Size = UDim2.new(1, -260, 1, 0), Position = UDim2.fromOffset(118, 0), TextXAlignment = Enum.TextXAlignment.Left })
			local amt = text(r, money(e[2]), 26, { Size = UDim2.fromOffset(140, 58), Position = UDim2.new(1, -150, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
			grad(amt, rgb(220, 255, 170), rgb(70, 210, 70))
		end
	end
	board:GetAttributeChangedSignal("Top"):Connect(draw)
	draw()
end)

-- data from the server ------------------------------------------------------------------------------
local function setData(v)
	D = v
	if v.Now then timeOffset = v.Now - os.time() end
	for _, f in onData do task.spawn(f) end
end
local firstSettings = true
Push.OnClientEvent:Connect(function(kind, a, b)
	if kind == "Data" then
		setData(a)
		if firstSettings and a.Settings then
			firstSettings = false
			for k, v in a.Settings do settings[k] = v end
			applySettings(false)
		end
	elseif kind == "Toast" then
		if settings.Popups then toast(a, b) end
	elseif kind == "Confetti" then confetti()
	elseif kind == "Flash" then whiteFlash()
	elseif kind == "CashBurst" then cashBurst(a, 16)
	elseif kind == "Trade" then W.TradeWindow.OnTrade(a)
	elseif kind == "TradeClosed" then W.TradeWindow.OnClosed(a)
	elseif kind == "TradeInvite" then W.TradeWindow.OnInvite(a, b)
	end
end)
task.spawn(function()
	local ok, v = act("Get")
	if ok and type(v) == "table" then setData(v) end
end)
-- timers on screen (daily, potions) refresh every second even without new data
task.spawn(function()
	while true do
		task.wait(1)
		if D.Cash then for _, f in onData do task.spawn(f) end end
	end
end)

UIS.InputBegan:Connect(function(i, gp)
	if gp then return end
	if i.KeyCode == Enum.KeyCode.Escape and current then closeAll() hud.Visible = true end
end)

]==]
client.Parent = scripts

print("[UIPack] Instalado com sucesso em StarterPlayer > StarterPlayerScripts > UIPackClient.")
print("[UIPack] Pressione Play para executar a interface.")
