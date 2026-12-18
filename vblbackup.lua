-- Polyfills
if not math.clamp then
	math.clamp = function(v, min, max)
		if v < min then return min end
		if v > max then return max end
		return v
	end
end

print("=== JOSSEPOPSIER ===")

local G = getgenv and getgenv() or _G
if G.JOSS_UNLOAD then pcall(G.JOSS_UNLOAD) end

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

-- ===================== STATES =====================
local hitboxEnabled = false
local hitboxSize    = 2.75
local hitboxVisible = true
local hitboxConn    = nil

local maxServeEnabled = false
local maxSpikeEnabled = false
-- TSH spike boost is ADDITIVE: this many percent is added on top of your own charge
-- (your 75 + boost 25 = 100). charge is assumed 0..1 so percent / 100 is added.
local maxSpikeBonus   = 25
local MAX_CHARGE      = 1      -- ceiling for the combined charge (1 = 100%)
local maxHook         = nil

local aimSetEnabled = false
local aimSetTarget  = "Nearest" -- "Nearest", "Farthest", "Random" or a teammate's username
local aimSetIgnoreUntil = 0 -- list refreshes must not overwrite your pick
local aimSetConns   = {}
local aimSetDir     = nil -- worked out every frame OUTSIDE the hook
local aimSetBeat    = nil

local shiftlockEnabled    = false
local asyncDesyncEnabled  = false
local desyncDuration      = 0.15
local lastDesync          = 0
local desyncConn          = nil

local espEnabled = false
local espBeams   = {}

local facingUntil = 0
local faceTime    = 0.05
local facingConn  = nil

local silentSpikeEnabled = false
local silentSpikeGui     = nil

-- ===================== CHANGER STATES =====================

local function scanFolder(root, filterFn)
	local out = {}
	if not root then return out end
	for _, v in ipairs(root:GetChildren()) do
		if filterFn(v) then table.insert(out, v.Name) end
	end
	table.sort(out)
	return out
end

-- ---- ball changer ----
local ballEnabled   = false
local ballSkin      = "ClassicBall"
local ballOriginals = {}
local ballClones    = {}

local function ballAssetFolder()
	local a = ReplicatedStorage:FindFirstChild("Assets")
	return a and a:FindFirstChild("Ball")
end

local function getBallList()
	local f = ballAssetFolder()
	if not f then return {"ClassicBall"} end
	local list = scanFolder(f, function(v) return v:IsA("Model") or v:IsA("Folder") end)
	return #list > 0 and list or {"ClassicBall"}
end

local function removeBallSkin(model)
	local c = ballClones[model]
	if c then c:Destroy(); ballClones[model] = nil end
	local orig = ballOriginals[model]
	if orig then
		for part, data in pairs(orig) do
			if part.Parent then pcall(function() part[data.field] = data.value end) end
		end
		ballOriginals[model] = nil
	end
end

