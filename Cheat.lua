--[[
	Parrot Utility - Rayfield script
	Tabs: Player (speed, jump, fly, noclip), Visuals (fullbright, FOV), ESP, Combat (aimbot, triggerbot, auto clicker),
	Players (teleport, spectate), Utility (anti-AFK, click TP, waypoints, rejoin), Misc (gravity, zoom, FPS boost, server hop)
	Toggle the UI with K (Rayfield default). Use the Unload button in Settings to remove everything cleanly.
]]

-- Rayfield sends anonymous usage analytics by default. This is the player-side opt-out
-- from the Rayfield source. Delete these two lines if you want the default behaviour.
pcall(function() if getgenv then getgenv().RAYFIELD_ANALYTICS = false end end)

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")

local lp = Players.LocalPlayer

-- Helpers
local function getChar() return lp.Character end
local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
	local c = getChar()
	return c and c:FindFirstChild("HumanoidRootPart")
end

-- State and connection tracking (so Unload can clean everything up)
local State = {
	SpeedOn = false, Speed = 50,
	JumpOn = false, Jump = 100,
	InfJump = false,
	Noclip = false,
	Fly = false, FlySpeed = 60,
	Fullbright = false,
	FovOn = false, Fov = 90,
	AntiAFK = false,
	ClickTP = false,
}

local conns = {}
local function addConn(c)
	table.insert(conns, c)
	return c
end

-- ============ Movement ============

-- Speed / jump are re-applied every frame while enabled, because games often reset them
addConn(RunService.Heartbeat:Connect(function()
	local hum = getHum()
	if not hum then return end
	if State.SpeedOn then
		hum.WalkSpeed = State.Speed
	end
	if State.JumpOn then
		hum.UseJumpPower = true
		hum.JumpPower = State.Jump
	end
end))

-- Infinite jump
addConn(UIS.JumpRequest:Connect(function()
	if not State.InfJump then return end
	local hum = getHum()
	if hum and hum.Health > 0 then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end))

-- Noclip
addConn(RunService.Stepped:Connect(function()
	if not State.Noclip then return end
	local char = getChar()
	if not char then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.CanCollide then
			part.CanCollide = false
		end
	end
end))

-- Fly
local flyObjects = {}
local flyConn

local function stopFly()
	if flyConn then
		flyConn:Disconnect()
		flyConn = nil
	end
	for _, obj in ipairs(flyObjects) do
		pcall(function() obj:Destroy() end)
	end
	table.clear(flyObjects)

	local hum = getHum()
	if hum then
		hum.PlatformStand = false
		hum.AutoRotate = true
	end
end

local function startFly()
	stopFly()
	local root, hum = getRoot(), getHum()
	if not root or not hum then return end

	local attachment = Instance.new("Attachment")
	attachment.Parent = root

	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Responsiveness = 25
	align.Parent = root

	flyObjects = { attachment, velocity, align }

	hum.PlatformStand = true
	hum.AutoRotate = false

	flyConn = RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam or not root.Parent then return end

		local dir = Vector3.zero
		if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
		if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
		if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
		if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
		if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
		if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end

		if dir.Magnitude > 0 then dir = dir.Unit end
		velocity.VectorVelocity = dir * State.FlySpeed
		align.CFrame = cam.CFrame
	end)
end

-- Re-attach fly after respawn
addConn(lp.CharacterAdded:Connect(function()
	if State.Fly then
		task.wait(0.6)
		if State.Fly then startFly() end
	end
end))

-- ============ Visuals ============

local originalLighting
local function setFullbright(on)
	if on then
		if not originalLighting then
			originalLighting = {
				Brightness = Lighting.Brightness,
				ClockTime = Lighting.ClockTime,
				FogEnd = Lighting.FogEnd,
				GlobalShadows = Lighting.GlobalShadows,
				Ambient = Lighting.Ambient,
			}
		end
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(178, 178, 178)
	elseif originalLighting then
		for property, value in pairs(originalLighting) do
			Lighting[property] = value
		end
		originalLighting = nil
	end
end

-- Keep fullbright applied if the game changes lighting
addConn(RunService.Heartbeat:Connect(function()
	if State.Fullbright then
		Lighting.ClockTime = 14
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
	end
end))

local defaultFov
addConn(RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if cam and State.FovOn then
		cam.FieldOfView = State.Fov
	end
end))

