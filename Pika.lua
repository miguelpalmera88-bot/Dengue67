local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local GUI_NAME = "Gatito_Hub_Brookhaven"

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then return hui end
	end
	local okCore, core = pcall(function() return game:GetService("CoreGui") end)
	if okCore and core then
		local okTest = pcall(function()
			local f = Instance.new("Folder")
			f.Name = "_GH_Test"
			f.Parent = core
			f:Destroy()
		end)
		if okTest then return core end
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
pcall(function()
	local old = guiParent:FindFirstChild(GUI_NAME)
	if old then old:Destroy() end
end)

local Theme = {
	Bg = Color3.fromRGB(16, 10, 26),
	Panel = Color3.fromRGB(24, 15, 38),
	Card = Color3.fromRGB(34, 21, 54),
	Accent = Color3.fromRGB(168, 85, 247),
	AccentSoft = Color3.fromRGB(216, 180, 254),
	AccentDark = Color3.fromRGB(88, 28, 135),
	Text = Color3.fromRGB(248, 246, 255),
	Muted = Color3.fromRGB(172, 162, 198),
	Off = Color3.fromRGB(45, 36, 66),
	Danger = Color3.fromRGB(220, 38, 38),
}

local State = {
	InfiniteJump = false,
	WalkSpeed = 16,
	Fly = false,
	FlySpeed = 50,
	Noclip = false,

	SelectedPlayer = nil,
	Spectate = false,
	OrbitTarget = false,
	OrbitAngle = 0,
	OrbitSpeed = 2000,
	EspPlayers = false,
	BusFling = false,
	BusFlingDuration = 5,
	BusVoidY = -450,

	AntiSit = false,
	AntiFling = false,
	GhostMode = false,

	BypassHouseLock = false,
	Lagger = false,
	LaggerDelay = 0.25,
	PushVehicles = false,
	PushForce = 160,

	RgbMenu = false,
	RgbCharacter = false,
	RgbSpeed = 1,
}

local connections = {}
local savedCollide = {}
local savedPartColors = {}
local savedGhostParts = {}
local espCache = {}
local bypassedParts = {}
local playerList = {}
local lastSafeCFrame = nil
local ghostGroundCF = nil
local ghostPlatform = nil
local busFlingActive = false

local espFolder = Instance.new("Folder")
espFolder.Name = "GH_ESP_Folder"
espFolder.Parent = guiParent

local laggerFolder = Instance.new("Folder")
laggerFolder.Name = "GH_Lagger_Effects"
laggerFolder.Parent = Workspace

local function trackConn(conn)
	if conn then table.insert(connections, conn) end
	return conn
end

local function getChar(plr)
	local p = plr or LocalPlayer
	return p and p.Character or nil
end

local function getRoot(char)
	local c = char or getChar()
	if not c then return nil end
	return c:FindFirstChild("HumanoidRootPart")
		or c:FindFirstChild("Torso")
		or c:FindFirstChild("UpperTorso")
end

local function getHum(char)
	local c = char or getChar()
	return c and c:FindFirstChildOfClass("Humanoid") or nil
end

local function restoreCharacterColors()
	for part, origColor in pairs(savedPartColors) do
		if part and part.Parent and part:IsA("BasePart") then
			pcall(function() part.Color = origColor end)
		end
	end
	table.clear(savedPartColors)
end

local function updateCharacterRgb(rgbColor)
	local char = getChar()
	if not char then return end
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			if savedPartColors[desc] == nil then
				savedPartColors[desc] = desc.Color
			end
			pcall(function() desc.Color = rgbColor end)
		end
	end
end

local function applyNoclip(active)
	local char = getChar()
	if not char then return end
	if active then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if savedCollide[part] == nil then
					savedCollide[part] = part.CanCollide
				end
				pcall(function() part.CanCollide = false end)
			end
		end
	else
		for part, oldVal in pairs(savedCollide) do
			if part and part.Parent then
				pcall(function() part.CanCollide = oldVal end)
			end
		end
		table.clear(savedCollide)
	end
end

local function getFlyMoveVector(hum)
	local move = Vector3.zero
	if hum and hum.MoveDirection.Magnitude > 0 then
		local camLook = Camera.CFrame.LookVector
		local flatLook = Vector3.new(camLook.X, 0, camLook.Z)
		local camRight = Camera.CFrame.RightVector
		local flatRight = Vector3.new(camRight.X, 0, camRight.Z)
		if flatLook.Magnitude > 0 then flatLook = flatLook.Unit end
		if flatRight.Magnitude > 0 then flatRight = flatRight.Unit end

		local rel = Camera.CFrame:VectorToObjectSpace(hum.MoveDirection)
		move += flatLook * (-rel.Z)
		move += flatRight * rel.X
	end

	if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += Camera.CFrame.LookVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= Camera.CFrame.LookVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= Camera.CFrame.RightVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += Camera.CFrame.RightVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
		move += Vector3.new(0, 1, 0)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		move -= Vector3.new(0, 1, 0)
	end

	if move.Magnitude > 0 then return move.Unit end
	return Vector3.zero
