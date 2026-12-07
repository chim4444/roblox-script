-- Polyfills
if not math.clamp then
	math.clamp = function(v, min, max)
		if v < min then return min end
		if v > max then return max end
		return v
	end
end

print("=== JOSSEPOPSIER ===")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LP = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local PG = LP:WaitForChild("PlayerGui")
if PG:FindFirstChild("JOSSEPOPSIER") then
	PG.JOSSEPOPSIER:Destroy()
end
if PG:FindFirstChild("NoicRoChessStandalone") then
	-- leave other UIs alone
end

-- ===================== STATES =====================
local hitboxEnabled = false
local hitboxSize = 2.75
local hitboxVisible = true
local hitboxConn = nil

local maxServeEnabled = false
local maxSpikeEnabled = false
local maxSpikeCharge = 0.95
local maxHook = nil

local shiftlockEnabled = false
local asyncDesyncEnabled = false
local desyncDuration = 0.15
local lastDesync = 0
local desyncConn = nil

local espEnabled = false
local espBeams = {}

local facingUntil = 0
local faceTime = 0.05
local facingConn = nil

local silentSpikeEnabled = false
local silentSpikeGui = nil

-- ===================== SILENT SPIKE =====================
local function getBallId()
	for _, obj in pairs(Workspace:GetChildren()) do
		if obj.Name:match("^CLIENT_BALL") then
			local id = tonumber(obj.Name:match("%d+"))
			if id then return id end
		end
	end
	return nil
end

local function doSilentSpike()
	local ballId = getBallId()
	if not ballId then return end

	local look = Camera.CFrame.LookVector
	local lx, lz = look.X, look.Z
	local mag = math.sqrt(lx*lx + lz*lz)
	if mag > 0.001 then
		lx, lz = lx / mag, lz / mag
	else
		lx, lz = 0, -1
	end

	local Interact = ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit.Services.BallService.RF.Interact

	pcall(function()
		Interact:InvokeServer({
			Charge = 1,
			Move = "Spike",
			SpecialCharge = 0,
			TiltDirection = Vector3.yAxis,
			LookVector = vector.create(lx, 0, lz),
			MoveDirection = vector.zero,
			ClientCanRunSpecial = false,
			From = "Client",
			Timestamp = workspace:GetServerTimeNow(),
			BallId = ballId,
			CustomClient = {}
		})
	end)
end

local function createSilentSpikeButton()
	if silentSpikeGui then silentSpikeGui:Destroy() end

	silentSpikeGui = Instance.new("ScreenGui")
	silentSpikeGui.Name = "SilentSpikeBtn"
	silentSpikeGui.ResetOnSpawn = false
	silentSpikeGui.Parent = PG

	local MainBtn = Instance.new("Frame")
	MainBtn.Size = UDim2.new(0, 150, 0, 48)
	MainBtn.Position = UDim2.new(0.5, -75, 0.75, 0)
	MainBtn.BackgroundColor3 = Color3.fromRGB(200, 40, 70)
	MainBtn.BorderSizePixel = 0
	MainBtn.Active = true
	MainBtn.Parent = silentSpikeGui
	Instance.new("UICorner", MainBtn).CornerRadius = UDim.new(0, 10)

	local Btn = Instance.new("TextButton")
	Btn.Size = UDim2.new(1, 0, 1, 0)
	Btn.BackgroundTransparency = 1
	Btn.Text = "SPIKE BALL"
	Btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Btn.Font = Enum.Font.GothamBold
	Btn.TextSize = 16
	Btn.Parent = MainBtn

	Btn.MouseButton1Click:Connect(doSilentSpike)

	local dragging = false
	local dragInput, dragStart, startPos

	local function update(input)
		local delta = input.Position - dragStart
		MainBtn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end

	MainBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = MainBtn.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	MainBtn.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then
			update(input)
		end
	end)
end

local function destroySilentSpikeButton()
	if silentSpikeGui then
		silentSpikeGui:Destroy()
		silentSpikeGui = nil
	end
end