-- ============ Utility ============

-- Anti-AFK
addConn(lp.Idled:Connect(function()
	if not State.AntiAFK then return end
	local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
	if ok and vu then
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end
end))

-- Ctrl + Click teleport
addConn(UIS.InputBegan:Connect(function(input, processed)
	if processed or not State.ClickTP then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 and UIS:IsKeyDown(Enum.KeyCode.LeftControl) then
		local root = getRoot()
		local mouse = lp:GetMouse()
		if root and mouse.Hit then
			root.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0))
		end
	end
end))

-- Waypoints (kept for this session)
local waypoints = {}
local selectedWaypoint
local waypointName = ""
local waypointDropdown

local function waypointNames()
	local names = {}
	for name in pairs(waypoints) do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

-- ============ Extra features ============

local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
local mouse = lp:GetMouse()

local hasDrawing = type(Drawing) == "table" or type(Drawing) == "userdata"

local function newDrawing(class, props)
	if not hasDrawing then return nil end
	local ok, obj = pcall(Drawing.new, class)
	if not ok or not obj then return nil end
	for key, value in pairs(props) do
		pcall(function() obj[key] = value end)
	end
	return obj
end

local function killDrawing(obj)
	if not obj then return end
	if not pcall(function() obj:Remove() end) then
		pcall(function() obj:Destroy() end)
	end
end

local function sameTeam(player)
	return lp.Team ~= nil and player.Team == lp.Team
end

local clickFn = mouse1click or function()
	if mouse1press and mouse1release then
		mouse1press()
		task.wait()
		mouse1release()
	end
end

-- ---------- ESP ----------
local ESP = {
	Enabled = false, Boxes = true, Names = true, Health = true, Distance = true,
	Tracers = false, TeamCheck = false, MaxDistance = 2000,
	Color = Color3.fromRGB(65, 145, 255),
}

local espFolder = Instance.new("Folder")
espFolder.Name = "ParrotESP"
espFolder.Parent = (gethui and gethui()) or CoreGui

local espObjects = {}

local function removeESP(player)
	local o = espObjects[player]
	if not o then return end
	espObjects[player] = nil
	pcall(function() o.Highlight:Destroy() end)
	pcall(function() o.Billboard:Destroy() end)
	killDrawing(o.Tracer)
end

local function createESP(player)
	if player == lp or espObjects[player] then return end

	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.75
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Enabled = false
	highlight.Parent = espFolder

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(200, 50)
	billboard.StudsOffset = Vector3.new(0, 3.2, 0)
	billboard.AlwaysOnTop = true
	billboard.Enabled = false
	billboard.Parent = espFolder

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextSize = 13
	label.Font = Enum.Font.GothamBold
	label.TextStrokeTransparency = 0.4
	label.Text = ""
	label.Parent = billboard

	local tracer = newDrawing("Line", { Thickness = 1.5, Visible = false })

	espObjects[player] = { Highlight = highlight, Billboard = billboard, Label = label, Tracer = tracer }
end

for _, player in ipairs(Players:GetPlayers()) do
	createESP(player)
end
addConn(Players.PlayerAdded:Connect(createESP))
addConn(Players.PlayerRemoving:Connect(removeESP))

addConn(RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local myRoot = getRoot()
	local viewport = cam.ViewportSize

	for player, o in pairs(espObjects) do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")

		local show = ESP.Enabled and hum ~= nil and root ~= nil and hum.Health > 0
		local dist = 0

		if show and ESP.TeamCheck and sameTeam(player) then
			show = false
		end
		if show and myRoot then
			dist = (root.Position - myRoot.Position).Magnitude
			if dist > ESP.MaxDistance then show = false end
		end

		if show then
			o.Highlight.Adornee = char
			o.Highlight.FillColor = ESP.Color
			o.Highlight.OutlineColor = ESP.Color
			o.Highlight.Enabled = ESP.Boxes

			local lines = {}
			if ESP.Names then table.insert(lines, player.DisplayName) end

			local info = {}
			if ESP.Health then table.insert(info, math.floor(hum.Health) .. " HP") end
			if ESP.Distance and myRoot then table.insert(info, math.floor(dist) .. "m") end
			if #info > 0 then table.insert(lines, table.concat(info, " | ")) end

			o.Billboard.Adornee = root
			o.Billboard.Enabled = #lines > 0
			o.Label.Text = table.concat(lines, "\n")
			o.Label.TextColor3 = ESP.Color

			if o.Tracer then
				local pos, onScreen = cam:WorldToViewportPoint(root.Position)
				if ESP.Tracers and onScreen then
					o.Tracer.From = Vector2.new(viewport.X / 2, viewport.Y)
					o.Tracer.To = Vector2.new(pos.X, pos.Y)
					o.Tracer.Color = ESP.Color
					o.Tracer.Visible = true
				else
					o.Tracer.Visible = false
				end
			end
		else
			o.Highlight.Enabled = false
			o.Billboard.Enabled = false
			if o.Tracer then o.Tracer.Visible = false end
		end
	end
end))