end

local function clearGhostPlatform()
	if ghostPlatform then
		pcall(function() ghostPlatform:Destroy() end)
		ghostPlatform = nil
	end
end

local function setGhostMode(active)
	local char = getChar()
	local root = getRoot(char)
	local hum = getHum(char)
	if not char or not root then
		State.GhostMode = false
		return false
	end

	if active then
		ghostGroundCF = root.CFrame
		for _, desc in ipairs(char:GetDescendants()) do
			if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
				if savedGhostParts[desc] == nil then
					savedGhostParts[desc] = {
						Transparency = desc.Transparency,
						CanCollide = desc.CanCollide,
					}
				end
				pcall(function()
					desc.Transparency = 0.85
					desc.CanCollide = false
				end)
			end
		end

		clearGhostPlatform()
		local skyPos = root.Position + Vector3.new(0, 2200, 0)
		local plat = Instance.new("Part")
		plat.Name = "GH_Ghost_Floor"
		plat.Size = Vector3.new(120, 2, 120)
		plat.Anchored = true
		plat.CanCollide = true
		plat.Transparency = 1
		plat.Position = skyPos - Vector3.new(0, 4, 0)
		plat.Parent = Workspace
		ghostPlatform = plat

		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = CFrame.new(skyPos)
		end)
		State.GhostMode = true
		return true
	else
		State.GhostMode = false
		clearGhostPlatform()
		for part, info in pairs(savedGhostParts) do
			if part and part.Parent then
				pcall(function()
					part.Transparency = info.Transparency
					part.CanCollide = info.CanCollide
				end)
			end
		end
		table.clear(savedGhostParts)

		if ghostGroundCF and root then
			pcall(function()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = ghostGroundCF + Vector3.new(0, 1.5, 0)
			end)
		end
		ghostGroundCF = nil
		if hum then
			pcall(function()
				Camera.CameraType = Enum.CameraType.Custom
				Camera.CameraSubject = hum
			end)
		end
		return false
	end
end

local function updateSpectate()
	if State.Spectate and State.SelectedPlayer and State.SelectedPlayer.Character then
		local tHum = getHum(State.SelectedPlayer.Character)
		local tRoot = getRoot(State.SelectedPlayer.Character)
		if tHum or tRoot then
			pcall(function()
				Camera.CameraType = Enum.CameraType.Custom
				Camera.CameraSubject = tHum or tRoot
			end)
			return
		end
	end

	local myHum = getHum()
	local myRoot = getRoot()
	if myHum or myRoot then
		pcall(function()
			Camera.CameraType = Enum.CameraType.Custom
			Camera.CameraSubject = myHum or myRoot
		end)
	end
end

local function clearEspFor(plr)
	local entry = espCache[plr]
	if entry then
		if entry.HL then pcall(function() entry.HL:Destroy() end) end
		if entry.BB then pcall(function() entry.BB:Destroy() end) end
		espCache[plr] = nil
	end
end

local function clearAllEsp()
	for plr in pairs(espCache) do
		clearEspFor(plr)
	end
end

local function updateEsp()
	if not State.EspPlayers then
		clearAllEsp()
		return
	end

	local myRoot = getRoot()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = getChar(plr)
			local head = char and char:FindFirstChild("Head")
			local root = getRoot(char)
			local hum = getHum(char)
			if char and head and root and hum and hum.Health > 0 then
				local entry = espCache[plr]
				if not entry or entry.Adornee ~= char then
					clearEspFor(plr)
					local hl = Instance.new("Highlight")
					hl.Adornee = char
					hl.FillColor = Theme.Accent
					hl.OutlineColor = Theme.AccentSoft
					hl.FillTransparency = 0.65
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.Parent = espFolder

					local bb = Instance.new("BillboardGui")
					bb.Adornee = head
					bb.Size = UDim2.fromOffset(140, 26)
					bb.StudsOffset = Vector3.new(0, 2.2, 0)
					bb.AlwaysOnTop = true
					bb.Parent = espFolder

					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromScale(1, 1)
					lbl.BackgroundColor3 = Theme.Bg
					lbl.BackgroundTransparency = 0.35
					lbl.TextColor3 = Theme.AccentSoft
					lbl.Font = Enum.Font.GothamBold
					lbl.TextSize = 10
					lbl.Parent = bb
					Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 5)

					entry = { Adornee = char, HL = hl, BB = bb, Lbl = lbl }
					espCache[plr] = entry
				end

				local dist = myRoot and math.floor((root.Position - myRoot.Position).Magnitude) or 0
				entry.Lbl.Text = string.format("%s (%dm)", plr.DisplayName, dist)
			else
				clearEspFor(plr)
			end
		end
	end