-- ===================== FEATURES =====================
local function updateHitboxes(scale)
	for _, model in ipairs(Workspace:GetChildren()) do
		if model:IsA("Model") and model.Name:match("^CLIENT_BALL_%d+$") then
			local ball = model:FindFirstChild("Ball.001")
			if hitboxEnabled then
				if not ball then
					local base = model:FindFirstChildWhichIsA("BasePart", true)
					if base then
						ball = Instance.new("Part")
						ball.Name = "Ball.001"
						ball.Shape = Enum.PartType.Ball
						ball.Size = Vector3.new(2, 2, 2) * scale
						ball.CFrame = base.CFrame
						ball.Anchored = true
						ball.CanCollide = false
						ball.Material = Enum.Material.Plastic
						ball.Color = Color3.fromRGB(80, 255, 120)
						ball.Parent = model
					end
				else
					ball.Size = Vector3.new(2, 2, 2) * scale
				end
				if ball then
					ball.Transparency = hitboxVisible and 0.85 or 1
				end
			else
				if ball then ball:Destroy() end
			end
		end
	end
end

local function toggleHitbox(state)
	hitboxEnabled = state
	if state then
		if not hitboxConn then
			hitboxConn = Workspace.ChildAdded:Connect(function(c)
				if c:IsA("Model") and c.Name:match("^CLIENT_BALL_") then
					task.wait(0.2)
					if hitboxEnabled then updateHitboxes(hitboxSize) end
				end
			end)
		end
		updateHitboxes(hitboxSize)
	else
		if hitboxConn then
			hitboxConn:Disconnect()
			hitboxConn = nil
		end
		for _, model in ipairs(Workspace:GetChildren()) do
			if model:IsA("Model") and model.Name:match("^CLIENT_BALL_") then
				local b = model:FindFirstChild("Ball.001")
				if b then b:Destroy() end
			end
		end
	end
end

-- ===================== MAX SERVE + AUTO TSH MAX SPIKE =====================
local function setupMaxHook()
	if maxHook then return end

	maxHook = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		local args = {...}

		if method == "InvokeServer" then
			local name = tostring(self.Name)

			if maxServeEnabled and name == "Serve" then
				if typeof(args[2]) == "number" then
					args[2] = 999
				end
				return maxHook(self, unpack(args))
			end

			if maxSpikeEnabled and name == "Interact" then
				if typeof(args[1]) == "table" then
					local data = args[1]
					if data.Move == "Spike" then
						data.Charge = maxSpikeCharge
						data.SpecialCharge = maxSpikeCharge
					end
				end
				return maxHook(self, unpack(args))
			end
		end

		return maxHook(self, ...)
	end))
end

local function setMaxServe(state)
	maxServeEnabled = state
	if state then setupMaxHook() end
end

local function setMaxSpike(state)
	maxSpikeEnabled = state
	if state then setupMaxHook() end
end

-- ===================== DESYNC =====================
local function applyDesync(state)
	pcall(function()
		setfflag("PhysicsSenderMaxBandwidthBps", state and "1" or "999999")
	end)
end

local function onJump()
	if not asyncDesyncEnabled then return end
	local now = tick()
	if now - lastDesync < 0.40 then return end
	lastDesync = now
	applyDesync(true)
	task.delay(desyncDuration, function()
		applyDesync(false)
	end)
end

local function setupDesync(char)
	if desyncConn then desyncConn:Disconnect() end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		desyncConn = hum.Jumping:Connect(onJump)
	end
end

-- ===================== IMPROVED AUTO SHIFTLOCK =====================
local function setupShiftlock(char)
	if facingConn then facingConn:Disconnect() end

	local hum = char:WaitForChild("Humanoid", 3)
	local root = char:WaitForChild("HumanoidRootPart", 3)
	if not hum or not root then return end

	facingConn = RunService.RenderStepped:Connect(function()
		if not shiftlockEnabled or not root.Parent then return end

		if tick() < facingUntil then
			local look = Camera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.05 then
				root.CFrame = CFrame.new(root.Position, root.Position + flat.Unit)
			end
		end
	end)

	hum.StateChanged:Connect(function(_, new)
		if shiftlockEnabled and (new == Enum.HumanoidStateType.Jumping or new == Enum.HumanoidStateType.Freefall) then
			facingUntil = tick() + faceTime
		end
	end)
end