-- ---------- Aimbot (hold right mouse button) ----------
local Aim = {
	Enabled = false, Holding = false, FOV = 150, Smooth = 5, Part = "Head",
	TeamCheck = true, WallCheck = false, ShowFOV = true,
}

local fovCircle = newDrawing("Circle", {
	Thickness = 1.5, NumSides = 64, Filled = false, Visible = false,
	Color = Color3.fromRGB(65, 145, 255),
})

addConn(UIS.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		Aim.Holding = true
	end
end))

addConn(UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		Aim.Holding = false
	end
end))

local function isVisible(part, char)
	local cam = workspace.CurrentCamera
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	local ignore = { char }
	local mine = getChar()
	if mine then table.insert(ignore, mine) end
	params.FilterDescendantsInstances = ignore

	local origin = cam.CFrame.Position
	return workspace:Raycast(origin, part.Position - origin, params) == nil
end

local function getClosestTarget()
	local cam = workspace.CurrentCamera
	if not cam then return nil end

	local center = cam.ViewportSize / 2
	local best, bestDist = nil, Aim.FOV

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= lp and not (Aim.TeamCheck and sameTeam(player)) then
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local part = char and char:FindFirstChild(Aim.Part)

			if hum and part and hum.Health > 0 then
				local pos, onScreen = cam:WorldToViewportPoint(part.Position)
				if onScreen then
					local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
					if d <= bestDist and (not Aim.WallCheck or isVisible(part, char)) then
						best, bestDist = part, d
					end
				end
			end
		end
	end

	return best
end

addConn(RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end

	if fovCircle then
		fovCircle.Visible = Aim.Enabled and Aim.ShowFOV
		fovCircle.Position = cam.ViewportSize / 2
		fovCircle.Radius = Aim.FOV
	end

	if not (Aim.Enabled and Aim.Holding) then return end

	local part = getClosestTarget()
	if not part then return end

	local goal = CFrame.lookAt(cam.CFrame.Position, part.Position)
	local alpha = math.clamp(1 / math.max(Aim.Smooth, 1), 0.02, 1)
	cam.CFrame = cam.CFrame:Lerp(goal, alpha)
end))

-- ---------- Triggerbot ----------
local Trigger = { Enabled = false, Delay = 0.05, Cooldown = 0.1, TeamCheck = true, Busy = false }

local function getTriggerTarget()
	local target = mouse.Target
	if not target then return nil end

	local char = target:FindFirstAncestorOfClass("Model")
	if not char then return nil end

	local player = Players:GetPlayerFromCharacter(char)
	if not player or player == lp then return nil end
	if Trigger.TeamCheck and sameTeam(player) then return nil end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end

	return char
end

addConn(RunService.Heartbeat:Connect(function()
	if not Trigger.Enabled or Trigger.Busy then return end

	local char = getTriggerTarget()
	if not char then return end

	Trigger.Busy = true
	task.spawn(function()
		if Trigger.Delay > 0 then task.wait(Trigger.Delay) end
		if Trigger.Enabled and getTriggerTarget() == char then
			pcall(clickFn)
		end
		task.wait(Trigger.Cooldown)
		Trigger.Busy = false
	end)
end))

-- ---------- Auto clicker ----------
local Auto = { Enabled = false, CPS = 10, Last = 0 }

addConn(RunService.Heartbeat:Connect(function()
	if not Auto.Enabled then return end
	if tick() - Auto.Last >= 1 / Auto.CPS then
		Auto.Last = tick()
		pcall(clickFn)
	end
end))

-- ---------- Player tools ----------
local selectedPlayer
local playerDropdown
local spectateTarget