end

local HOUSE_LOCK_KEYWORDS = {
	"ban", "block", "lock", "barrier", "forcefield", "kick", "eject",
	"door", "gate", "security", "laser", "shield"
}

local function matchesLockName(nameLower)
	for _, kw in ipairs(HOUSE_LOCK_KEYWORDS) do
		if nameLower:find(kw, 1, true) then
			return true
		end
	end
	return false
end

local function isHouseLockCandidate(obj)
	if not obj or not obj:IsA("BasePart") then return false end
	if obj.Parent == getChar() then return false end
	local nameLower = obj.Name:lower()
	local parentLower = obj.Parent and obj.Parent.Name:lower() or ""

	if matchesLockName(nameLower) or matchesLockName(parentLower) then
		return true
	end

	local inHouseHierarchy = false
	local cur = obj.Parent
	while cur and cur ~= Workspace do
		local n = cur.Name:lower()
		if n:find("house", 1, true) or n:find("plot", 1, true) or n:find("home", 1, true) or n:find("mansion", 1, true) then
			inHouseHierarchy = true
			break
		end
		cur = cur.Parent
	end

	if inHouseHierarchy and obj.CanCollide and obj.Transparency >= 0.35 then
		return true
	end
	return false
end

local function restoreBypassedParts()
	for part, data in pairs(bypassedParts) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = data.CanCollide
				if data.CanTouch ~= nil then part.CanTouch = data.CanTouch end
			end)
		end
	end
	table.clear(bypassedParts)
end

local function applyHouseUnlock(active)
	if not active then
		restoreBypassedParts()
		return
	end

	local root = getRoot()
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not bypassedParts[desc] then
			if isHouseLockCandidate(desc) then
				local nearOrRelevant = true
				if root then
					nearOrRelevant = (desc.Position - root.Position).Magnitude <= 260
				end
				if nearOrRelevant then
					bypassedParts[desc] = {
						CanCollide = desc.CanCollide,
						CanTouch = desc.CanTouch,
					}
					pcall(function()
						desc.CanCollide = false
						desc.CanTouch = false
					end)
				end
			end
		end
	end
end

local function applyAntiFling(root)
	if not root or State.OrbitTarget or busFlingActive then return end
	local linVel = root.AssemblyLinearVelocity
	local angVel = root.AssemblyAngularVelocity
	local badVel = linVel.Magnitude > 140 or angVel.Magnitude > 120 or math.abs(linVel.Y) > 120

	if badVel then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if lastSafeCFrame then root.CFrame = lastSafeCFrame end
		end)
	elseif not State.Fly and not State.GhostMode then
		lastSafeCFrame = root.CFrame
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			for _, part in ipairs(plr.Character:GetDescendants()) do
				if part:IsA("BasePart") then
					pcall(function() part.CanCollide = false end)
				end
			end
		end
	end
end

local function applyPushVehicles()
	local myRoot = getRoot()
	if not myRoot then return end
	local movedCount = 0

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("VehicleSeat") or desc:IsA("Seat") then
			local model = desc:FindFirstAncestorOfClass("Model")
			local primary = model and (model.PrimaryPart or desc) or desc
			if primary and primary:IsA("BasePart") and not primary.Anchored then
				local dist = (primary.Position - myRoot.Position).Magnitude
				if dist <= 90 then
					local dir = (primary.Position - myRoot.Position)
					if dir.Magnitude < 0.1 then dir = myRoot.CFrame.LookVector end
					pcall(function()
						primary.AssemblyLinearVelocity = (dir.Unit * State.PushForce) + Vector3.new(0, State.PushForce * 0.45, 0)
						primary.AssemblyAngularVelocity = Vector3.new(0, 12, 0)
					end)
					movedCount += 1
					if movedCount >= 8 then break end
				end
			end
		end
	end
end

local function spawnLightBombPulse()
	local root = getRoot()
	if not root then return end
	if #laggerFolder:GetChildren() >= 18 then
		local oldest = laggerFolder:GetChildren()[1]
		if oldest then pcall(function() oldest:Destroy() end) end
	end

	local offset = Vector3.new(math.random(-14, 14), math.random(1, 5), math.random(-14, 14))
	local bomb = Instance.new("Part")
	bomb.Name = "GH_Bomb"
	bomb.Size = Vector3.new(1.4, 1.4, 1.4)
	bomb.Shape = Enum.PartType.Ball
	bomb.Material = Enum.Material.Neon
	bomb.Color = Color3.fromRGB(220, 38, 38)
	bomb.CanCollide = false
	bomb.Anchored = true
	bomb.Position = root.Position + offset
	bomb.Parent = laggerFolder

	local exp = Instance.new("Explosion")
	exp.Position = bomb.Position
	exp.BlastRadius = 10
	exp.BlastPressure = 0
	exp.Parent = laggerFolder

	task.delay(0.35, function()
		pcall(function() bomb:Destroy() end)
		pcall(function() exp:Destroy() end)
	end)
