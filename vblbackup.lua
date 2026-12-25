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
local espRange   = true  -- thin lines for how far a last-second tilt switch could swing
local espSelf    = false -- draw the line on yourself to check it against what the game does

local facingUntil = 0
local faceTime    = 0.05
local facingConn  = nil
local shiftStateConn = nil
-- Dash Cancel: the dash release is the StyleService.RF.RequestSpecialCallback call (spy log); jump right then
local dashCancel = {enabled = false, delay = 0, firedAt = nil, beat = nil}
local noAirTurnEnabled = false -- hold your take-off heading even with Roblox's own shift lock on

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

-- Same trick as the effect changer: mute the game's OnFlashCard handlers and call them ourselves with
-- your card id swapped, so the game draws YOUR pick instead of patching its UI afterwards.
local cardGame = {} -- [game handler] = its disabled connection
local cardBeat = nil
local CARD_DEBUG = true -- prints one line per card event so a miss is visible in F9

local function isMe(v)
	return v == LP or v == LP.UserId or (typeof(v) == "string" and v == LP.Name)
end

local function teardownCardHook()
	if cardConn then cardConn:Disconnect(); cardConn = nil end
	if cardBeat then cardBeat:Disconnect(); cardBeat = nil end
	for _, c in pairs(cardGame) do pcall(function() c:Enable() end) end
	table.clear(cardGame)
	cardFiredFor = nil
end

local function setupCardHook()
	teardownCardHook()
	if not getconnections then warn("[JOSSEPOPSIER] card changer needs getconnections") return end
	local ok, flash = pcall(function()
		return ReplicatedStorage.Packages._Index["sleitnick_knit@1.7.0"].knit
			.Services.PlayerCardService.RE.OnFlashCard
	end)
	if not ok or not flash then return end

	local function forward(...)
		local args = table.pack(...)
		local data = args[1]
		local mine = type(data) == "table" and isMe(data.Player)
		if CARD_DEBUG then
			print("[card]", type(data) == "table" and tostring(data.Player) or typeof(data),
				type(data) == "table" and tostring(data.PlayerCardItemId) or "", "mine=" .. tostring(mine))
		end
		if cardEnabled and mine then
			local copy = {}
			for k, v in pairs(data) do copy[k] = v end
			copy.PlayerCardItemId = cardSkin
			args[1] = copy
		end
		for fn in pairs(cardGame) do
			task.spawn(function(...)
				if setthreadidentity then setthreadidentity(2) end
				fn(...)
			end, table.unpack(args, 1, args.n))
		end
	end

	local function sweep()
		local live = {}
		for _, c in ipairs(getconnections(flash.OnClientEvent)) do
			local fn = c.Function
			if type(fn) == "function" and fn ~= forward and (cardGame[fn] or c.Enabled ~= false) then
				live[fn] = c
				pcall(function() c:Disable() end)
			end
		end
		cardGame = live
	end

	sweep()
	cardConn = flash.OnClientEvent:Connect(forward)
	local last = os.clock()
	cardBeat = RunService.Heartbeat:Connect(function()
		if os.clock() - last > 1 then last = os.clock(); sweep() end
	end)
end

-- effects that moved, slowed or ragdolled the character in the 198-effect log
local AFFECTS = {}
for name in ([[BallPortal BananaSlip BlackHole BlueHeart ChocolateBeam EasterBeam EverybodyDance
	FallingAcorn Fountain GiantTongue GoldCoinPop GreenEnergy KrakenPull Laughing MadBull
	PlayerBubble Plushie PotExplosion SixSeven2 Supernova TimeStopper TimeStopperEaster
	Trampoline WatermelonSmash]]):gmatch("%S+") do
	AFFECTS[name .. "ScoreEffect"] = true
end

-- ---- score effect changer ----
local effectEnabled   = false
local effectSkin      = "SupernovaScoreEffect"
local effectConns     = {}
local effectGame      = {} -- [game handler] = its disabled connection