local function playerNameList()
	local names = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then table.insert(names, p.Name) end
	end
	table.sort(names)
	return names
end

local function stopSpectate()
	spectateTarget = nil
	local cam = workspace.CurrentCamera
	local hum = getHum()
	if cam and hum then cam.CameraSubject = hum end
end

addConn(RunService.Heartbeat:Connect(function()
	if not spectateTarget then return end
	local cam = workspace.CurrentCamera
	local p = Players:FindFirstChild(spectateTarget)
	local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	if cam and hum and cam.CameraSubject ~= hum then
		cam.CameraSubject = hum
	end
end))

-- ---------- Misc ----------
local defaultGravity = workspace.Gravity
local defaultZoom = lp.CameraMaxZoomDistance

local function serverHop()
	local ok, body = pcall(function()
		return game:HttpGet(("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(game.PlaceId))
	end)
	if not ok then
		Rayfield:Notify({ Title = "Server hop", Content = "Could not fetch the server list.", Duration = 4 })
		return
	end

	local decoded, data = pcall(function() return HttpService:JSONDecode(body) end)
	local candidates = {}
	if decoded and data and data.data then
		for _, server in ipairs(data.data) do
			if server.id ~= game.JobId and server.playing and server.maxPlayers and server.playing < server.maxPlayers then
				table.insert(candidates, server.id)
			end
		end
	end

	if #candidates == 0 then
		Rayfield:Notify({ Title = "Server hop", Content = "No other server found.", Duration = 4 })
		return
	end

	TeleportService:TeleportToPlaceInstance(game.PlaceId, candidates[math.random(#candidates)], lp)
end

local function fpsBoost()
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
	Lighting.GlobalShadows = false
	for _, v in ipairs(workspace:GetDescendants()) do
		if v:IsA("ParticleEmitter") or v:IsA("Trail") or v:IsA("Smoke") or v:IsA("Fire") or v:IsA("Sparkles") then
			v.Enabled = false
		end
	end
end

-- ---------- Cleanup (called by Unload) ----------
local function cleanupExtras()
	ESP.Enabled = false
	Aim.Enabled = false
	Trigger.Enabled = false
	Auto.Enabled = false

	for player in pairs(espObjects) do
		removeESP(player)
	end
	pcall(function() espFolder:Destroy() end)

	killDrawing(fovCircle)
	fovCircle = nil

	stopSpectate()
	workspace.Gravity = defaultGravity
	lp.CameraMaxZoomDistance = defaultZoom
end

-- ============ UI ============

local Window = Rayfield:CreateWindow({
	Name = "Parrot Utility",
	LoadingTitle = "Parrot Utility",
	LoadingSubtitle = "Rayfield",
	Theme = "DarkBlue",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "ParrotUtility",
		FileName = "Config",
	},
	KeySystem = false,
})

-- Player tab
local PlayerTab = Window:CreateTab("Player", "user")

PlayerTab:CreateSection("Movement")

PlayerTab:CreateToggle({
	Name = "Walk Speed",
	CurrentValue = false,
	Flag = "SpeedOn",
	Callback = function(value)
		State.SpeedOn = value
		if not value then
			local hum = getHum()
			if hum then hum.WalkSpeed = 16 end
		end
	end,
})

PlayerTab:CreateSlider({
	Name = "Speed Value",
	Range = { 16, 200 },
	Increment = 1,
	Suffix = "studs/s",
	CurrentValue = 50,
	Flag = "SpeedValue",
	Callback = function(value)
		State.Speed = value
	end,
})

PlayerTab:CreateToggle({
	Name = "Jump Power",
	CurrentValue = false,
	Flag = "JumpOn",
	Callback = function(value)
		State.JumpOn = value
		if not value then
			local hum = getHum()
			if hum then hum.JumpPower = 50 end
		end
	end,
})

PlayerTab:CreateSlider({
	Name = "Jump Value",
	Range = { 50, 300 },
	Increment = 5,
	CurrentValue = 100,
	Flag = "JumpValue",
	Callback = function(value)
		State.Jump = value
	end,
})

PlayerTab:CreateToggle({
	Name = "Infinite Jump",
	CurrentValue = false,
	Flag = "InfJump",
	Callback = function(value)
		State.InfJump = value
	end,
})

PlayerTab:CreateSection("Flight")

PlayerTab:CreateToggle({
	Name = "Fly (WASD, Space up, Ctrl down)",
	CurrentValue = false,
	Flag = "Fly",
	Callback = function(value)
		State.Fly = value
		if value then startFly() else stopFly() end
	end,
})

PlayerTab:CreateSlider({
	Name = "Fly Speed",
	Range = { 10, 300 },
	Increment = 5,
	CurrentValue = 60,
	Flag = "FlySpeed",
	Callback = function(value)
		State.FlySpeed = value
	end,
})

PlayerTab:CreateToggle({
	Name = "Noclip",
	CurrentValue = false,
	Flag = "Noclip",
	Callback = function(value)
		State.Noclip = value
		if not value then
			local char = getChar()
			if char then
				for _, part in ipairs(char:GetDescendants()) do
					if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
						part.CanCollide = true
					end
				end
			end
		end
	end,
})

PlayerTab:CreateSection("Character")

PlayerTab:CreateButton({
	Name = "Reset Character",
	Callback = function()
		local hum = getHum()
		if hum then hum.Health = 0 end
	end,
})

-- Visuals tab
local VisualTab = Window:CreateTab("Visuals", "eye")

VisualTab:CreateToggle({
	Name = "Fullbright",
	CurrentValue = false,
	Flag = "Fullbright",
	Callback = function(value)
		State.Fullbright = value
		setFullbright(value)
	end,
})

VisualTab:CreateToggle({
	Name = "Custom FOV",
	CurrentValue = false,
	Flag = "FovOn",
	Callback = function(value)
		local cam = workspace.CurrentCamera
		if value then
			defaultFov = defaultFov or (cam and cam.FieldOfView) or 70
		elseif cam and defaultFov then
			cam.FieldOfView = defaultFov
		end
		State.FovOn = value
	end,
})

VisualTab:CreateSlider({
	Name = "FOV Value",
	Range = { 30, 120 },
	Increment = 1,
	CurrentValue = 90,
	Flag = "FovValue",
	Callback = function(value)
		State.Fov = value
	end,
})

-- Utility tab
local UtilTab = Window:CreateTab("Utility", "wrench")

UtilTab:CreateSection("Quality of life")

UtilTab:CreateToggle({
	Name = "Anti-AFK",
	CurrentValue = false,
	Flag = "AntiAFK",
	Callback = function(value)
		State.AntiAFK = value
	end,
})

UtilTab:CreateToggle({
	Name = "Ctrl + Click Teleport",
	CurrentValue = false,
	Flag = "ClickTP",
	Callback = function(value)
		State.ClickTP = value
	end,
})

UtilTab:CreateSection("Waypoints (this session)")

UtilTab:CreateInput({
	Name = "Waypoint Name",
	CurrentValue = "",
	PlaceholderText = "e.g. Base",
	RemoveTextAfterFocusLost = false,
	Ext = true,
	Callback = function(text)
		waypointName = text
	end,
})

UtilTab:CreateButton({
	Name = "Save Current Position",
	Callback = function()
		local root = getRoot()
		if not root then return end

		local name = waypointName ~= "" and waypointName or ("Waypoint " .. (#waypointNames() + 1))
		waypoints[name] = root.CFrame
		selectedWaypoint = name

		if waypointDropdown then
			waypointDropdown:Refresh(waypointNames())
			waypointDropdown:Set({ name })
		end
		Rayfield:Notify({ Title = "Waypoint saved", Content = name, Duration = 3 })
	end,
})

waypointDropdown = UtilTab:CreateDropdown({
	Name = "Saved Waypoints",
	Options = {},
	CurrentOption = {},
	MultipleOptions = false,
	Ext = true,
	Callback = function(option)
		selectedWaypoint = option[1]
	end,
})

UtilTab:CreateButton({
	Name = "Teleport to Selected",
	Callback = function()
		local root = getRoot()
		local cf = selectedWaypoint and waypoints[selectedWaypoint]
		if root and cf then
			root.CFrame = cf
		end
	end,
})

UtilTab:CreateButton({
	Name = "Delete Selected",
	Callback = function()
		if selectedWaypoint and waypoints[selectedWaypoint] then
			waypoints[selectedWaypoint] = nil
			selectedWaypoint = nil
			waypointDropdown:Refresh(waypointNames())
			waypointDropdown:Set({})
		end
	end,
})

UtilTab:CreateSection("Server")

UtilTab:CreateButton({
	Name = "Rejoin Server",
	Callback = function()
		if #Players:GetPlayers() <= 1 then
			lp:Kick("\nRejoining...")
			task.wait()
			TeleportService:Teleport(game.PlaceId, lp)
		else
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, lp)
		end
	end,
})

-- ESP tab
local ESPTab = Window:CreateTab("ESP", "target")

ESPTab:CreateSection("Player ESP")

ESPTab:CreateToggle({
	Name = "Enable ESP",
	CurrentValue = false,
	Flag = "ESPOn",
	Callback = function(value) ESP.Enabled = value end,
})

ESPTab:CreateToggle({
	Name = "Highlight",
	CurrentValue = true,
	Flag = "ESPBoxes",
	Callback = function(value) ESP.Boxes = value end,
})

ESPTab:CreateToggle({
	Name = "Names",
	CurrentValue = true,
	Flag = "ESPNames",
	Callback = function(value) ESP.Names = value end,
})

ESPTab:CreateToggle({
	Name = "Health",
	CurrentValue = true,
	Flag = "ESPHealth",
	Callback = function(value) ESP.Health = value end,
})

ESPTab:CreateToggle({
	Name = "Distance",
	CurrentValue = true,
	Flag = "ESPDist",
	Callback = function(value) ESP.Distance = value end,
})

ESPTab:CreateToggle({
	Name = "Tracers",
	CurrentValue = false,
	Flag = "ESPTracers",
	Callback = function(value) ESP.Tracers = value end,
})

ESPTab:CreateToggle({
	Name = "Team Check (hide teammates)",
	CurrentValue = false,
	Flag = "ESPTeam",
	Callback = function(value) ESP.TeamCheck = value end,
})

ESPTab:CreateSlider({
	Name = "Max Distance",
	Range = { 100, 5000 },
	Increment = 50,
	Suffix = "studs",
	CurrentValue = 2000,
	Flag = "ESPMaxDist",
	Callback = function(value) ESP.MaxDistance = value end,
})

ESPTab:CreateColorPicker({
	Name = "ESP Color",
	Color = Color3.fromRGB(65, 145, 255),
	Flag = "ESPColor",
	Callback = function(value) ESP.Color = value end,
})

if not hasDrawing then
	ESPTab:CreateLabel("Tracers and the aimbot FOV circle need Drawing API support, which this executor doesn't expose.")
end

-- Combat tab
local CombatTab = Window:CreateTab("Combat", "crosshair")

CombatTab:CreateSection("Aimbot (hold right mouse button)")

CombatTab:CreateToggle({
	Name = "Enable Aimbot",
	CurrentValue = false,
	Callback = function(value) Aim.Enabled = value end,
})

CombatTab:CreateSlider({
	Name = "FOV Radius",
	Range = { 30, 500 },
	Increment = 5,
	Suffix = "px",
	CurrentValue = 150,
	Flag = "AimFov",
	Callback = function(value) Aim.FOV = value end,
})

CombatTab:CreateToggle({
	Name = "Show FOV Circle",
	CurrentValue = true,
	Flag = "AimShowFov",
	Callback = function(value) Aim.ShowFOV = value end,
})

CombatTab:CreateSlider({
	Name = "Smoothness (1 = instant)",
	Range = { 1, 30 },
	Increment = 1,
	CurrentValue = 5,
	Flag = "AimSmooth",
	Callback = function(value) Aim.Smooth = value end,
})

CombatTab:CreateDropdown({
	Name = "Target Part",
	Options = { "Head", "HumanoidRootPart", "UpperTorso" },
	CurrentOption = { "Head" },
	MultipleOptions = false,
	Flag = "AimPart",
	Callback = function(option) Aim.Part = option[1] end,
})

CombatTab:CreateToggle({
	Name = "Team Check",
	CurrentValue = true,
	Flag = "AimTeam",
	Callback = function(value) Aim.TeamCheck = value end,
})

CombatTab:CreateToggle({
	Name = "Wall Check",
	CurrentValue = false,
	Flag = "AimWall",
	Callback = function(value) Aim.WallCheck = value end,
})

CombatTab:CreateSection("Triggerbot")

CombatTab:CreateToggle({
	Name = "Enable Triggerbot",
	CurrentValue = false,
	Callback = function(value) Trigger.Enabled = value end,
})

CombatTab:CreateSlider({
	Name = "Reaction Delay",
	Range = { 0, 0.5 },
	Increment = 0.01,
	Suffix = "s",
	CurrentValue = 0.05,
	Flag = "TrigDelay",
	Callback = function(value) Trigger.Delay = value end,
})

CombatTab:CreateSlider({
	Name = "Fire Cooldown",
	Range = { 0.05, 1 },
	Increment = 0.01,
	Suffix = "s",
	CurrentValue = 0.1,
	Flag = "TrigCooldown",
	Callback = function(value) Trigger.Cooldown = value end,
})

CombatTab:CreateToggle({
	Name = "Team Check",
	CurrentValue = true,
	Flag = "TrigTeam",
	Callback = function(value) Trigger.TeamCheck = value end,
})

CombatTab:CreateSection("Auto Clicker")

CombatTab:CreateToggle({
	Name = "Enable Auto Clicker",
	CurrentValue = false,
	Callback = function(value) Auto.Enabled = value end,
})

CombatTab:CreateSlider({
	Name = "Clicks Per Second",
	Range = { 1, 30 },
	Increment = 1,
	CurrentValue = 10,
	Flag = "AutoClickCPS",
	Callback = function(value) Auto.CPS = value end,
})

-- Players tab
local PlayersTab = Window:CreateTab("Players", "users")

PlayersTab:CreateSection("Select a player")

playerDropdown = PlayersTab:CreateDropdown({
	Name = "Player",
	Options = playerNameList(),
	CurrentOption = {},
	MultipleOptions = false,
	Ext = true,
	Callback = function(option) selectedPlayer = option[1] end,
})

PlayersTab:CreateButton({
	Name = "Refresh Player List",
	Callback = function()
		playerDropdown:Refresh(playerNameList())
	end,
})

PlayersTab:CreateButton({
	Name = "Teleport to Player",
	Callback = function()
		local target = selectedPlayer and Players:FindFirstChild(selectedPlayer)
		local targetRoot = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		local root = getRoot()
		if root and targetRoot then
			root.CFrame = targetRoot.CFrame * CFrame.new(0, 0, 3)
		end
	end,
})

PlayersTab:CreateToggle({
	Name = "Spectate Player",
	CurrentValue = false,
	Ext = true,
	Callback = function(value)
		if value and selectedPlayer then
			spectateTarget = selectedPlayer
		else
			stopSpectate()
		end
	end,
})

-- Misc tab
local MiscTab = Window:CreateTab("Misc", "zap")

MiscTab:CreateSection("World")

MiscTab:CreateSlider({
	Name = "Gravity",
	Range = { 0, 300 },
	Increment = 5,
	CurrentValue = math.floor(defaultGravity),
	Flag = "Gravity",
	Callback = function(value) workspace.Gravity = value end,
})

MiscTab:CreateButton({
	Name = "Reset Gravity",
	Callback = function() workspace.Gravity = defaultGravity end,
})

MiscTab:CreateToggle({
	Name = "Unlock Camera Zoom",
	CurrentValue = false,
	Flag = "ZoomUnlock",
	Callback = function(value)
		lp.CameraMaxZoomDistance = value and 100000 or defaultZoom
	end,
})

MiscTab:CreateSection("Performance and servers")

MiscTab:CreateButton({
	Name = "FPS Boost",
	Callback = function()
		fpsBoost()
		Rayfield:Notify({ Title = "FPS Boost", Content = "Particles and shadows turned off.", Duration = 3 })
	end,
})

MiscTab:CreateButton({
	Name = "Server Hop",
	Callback = serverHop,
})

-- Settings tab
local SettingsTab = Window:CreateTab("Settings", "settings")

SettingsTab:CreateButton({
	Name = "Unload Script",
	Callback = function()
		State.Fly = false
		stopFly()
		State.Noclip = false
		State.Fullbright = false
		setFullbright(false)

		local hum = getHum()
		if hum then
			hum.WalkSpeed = 16
			hum.JumpPower = 50
		end

		local cam = workspace.CurrentCamera
		if cam and defaultFov then cam.FieldOfView = defaultFov end

		cleanupExtras()

		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(conns)

		Rayfield:Destroy()
	end,
})

-- Load saved settings last
Rayfield:LoadConfiguration()