end

local function findNearestBus()
	local myRoot = getRoot()
	if not myRoot then return nil end
	local bestPart, bestDist = nil, math.huge

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not desc.Anchored then
			local n = desc.Name:lower()
			local pName = desc.Parent and desc.Parent.Name:lower() or ""
			if n:find("bus", 1, true) or pName:find("bus", 1, true) or desc.Size.Magnitude >= 14 then
				local d = (desc.Position - myRoot.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestPart = desc
				end
			end
		end
	end
	return bestPart
end

local function runBusFling(targetPlr)
	if busFlingActive then return end
	local plr = targetPlr or State.SelectedPlayer
	if not plr or not plr.Character then
		State.BusFling = false
		return
	end

	local tRoot = getRoot(plr.Character)
	local myRoot = getRoot()
	local myHum = getHum()
	if not tRoot or not myRoot then
		State.BusFling = false
		return
	end

	busFlingActive = true
	local safeCenterCF = lastSafeCFrame or myRoot.CFrame

	task.spawn(function()
		pcall(function()
			if myHum then
				myHum.Sit = false
				myHum:ChangeState(Enum.HumanoidStateType.Running)
			end

			local busPart = findNearestBus()
			local startClock = os.clock()

			while State.BusFling and (os.clock() - startClock) < State.BusFlingDuration do
				if not plr.Parent or not plr.Character then break end
				tRoot = getRoot(plr.Character)
				myRoot = getRoot()
				if not tRoot or not myRoot then break end

				local elapsed = os.clock() - startClock
				local shuttleSign = (math.floor(elapsed * 16) % 2 == 0) and 1 or -1
				local targetPos = tRoot.Position + (tRoot.CFrame.LookVector * (shuttleSign * 4.5)) + Vector3.new(0, 1.2, 0)

				if not busPart or not busPart.Parent then
					busPart = findNearestBus()
				end

				if busPart then
					busPart.AssemblyLinearVelocity = (tRoot.Position - busPart.Position).Unit * 260 + Vector3.new(0, 80, 0)
					busPart.AssemblyAngularVelocity = Vector3.new(450, 450, 450)
					busPart.CFrame = CFrame.lookAt(targetPos, tRoot.Position)
				end

				myRoot.AssemblyLinearVelocity = (tRoot.Position - myRoot.Position).Unit * 220
				myRoot.AssemblyAngularVelocity = Vector3.new(0, 500, 0)
				myRoot.CFrame = CFrame.lookAt(targetPos, tRoot.Position)

				if (myRoot.Position - tRoot.Position).Magnitude <= 6.5 then
					break
				end

				RunService.Heartbeat:Wait()
			end

			if plr.Parent and plr.Character then
				tRoot = getRoot(plr.Character)
				myRoot = getRoot()
				myHum = getHum()

				if tRoot and myRoot then
					myRoot.CFrame = tRoot.CFrame
					myRoot.AssemblyLinearVelocity = Vector3.new(0, -320, 0)
					myRoot.AssemblyAngularVelocity = Vector3.new(600, 600, 600)

					if busPart and busPart.Parent then
						busPart.CFrame = tRoot.CFrame
						busPart.AssemblyLinearVelocity = Vector3.new(0, -400, 0)
					end
					task.wait(0.1)

					if myHum then
						myHum:ChangeState(Enum.HumanoidStateType.Jumping)
					end
					task.wait(0.06)

					local voidPos = Vector3.new(tRoot.Position.X, State.BusVoidY, tRoot.Position.Z)
					myRoot.CFrame = CFrame.new(voidPos)
					if busPart and busPart.Parent then
						busPart.CFrame = CFrame.new(voidPos)
						busPart.AssemblyLinearVelocity = Vector3.new(0, -500, 0)
					end
					task.wait(0.16)
				end
			end

			myRoot = getRoot()
			myHum = getHum()
			if myRoot then
				myRoot.AssemblyLinearVelocity = Vector3.zero
				myRoot.AssemblyAngularVelocity = Vector3.zero
				myRoot.CFrame = safeCenterCF + Vector3.new(0, 2, 0)
			end
			if myHum then
				myHum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end)

		State.BusFling = false
		busFlingActive = false
	end)
end
local screenGui = Instance.new("ScreenGui")
screenGui.Name = GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 85
screenGui.Parent = guiParent

local function makeDraggable(frame, handle, onTap)
	local dragging, dragStart, startPos, moved = false, nil, nil, false
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			dragStart = input.Position
			startPos = frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					if not moved and onTap then onTap() end
				end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			if delta.Magnitude > 5 then moved = true end
			frame.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local bubbleBtn = Instance.new("ImageButton")
bubbleBtn.Name = "Gatito_Bubble"
bubbleBtn.Size = UDim2.fromOffset(52, 52)
bubbleBtn.Position = UDim2.fromOffset(20, 42)
bubbleBtn.BackgroundColor3 = Theme.Panel
bubbleBtn.Image = "rbxassetid://12848047580"
bubbleBtn.ScaleType = Enum.ScaleType.Crop
bubbleBtn.BorderSizePixel = 0
bubbleBtn.Parent = screenGui
Instance.new("UICorner", bubbleBtn).CornerRadius = UDim.new(1, 0)
local bubbleStroke = Instance.new("UIStroke", bubbleBtn)
bubbleStroke.Color = Theme.Accent
bubbleStroke.Thickness = 2.2

local EXPANDED_SIZE = UDim2.fromOffset(304, 350)
local COLLAPSED_SIZE = UDim2.fromOffset(304, 34)
local isMinimized = false
local menuVisible = false

local mainFrame = Instance.new("Frame")
mainFrame.Size = EXPANDED_SIZE
mainFrame.Position = UDim2.fromOffset(82, 42)
mainFrame.BackgroundColor3 = Theme.Bg
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Visible = menuVisible
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke", mainFrame)
stroke.Color = Theme.Accent
stroke.Thickness = 1.8

makeDraggable(bubbleBtn, bubbleBtn, function()
	menuVisible = not menuVisible
	mainFrame.Visible = menuVisible
end)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Theme.Panel
header.BorderSizePixel = 0
header.Parent = mainFrame
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)
makeDraggable(mainFrame, header)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -68, 1, 0)
titleLbl.Position = UDim2.fromOffset(10, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "GATITO HUB - BROOKHAVEN"
titleLbl.TextColor3 = Theme.Text
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextSize = 10
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = header

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -56, 0.5, -12)
minBtn.BackgroundColor3 = Theme.AccentDark
minBtn.Text = "-"
minBtn.TextColor3 = Theme.Text
minBtn.Font = Enum.Font.GothamBlack
minBtn.TextSize = 15
minBtn.Parent = header
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 24)
closeBtn.Position = UDim2.new(1, -28, 0.5, -12)
closeBtn.BackgroundColor3 = Theme.Danger
closeBtn.Text = "X"
closeBtn.TextColor3 = Theme.Text
closeBtn.Font = Enum.Font.GothamBlack
closeBtn.TextSize = 11
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -12, 1, -40)
content.Position = UDim2.fromOffset(6, 36)
content.BackgroundTransparency = 1
content.Parent = mainFrame

minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	content.Visible = not isMinimized
	mainFrame.Size = isMinimized and COLLAPSED_SIZE or EXPANDED_SIZE
	minBtn.Text = isMinimized and "+" or "-"
end)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, 0, 0, 24)
tabBar.BackgroundTransparency = 1
tabBar.Parent = content

local pages = {}
local tabBtns = {}

local function makeTab(idx, labelText)
	local count = 5
	local w = 1 / count
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(w - 0.012, 0, 1, 0)
	btn.Position = UDim2.new((idx - 1) * w + 0.004, 0, 0, 0)
	btn.BackgroundColor3 = Theme.Card
	btn.Text = labelText
	btn.TextColor3 = Theme.Muted
	btn.Font = Enum.Font.GothamBlack
	btn.TextSize = 8
	btn.Parent = tabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local page = Instance.new("ScrollingFrame")
	page.Size = UDim2.new(1, 0, 1, -29)
	page.Position = UDim2.fromOffset(0, 29)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 3
	page.ScrollBarImageColor3 = Theme.Accent
	page.CanvasSize = UDim2.fromOffset(0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.Visible = false
	page.Parent = content

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = page

	pages[idx] = page
	tabBtns[idx] = btn

	btn.MouseButton1Click:Connect(function()
		for i, p in ipairs(pages) do
			p.Visible = (i == idx)
			tabBtns[i].BackgroundColor3 = (i == idx) and Theme.AccentDark or Theme.Card
			tabBtns[i].TextColor3 = (i == idx) and Theme.Text or Theme.Muted
		end
	end)

	return page
end

local pMove = makeTab(1, "MOVER")
local pPlayer = makeTab(2, "PLAYER")
local pProt = makeTab(3, "ANTI")
local pHouse = makeTab(4, "CAOS")
local pVisual = makeTab(5, "RGB")

pages[1].Visible = true
tabBtns[1].BackgroundColor3 = Theme.AccentDark
tabBtns[1].TextColor3 = Theme.Text

local function addToggle(parent, order, text, initVal, onToggle)
	local btn = Instance.new("TextButton")
	btn.LayoutOrder = order
	btn.Size = UDim2.new(1, -4, 0, 28)
	btn.BackgroundColor3 = Theme.Card
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.73, 0, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = Theme.Text
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 10
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = btn

	local pill = Instance.new("TextLabel")
	pill.Size = UDim2.fromOffset(42, 18)
	pill.Position = UDim2.new(1, -48, 0.5, -9)
	pill.Font = Enum.Font.GothamBlack
	pill.TextSize = 9
	pill.Parent = btn
	Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 5)

	local function refresh(v)
		pill.Text = v and "ON" or "OFF"
		pill.BackgroundColor3 = v and Theme.Accent or Theme.Off
		pill.TextColor3 = v and Color3.fromRGB(255, 255, 255) or Theme.Muted
	end

	refresh(initVal)
	btn.MouseButton1Click:Connect(function()
		refresh(onToggle())
	end)
	return refresh