-- ===================== DIRECTION ESP =====================
local function getTiltAmount(root, hum)
	if not root or not hum then return 0 end

	local moveDir = hum.MoveDirection
	if moveDir.Magnitude < 0.1 then return 0 end

	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.1 then return 0 end
	flatLook = flatLook.Unit

	local right = Vector3.new(flatLook.Z, 0, -flatLook.X)
	local sideAmount = moveDir:Dot(right)

	return math.clamp(sideAmount * 1.6, -1, 1)
end

local function clearESP()
	for _, data in pairs(espBeams) do
		pcall(function()
			if data.Beam then data.Beam:Destroy() end
			if data.A0 then data.A0:Destroy() end
			if data.A1 then data.A1:Destroy() end
		end)
	end
	table.clear(espBeams)
end

RunService.RenderStepped:Connect(function()
	if not espEnabled then return end

	for _, player in ipairs(Players:GetPlayers()) do
		if player.Team == LP.Team then
			if espBeams[player] then
				pcall(function()
					espBeams[player].Beam:Destroy()
					espBeams[player].A0:Destroy()
					espBeams[player].A1:Destroy()
				end)
				espBeams[player] = nil
			end
			continue
		end

		local char = player.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso")

			if hum and hum.Health > 0 and root then
				local data = espBeams[player]

				if not data then
					local a0 = Instance.new("Attachment")
					a0.Parent = Workspace.Terrain
					local a1 = Instance.new("Attachment")
					a1.Parent = Workspace.Terrain

					local beam = Instance.new("Beam")
					beam.Attachment0 = a0
					beam.Attachment1 = a1
					beam.Width0 = 0.45
					beam.Width1 = 0.45
					beam.FaceCamera = true
					beam.LightEmission = 0.4
					beam.Parent = Workspace.Terrain

					data = {Beam = beam, A0 = a0, A1 = a1}
					espBeams[player] = data
				end

				local look = root.CFrame.LookVector
				local dir = Vector3.new(look.X, 0, look.Z)
				if dir.Magnitude < 0.05 then
					dir = Vector3.new(0, 0, -1)
				else
					dir = dir.Unit
				end

				local state = hum:GetState()
				local inAir = state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall

				local tilt = getTiltAmount(root, hum)

				if inAir and math.abs(tilt) > 0.22 then
					local angle = math.rad(-tilt * 13)
					local cos, sin = math.cos(angle), math.sin(angle)

					local newX = dir.X * cos - dir.Z * sin
					local newZ = dir.X * sin + dir.Z * cos
					dir = Vector3.new(newX, 0, newZ).Unit

					data.Beam.Color = ColorSequence.new(Color3.fromRGB(0, 140, 255))
				else
					data.Beam.Color = ColorSequence.new(Color3.fromRGB(200, 30, 30))
				end

				data.A0.WorldPosition = root.Position + dir * 0.7
				data.A1.WorldPosition = root.Position + dir * 60
			end
		end
	end

	for player, data in pairs(espBeams) do
		if not player.Parent then
			pcall(function()
				data.Beam:Destroy()
				data.A0:Destroy()
				data.A1:Destroy()
			end)
			espBeams[player] = nil
		end
	end
end)

-- ===================== ONYX UI =====================
local success, OnyxUI = pcall(function()
	return loadstring(game:HttpGet("https://raw.githubusercontent.com/ludicious-claw/ideal-happiness/refs/heads/main/OnyxUI.lua"))()
end)

if not success or not OnyxUI then
	warn("[JOSSEPOPSIER] Failed to load OnyxUI")
	return
end

local Window = OnyxUI:CreateWindow({
	name = "JOSSEPOPSIER",
	subtitle = "Volleyball Legends",
	toggleKey = Enum.KeyCode.RightShift,
	mobile = UserInputService.TouchEnabled or not UserInputService.KeyboardEnabled,
	configuration = {
		fileName = "JOSSEPOPSIER",
		autoSave = false,
		autoLoad = false
	}
})

if Window._gui then
	Window._gui.Name = "JOSSEPOPSIER"
	Window._gui.ResetOnSpawn = false
	Window._gui.Parent = PG
end

-- ===== MAIN TAB =====
local MainTab = Window:CreateTab({ name = "Main" })