-- Ultra Fast Mode (the game's own setting, attribute Settings_UltraFastMode) makes the client skip an
-- effect almost entirely: ~3 objects instead of 60+, and no movers, slow or ragdoll (debug log).
-- Harmful effects get a short Ultra burst; everything else keeps its visuals.
local ULTRA_ATTR = "Settings_UltraFastMode"
local ultraSkipEnabled = false
local ultraToken, ultraBase = 0, nil

local function restoreUltra()
	if ultraBase ~= nil then
		LP:SetAttribute(ULTRA_ATTR, ultraBase)
		ultraBase = nil
	end
end

local function ultraBurst()
	local flipped = false
	if ultraBase == nil then
		local current = LP:GetAttribute(ULTRA_ATTR)
		if current == true then return end -- you already run Ultra Fast Mode
		ultraBase, flipped = current or false, true
	end
	LP:SetAttribute(ULTRA_ATTR, true)
	ultraToken += 1
	local token = ultraToken
	task.delay(1.2, function() if token == ultraToken then restoreUltra() end end)
	if flipped then task.wait(0.3) end -- the game reads the setting a moment after the attribute changes
end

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
	restoreUltra()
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
		local mine = typeof(hitter) == "Instance" and hitter.Name == LP.Name
		if effectEnabled and args[3] == false and mine then
			if effectSkin == "GroundHit1" then args[2], args[5] = false, nil
			elseif effectSkin == "GroundHit2" then args[2], args[5] = true, nil
			else args[5] = effectSkin end
		end
		-- a harmful effect: skip it with a short Ultra burst (only your Effect Changer pick keeps its visuals)
		if ultraSkipEnabled and args[3] == false and not (mine and effectEnabled) and AFFECTS[args[5]] then ultraBurst() end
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
local LOCK_TIME  = 6
-- effects that cut your walk speed; only these get the speed restore, so a Kazana charge's own slow stays
local SPEED_HITS = {TimeStopperScoreEffect = true, TimeStopperEasterScoreEffect = true,
	KrakenPullScoreEffect = true, LaughingScoreEffect = true}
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
	local jumpUntil, flingUntil, slowAt, speedGuardUntil = 0, 0, 0, 0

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
			if SPEED_HITS[name] then speedGuardUntil = os.clock() + 3.5 end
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
			safeCF = root.CFrame
			if hum.WalkSpeed >= 16 then normalSpeed = hum.WalkSpeed end -- a charge's slow walk isn't "normal"
			return
		end
		hum.PlatformStand = false
		-- (AutoRotate is left alone on purpose: the game turns it off in the air, forcing it on let you turn)
		if os.clock() < speedGuardUntil and hum.WalkSpeed < normalSpeed then hum.WalkSpeed = normalSpeed end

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
			if dashCancel.enabled and name == "RequestSpecialCallback" then
				dashCancel.firedAt = os.clock() -- just a timestamp, the jump happens on Heartbeat
			end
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

-- ===================== DASH CANCEL =====================
local function dashCancelJump()
	local char = LP.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	if hum.FloorMaterial == Enum.Material.Air then return end -- already in the air, nothing to cancel
	-- the game's own jump path first (it sends the Jump remotes), plain Humanoid jump as the fallback
	local jumped = pcall(function()
		require(ReplicatedStorage.Packages.Knit).GetController("GameController"):PerformJump()
	end)
	if not jumped then
		hum.Jump = true
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end

local function setDashCancel(on)
	dashCancel.enabled = on
	if on then
		setupMaxHook() -- the shared namecall hook; defined below, called at runtime
		if not dashCancel.beat then
			dashCancel.beat = RunService.Heartbeat:Connect(function()
				local t = dashCancel.firedAt
				if t and os.clock() - t >= dashCancel.delay then
					dashCancel.firedAt = nil
					dashCancelJump()
				end
			end)
		end
	else
		if dashCancel.beat then dashCancel.beat:Disconnect(); dashCancel.beat = nil end
		dashCancel.firedAt = nil
	end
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
-- Auto Shiftlock: face the camera ONCE at take-off. No Air Turn: keep whatever heading you took off with
-- (this also beats Roblox's own shift lock, which turns you mid-air). Either way the heading is held
-- until you land: no turning in the air.
local function setupShiftlock(char)
	if facingConn then facingConn:Disconnect(); facingConn = nil end
	if shiftStateConn then shiftStateConn:Disconnect(); shiftStateConn = nil end
	local hum = char:WaitForChild("Humanoid", 3)
	local root = char:WaitForChild("HumanoidRootPart", 3)
	if not hum or not root then return end

	local lockDir = nil   -- flat heading frozen at take-off
	local froze = false   -- we turned AutoRotate off, so we turn it back on

	local function release()
		lockDir = nil
		if froze then hum.AutoRotate = true; froze = false end
	end

	facingConn = RunService.RenderStepped:Connect(function()
		if not (shiftlockEnabled or noAirTurnEnabled) then
			if lockDir then release() end
			return
		end
		if lockDir and root.Parent then
			root.CFrame = CFrame.new(root.Position, root.Position + lockDir)
		end
	end)

	shiftStateConn = hum.StateChanged:Connect(function(_, new)
		if new ~= Enum.HumanoidStateType.Jumping and new ~= Enum.HumanoidStateType.Freefall then
			release() -- landed (or anything grounded): turning is yours again
			return
		end
		if (shiftlockEnabled or noAirTurnEnabled) and new == Enum.HumanoidStateType.Jumping then
			local look = shiftlockEnabled and Camera.CFrame.LookVector or root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.05 then
				lockDir = flat.Unit
				if hum.AutoRotate then hum.AutoRotate = false; froze = true end
			end
		end
	end)
end

-- ===================== CHARGE CAMERA FIX =====================
-- Logged: the finger holding a charge (Kazana) is an UNPROCESSED touch, so Roblox's camera sees two
-- fingers when you drag with the other hand and turns the drag into a pinch zoom. While charging this
-- adds the rotation of that second finger itself (sensitivity learned from your normal drags) and
-- freezes the zoom.
local camFixEnabled = false
local camFixConns   = {}
local camFixPatched = false
local camPix        = Vector2.zero -- pixels the camera finger moved since the last camera update
local camScale      = nil          -- radians per pixel, learned from one-finger drags
local chargeStart   = nil
local touchBorn     = {}           -- [touch] = when it started
local savedZoom     = nil
local CAMFIX_GAP    = 0.15         -- the camera finger starts at least this long after the charge press

local function isCharging()
	local c = LP.Character
	return camFixEnabled and c ~= nil and c:GetAttribute("IgnoreWalkAnimations") == true
end

local function freezeZoom(on)
	if on then
		if not savedZoom then
			savedZoom = {LP.CameraMinZoomDistance, LP.CameraMaxZoomDistance}
			local d = (Camera.CFrame.Position - Camera.Focus.Position).Magnitude
			LP.CameraMinZoomDistance, LP.CameraMaxZoomDistance = d, d
		end
	elseif savedZoom then
		LP.CameraMaxZoomDistance = savedZoom[2]
		LP.CameraMinZoomDistance = savedZoom[1]
		savedZoom = nil
	end
end

local function aliveTouches()
	local n = 0
	for _ in pairs(touchBorn) do n += 1 end
	return n
end

local function patchCameraInput()
	if camFixPatched then return true end
	local ok, CI = pcall(function()
		return require(LP:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")
			:WaitForChild("CameraModule"):WaitForChild("CameraInput"))
	end)
	if not ok or type(CI) ~= "table" or type(CI.getRotation) ~= "function" then return false end
	local orig = CI.getRotation
	CI.getRotation = function(...)
		local rot = orig(...)
		local px = camPix
		camPix = Vector2.zero
		if not camFixEnabled or typeof(rot) ~= "Vector2" then return rot end
		if isCharging() then
			-- the stock camera gives 0 here; add the second finger's drag ourselves
			if camScale and rot.Magnitude < 1e-4 and px.Magnitude > 0 then
				return rot + Vector2.new(px.X * camScale.X, px.Y * camScale.Y)
			end
		elseif px.Magnitude > 2 and rot.Magnitude > 1e-4 and aliveTouches() == 1 then
			-- learn the sign and size of a normal one-finger drag
			local sx, sy = camScale and camScale.X or 0, camScale and camScale.Y or 0
			if math.abs(px.X) > 1.5 then sx = sx == 0 and rot.X / px.X or sx + (rot.X / px.X - sx) * 0.2 end
			if math.abs(px.Y) > 1.5 then sy = sy == 0 and rot.Y / px.Y or sy + (rot.Y / px.Y - sy) * 0.2 end
			camScale = Vector2.new(sx, sy)
		end
		return rot
	end
	camFixPatched = true
	return true
end

local function stopCamFix()
	for _, c in ipairs(camFixConns) do c:Disconnect() end
	table.clear(camFixConns)
	table.clear(touchBorn)
	camPix, chargeStart = Vector2.zero, nil
	freezeZoom(false)
end

local function watchChargeChar(char)
	camFixConns[#camFixConns+1] = char:GetAttributeChangedSignal("IgnoreWalkAnimations"):Connect(function()
		if char:GetAttribute("IgnoreWalkAnimations") == true then
			chargeStart = os.clock()
			freezeZoom(true)
		else
			chargeStart = nil
			freezeZoom(false)
		end
	end)
end

local function startCamFix()
	stopCamFix()
	if not patchCameraInput() then warn("[JOSSEPOPSIER] camera fix: PlayerModule CameraInput not found") return end
	camFixConns[#camFixConns+1] = UserInputService.TouchStarted:Connect(function(input, processed)
		if not processed then touchBorn[input] = os.clock() end
	end)
	camFixConns[#camFixConns+1] = UserInputService.TouchEnded:Connect(function(input)
		touchBorn[input] = nil
	end)
	camFixConns[#camFixConns+1] = UserInputService.TouchMoved:Connect(function(input, processed)
		if processed then return end
		local born = touchBorn[input] or 0
		if chargeStart and born < chargeStart + CAMFIX_GAP then return end -- the charge finger itself
		camPix += Vector2.new(input.Delta.X, input.Delta.Y)
	end)
	if LP.Character then watchChargeChar(LP.Character) end
	camFixConns[#camFixConns+1] = LP.CharacterAdded:Connect(watchChargeChar)
end

-- ===================== DIRECTION ESP =====================
-- Logged: the game publishes the tilt a player STARTS the jump with as the attribute
-- Gameplay_TiltDirection (world-space, (0,1,0) = none). A tilt SWITCH is not published: the final
-- tilt only exists inside the spike's Interact call at contact. So the solid line is the last known
-- tilt, and the thin "range" lines show how far a switch could swing it either way.
-- Spike direction ~ facing + tilt * TILT_BASE * Multiplier_TiltPower * side factor.
-- FILL: TILT_BASE is the 0.3 the game's own tilt hack uses, tune it with "Direction ESP: Show Myself".
local TILT_BASE = 0.3
local TILT_PROFILES = {
	rintaro = {left = 1.0, right = 0.6}, -- Sanju: leans left harder than right
	kijo    = {left = 1.7, right = 1.6}, -- Kijo: much more tilt both ways
}

local function tiltProfile(player)
	local s = string.lower(tostring(player:GetAttribute("Gameplay_Style") or ""))
	for key, profile in pairs(TILT_PROFILES) do
		if s:find(key, 1, true) then return profile end -- also catches Kijo2 etc.
	end
	return nil
end

local function makeBeam(width, transparency)
	local a0 = Instance.new("Attachment"); a0.Parent = Workspace.Terrain
	local a1 = Instance.new("Attachment"); a1.Parent = Workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0; beam.Attachment1 = a1
	beam.Width0 = width; beam.Width1 = width
	beam.Transparency = NumberSequence.new(transparency)
	beam.FaceCamera = true; beam.LightEmission = 0.4
	beam.Parent = Workspace.Terrain
	return {Beam = beam, A0 = a0, A1 = a1}
end

local function placeBeam(b, root, dir, color, visible)
	b.Beam.Enabled = visible
	if not visible then return end
	b.Beam.Color = ColorSequence.new(color)
	b.A0.WorldPosition = root.Position + dir * 0.7
	b.A1.WorldPosition = root.Position + dir * 60
end

local function dropBeam(player)
	local data = espBeams[player]
	if data then
		for _, b in pairs(data) do
			pcall(function() b.Beam:Destroy(); b.A0:Destroy(); b.A1:Destroy() end)
		end
		espBeams[player] = nil
	end
end

local function clearESP()
	for player in pairs(espBeams) do dropBeam(player) end
end

RunService.RenderStepped:Connect(function()
	if not espEnabled then return end
	for _, player in ipairs(Players:GetPlayers()) do
		local skip
		if player == LP then skip = not espSelf else skip = player.Team == LP.Team end
		if skip then dropBeam(player); continue end

		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso"))
		if not (hum and hum.Health > 0 and root) then continue end

		local data = espBeams[player]
		if not data then
			data = {main = makeBeam(0.45, 0), left = makeBeam(0.18, 0.45), right = makeBeam(0.18, 0.45)}
			espBeams[player] = data
		end

		local look = root.CFrame.LookVector
		local dir = Vector3.new(look.X,0,look.Z)
		if dir.Magnitude < 0.05 then dir = Vector3.new(0,0,-1) else dir = dir.Unit end
		local leftVec = Vector3.new(dir.Z, 0, -dir.X) -- their left
		local state = hum:GetState()
		local inAir = state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall

		local color = player == LP and Color3.fromRGB(255,200,0) or Color3.fromRGB(200,30,30)
		local profile = tiltProfile(player) -- nil = no tilt style, line stays straight
		local power = tonumber(player:GetAttribute("Multiplier_TiltPower")) or 1
		local tilt = player:GetAttribute("Gameplay_TiltDirection")
		local mainDir = dir

		if profile and typeof(tilt) == "Vector3" then
			local tx, tz = tilt.X, tilt.Z
			if math.sqrt(tx*tx + tz*tz) > 0.1 then
				local side = tx * leftVec.X + tz * leftVec.Z -- > 0 = tilting to their left
				local factor = side >= 0 and profile.left or profile.right
				mainDir = (dir + Vector3.new(tx, 0, tz) * TILT_BASE * power * factor).Unit
				color = Color3.fromRGB(0,140,255)
			end
		end

		placeBeam(data.main, root, mainDir, color, true)

		-- how far a last-second switch could swing it, sideways extremes only
		local showRange = espRange and profile ~= nil and inAir
		local lDir = profile and (dir + leftVec * TILT_BASE * power * profile.left).Unit or dir
		local rDir = profile and (dir - leftVec * TILT_BASE * power * profile.right).Unit or dir
		placeBeam(data.left, root, lDir, Color3.fromRGB(255,150,0), showRange)
		placeBeam(data.right, root, rDir, Color3.fromRGB(255,150,0), showRange)
	end
	for player in pairs(espBeams) do
		if not player.Parent then dropBeam(player) end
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
	name = "Dash Cancel", value = dashCancel.enabled,
	callback = function(v) setDashCancel(v) end
})
CreateTypedSlider(MoveSection, {
	name = "Dash Cancel Delay", range = {0, 0.3}, value = dashCancel.delay, increment = 0.01, suffix = "s",
}, function(v) dashCancel.delay = v end)
keep(MoveSection, "Toggle", {
	name = "No Air Turn", value = noAirTurnEnabled,
	callback = function(v)
		noAirTurnEnabled = v
		if v and LP.Character then setupShiftlock(LP.Character) end
	end
})
keep(MoveSection, "Toggle", {
	name = "Charge Camera Fix", value = camFixEnabled,
	callback = function(v)
		camFixEnabled = v
		if v then startCamFix() else stopCamFix() end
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
keep(EspSection, "Toggle", {
	name = "Direction ESP: Tilt Range", value = espRange,
	callback = function(v) espRange = v end
})
keep(EspSection, "Toggle", {
	name = "Direction ESP: Show Myself", value = espSelf,
	callback = function(v) espSelf=v; if not v then dropBeam(LP) end end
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
		if effectEnabled or ultraSkipEnabled then setupEffectHook() else teardownEffectHook() end
	end
})
keep(EffectSection, "Toggle", {
	name = "Skip Harmful Effects (Ultra)", value = ultraSkipEnabled,
	callback = function(v)
		ultraSkipEnabled = v
		if effectEnabled or ultraSkipEnabled then setupEffectHook() else teardownEffectHook() end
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
	ultraSkipEnabled = false; restoreUltra()
	camFixEnabled = false; stopCamFix()
	setDashCancel(false)
	noAirTurnEnabled = false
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
	if shiftStateConn then shiftStateConn:Disconnect() end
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
	if shiftlockEnabled or noAirTurnEnabled then setupShiftlock(char) end
	if asyncDesyncEnabled then setupDesync(char) end
	if antiPhysicsEnabled then setupAntiPhysics(char) end
	if jerseyEnabled then setupJersey(char) end
	if cardEnabled then
		task.wait(1); teardownCardHook(); setupCardHook()
	end
end)

print("JOSSEPOPSIER loaded — Ball/Card/Effect changers active")