end

local function addInput(parent, order, text, defaultVal, minV, maxV, onApply)
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -4, 0, 28)
	row.BackgroundColor3 = Theme.Card
	row.BorderSizePixel = 0
	row.Parent = parent
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.66, 0, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = Theme.Text
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 10
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(52, 20)
	box.Position = UDim2.new(1, -58, 0.5, -10)
	box.BackgroundColor3 = Theme.AccentDark
	box.TextColor3 = Theme.Text
	box.Font = Enum.Font.GothamBlack
	box.TextSize = 10
	box.Text = tostring(defaultVal)
	box.ClearTextOnFocus = false
	box.Parent = row
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 5)

	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n and n >= minV and n <= maxV then
			onApply(n)
		else
			box.Text = tostring(defaultVal)
		end
	end)
end

addToggle(pMove, 1, "Infinity Jump", State.InfiniteJump, function()
	State.InfiniteJump = not State.InfiniteJump
	return State.InfiniteJump
end)

addInput(pMove, 2, "Velocidade (16-200)", State.WalkSpeed, 16, 200, function(v)
	State.WalkSpeed = v
	local hum = getHum()
	if hum and not State.Fly then hum.WalkSpeed = v end
end)

addToggle(pMove, 3, "Fly (Cima/Baixo/Lados)", State.Fly, function()
	State.Fly = not State.Fly
	local hum = getHum()
	local root = getRoot()
	if State.Fly then
		if hum then pcall(function() hum.PlatformStand = true end) end
	else
		if hum then
			pcall(function()
				hum.PlatformStand = false
				hum.WalkSpeed = State.WalkSpeed
			end)
		end
		if root then
			pcall(function()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end)
		end
	end
	return State.Fly
end)

addInput(pMove, 4, "Fly Speed (10-200)", State.FlySpeed, 10, 200, function(v)
	State.FlySpeed = v
end)

addToggle(pMove, 5, "Noclip", State.Noclip, function()
	State.Noclip = not State.Noclip
	applyNoclip(State.Noclip)
	return State.Noclip
end)

local selLbl = Instance.new("TextLabel")
selLbl.LayoutOrder = 1
selLbl.Size = UDim2.new(1, -4, 0, 22)
selLbl.BackgroundColor3 = Theme.Panel
selLbl.Text = "Escolhido: Nenhum"
selLbl.TextColor3 = Theme.AccentSoft
selLbl.Font = Enum.Font.GothamBold
selLbl.TextSize = 9
selLbl.TextTruncate = Enum.TextTruncate.AtEnd
selLbl.Parent = pPlayer
Instance.new("UICorner", selLbl).CornerRadius = UDim.new(0, 6)

addToggle(pPlayer, 2, "Espectar Visao do Escolhido", State.Spectate, function()
	State.Spectate = not State.Spectate
	updateSpectate()
	return State.Spectate
end)

addToggle(pPlayer, 3, "Rodar a 2 Studs (Vel 2000)", State.OrbitTarget, function()
	State.OrbitTarget = not State.OrbitTarget
	if not State.OrbitTarget then
		local root = getRoot()
		if root then
			pcall(function()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end)
		end
	end
	return State.OrbitTarget
end)

addToggle(pPlayer, 4, "ESP Player", State.EspPlayers, function()
	State.EspPlayers = not State.EspPlayers
	if not State.EspPlayers then clearAllEsp() end
	return State.EspPlayers
end)

local busRefresh = addToggle(pPlayer, 5, "Bus Fling 5s -> Void/Centro", State.BusFling, function()
	State.BusFling = not State.BusFling
	if State.BusFling then
		runBusFling(State.SelectedPlayer)
	end
	return State.BusFling
end)

local plrListFrame = Instance.new("Frame")
plrListFrame.LayoutOrder = 6
plrListFrame.Size = UDim2.new(1, -4, 0, 102)
plrListFrame.BackgroundColor3 = Theme.Panel
plrListFrame.BorderSizePixel = 0
plrListFrame.Parent = pPlayer
Instance.new("UICorner", plrListFrame).CornerRadius = UDim.new(0, 7)

local plrScroll = Instance.new("ScrollingFrame")
plrScroll.Size = UDim2.new(1, -4, 1, -4)
plrScroll.Position = UDim2.fromOffset(2, 2)
plrScroll.BackgroundTransparency = 1
plrScroll.BorderSizePixel = 0
plrScroll.ScrollBarThickness = 2
plrScroll.CanvasSize = UDim2.fromOffset(0, 0)
plrScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
plrScroll.Parent = plrListFrame