local function applyBallSkin(model)
	local folder = ballAssetFolder()
	if not folder then return end
	local skinChild = folder:FindFirstChild(ballSkin)
	if not skinChild then return end
	removeBallSkin(model)
	local base = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not base then return end
	local origData = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			origData[d] = {field="Transparency", value=d.Transparency}; d.Transparency = 1
		elseif d:IsA("Decal") or d:IsA("Texture") then
			origData[d] = {field="Transparency", value=d.Transparency}; d.Transparency = 1
		elseif d:IsA("Trail") or d:IsA("ParticleEmitter") or d:IsA("Beam") then
			origData[d] = {field="Enabled", value=d.Enabled}; d.Enabled = false
		end
	end
	ballOriginals[model] = origData
	local clone = skinChild:Clone(); clone.Name = "_JOSS_BALL_SKIN"
	local parts = {}
	if clone:IsA("BasePart") then parts[#parts+1] = clone end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then parts[#parts+1] = d end
	end
	local pivot = (clone:IsA("Model") and clone.PrimaryPart) or parts[1]
	if pivot then
		local offset = clone:GetPivot():ToObjectSpace(pivot.CFrame)
		clone:PivotTo(base.CFrame * offset:Inverse())
	else
		clone:PivotTo(base.CFrame)
	end
	for _, p in ipairs(parts) do
		p.Anchored=false; p.CanCollide=false; p.CanQuery=false; p.CanTouch=false; p.Massless=true
		local wc = Instance.new("WeldConstraint"); wc.Part0=base; wc.Part1=p; wc.Parent=p
	end
	clone.Parent = model; ballClones[model] = clone
end

local function refreshAllBalls()
	for _, obj in ipairs(Workspace:GetChildren()) do
		if obj:IsA("Model") and obj.Name:match("^CLIENT_BALL_") then
			if ballEnabled then applyBallSkin(obj) else removeBallSkin(obj) end
		end
	end
end

Workspace.ChildAdded:Connect(function(child)
	if ballEnabled and child:IsA("Model") and child.Name:match("^CLIENT_BALL_") then
		task.wait(0.15)
		if ballEnabled then applyBallSkin(child) end
	end
end)

-- ---- player card changer ----
local cardEnabled  = false
local cardSkin     = "UltimateChampionPlayerCard"
local cardFiredFor = nil
local cardConn     = nil

local function getCardList()
	local ents = ReplicatedStorage:FindFirstChild("Content")
	ents = ents and ents:FindFirstChild("Item")
	ents = ents and ents:FindFirstChild("Entities")
	if not ents then return {"UltimateChampionPlayerCard","ContentCreatorPlayerCard","ProPlayerCard"} end
	local list = scanFolder(ents, function(v)
		return v:IsA("ModuleScript") and (v.Name:match("Card") or v.Name:match("PlayerCard"))
	end)
	return #list > 0 and list or {"UltimateChampionPlayerCard"}
end

local function fireCard()
	if not firesignal then return end
	local ok, svc = pcall(function()
		return ReplicatedStorage.Packages
			._Index["sleitnick_knit@1.7.0"].knit
			.Services.PlayerCardService.RE.OnFlashCard
	end)
	if not ok or not svc then return end
	firesignal(svc.OnClientEvent, {
		PlayerCardItemId = cardSkin,
		Context = {Custom={}, PlacementId="ScoredPoint"},
		Player = LP,
	})
end

local function setupCardHook()
	if cardConn then return end
	local gui = LP.PlayerGui:FindFirstChild("Interface")
	local persistent = gui and gui:FindFirstChild("Persistent")
	if not persistent then return end
	cardConn = persistent.ChildAdded:Connect(function(child)
		if child.Name ~= "FlashPlayerCardFrame" then return end
		task.wait(0.1)
		if not cardEnabled then return end
		local uname = child:FindFirstChild("Username", true)
		if not uname or not uname:IsA("TextLabel") then return end
		if not string.upper(uname.Text):find(string.upper(LP.Name), 1, true) then return end
		if cardFiredFor == child then return end
		cardFiredFor = child; child:Destroy()
		task.wait(0.1); fireCard()
	end)
end

local function teardownCardHook()
	if cardConn then cardConn:Disconnect(); cardConn = nil end
	cardFiredFor = nil
end

-- ---- score effect changer ----
local effectEnabled   = false
local effectSkin      = "SupernovaScoreEffect"
local effectConns     = {}
local effectGame      = {} -- [game handler] = its disabled connection

local function getEffectList()
	local list, seen = {}, {}
	local function add(name)
		if not seen[name] then seen[name] = true; list[#list+1] = name end
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local se = assets and assets:FindFirstChild("ScoreEffect")
	if se then
		-- every class: newer effects aren't necessarily ModuleScripts
		for _, v in ipairs(se:GetChildren()) do add(v.Name) end
	end
	local ents = ReplicatedStorage:FindFirstChild("Content")
	ents = ents and ents:FindFirstChild("Item")
	ents = ents and ents:FindFirstChild("Entities")
	if ents then
		for _, v in ipairs(ents:GetChildren()) do
			if v.Name:match("ScoreEffect$") then add(v.Name) end
		end
	end
	local eff = assets and assets:FindFirstChild("Effects")
	if eff then
		for _, name in ipairs({"GroundHit1","GroundHit2","SupernovaScoreEffect"}) do
			if eff:FindFirstChild(name) then add(name) end
		end
	end
	if #list == 0 then list = {"SupernovaScoreEffect","GroundHit1","GroundHit2"} end
	table.sort(list); return list
end

local function teardownEffectHook()
	for _, c in ipairs(effectConns) do c:Disconnect() end
	table.clear(effectConns)
	for _, c in pairs(effectGame) do pcall(function() c:Enable() end) end
	table.clear(effectGame)
end

local function setupEffectHook()
	teardownEffectHook()
	if not getconnections then warn("[JOSSEPOPSIER] executor has no getconnections") return end
	local ok, HitGround = pcall(function()
		return ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit
			.Services.BallService.RE.HitGround
	end)
	if not ok or not HitGround then return end

	-- args (logged): 1 pos, 2 strong, 3 out of bounds, 4 number, 5 effect, 6 last hitter model, 7 normal
	local function forward(...)
		local args = table.pack(...)
		local hitter = args[6]
		if args[3] == false and typeof(hitter) == "Instance" and hitter.Name == LP.Name then
			if effectSkin == "GroundHit1" then args[2], args[5] = false, nil
			elseif effectSkin == "GroundHit2" then args[2], args[5] = true, nil
			else args[5] = effectSkin end
		end
		for fn in pairs(effectGame) do
			task.spawn(function(...)
				if setthreadidentity then setthreadidentity(2) end
				fn(...)
			end, table.unpack(args, 1, args.n))
		end
	end

	local function sweep()
		local live = {}
		for _, c in ipairs(getconnections(HitGround.OnClientEvent)) do
			local fn = c.Function
			if type(fn) == "function" and fn ~= forward and (effectGame[fn] or c.Enabled ~= false) then
				live[fn] = c
				pcall(function() c:Disable() end)
			end
		end
		effectGame = live
	end

	sweep()
	effectConns[#effectConns+1] = HitGround.OnClientEvent:Connect(forward)
	local last = os.clock()
	effectConns[#effectConns+1] = RunService.Heartbeat:Connect(function()
		if os.clock() - last > 1 then last = os.clock(); sweep() end
	end)
end

-- ---- anti effect physics ----
-- effects that moved, slowed or ragdolled the character in the 198-effect log
local AFFECTS = {}
for name in ([[BallPortal BananaSlip BlackHole BlueHeart ChocolateBeam EasterBeam EverybodyDance
	FallingAcorn Fountain GiantTongue GoldCoinPop GreenEnergy KrakenPull Laughing MadBull
	PlayerBubble Plushie PotExplosion SixSeven2 Supernova TimeStopper TimeStopperEaster
	Trampoline WatermelonSmash]]):gmatch("%S+") do
	AFFECTS[name .. "ScoreEffect"] = true
end

local LOCK_TIME  = 6
local TRIP_STATES = {
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.PlatformStanding,
}
local antiPhysicsEnabled = false
local antiPhysicsConns   = {}
local antiPhysicsOff     = {} -- movers / welds we disabled
local antiHum            = nil
local lockUntil          = 0

local function setTripStates(on)
	if not antiHum then return end
	for _, state in ipairs(TRIP_STATES) do antiHum:SetStateEnabled(state, on) end
end

local function teardownAntiPhysics()
	for _, c in ipairs(antiPhysicsConns) do c:Disconnect() end
	table.clear(antiPhysicsConns)
	for obj in pairs(antiPhysicsOff) do
		if obj.Parent then obj.Enabled = true end
	end
	table.clear(antiPhysicsOff)
	setTripStates(true)
	antiHum, lockUntil = nil, 0
end

local function watchAnti(signal, fn)
	antiPhysicsConns[#antiPhysicsConns+1] = signal:Connect(fn)
end

local function setupAntiPhysics(char)
	teardownAntiPhysics()
	if not antiPhysicsEnabled or not char then return end
	local hum = char:WaitForChild("Humanoid", 3)
	local root = char:WaitForChild("HumanoidRootPart", 3)
	local ok, HitGround = pcall(function()
		return ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit
			.Services.BallService.RE.HitGround
	end)
	if not hum or not root or not ok or not HitGround then return end
	antiHum = hum

	local safeCF, normalSpeed, tripping = root.CFrame, hum.WalkSpeed, false
	local function locked() return os.clock() < lockUntil end
	local jumpUntil, flingUntil, slowAt = 0, 0, 0

	-- your own jumps go through the Jumping state, effect lifts don't
	watchAnti(hum.StateChanged, function(_, new)
		if new == Enum.HumanoidStateType.Jumping then jumpUntil = os.clock() + 1.2 end
	end)
	watchAnti(hum:GetPropertyChangedSignal("PlatformStand"), function()
		if hum.PlatformStand and locked() then
			flingUntil = os.clock() + 0.5
			hum.PlatformStand = false
		end
	end)

	watchAnti(HitGround.OnClientEvent, function(_, _, out, _, name, hitter)
		if out then return end
		-- the effect changer swaps the name for the game, not for us
		if effectEnabled and typeof(hitter) == "Instance" and hitter.Name == LP.Name then
			name = effectSkin
		end
		if AFFECTS[name] then
			lockUntil = os.clock() + LOCK_TIME
			setTripStates(false)
			tripping = true
		end
	end)

	watchAnti(char.DescendantAdded, function(d)
		if d.Name == "BasicSlowdown" then slowAt = os.clock() end
		task.defer(function() -- lets the HitGround listener run first
			if not locked() then return end
			-- only the movers effects add: your dive's own stay alone
			if d:IsA("AlignPosition") or d.Name == "BubbleRiseLinearVelocity"
				or (d:IsA("LinearVelocity") and os.clock() - slowAt < 1)
				or (d:IsA("Weld") and d.Parent == root) then
				antiPhysicsOff[d] = true
				d.Enabled = false
			end
		end)
	end)

	-- effect props can't shove or trigger on you
	watchAnti(Workspace.DescendantAdded, function(d)
		if not d:IsA("BasePart") then return end
		task.defer(function()
			local effects = Workspace:FindFirstChild("Effects")
			if locked() and effects and d:IsDescendantOf(effects) then
				d.CanCollide, d.CanTouch = false, false
			end
		end)
	end)

	-- forced dances are Animations parented straight to the Humanoid
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		watchAnti(animator.AnimationPlayed, function(track)
			task.defer(function()
				if locked() and track.Animation and track.Animation.Parent == hum then track:Stop(0) end
			end)
		end)
	end

	watchAnti(RunService.Heartbeat, function(dt)
		if not locked() then
			if tripping then setTripStates(true); tripping = false end
			safeCF, normalSpeed = root.CFrame, hum.WalkSpeed
			return
		end
		hum.PlatformStand = false
		hum.AutoRotate = true
		if hum.WalkSpeed < normalSpeed then hum.WalkSpeed = normalSpeed end

		-- undo effect teleports only: too far for one frame, too near to be the game resetting you
		local moved = (root.Position - safeCF.Position).Magnitude
		if moved > math.max(4, 150 * dt) and moved < 25 then root.CFrame = safeCF end
		safeCF = root.CFrame

		local vel = root.AssemblyLinearVelocity
		if os.clock() < flingUntil then
			local walk = hum.MoveDirection * hum.WalkSpeed
			vel = Vector3.new(walk.X, vel.Y, walk.Z)
			root.AssemblyAngularVelocity = Vector3.zero
		end
		if vel.Y > 1 and os.clock() > jumpUntil then vel = Vector3.new(vel.X, 0, vel.Z) end
		if vel ~= root.AssemblyLinearVelocity then root.AssemblyLinearVelocity = vel end
	end)
end

-- ---- jersey changer ----
local jerseyEnabled   = false
local jerseySkin      = "ClassicJersey"
local jerseyColor     = "Purple Team"
local jerseyOriginals = {}
local jerseyConns     = {}
local CLOTHING = {Shirt = "ShirtTemplate", Pants = "PantsTemplate"}

local function jerseyAssetFolder()
	local a = ReplicatedStorage:FindFirstChild("Assets")
	return a and a:FindFirstChild("Jersey")
end

local function getJerseyList()
	local list = scanFolder(jerseyAssetFolder(), function() return true end)
	return #list > 0 and list or {"ClassicJersey"}
end

local function jerseySource(class)
	local f = jerseyAssetFolder()
	local j = f and f:FindFirstChild(jerseySkin)
	local team = j and j:FindFirstChild(jerseyColor)
	return team and team:FindFirstChild(class)
end

local function applyClothing(item)
	local prop = CLOTHING[item.ClassName]
	if not prop then return end
	local src = jerseySource(item.ClassName)
	if not src then return end
	if not jerseyOriginals[item] then
		jerseyOriginals[item] = {template = item[prop], color = item.Color3}
	end
	item[prop] = src[prop]
	item.Color3 = src.Color3
end

local function watchClothing(item)
	local prop = CLOTHING[item.ClassName]
	if not prop then return end
	applyClothing(item)
	-- the game re-dresses you on team swaps: remember its value, put ours back
	jerseyConns[#jerseyConns+1] = item:GetPropertyChangedSignal(prop):Connect(function()
		local src = jerseySource(item.ClassName)
		if src and item[prop] ~= src[prop] then
			if jerseyOriginals[item] then jerseyOriginals[item].template = item[prop] end
			applyClothing(item)
		end
	end)
end

local function teardownJersey()
	for _, c in ipairs(jerseyConns) do c:Disconnect() end
	table.clear(jerseyConns)
	for item, orig in pairs(jerseyOriginals) do
		if item.Parent then
			item[CLOTHING[item.ClassName]] = orig.template
			item.Color3 = orig.color
		end
	end
	table.clear(jerseyOriginals)
end

local function setupJersey(char)
	teardownJersey()
	if not jerseyEnabled or not char then return end
	for _, c in ipairs(char:GetChildren()) do watchClothing(c) end
	jerseyConns[#jerseyConns+1] = char.ChildAdded:Connect(watchClothing)
end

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
	if mag > 0.001 then lx,lz = lx/mag,lz/mag else lx,lz = 0,-1 end
	local Interact = ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit.Services.BallService.RF.Interact
	pcall(function()
		Interact:InvokeServer({
			Charge=1, Move="Spike", SpecialCharge=0,
			TiltDirection=Vector3.yAxis,
			LookVector=vector.create(lx,0,lz),
			MoveDirection=vector.zero,
			ClientCanRunSpecial=false, From="Client",
			Timestamp=workspace:GetServerTimeNow(),
			BallId=ballId, CustomClient={}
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
	MainBtn.Size = UDim2.new(0,150,0,48)
	MainBtn.Position = UDim2.new(0.5,-75,0.75,0)
	MainBtn.BackgroundColor3 = Color3.fromRGB(200,40,70)
	MainBtn.BorderSizePixel = 0
	MainBtn.Active = true
	MainBtn.Parent = silentSpikeGui
	Instance.new("UICorner", MainBtn).CornerRadius = UDim.new(0,10)
	local Btn = Instance.new("TextButton")
	Btn.Size = UDim2.new(1,0,1,0)
	Btn.BackgroundTransparency = 1
	Btn.Text = "SPIKE BALL"
	Btn.TextColor3 = Color3.fromRGB(255,255,255)
	Btn.Font = Enum.Font.GothamBold
	Btn.TextSize = 16
	Btn.Parent = MainBtn
	Btn.MouseButton1Click:Connect(doSilentSpike)
	local dragging=false; local dragInput,dragStart,startPos
	local function update(input)
		local delta = input.Position - dragStart
		MainBtn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset+delta.X, startPos.Y.Scale, startPos.Y.Offset+delta.Y)
	end
	MainBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging=true; dragStart=input.Position; startPos=MainBtn.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging=false end
			end)
		end
	end)
	MainBtn.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput=input
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then update(input) end
	end)
end

local function destroySilentSpikeButton()
	if silentSpikeGui then silentSpikeGui:Destroy(); silentSpikeGui=nil end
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
						ball.Name="Ball.001"; ball.Shape=Enum.PartType.Ball
						ball.Size=Vector3.new(2,2,2)*scale
						ball.CFrame=base.CFrame; ball.Anchored=true
						ball.CanCollide=false; ball.Material=Enum.Material.Plastic
						ball.Color=Color3.fromRGB(80,255,120); ball.Parent=model
					end
				else
					ball.Size = Vector3.new(2,2,2)*scale
				end
				if ball then ball.Transparency = hitboxVisible and 0.85 or 1 end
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
		if hitboxConn then hitboxConn:Disconnect(); hitboxConn=nil end
		for _, model in ipairs(Workspace:GetChildren()) do
			if model:IsA("Model") and model.Name:match("^CLIENT_BALL_") then
				local b = model:FindFirstChild("Ball.001")
				if b then b:Destroy() end
			end
		end
	end
end

-- ===================== AIM SET =====================
local function aimSetCandidates()
	local list, team = {}, LP.Team
	if not team then return list end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and p.Team == team then
			local c = p.Character
			local hrp = c and c:FindFirstChild("HumanoidRootPart")
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then list[#list+1] = {player = p, root = hrp} end
		end
	end
	return list
end

local function aimSetOptions()
	local names, team = {}, LP.Team
	if team then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP and p.Team == team then names[#names+1] = p.Name end
		end
	end
	table.sort(names)
	local out = {"Nearest", "Farthest", "Random"}
	for _, n in ipairs(names) do out[#out+1] = n end
	return out
end

-- flat direction from you to the chosen teammate, nil when there is nobody to aim at
local function aimSetDirection()
	local char = LP.Character
	local me = char and char:FindFirstChild("HumanoidRootPart")
	if not me then return nil end
	local list, pick = aimSetCandidates(), nil
	if aimSetTarget == "Random" then
		if #list > 0 then pick = list[math.random(#list)] end
	elseif aimSetTarget == "Nearest" then
		local best = math.huge
		for _, c in ipairs(list) do
			local d = (c.root.Position - me.Position).Magnitude
			if d < best then best, pick = d, c end
		end
	elseif aimSetTarget == "Farthest" then
		local best = -1
		for _, c in ipairs(list) do
			local d = (c.root.Position - me.Position).Magnitude
			if d > best then best, pick = d, c end
		end
	else
		for _, c in ipairs(list) do
			if c.player.Name == aimSetTarget then pick = c; break end
		end
	end
	if not pick then return nil end
	local d = pick.root.Position - me.Position
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude < 0.01 then return nil end
	return flat.Unit
end

-- the game may send Luau `vector`s; hand back the same type it gave us
local function likeVec(sample, x, y, z)
	if typeof(sample) == "vector" and vector and vector.create then return vector.create(x, y, z) end
	return Vector3.new(x, y, z)
end

-- ===================== MAX SERVE / SPIKE / AIM SET (one shared namecall hook) =====================
local function setupMaxHook()
	if maxHook then return end
	maxHook = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		local args = {...}
		if method == "InvokeServer" then
			local name = tostring(self.Name)
			if maxServeEnabled and name == "Serve" then
				if typeof(args[2]) == "number" then args[2] = 999 end
				return maxHook(self, unpack(args))
			end
			if name == "Interact" and typeof(args[1]) == "table" then
				local data = args[1]
				if maxSpikeEnabled and data.Move == "Spike" then
					-- ADD the boost on top of whatever charge the game sent
					local add = maxSpikeBonus / 100
					data.Charge        = math.clamp((tonumber(data.Charge) or 0) + add, 0, MAX_CHARGE)
					data.SpecialCharge = math.clamp((tonumber(data.SpecialCharge) or 0) + add, 0, MAX_CHARGE)
				end
				-- NOTHING in here may call a Roblox method (:GetPlayers, :FindFirstChild ...): every
				-- one re-enters this hook and overwrites getnamecallmethod, so the real InvokeServer
				-- below would run as the wrong method and the set would never leave. aimSetDir is
				-- prepared on Heartbeat instead.
				local dir = aimSetDir
				if aimSetEnabled and dir and data.Move == "JumpSet" then
					data.LookVector    = likeVec(data.LookVector, dir.X, 0, dir.Z)
					data.TiltDirection = likeVec(data.TiltDirection, dir.X, 1, dir.Z)
					data.MoveDirection = likeVec(data.MoveDirection, 0, 0, 0)
				end
				return maxHook(self, unpack(args))
			end
		end
		return maxHook(self, ...)
	end))
end

local function setMaxServe(state) maxServeEnabled=state; if state then setupMaxHook() end end
local function setMaxSpike(state) maxSpikeEnabled=state; if state then setupMaxHook() end end

-- ===================== DESYNC =====================
local function applyDesync(state)
	pcall(function() setfflag("PhysicsSenderMaxBandwidthBps", state and "1" or "999999") end)
end

local function onJump()
	if not asyncDesyncEnabled then return end
	local now = tick()
	if now - lastDesync < 0.40 then return end
	lastDesync = now; applyDesync(true)
	task.delay(desyncDuration, function() applyDesync(false) end)
end

local function setupDesync(char)
	if desyncConn then desyncConn:Disconnect() end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then desyncConn = hum.Jumping:Connect(onJump) end
end

-- ===================== SHIFTLOCK =====================
local function setupShiftlock(char)
	if facingConn then facingConn:Disconnect() end
	local hum = char:WaitForChild("Humanoid", 3)
	local root = char:WaitForChild("HumanoidRootPart", 3)
	if not hum or not root then return end
	facingConn = RunService.RenderStepped:Connect(function()
		if not shiftlockEnabled or not root.Parent then return end
		if tick() < facingUntil then
			local look = Camera.CFrame.LookVector
			local flat = Vector3.new(look.X,0,look.Z)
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
local TILT_STYLES = {"rintaro", "kijo"} -- rintaro = sanju

local function usesTilt(player)
	local s = string.lower(tostring(player:GetAttribute("Gameplay_Style") or ""))
	for _, name in ipairs(TILT_STYLES) do
		if s:find(name, 1, true) then return true end -- also catches Kijo2 etc.
	end
	return false
end

local function getTiltAmount(root, hum)
	if not root then return 0 end
	local vel = root.AssemblyLinearVelocity
	local flatVel = Vector3.new(vel.X, 0, vel.Z)
	if flatVel.Magnitude < 2 then return 0 end -- standing / jitter
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.1 then return 0 end
	flatLook = flatLook.Unit
	local right = Vector3.new(flatLook.Z, 0, -flatLook.X)
	return math.clamp(flatVel.Unit:Dot(right) * 1.6, -1, 1)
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
					local a0 = Instance.new("Attachment"); a0.Parent = Workspace.Terrain
					local a1 = Instance.new("Attachment"); a1.Parent = Workspace.Terrain
					local beam = Instance.new("Beam")
					beam.Attachment0=a0; beam.Attachment1=a1
					beam.Width0=0.45; beam.Width1=0.45
					beam.FaceCamera=true; beam.LightEmission=0.4
					beam.Parent = Workspace.Terrain
					data = {Beam=beam, A0=a0, A1=a1}; espBeams[player] = data
				end
				local look = root.CFrame.LookVector
				local dir = Vector3.new(look.X,0,look.Z)
				if dir.Magnitude < 0.05 then dir=Vector3.new(0,0,-1) else dir=dir.Unit end
				local state = hum:GetState()
				local inAir = state==Enum.HumanoidStateType.Jumping or state==Enum.HumanoidStateType.Freefall
				local tilt = getTiltAmount(root, hum)
				if usesTilt(player) and inAir and math.abs(tilt) > 0.22 then
					local angle = math.rad(-tilt*13)
					local cos,sin = math.cos(angle),math.sin(angle)
					dir = Vector3.new(dir.X*cos-dir.Z*sin, 0, dir.X*sin+dir.Z*cos).Unit
					data.Beam.Color = ColorSequence.new(Color3.fromRGB(0,140,255))
				else
					data.Beam.Color = ColorSequence.new(Color3.fromRGB(200,30,30))
				end
				data.A0.WorldPosition = root.Position + dir*0.7
				data.A1.WorldPosition = root.Position + dir*60
			end
		end
	end
	for player, data in pairs(espBeams) do
		if not player.Parent then
			pcall(function() data.Beam:Destroy(); data.A0:Destroy(); data.A1:Destroy() end)
			espBeams[player] = nil
		end
	end
end)

-- ===================== ONYX UI =====================
local success, OnyxUI = pcall(function()
	return loadstring(game:HttpGet("https://raw.githubusercontent.com/onyxuilibrary/onyx-ui/main/source.lua"))()
end)

if not success or not OnyxUI then
	warn("[JOSSEPOPSIER] Failed to load OnyxUI")
	return
end

local Window = OnyxUI:CreateWindow({
	name        = "JOSSEPOPSIER",
	subtitle    = "Volleyball Legends",
	toggleKey   = Enum.KeyCode.RightShift,
	mobile      = UserInputService.TouchEnabled or not UserInputService.KeyboardEnabled,
	configuration = { fileName="JOSSEPOPSIER", autoSave=false, autoLoad=false }
})

if Window._gui then
	Window._gui.Name = "JOSSEPOPSIER"
	Window._gui.ResetOnSpawn = false
	Window._gui.Parent = PG
end

-- remembers every toggle / slider / dropdown between executions
local HttpService = game:GetService("HttpService")
local STATE_FILE = "JOSSEPOPSIER_state.json"
local saved, unloading = {}, false
pcall(function() saved = HttpService:JSONDecode(readfile(STATE_FILE)) end)
if type(saved) ~= "table" then saved = {} end

local restoreValues, restoreToggles = {}, {}

local function remember(key, v)
	if unloading then return end
	saved[key] = v
	pcall(function() writefile(STATE_FILE, HttpService:JSONEncode(saved)) end)
end

local function keep(section, kind, cfg)
	local key, cb = cfg.name, cfg.callback
	if saved[key] ~= nil then
		cfg.value = saved[key]
		local list = kind == "Toggle" and restoreToggles or restoreValues
		list[#list+1] = function() cb(saved[key]) end
	end
	cfg.callback = function(v) remember(key, v); cb(v) end
	return section["Create" .. kind](section, cfg)
end

-- slider + typed number box, kept in sync both ways.
-- typing a number goes through slider:Set, so it snaps to the step and clamps to the range.
local function CreateTypedSlider(section, cfg, apply)
	local input
	if saved[cfg.name] ~= nil then
		cfg.value = saved[cfg.name]
		restoreValues[#restoreValues+1] = function() apply(cfg.value) end
	end
	local slider = section:CreateSlider({
		name = cfg.name, range = cfg.range, value = cfg.value,
		increment = cfg.increment, suffix = cfg.suffix or "",
		callback = function(v)
			remember(cfg.name, v)
			apply(v)
			if input then input:Set(tostring(v), true) end
		end
	})
	input = section:CreateInput({
		name = cfg.name .. " (type)", numeric = true,
		value = tostring(cfg.value), placeholder = "type a number",
		callback = function(text)
			local n = tonumber(text)
			if n then slider:Set(n) end
		end
	})
	return slider, input
end

-- ===== MAIN TAB =====
local MainTab = Window:CreateTab({ name = "Main" })

local HitboxSection = MainTab:CreateSection({ name = "Hitbox", side = "left" })
keep(HitboxSection, "Toggle", {
	name = "Hitbox Extender", value = hitboxEnabled,
	callback = function(v) toggleHitbox(v) end
})
CreateTypedSlider(HitboxSection, {
	name = "Hitbox Size", range = {1,8}, value = hitboxSize, increment = 0.05,
}, function(v)
	hitboxSize = v
	if hitboxEnabled then updateHitboxes(v) end
end)

local SpikeSection = MainTab:CreateSection({ name = "Spike / Serve", side = "right" })
keep(SpikeSection, "Toggle", {
	name = "Max Serve", value = maxServeEnabled,
	callback = function(v) setMaxServe(v) end
})
keep(SpikeSection, "Toggle", {
	name = "TSH Spike Boost (adds)", value = maxSpikeEnabled,
	callback = function(v) setMaxSpike(v) end
})
CreateTypedSlider(SpikeSection, {
	name = "Spike Boost", range = {0,100}, value = maxSpikeBonus, increment = 1, suffix = "%",
}, function(v) maxSpikeBonus = v end)
keep(SpikeSection, "Toggle", {
	name = "Silent Spike Button", value = silentSpikeEnabled,
	callback = function(v)
		silentSpikeEnabled = v
		if v then createSilentSpikeButton() else destroySilentSpikeButton() end
	end
})

local AimSection = MainTab:CreateSection({ name = "Aim Set", side = "left" })
keep(AimSection, "Toggle", {
	name = "Aim Set", value = aimSetEnabled,
	callback = function(v)
		aimSetEnabled = v
		if v then
			setupMaxHook()
			if not aimSetBeat then
				aimSetBeat = RunService.Heartbeat:Connect(function() aimSetDir = aimSetDirection() end)
			end
		else
			if aimSetBeat then aimSetBeat:Disconnect(); aimSetBeat = nil end
			aimSetDir = nil
		end
	end
})
local aimSetDropdown = keep(AimSection, "Dropdown", {
	name = "Aim Set Target", options = aimSetOptions(), value = aimSetTarget,
	callback = function(v)
		-- a list refresh re-fires this with the first entry; ignore that
		if v and os.clock() > aimSetIgnoreUntil then aimSetTarget = v end
	end
})

local aimSetShown = table.concat(aimSetOptions(), "|")
local function refreshAimSetList(force)
	local options = aimSetOptions()
	local joined = table.concat(options, "|")
	if joined == aimSetShown and force ~= true then return end -- nothing changed, leave the pick alone
	aimSetShown = joined
	aimSetIgnoreUntil = os.clock() + 0.5
	pcall(function() aimSetDropdown:Refresh(options) end)
	pcall(function() aimSetDropdown:Set(aimSetTarget, true) end) -- keep the shown pick
	aimSetIgnoreUntil = os.clock() + 0.5
end
AimSection:CreateButton({ name = "Refresh Teammates", callback = function() refreshAimSetList(true) end })

local function watchTeam(p)
	aimSetConns[#aimSetConns+1] = p:GetPropertyChangedSignal("Team"):Connect(function() task.defer(refreshAimSetList) end)
end
for _, p in ipairs(Players:GetPlayers()) do watchTeam(p) end
aimSetConns[#aimSetConns+1] = Players.PlayerAdded:Connect(function(p) watchTeam(p); task.defer(refreshAimSetList) end)
aimSetConns[#aimSetConns+1] = Players.PlayerRemoving:Connect(function() task.defer(refreshAimSetList) end)

-- ===== CHARACTER TAB =====
local CharTab = Window:CreateTab({ name = "Character" })

local MoveSection = CharTab:CreateSection({ name = "Movement", side = "left" })
keep(MoveSection, "Toggle", {
	name = "Auto Shiftlock", value = shiftlockEnabled,
	callback = function(v)
		shiftlockEnabled = v
		if v and LP.Character then setupShiftlock(LP.Character) end
	end
})
keep(MoveSection, "Toggle", {
	name = "Desync", value = asyncDesyncEnabled,
	callback = function(v)
		asyncDesyncEnabled = v
		if v and LP.Character then setupDesync(LP.Character) end
	end
})
CreateTypedSlider(MoveSection, {
	name = "Desync Duration", range = {0.05,1.00}, value = desyncDuration, increment = 0.01, suffix = "s",
}, function(v) desyncDuration = v end)

local WarnSection = CharTab:CreateSection({ name = "Warning", side = "right" })
WarnSection:CreateLabel("Recommended: 0.15")
WarnSection:CreateLabel("Higher values look obvious")
WarnSection:CreateLabel("and raise ban risk")

-- ===== VISUALS TAB =====
local VisTab = Window:CreateTab({ name = "Visuals" })

local EspSection = VisTab:CreateSection({ name = "ESP", side = "left" })
keep(EspSection, "Toggle", {
	name = "Hitbox ESP", value = hitboxVisible,
	callback = function(v) hitboxVisible=v; updateHitboxes(hitboxSize) end
})
keep(EspSection, "Toggle", {
	name = "Direction ESP", value = espEnabled,
	callback = function(v) espEnabled=v; if not v then clearESP() end end
})

-- ===== BALL CHANGER =====
local BallSection = VisTab:CreateSection({ name = "Ball Changer", side = "left" })

local ballList = getBallList()

keep(BallSection, "Toggle", {
	name = "Ball Changer", value = false,
	callback = function(v)
		ballEnabled = v
		refreshAllBalls()
	end
})

local ballDropdown = keep(BallSection, "Dropdown", {
	name    = "Ball Skin",
	options = ballList,
	value   = ballList[1] or "ClassicBall",
	callback = function(v)
		if v then
			ballSkin = v
			if ballEnabled then refreshAllBalls() end
		end
	end
})

BallSection:CreateButton({
	name = "Refresh Ball List",
	callback = function()
		local newList = getBallList()
		ballDropdown:Refresh(newList)
	end
})

-- ===== JERSEY CHANGER =====
local JerseySection = VisTab:CreateSection({ name = "Jersey Changer", side = "left" })

local jerseyList = getJerseyList()

keep(JerseySection, "Toggle", {
	name = "Jersey Changer", value = false,
	callback = function(v)
		jerseyEnabled = v
		setupJersey(LP.Character)
	end
})

local jerseyDropdown = keep(JerseySection, "Dropdown", {
	name    = "Jersey",
	options = jerseyList,
	value   = table.find(jerseyList, jerseySkin) and jerseySkin or jerseyList[1],
	callback = function(v)
		if v then
			jerseySkin = v
			setupJersey(LP.Character)
		end
	end
})

keep(JerseySection, "Dropdown", {
	name    = "Jersey Color",
	options = {"Black Team", "Orange Team", "Purple Team", "Red Team", "White Team"},
	value   = jerseyColor,
	callback = function(v)
		if v then
			jerseyColor = v
			setupJersey(LP.Character)
		end
	end
})

JerseySection:CreateButton({
	name = "Refresh Jersey List",
	callback = function()
		jerseyDropdown:Refresh(getJerseyList())
	end
})

-- ===== PLAYER CARD CHANGER =====
local CardSection = VisTab:CreateSection({ name = "Player Card", side = "right" })

local cardList = getCardList()

keep(CardSection, "Toggle", {
	name = "Card Changer", value = false,
	callback = function(v)
		cardEnabled = v
		if v then setupCardHook() else teardownCardHook() end
	end
})

local cardDropdown = keep(CardSection, "Dropdown", {
	name    = "Card Skin",
	options = cardList,
	value   = cardList[1] or "UltimateChampionPlayerCard",
	callback = function(v)
		if v then cardSkin = v end
	end
})

CardSection:CreateButton({
	name = "Preview Card",
	callback = function() fireCard() end
})

CardSection:CreateButton({
	name = "Refresh Card List",
	callback = function()
		local newList = getCardList()
		cardDropdown:Refresh(newList)
	end
})

-- ===== SCORE EFFECT CHANGER =====
local EffectSection = VisTab:CreateSection({ name = "Score Effect", side = "right" })

local effectList = getEffectList()

keep(EffectSection, "Toggle", {
	name = "Effect Changer", value = false,
	callback = function(v)
		effectEnabled = v
		if v then setupEffectHook() else teardownEffectHook() end
	end
})

local effectDropdown = keep(EffectSection, "Dropdown", {
	name    = "Score Effect",
	options = effectList,
	value   = effectList[1] or "SupernovaScoreEffect",
	callback = function(v)
		if v then effectSkin = v end
	end
})

keep(EffectSection, "Toggle", {
	name = "Anti Effect Physics", value = antiPhysicsEnabled,
	callback = function(v)
		antiPhysicsEnabled = v
		setupAntiPhysics(LP.Character)
	end
})

EffectSection:CreateButton({
	name = "Refresh Effect List",
	callback = function()
		local newList = getEffectList()
		effectDropdown:Refresh(newList)
	end
})

-- ===== INFO / UNLOAD =====
local function unload()
	unloading = true
	maxServeEnabled, maxSpikeEnabled, aimSetEnabled = false, false, false
	for _, c in ipairs(aimSetConns) do c:Disconnect() end
	if aimSetBeat then aimSetBeat:Disconnect(); aimSetBeat = nil end
	aimSetDir = nil
	shiftlockEnabled, asyncDesyncEnabled = false, false
	espEnabled, ballEnabled, cardEnabled, effectEnabled, jerseyEnabled = false, false, false, false, false
	if Window.Unload then pcall(Window.Unload, Window) end
	destroySilentSpikeButton()
	clearESP()
	toggleHitbox(false)
	teardownCardHook()
	teardownEffectHook()
	antiPhysicsEnabled = false
	teardownAntiPhysics()
	teardownJersey()
	refreshAllBalls()
	if facingConn then facingConn:Disconnect() end
	if desyncConn then desyncConn:Disconnect() end
end
G.JOSS_UNLOAD = unload

local InfoSection = VisTab:CreateSection({ name = "Info", side = "left" })
InfoSection:CreateLabel("Menu key: Right Shift")
InfoSection:CreateLabel("Drag silent spike button")
InfoSection:CreateButton({ name = "Unload", callback = unload })

-- re-apply saved settings: values first, so toggles start with the right skins
for _, f in ipairs(restoreValues) do task.spawn(f) end
for _, f in ipairs(restoreToggles) do task.spawn(f) end

-- Character added
LP.CharacterAdded:Connect(function(char)
	task.wait(0.35)
	if shiftlockEnabled then setupShiftlock(char) end
	if asyncDesyncEnabled then setupDesync(char) end
	if antiPhysicsEnabled then setupAntiPhysics(char) end
	if jerseyEnabled then setupJersey(char) end
	if cardEnabled then
		task.wait(1); teardownCardHook(); setupCardHook()
	end
end)

print("JOSSEPOPSIER loaded — Ball/Card/Effect changers active")