local HitboxSection = MainTab:CreateSection({ name = "Hitbox", side = "left" })
HitboxSection:CreateToggle({
	name = "Hitbox Extender",
	value = hitboxEnabled,
	callback = function(v)
		toggleHitbox(v)
	end
})
HitboxSection:CreateSlider({
	name = "Hitbox Size",
	range = {1, 8},
	value = hitboxSize,
	increment = 0.05,
	suffix = "",
	callback = function(v)
		hitboxSize = v
		if hitboxEnabled then
			updateHitboxes(v)
		end
	end
})

local SpikeSection = MainTab:CreateSection({ name = "Spike / Serve", side = "right" })
SpikeSection:CreateToggle({
	name = "Max Serve",
	value = maxServeEnabled,
	callback = function(v)
		setMaxServe(v)
	end
})
SpikeSection:CreateToggle({
	name = "Auto TSH Max Spike",
	value = maxSpikeEnabled,
	callback = function(v)
		setMaxSpike(v)
	end
})
SpikeSection:CreateSlider({
	name = "Spike Charge",
	range = {0.50, 1.00},
	value = maxSpikeCharge,
	increment = 0.01,
	suffix = "",
	callback = function(v)
		maxSpikeCharge = v
	end
})
SpikeSection:CreateToggle({
	name = "Silent Spike Button",
	value = silentSpikeEnabled,
	callback = function(v)
		silentSpikeEnabled = v
		if v then
			createSilentSpikeButton()
		else
			destroySilentSpikeButton()
		end
	end
})

-- ===== CHARACTER TAB =====
local CharTab = Window:CreateTab({ name = "Character" })

local MoveSection = CharTab:CreateSection({ name = "Movement", side = "left" })
MoveSection:CreateToggle({
	name = "Auto Shiftlock",
	value = shiftlockEnabled,
	callback = function(v)
		shiftlockEnabled = v
		if v and LP.Character then
			setupShiftlock(LP.Character)
		end
	end
})
MoveSection:CreateToggle({
	name = "Desync",
	value = asyncDesyncEnabled,
	callback = function(v)
		asyncDesyncEnabled = v
		if v and LP.Character then
			setupDesync(LP.Character)
		end
	end
})
MoveSection:CreateSlider({
	name = "Desync Duration",
	range = {0.05, 1.00},
	value = desyncDuration,
	increment = 0.01,
	suffix = "s",
	callback = function(v)
		desyncDuration = v
	end
})

local WarnSection = CharTab:CreateSection({ name = "Warning", side = "right" })
WarnSection:CreateLabel("Recommended: 0.15")
WarnSection:CreateLabel("Higher values look obvious")
WarnSection:CreateLabel("and raise ban risk")

-- ===== VISUALS TAB =====
local VisTab = Window:CreateTab({ name = "Visuals" })

local EspSection = VisTab:CreateSection({ name = "ESP", side = "left" })
EspSection:CreateToggle({
	name = "Hitbox ESP",
	value = hitboxVisible,
	callback = function(v)
		hitboxVisible = v
		updateHitboxes(hitboxSize)
	end
})
EspSection:CreateToggle({
	name = "Direction ESP",
	value = espEnabled,
	callback = function(v)
		espEnabled = v
		if not v then
			clearESP()
		end
	end
})

local InfoSection = VisTab:CreateSection({ name = "Info", side = "right" })
InfoSection:CreateLabel("Menu key: Right Shift")
InfoSection:CreateLabel("Drag silent spike button")
InfoSection:CreateButton({
	name = "Unload",
	callback = function()
		if Window.Unload then
			pcall(Window.Unload, Window)
		end
		if silentSpikeGui then
			silentSpikeGui:Destroy()
		end
		clearESP()
		if hitboxConn then hitboxConn:Disconnect() end
		if facingConn then facingConn:Disconnect() end
		if desyncConn then desyncConn:Disconnect() end
		if maxHook then
			-- leave hook (can't cleanly unhook easily)
		end
	end
})

-- Character added
LP.CharacterAdded:Connect(function(char)
	task.wait(0.35)
	if shiftlockEnabled then setupShiftlock(char) end
	if asyncDesyncEnabled then setupDesync(char) end
end)

print("JOSSEPOPSIER loaded (OnyxUI)")