local plrLayout = Instance.new("UIListLayout")
plrLayout.Padding = UDim.new(0, 3)
plrLayout.SortOrder = Enum.SortOrder.LayoutOrder
plrLayout.Parent = plrScroll

local function refreshPlayers()
	playerList = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			table.insert(playerList, plr)
		end
	end
	if #playerList == 0 then
		State.SelectedPlayer = nil
		State.Spectate = false
		State.OrbitTarget = false
	elseif not State.SelectedPlayer or not State.SelectedPlayer.Parent then
		State.SelectedPlayer = playerList[1]
	end

	for _, c in ipairs(plrScroll:GetChildren()) do
		if c:IsA("TextButton") then c:Destroy() end
	end

	if State.SelectedPlayer then
		selLbl.Text = "Escolhido: " .. State.SelectedPlayer.DisplayName .. " (@" .. State.SelectedPlayer.Name .. ")"
	else
		selLbl.Text = "Escolhido: Nenhum"
	end

	for i, plr in ipairs(playerList) do
		local item = Instance.new("TextButton")
		item.LayoutOrder = i
		item.Size = UDim2.new(1, -2, 0, 21)
		item.BackgroundColor3 = (plr == State.SelectedPlayer) and Theme.Accent or Theme.Card
		item.Text = plr.DisplayName .. " (@" .. plr.Name .. ")"
		item.TextColor3 = Theme.Text
		item.Font = Enum.Font.GothamBold
		item.TextSize = 9
		item.TextTruncate = Enum.TextTruncate.AtEnd
		item.Parent = plrScroll
		Instance.new("UICorner", item).CornerRadius = UDim.new(0, 5)

		item.MouseButton1Click:Connect(function()
			State.SelectedPlayer = plr
			refreshPlayers()
			updateSpectate()
		end)
	end
end

refreshPlayers()
trackConn(Players.PlayerAdded:Connect(function() task.wait(0.1) refreshPlayers() end))
trackConn(Players.PlayerRemoving:Connect(function(plr)
	clearEspFor(plr)
	refreshPlayers()
end))
addToggle(pProt, 1, "Anti Sit", State.AntiSit, function()
	State.AntiSit = not State.AntiSit
	local hum = getHum()
	if hum then
		pcall(function()
			if State.AntiSit then
				hum.Sit = false
				if hum.SeatPart then hum.SeatPart = nil end
			end
			hum:SetStateEnabled(Enum.HumanoidStateType.Seated, not State.AntiSit)
		end)
	end
	return State.AntiSit
end)

addToggle(pProt, 2, "Anti Impacto / Anti Fling", State.AntiFling, function()
	State.AntiFling = not State.AntiFling
	local root = getRoot()
	if State.AntiFling and root then lastSafeCFrame = root.CFrame end
	return State.AntiFling
end)

addToggle(pProt, 3, "Modo Fantasma", State.GhostMode, function()
	return setGhostMode(not State.GhostMode)
end)

addToggle(pHouse, 1, "Desbloqueador Auto (Bloqueios)", State.BypassHouseLock, function()
	State.BypassHouseLock = not State.BypassHouseLock
	applyHouseUnlock(State.BypassHouseLock)
	return State.BypassHouseLock
end)

addToggle(pHouse, 2, "Lagger (Bombas Leves)", State.Lagger, function()
	State.Lagger = not State.Lagger
	if not State.Lagger then
		for _, c in ipairs(laggerFolder:GetChildren()) do
			pcall(function() c:Destroy() end)
		end
	end
	return State.Lagger
end)

addInput(pHouse, 3, "Delay Lagger (0.1-2)", State.LaggerDelay, 0.1, 2, function(v)
	State.LaggerDelay = v
end)

addToggle(pHouse, 4, "Empurrar Veiculos", State.PushVehicles, function()
	State.PushVehicles = not State.PushVehicles
	return State.PushVehicles
end)

addInput(pHouse, 5, "Forca Veiculos (50-400)", State.PushForce, 50, 400, function(v)
	State.PushForce = v
end)

addToggle(pVisual, 1, "Modo RGB no Menu", State.RgbMenu, function()
	State.RgbMenu = not State.RgbMenu
	if not State.RgbMenu then
		stroke.Color = Theme.Accent
		bubbleStroke.Color = Theme.Accent
		titleLbl.TextColor3 = Theme.Text
	end
	return State.RgbMenu
end)

addToggle(pVisual, 2, "Personagem Piscando RGB", State.RgbCharacter, function()
	State.RgbCharacter = not State.RgbCharacter
	if not State.RgbCharacter then restoreCharacterColors() end
	return State.RgbCharacter
end)

addInput(pVisual, 3, "Velocidade RGB (0.2-5)", State.RgbSpeed, 0.2, 5, function(v)
	State.RgbSpeed = v
end)

trackConn(UserInputService.JumpRequest:Connect(function()
	if State.InfiniteJump then
		local hum = getHum()
		if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end) end
	end
end))

local lastHouseScan = 0
local lastBombTime = 0
local lastPushTime = 0
local rgbClock = 0

trackConn(RunService.Heartbeat:Connect(function(dt)
	local char = getChar()
	local root = getRoot(char)
	local hum = getHum(char)
	local now = os.clock()

	if hum then
		pcall(function()
			if not State.Fly and not State.GhostMode then
				hum.WalkSpeed = State.WalkSpeed
			end
			if State.AntiSit then
				hum.Sit = false
				if hum.SeatPart then hum.SeatPart = nil end
				hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
			else
				hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
			end
		end)
	end

	if State.Noclip then
		applyNoclip(true)
	end

	if State.Fly and root then
		local dir = getFlyMoveVector(hum)
		pcall(function()
			root.AssemblyLinearVelocity = dir * State.FlySpeed
			root.AssemblyAngularVelocity = Vector3.zero
			if dir.Magnitude > 0 then
				local lookPos = root.Position + Vector3.new(dir.X, 0, dir.Z)
				if (lookPos - root.Position).Magnitude > 0.01 then
					root.CFrame = CFrame.lookAt(root.Position, lookPos)
				end
			end
		end)
	elseif State.OrbitTarget and root then
		local target = State.SelectedPlayer
		local tRoot = target and target.Character and getRoot(target.Character)
		if tRoot then
			State.OrbitAngle = (State.OrbitAngle + dt * 28) % (math.pi * 2)
			local offset = Vector3.new(
				math.cos(State.OrbitAngle) * 2,
				0,
				math.sin(State.OrbitAngle) * 2
			)
			local orbitPos = tRoot.Position + offset
			local tangentDir = Vector3.new(-math.sin(State.OrbitAngle), 0, math.cos(State.OrbitAngle))
			if tangentDir.Magnitude < 0.01 then tangentDir = Vector3.new(1, 0, 0) end

			pcall(function()
				root.CFrame = CFrame.lookAt(orbitPos, Vector3.new(tRoot.Position.X, orbitPos.Y, tRoot.Position.Z))
				root.AssemblyLinearVelocity = tangentDir.Unit * State.OrbitSpeed
				root.AssemblyAngularVelocity = Vector3.new(0, State.OrbitSpeed, 0)
			end)
		end
	end

	if State.AntiFling and root then
		applyAntiFling(root)
	end

	if State.BypassHouseLock and (now - lastHouseScan) >= 1.2 then
		lastHouseScan = now
		applyHouseUnlock(true)
	end

	if State.Lagger and (now - lastBombTime) >= State.LaggerDelay then
		lastBombTime = now
		spawnLightBombPulse()
	end

	if State.PushVehicles and (now - lastPushTime) >= 0.35 then
		lastPushTime = now
		applyPushVehicles()
	end

	if not State.BusFling and busRefresh then
		busRefresh(false)
	end

	if State.RgbMenu or State.RgbCharacter then
		rgbClock = (rgbClock + dt * State.RgbSpeed * 0.45) % 1
		local rgbColor = Color3.fromHSV(rgbClock, 0.85, 1)

		if State.RgbMenu then
			stroke.Color = rgbColor
			bubbleStroke.Color = rgbColor
			titleLbl.TextColor3 = rgbColor
		end

		if State.RgbCharacter then
			updateCharacterRgb(rgbColor)
		end
	end

	updateSpectate()
	updateEsp()
end))

trackConn(Players.PlayerRemoving:Connect(clearEspFor))

closeBtn.MouseButton1Click:Connect(function()
	State.InfiniteJump = false
	State.Fly = false
	State.Noclip = false
	State.Spectate = false
	State.OrbitTarget = false
	State.EspPlayers = false
	State.BusFling = false
	State.AntiSit = false
	State.AntiFling = false
	State.GhostMode = false
	State.BypassHouseLock = false
	State.Lagger = false
	State.PushVehicles = false
	State.RgbMenu = false
	State.RgbCharacter = false

	setGhostMode(false)
	applyNoclip(false)
	clearAllEsp()
	restoreBypassedParts()
	restoreCharacterColors()

	local hum = getHum()
	local root = getRoot()
	if hum then
		pcall(function()
			hum.PlatformStand = false
			hum.WalkSpeed = 16
			hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
			Camera.CameraType = Enum.CameraType.Custom
			Camera.CameraSubject = hum
		end)
	end
	if root then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end)
	end

	for _, c in ipairs(connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(connections)

	pcall(function() laggerFolder:Destroy() end)
	pcall(function() espFolder:Destroy() end)
	pcall(function() screenGui:Destroy() end)
end)
