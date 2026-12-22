-- UDebug v4.0.0 | universal Roblox debug / dump tool (Dex + SimpleSpy + state diff + watchers + tracer) | OnyxUI | Delta Mobile
-- Read-only: never fires a remote, never writes game state. "Copy as code" only produces text for YOUR script.
-- AC RISK: Remote Spy installs a __namecall hook (visible to metatable scans). Direct-call hook adds a hookfunction hook. Use an alt, turn spy off when done.
-- "Require" runs a module's init code. Separate section on purpose.

local CFG = {
    LIB_URLS = {
        "https://api.pastes.dev/ENhxCItTkl", -- Onyx UI 1.7.0 (same build the Noic script loads)
        "https://raw.githubusercontent.com/onyxuilibrary/onyx-ui/main/source.lua", -- from the lib header, not verified
    },
    LOG_MAX = 20000,     -- full buffer behind Copy/Save
    CONSOLE_LINES = 160, -- lines kept in the on-screen console (TextLabel size limit)
    HIT_CAP = 100,
    SPY_FREE = 25,       -- first N calls per remote logged, then every 50th (slider in Spy tab)
    SNAP_CAP = 40000,    -- max entries per snapshot
    WATCH_CAP = 300,     -- max watched instances
    HISTORY_MAX = 500,   -- spy calls kept for "copy as code"
}

local env = (getgenv and getgenv()) or _G
if type(env.UDebugCleanup) == "function" then pcall(env.UDebugCleanup) end
env.UDebugCleanup = nil
env.UDebugTrace = false

local okMain, errMain = pcall(function()
    if not game:IsLoaded() then game.Loaded:Wait() end

    local Players = game:GetService("Players")
    local RS = game:GetService("ReplicatedStorage")
    local RF = game:GetService("ReplicatedFirst")
    local UIS = game:GetService("UserInputService")
    local LP = Players.LocalPlayer
    if not LP then error("LocalPlayer is nil") end

    local t0 = os.clock()
    local threads, conns = {}, {}
    local logBuf, pending = {}, {}
    local ycount = 0
    local spyOn, deep = false, false
    local counts, ignore, onlySet, hooked, totals = {}, {}, {}, {}, {}
    local history, callId, spyStart, spyDir = {}, 0, 0, "Both"
    local snapBase, snapLast, trackInst = nil, nil, false
    local watchLast, watchCounts, watchCount, watchDesc, watchKids = {}, {}, 0, false, true
    local vals = { path = "", find = "", kw = "", ignore = "", only = "", dignore = "", wprops = "", callid = "", mignore = "" }
    local schema, lastSig, lastClick = {}, {}, nil
    local modWatches, modInterval, modIgnore = {}, 1, {}
    local useFnHook = false
    local chunkCursor, chunkSize = 1, 600
    local ui = {}
    local busy = false

    local function addConn(group, c)
        conns[group] = conns[group] or {}
        table.insert(conns[group], c)
    end
    local function clearConns(group)
        local g = conns[group]
        if g then for _, c in ipairs(g) do pcall(function() c:Disconnect() end) end end
        conns[group] = nil
    end

    ------------------------------------------------------------------
    -- log (full buffer for Copy/Save, batched pushes into the Onyx console)
    ------------------------------------------------------------------
    local function log(s)
        s = tostring(s)
        if #s > 2000 then s = s:sub(1, 2000) .. "...[trunc]" end
        logBuf[#logBuf + 1] = s
        if #logBuf > CFG.LOG_MAX then table.remove(logBuf, 1) end
        pending[#pending + 1] = #s > 400 and (s:sub(1, 400) .. "...") or s
        if #pending > 2000 then table.remove(pending, 1) end
    end
    local function hdr(title) log("\n===== " .. title .. " =====") end
    local function yieldMaybe()
        ycount = ycount + 1
        if ycount % 150 == 0 then task.wait() end -- yield every 150 items so a big dump never freezes the phone
    end
    local function toast(title, sub)
        pcall(function() ui.win:Toast({ title = title, subtitle = sub, duration = 2 }) end)
    end

    ------------------------------------------------------------------
    -- display serializer (for the log)
    ------------------------------------------------------------------
    local function P(inst)
        local ok, s = pcall(function() return inst:GetFullName() end)
        return ok and s or tostring(inst)
    end

    local function ser(v, d, seen)
        d = d or 0
        local t = typeof(v)
        if t == "string" then
            local s = v:gsub("[\r\n]", " ")
            if #s > 120 then s = s:sub(1, 120) .. "..." end
            return '"' .. s .. '"'
        elseif t == "number" or t == "boolean" or t == "nil" then
            return tostring(v)
        elseif t == "Instance" then
            return "<" .. v.ClassName .. " " .. P(v) .. ">"
        elseif t == "Vector3" then
            return string.format("V3(%.2f,%.2f,%.2f)", v.X, v.Y, v.Z)
        elseif t == "Vector2" then
            return string.format("V2(%.2f,%.2f)", v.X, v.Y)
        elseif t == "CFrame" then
            return string.format("CF(%.2f,%.2f,%.2f)", v.X, v.Y, v.Z)
        elseif t == "Color3" then
            return string.format("C3(%d,%d,%d)", v.R * 255, v.G * 255, v.B * 255)
        elseif t == "table" then
            seen = seen or {}
            if d >= 3 or seen[v] then return "{...}" end
            seen[v] = true
            local out, n = {}, 0
            if #v > 0 then
                for i = 1, #v do
                    n = n + 1
                    if n > 25 then out[#out + 1] = "..."; break end
                    out[#out + 1] = ser(v[i], d + 1, seen)
                end
            else
                for k, val in pairs(v) do
                    n = n + 1
                    if n > 25 then out[#out + 1] = "..."; break end
                    out[#out + 1] = tostring(k) .. "=" .. ser(val, d + 1, seen)
                end
            end
            seen[v] = nil
            return "{" .. table.concat(out, ", ") .. "}"
        elseif t == "function" then
            return "function"
        end
        local ok, s = pcall(tostring, v)
        return ok and s or t
    end

    local function serArgs(pk)
        local out = {}
        for i = 1, pk.n do out[i] = ser(pk[i]) end
        return table.concat(out, ", ")
    end

    ------------------------------------------------------------------
    -- code serializer (runnable Lua for "copy as code")
    ------------------------------------------------------------------
    local function q(s) return string.format("%q", s) end

    local function num(n)
        if n ~= n then return "0/0" end
        if n == math.huge then return "math.huge" end
        if n == -math.huge then return "-math.huge" end
        if n == math.floor(n) and math.abs(n) < 1e15 then return string.format("%d", n) end
        local s = string.format("%.14g", n)
        if tonumber(s) ~= n then s = string.format("%.17g", n) end
        return s
    end

    local function instCode(inst)
        if inst == game then return "game" end
        local chain, cur = {}, inst
        while cur and cur ~= game do
            table.insert(chain, 1, cur)
            cur = cur.Parent
        end
        if cur ~= game then return "nil --[[" .. inst.ClassName .. " " .. inst.Name .. " not in DataModel]]" end
        local s = "game"
        for i, c in ipairs(chain) do
            if c == LP then
                s = 'game:GetService("Players").LocalPlayer'
            elseif i == 1 then
                local okS, svc = pcall(function() return game:GetService(c.ClassName) end)
                if okS and svc == c then
                    s = s .. ":GetService(" .. q(c.ClassName) .. ")"
                else
                    s = s .. ":WaitForChild(" .. q(c.Name) .. ")"
                end
            else
                s = s .. ":WaitForChild(" .. q(c.Name) .. ")"
            end
        end
        return s
    end

    local function code(v, d, seen)
        d = d or 0
        local t = typeof(v)
        if t == "nil" then return "nil"
        elseif t == "boolean" then return tostring(v)
        elseif t == "number" then return num(v)
        elseif t == "string" then return q(v)
        elseif t == "Instance" then return instCode(v)
        elseif t == "Vector3" then return string.format("Vector3.new(%s, %s, %s)", num(v.X), num(v.Y), num(v.Z))
        elseif t == "Vector2" then return string.format("Vector2.new(%s, %s)", num(v.X), num(v.Y))
        elseif t == "CFrame" then
            local c = { v:GetComponents() }
            for i = 1, #c do c[i] = num(c[i]) end
            return "CFrame.new(" .. table.concat(c, ", ") .. ")"
        elseif t == "Color3" then return string.format("Color3.new(%s, %s, %s)", num(v.R), num(v.G), num(v.B))
        elseif t == "UDim2" then return string.format("UDim2.new(%s, %s, %s, %s)", num(v.X.Scale), num(v.X.Offset), num(v.Y.Scale), num(v.Y.Offset))
        elseif t == "UDim" then return string.format("UDim.new(%s, %s)", num(v.Scale), num(v.Offset))
        elseif t == "NumberRange" then return string.format("NumberRange.new(%s, %s)", num(v.Min), num(v.Max))
        elseif t == "BrickColor" then return "BrickColor.new(" .. q(v.Name) .. ")"
        elseif t == "EnumItem" then return tostring(v)
        elseif t == "table" then
            seen = seen or {}
            if d >= 6 or seen[v] then return "{} --[[depth/cycle cut]]" end
            seen[v] = true
            local out, n, total = {}, #v, 0
            for _ in pairs(v) do total = total + 1 end
            if n == total then
                for i = 1, n do out[i] = code(v[i], d + 1, seen) end
            else
                for k, val in pairs(v) do
                    local key
                    if type(k) == "string" and k:match("^[%a_][%w_]*$") then key = k else key = "[" .. code(k, d + 1, seen) .. "]" end
                    out[#out + 1] = key .. " = " .. code(val, d + 1, seen)
                end
            end
            seen[v] = nil
            return "{" .. table.concat(out, ", ") .. "}"
        end
        return "nil --[[" .. t .. "]]"
    end

    local function props(inst, geo)
        local s = ""
        pcall(function()
            if geo and inst:IsA("BasePart") then s = s .. " pos=" .. ser(inst.Position) end
            if inst:IsA("ValueBase") then s = s .. " =" .. ser(inst.Value) end
            if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then s = s .. " text=" .. ser(inst.Text) end
            if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then s = s .. " img=" .. ser(inst.Image) end
            local a = {}
            for k, v in pairs(inst:GetAttributes()) do a[#a + 1] = k .. "=" .. ser(v) end
            table.sort(a)
            if #a > 0 then s = s .. " {" .. table.concat(a, ", ") .. "}" end
        end)
        return s
    end

    local function tree(root, maxDepth, maxKids)
        local function rec(inst, depth, indent)
            yieldMaybe()
            log(indent .. inst.ClassName .. " " .. inst.Name .. props(inst, true))
            local kids = inst:GetChildren()
            if depth >= maxDepth then
                if #kids > 0 then log(indent .. "  ... (" .. #kids .. " children)") end
                return
            end
            for i, k in ipairs(kids) do
                if i > maxKids then
                    log(indent .. "  ... +" .. (#kids - maxKids) .. " more")
                    break
                end
                pcall(rec, k, depth + 1, indent .. "  ")
            end
        end
        pcall(rec, root, 0, "")
    end

    -- path resolver: "game.Workspace.Map", "ReplicatedStorage.Remotes", "lp.PlayerGui", "workspace"
    -- limitation: instance names containing "." can't be addressed
    local function resolve(path)
        path = tostring(path or ""):match("^%s*(.-)%s*$")
        if path == "" then return nil end
        local cur = game
        local first = true
        for name in path:gmatch("[^%.]+") do
            local low = name:lower()
            if first and low == "game" then
                -- stay on game
            elseif first and low == "workspace" then
                cur = workspace
            elseif first and (low == "lp" or low == "localplayer") then
                cur = LP
            else
                local nxt = cur:FindFirstChild(name)
                if not nxt and cur == game then
                    local ok, svc = pcall(function() return game:GetService(name) end)
                    if ok then nxt = svc end
                end
                if not nxt then return nil, "no '" .. name .. "' under " .. P(cur) end
                cur = nxt
            end
            first = false
        end
        return cur
    end

    local function isOwnGui(d)
        local g = ui.win and ui.win._gui
        if not g then return false end
        return d == g or d:IsDescendantOf(g)
    end

    local function parseSet(str)
        local set = {}
        for name in (str or ""):gmatch("[^,]+") do
            local n = name:match("^%s*(.-)%s*$"):lower()
            if n ~= "" then set[n] = true end
        end
        return set
    end

    local function copyText(s, label)
        if type(setclipboard) == "function" then
            local ok = pcall(setclipboard, s)
            if ok then toast("Copied", label) return true end
        end
        toast("No clipboard", "printed to the log instead")
        return false
    end

    ------------------------------------------------------------------
    -- DUMP ACTIONS (no args, all read vals.*)
    ------------------------------------------------------------------
    local function actCaps()
        hdr("ENV / CAPABILITIES")
        log("PlaceId " .. game.PlaceId .. " | GameId " .. game.GameId .. " | JobId " .. tostring(game.JobId))
        log("Player " .. LP.Name .. " (" .. LP.UserId .. ")")
        local okE, ex, exv = pcall(function() return identifyexecutor() end)
        log("Executor: " .. (okE and (tostring(ex) .. " " .. tostring(exv or "")) or "unknown"))
        local caps = {
            { "hookmetamethod", type(hookmetamethod) }, { "hookfunction", type(hookfunction) },
            { "newcclosure", type(newcclosure) }, { "getnamecallmethod", type(getnamecallmethod) },
            { "checkcaller", type(checkcaller) }, { "getcallingscript", type(getcallingscript) },
            { "getrawmetatable", type(getrawmetatable) }, { "getgc", type(getgc) },
            { "getloadedmodules", type(getloadedmodules) }, { "getscripts", type(getscripts) },
            { "getconnections", type(getconnections) }, { "getnilinstances", type(getnilinstances) },
            { "debug.getupvalue", type(debug and debug.getupvalue) }, { "debug.traceback", type(debug and debug.traceback) },
            { "setclipboard", type(setclipboard) }, { "writefile", type(writefile) },
            { "readfile", type(readfile) }, { "request", type(request or http_request) },
            { "gethui", type(gethui) },
        }
        for _, c in ipairs(caps) do
            log(string.format("  %-20s %s", c[1], c[2] == "function" and "YES" or "no"))
        end
    end

    local function treeOf(root, d, k)
        hdr("TREE " .. P(root) .. " (depth " .. d .. ")")
        tree(root, d, k)
    end

    local function actTree()
        local root, err = resolve(vals.path)
        if not root then log("set a Path first (e.g. ReplicatedStorage, workspace.Map, lp.PlayerGui)" .. (err and (" | " .. err) or "")) return end
        treeOf(root, deep and 6 or 3, deep and 80 or 40)
    end

    local function actInspect()
        local inst, err = resolve(vals.path)
        if not inst then log("set a Path first" .. (err and (" | " .. err) or "")) return end
        hdr("INSPECT " .. P(inst))
        log("ClassName: " .. inst.ClassName .. " | children: " .. #inst:GetChildren() .. " | descendants: " .. #inst:GetDescendants())
        local PL = { "Parent", "Archivable", "Position", "Size", "CFrame", "Anchored", "CanCollide", "Transparency", "Material",
            "Color", "Text", "Image", "Visible", "Enabled", "AbsolutePosition", "AbsoluteSize", "LayoutOrder", "ZIndex", "Value",
            "Disabled", "RunContext", "Health", "MaxHealth", "WalkSpeed", "JumpPower", "PrimaryPart", "Adornee", "Team", "TeamColor" }
        for _, p in ipairs(PL) do
            local ok, v = pcall(function() return inst[p] end)
            if ok and v ~= nil then log("  " .. p .. " = " .. ser(v)) end
        end
        local n = 0
        for k, v in pairs(inst:GetAttributes()) do n = n + 1; log("  @" .. k .. " = " .. ser(v)) end
        if n == 0 then log("  (no attributes)") end
        log("  -- children")
        local kids = inst:GetChildren()
        for i, c in ipairs(kids) do
            if i > 60 then log("  ... +" .. (#kids - 60) .. " more") break end
            log("  " .. c.ClassName .. " " .. c.Name .. props(c, true))
        end
    end

    local function actRemotes()
        hdr("ALL REMOTES")
        local root = resolve(vals.path) or game
        local n = 0
        for _, d in ipairs(root:GetDescendants()) do
            yieldMaybe()
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                n = n + 1
                log(d.ClassName .. "  " .. P(d))
            end
        end
        log("total remotes under " .. P(root) .. ": " .. n)
    end

    local function actFind()
        local qy = (vals.find or ""):lower()
        if qy == "" then log("type a name/class fragment in the Find box") return end
        hdr("FIND '" .. qy .. "'")
        local roots
        local scoped = resolve(vals.path)
        if scoped then
            roots = { scoped }
        else
            roots = { RS, RF, workspace, Players, game:GetService("Lighting"), game:GetService("StarterGui"),
                game:GetService("StarterPlayer"), game:GetService("Teams"), game:GetService("SoundService") }
        end
        local n = 0
        for _, root in ipairs(roots) do
            for _, d in ipairs(root:GetDescendants()) do
                yieldMaybe()
                if (d.Name:lower():find(qy, 1, true) or d.ClassName:lower():find(qy, 1, true)) and not isOwnGui(d) then
                    n = n + 1
                    if n > CFG.HIT_CAP then log("... capped at " .. CFG.HIT_CAP) return end
                    log(d.ClassName .. "  " .. P(d) .. props(d, true))
                end
            end
        end
        log("hits: " .. n)
    end

    local function actScripts()
        hdr("SCRIPTS / MODULES (not required, names only)")
        if type(getloadedmodules) == "function" then
            local ok, mods = pcall(getloadedmodules)
            if ok and type(mods) == "table" then
                log("loaded modules: " .. #mods)
                for i = 1, math.min(200, #mods) do log("  [loaded] " .. P(mods[i])) end
            end
        end
        if type(getscripts) == "function" then
            local ok, s = pcall(getscripts)
            if ok and type(s) == "table" then log("getscripts(): " .. #s) end
        end
        local roots = { RS, RF, game:GetService("StarterGui"), game:GetService("StarterPlayer") }
        if LP:FindFirstChild("PlayerScripts") then roots[#roots + 1] = LP.PlayerScripts end
        if LP:FindFirstChild("PlayerGui") then roots[#roots + 1] = LP.PlayerGui end
        local n = 0
        for _, root in ipairs(roots) do
            for _, m in ipairs(root:GetDescendants()) do
                yieldMaybe()
                if m:IsA("LuaSourceContainer") and not isOwnGui(m) then
                    n = n + 1
                    if n > 300 then log("... capped at 300") return end
                    log(m.ClassName .. "  " .. P(m))
                end
            end
        end
        log("script-like instances listed: " .. n)
    end

    local function dumpUps(fn, indent)
        if type(debug) ~= "table" or type(debug.getupvalue) ~= "function" then return end
        for i = 1, 15 do
            -- executors differ: Roblox-style returns value only, Lua-style returns name, value
            local ok, a, b = pcall(debug.getupvalue, fn, i)
            if not ok then break end
            local name, val = "?", a
            if b ~= nil then name, val = tostring(a), b end
            if type(val) == "function" then
                log(indent .. "up" .. i .. " " .. name .. ": function")
            elseif val ~= nil then
                log(indent .. "up" .. i .. " " .. name .. " = " .. ser(val, 1))
            end
        end
    end

    local function describeTable(t, indent)
        local keys = {}
        for k, v in pairs(t) do keys[#keys + 1] = { tostring(k), typeof(v), v } end
        table.sort(keys, function(a, b) return a[1] < b[1] end)
        local fnDumped = 0
        for i, e in ipairs(keys) do
            if i > 60 then log(indent .. "... +" .. (#keys - 60) .. " more") break end
            if e[2] == "table" then
                local n = 0
                for _ in pairs(e[3]) do n = n + 1 end
                log(indent .. e[1] .. ": table (" .. n .. " entries)")
            elseif e[2] == "function" then
                log(indent .. e[1] .. ": function")
                if fnDumped < 12 then fnDumped = fnDumped + 1; dumpUps(e[3], indent .. "    ") end
            else
                log(indent .. e[1] .. ": " .. e[2] .. " = " .. ser(e[3], 2))
            end
        end
    end

    local function actRequire()
        local m, err = resolve(vals.path)
        if not m or not m:IsA("ModuleScript") then log("set Path to a ModuleScript (e.g. ReplicatedStorage.Modules.Foo)" .. (err and (" | " .. err) or "")) return end
        hdr("REQUIRE " .. P(m) .. " (runs module init code)")
        local done, ok, res = false, nil, nil
        task.spawn(function()
            ok, res = pcall(require, m)
            done = true
        end)
        local t = os.clock()
        while not done and os.clock() - t < 3 do task.wait(0.05) end -- 3s: a module that yields forever must not hang the dump
        if not done then log("require TIMEOUT") return end
        if not ok then log("require ERR " .. tostring(res):sub(1, 200)) return end
        log("returned " .. typeof(res))
        if type(res) == "table" then
            describeTable(res, "  ")
            local mt = getmetatable(res)
            if type(mt) == "table" and type(mt.__index) == "table" then
                log("  [metatable __index]")
                describeTable(mt.__index, "    ")
            end
        elseif type(res) == "function" then
            dumpUps(res, "  ")
        else
            log("  " .. ser(res))
        end
    end

    local DEFAULT_KW = { "turn", "clock", "time", "state", "phase", "round", "match", "game", "score", "team", "color",
        "side", "coins", "cash", "money", "level", "xp", "health", "stage", "timer", "result", "winner", "player" }
    local function actState()
        hdr("LOCALPLAYER ATTRIBUTES / VALUES")
        log(LP.Name .. props(LP, false))
        for _, c in ipairs(LP:GetChildren()) do
            if c:IsA("ValueBase") or c:IsA("Folder") then
                log("  " .. c.ClassName .. " " .. c.Name .. props(c, false))
                if c:IsA("Folder") then
                    for _, c2 in ipairs(c:GetChildren()) do log("      " .. c2.ClassName .. " " .. c2.Name .. props(c2, false)) end
                end
            end
        end
        local kws = {}
        for w in (vals.kw or ""):gmatch("[^,%s]+") do kws[#kws + 1] = w:lower() end
        if #kws == 0 then kws = DEFAULT_KW end
        local function kwHit(name)
            name = name:lower()
            for _, k in ipairs(kws) do if name:find(k, 1, true) then return true end end
            return false
        end
        hdr("STATE SCAN (values/attributes matching: " .. table.concat(kws, ",", 1, math.min(#kws, 12)) .. ")")
        local roots = { RS, workspace, Players, game:GetService("Teams"), RF }
        local printed = 0
        for _, root in ipairs(roots) do
            log("-- root " .. root.Name .. props(root, false))
            for _, d in ipairs(root:GetDescendants()) do
                yieldMaybe()
                if printed >= 150 then break end
                local hit = d:IsA("ValueBase") and kwHit(d.Name)
                if not hit then
                    local okA, attrs = pcall(function() return d:GetAttributes() end)
                    if okA then
                        for k in pairs(attrs) do
                            if kwHit(k) then hit = true break end
                        end
                    end
                end
                if hit then
                    printed = printed + 1
                    log(d.ClassName .. "  " .. P(d) .. props(d, false))
                end
            end
        end
        log("matches printed: " .. printed .. " (cap 150)")
    end

    local function actGui()
        hdr("PLAYERGUI TREE (depth " .. (deep and 6 or 4) .. ", own UI skipped)")
        local pg = LP:FindFirstChild("PlayerGui")
        if not pg then log("no PlayerGui") return end
        for _, g in ipairs(pg:GetChildren()) do
            if not isOwnGui(g) then tree(g, deep and 6 or 4, 25) end
        end
        hdr("TEXT SCAN: clock-looking text")
        local clk = 0
        for _, d in ipairs(pg:GetDescendants()) do
            yieldMaybe()
            if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and not isOwnGui(d) then
                local txt = d.Text or ""
                if txt:match("%d+:%d%d") and clk < 60 then
                    clk = clk + 1
                    log("CLOCK?  " .. P(d) .. "  text=" .. ser(txt) .. "  visible=" .. tostring(d.Visible))
                end
            end
        end
    end

    local function actPlayers()
        hdr("PLAYERS")
        for _, p in ipairs(Players:GetPlayers()) do
            log(p.Name .. " (" .. p.UserId .. ") team=" .. tostring(p.Team) .. props(p, false))
            local ls = p:FindFirstChild("leaderstats")
            if ls then
                for _, v in ipairs(ls:GetChildren()) do log("    leaderstat " .. v.Name .. props(v, false)) end
            end
            local ch = p.Character
            if ch then
                local hrp = ch:FindFirstChild("HumanoidRootPart")
                local hum = ch:FindFirstChildOfClass("Humanoid")
                log("    char " .. P(ch) .. (hrp and (" pos=" .. ser(hrp.Position)) or "") ..
                    (hum and (" hp=" .. hum.Health .. "/" .. hum.MaxHealth) or "") .. props(ch, false))
            end
        end
    end

    local function actFull()
        actCaps()
        treeOf(RS, 4, 60)
        treeOf(RF, 3, 40)
        actRemotes()
        actScripts()
        actState()
        actGui()
        actPlayers()
    end

    ------------------------------------------------------------------
    -- SNAPSHOT DIFF
    -- snapshot = flat map "kind|path" -> value string. kinds: val (ValueBase), attr, text (GUI text),
    -- hum (humanoid hp), inst (existence, only when Track instances is on)
    ------------------------------------------------------------------
    local function takeSnap()
        local s, n, capped = {}, 0, false
        local ign = {}
        for w in (vals.dignore or ""):gmatch("[^,%s]+") do ign[#ign + 1] = w:lower() end
        local function put(k, v)
            if n >= CFG.SNAP_CAP then capped = true return end
            if #ign > 0 then
                local lk = k:lower()
                for _, w in ipairs(ign) do
                    if lk:find(w, 1, true) then return end
                end
            end
            if s[k] == nil then n = n + 1 end
            s[k] = v
        end
        local scoped = resolve(vals.path)
        local roots = scoped and { scoped } or { RS, RF, workspace, Players, game:GetService("Teams") }
        local function visit(d)
            local isVal = d:IsA("ValueBase")
            local isTxt = d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")
            local isHum = d:IsA("Humanoid")
            local attrs = d:GetAttributes()
            local hasAttr = next(attrs) ~= nil
            if not (trackInst or isVal or isTxt or isHum or hasAttr) then return end
            local path = P(d)
            if trackInst then put("inst|" .. path, d.ClassName) end
            if isVal then put("val|" .. path, ser(d.Value)) end
            if isTxt and not isOwnGui(d) then put("text|" .. path, ser(d.Text) .. (d.Visible and "" or " [hidden]")) end
            if isHum then put("hum|" .. path, "hp=" .. d.Health .. "/" .. d.MaxHealth) end
            for k, v in pairs(attrs) do put("attr|" .. path .. "@" .. k, ser(v)) end
        end
        for _, root in ipairs(roots) do
            pcall(visit, root)
            for _, d in ipairs(root:GetDescendants()) do
                yieldMaybe()
                if capped then break end
                pcall(visit, d)
            end
        end
        if capped then log("(snapshot cap " .. CFG.SNAP_CAP .. " hit: set a Path to narrow the scan)") end
        return s, n
    end

    local function short(v)
        v = tostring(v)
        if #v > 160 then v = v:sub(1, 160) .. "..." end
        return v
    end

    local function diffSnaps(a, b, title)
        hdr(title)
        local changed, added, removed = {}, {}, {}
        for k, v in pairs(b) do
            local o = a[k]
            if o == nil then added[#added + 1] = k elseif o ~= v then changed[#changed + 1] = k end
        end
        for k in pairs(a) do
            if b[k] == nil then removed[#removed + 1] = k end
        end
        table.sort(changed); table.sort(added); table.sort(removed)
        local function dump(list, label, fmt)
            log("-- " .. label .. ": " .. #list)
            for i, k in ipairs(list) do
                if i > 150 then log("   ... +" .. (#list - 150) .. " more (add names to Diff ignore or set a Path)") break end
                log("   " .. fmt(k))
            end
        end
        dump(changed, "CHANGED", function(k) return k .. ": " .. short(a[k]) .. " -> " .. short(b[k]) end)
        dump(added, "ADDED", function(k) return k .. " = " .. short(b[k]) end)
        dump(removed, "REMOVED", function(k) return k .. " (was " .. short(a[k]) .. ")" end)
    end

    local function actSnapBase()
        local s, n = takeSnap()
        snapBase, snapLast = s, s
        log("baseline taken: " .. n .. " entries. do your action, then Diff vs baseline.")
    end

    local function actDiffBase()
        if not snapBase then log("no baseline yet: press Snapshot baseline first") return end
        local cur = takeSnap()
        diffSnaps(snapBase, cur, "DIFF vs BASELINE")
        snapLast = cur
    end

    local function actDiffLast()
        local cur, n = takeSnap()
        if not snapLast then
            snapLast = cur
            log("first snapshot stored (" .. n .. " entries). do an action, press again.")
            return
        end
        diffSnaps(snapLast, cur, "DIFF vs LAST")
        snapLast = cur
    end

    ------------------------------------------------------------------
    -- WATCH / CHANGE LOGGER
    ------------------------------------------------------------------
    local function wlog(base, prop, new)
        local key = base .. "." .. prop
        local old = watchLast[key]
        if old == new then return end
        watchLast[key] = new
        local c = (watchCounts[key] or 0) + 1
        watchCounts[key] = c
        if c == 61 then log("(watch rate limit: " .. key .. " now logged every 25th change)") end
        if c > 60 and c % 25 ~= 0 then return end
        log(string.format("[%.1fs] WATCH %s: %s -> %s", os.clock() - t0, key, old == nil and "(unset)" or short(old), short(new)))
    end

    local function interesting(d)
        return d:IsA("ValueBase") or d:IsA("Humanoid") or d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")
            or next(d:GetAttributes()) ~= nil
    end

    local function watchOne(inst, extra)
        if watchCount >= CFG.WATCH_CAP then return false end
        watchCount = watchCount + 1
        local base = P(inst)
        for k, v in pairs(inst:GetAttributes()) do watchLast[base .. ".@" .. k] = ser(v) end
        addConn("watch", inst.AttributeChanged:Connect(function(name)
            wlog(base, "@" .. name, ser(inst:GetAttribute(name)))
        end))
        local plist, seen = {}, {}
        local function add(p)
            if not seen[p] then seen[p] = true; plist[#plist + 1] = p end
        end
        if inst:IsA("ValueBase") then add("Value") end
        if inst:IsA("Humanoid") then add("Health"); add("MaxHealth"); add("WalkSpeed"); add("JumpPower") end
        if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then add("Text") end
        if inst:IsA("GuiObject") then add("Visible") end
        for _, p in ipairs(extra) do add(p) end
        for _, p in ipairs(plist) do
            local okR, cur = pcall(function() return inst[p] end)
            if okR then
                watchLast[base .. "." .. p] = ser(cur)
                local okS, sig = pcall(function() return inst:GetPropertyChangedSignal(p) end)
                if okS and sig then
                    addConn("watch", sig:Connect(function()
                        local ok2, v = pcall(function() return inst[p] end)
                        if ok2 then wlog(base, p, ser(v)) end
                    end))
                end
            end
        end
        return true
    end

    local function doWatch(root, desc, extra)
        local before = watchCount
        watchOne(root, extra)
        if desc then
            for _, d in ipairs(root:GetDescendants()) do
                yieldMaybe()
                if watchCount >= CFG.WATCH_CAP then log("(watch cap " .. CFG.WATCH_CAP .. " hit)") break end
                if interesting(d) then pcall(watchOne, d, extra) end
            end
        end
        if watchKids then
            local addSig = desc and root.DescendantAdded or root.ChildAdded
            local remSig = desc and root.DescendantRemoving or root.ChildRemoved
            local rb = P(root)
            addConn("watch", addSig:Connect(function(d)
                log(string.format("[%.1fs] WATCH + %s %s (under %s)", os.clock() - t0, d.ClassName, d.Name, rb))
                if desc and interesting(d) then pcall(watchOne, d, extra) end
            end))
            addConn("watch", remSig:Connect(function(d)
                log(string.format("[%.1fs] WATCH - %s %s (under %s)", os.clock() - t0, d.ClassName, d.Name, rb))
            end))
        end
        log("watching " .. P(root) .. ": " .. (watchCount - before) .. " instances (total " .. watchCount .. ")")
    end

    local function extraProps()
        local out = {}
        for p in (vals.wprops or ""):gmatch("[^,%s]+") do out[#out + 1] = p end
        return out
    end

    local function actWatch()
        local inst, err = resolve(vals.path)
        if not inst then log("set a Path first" .. (err and (" | " .. err) or "")) return end
        doWatch(inst, watchDesc, extraProps())
    end

    local function actWatchMe()
        doWatch(LP, true, extraProps())
        local ch = LP.Character
        if ch then
            local hum = ch:FindFirstChildOfClass("Humanoid")
            if hum then pcall(watchOne, hum, extraProps()) end
        end
    end

    local function actUnwatch()
        clearConns("watch")
        watchLast, watchCounts, watchCount = {}, {}, 0
        modWatches = {}
        log("all watches stopped")
    end

    local function actWatchList()
        hdr("WATCHES")
        local n = 0
        for k, v in pairs(watchLast) do
            n = n + 1
            if n <= 80 then log("  " .. k .. " = " .. short(v)) end
        end
        log("watched instances: " .. watchCount .. " | tracked keys: " .. n)
    end

    ------------------------------------------------------------------
    -- SCHEMA INFERENCE (from spy traffic)
    ------------------------------------------------------------------
    local function schemaAdd(key, args)
        local sc = schema[key]
        if not sc then sc = { n = 0, argc = {}, a = {} }; schema[key] = sc end
        sc.n = sc.n + 1
        sc.argc[args.n] = (sc.argc[args.n] or 0) + 1
        for i = 1, math.min(args.n, 12) do
            local v = args[i]
            local t = typeof(v)
            local a = sc.a[i]
            if not a then
                a = { types = {}, set = {}, nset = 0, over = false, seen = false, first = nil, varies = false,
                    keys = {}, nkeys = 0, classes = {}, int = true }
                sc.a[i] = a
            end
            a.types[t] = (a.types[t] or 0) + 1
            local fp
            if t == "string" then
                fp = v
                if not a.set[v] then
                    if a.nset < 20 then a.set[v] = true; a.nset = a.nset + 1 else a.over = true end
                end
            elseif t == "number" then
                fp = tostring(v)
                if v == v then
                    if a.min == nil or v < a.min then a.min = v end
                    if a.max == nil or v > a.max then a.max = v end
                    if v ~= math.floor(v) then a.int = false end
                end
            elseif t == "boolean" then
                fp = tostring(v)
            elseif t == "Instance" then
                a.classes[v.ClassName] = true
                fp = v.ClassName .. "/" .. v.Name
            elseif t == "table" then
                local n = 0
                for k in pairs(v) do
                    n = n + 1
                    local ks = tostring(k)
                    if not a.keys[ks] and a.nkeys < 12 then a.keys[ks] = true; a.nkeys = a.nkeys + 1 end
                end
                fp = "#" .. n
            else
                fp = t
            end
            if not a.seen then a.seen = true; a.first = fp elseif a.first ~= fp then a.varies = true end
        end
    end

    local function describeArg(a, ncalls)
        local types = {}
        for t, c in pairs(a.types) do types[#types + 1] = t .. (c < ncalls and ("(" .. c .. ")") or "") end
        table.sort(types)
        local d = table.concat(types, "|")
        if a.nset > 0 then
            local list = {}
            for v in pairs(a.set) do list[#list + 1] = v end
            table.sort(list)
            local shown = {}
            for i = 1, math.min(8, #list) do shown[i] = '"' .. short(list[i]) .. '"' end
            if not a.over and a.nset <= 8 and ncalls >= 5 then
                d = d .. "  enum-like [" .. table.concat(shown, ", ") .. "]"
            else
                d = d .. "  " .. a.nset .. (a.over and "+" or "") .. " distinct e.g. " .. table.concat(shown, ", ", 1, math.min(3, #shown))
            end
        end
        if a.min ~= nil then d = d .. "  range " .. num(a.min) .. ".." .. num(a.max) .. (a.int and " int" or "") end
        if a.nkeys > 0 then
            local ks = {}
            for k in pairs(a.keys) do ks[#ks + 1] = k end
            table.sort(ks)
            d = d .. "  keys {" .. table.concat(ks, ",") .. "}"
        end
        local cl = {}
        for c in pairs(a.classes) do cl[#cl + 1] = c end
        if #cl > 0 then table.sort(cl); d = d .. "  classes {" .. table.concat(cl, ",") .. "}" end
        d = d .. (a.varies and "  varies" or ("  const " .. short(tostring(a.first))))
        return d
    end

    local function actSchema()
        hdr("REMOTE SCHEMAS (inferred from spy traffic since spy was turned on)")
        local arr = {}
        for k, sc in pairs(schema) do arr[#arr + 1] = { k, sc } end
        if #arr == 0 then log("no traffic recorded: turn Remote Spy on, use the game, then run this") return end
        table.sort(arr, function(x, y) return x[2].n > y[2].n end)
        for i = 1, math.min(25, #arr) do
            local key, sc = arr[i][1], arr[i][2]
            local ac = {}
            for c, n in pairs(sc.argc) do ac[#ac + 1] = c .. " args x" .. n end
            table.sort(ac)
            log(key .. "  (" .. sc.n .. " calls; " .. table.concat(ac, ", ") .. ")")
            local maxArg = 0
            for i2 in pairs(sc.a) do if i2 > maxArg then maxArg = i2 end end
            for i2 = 1, maxArg do
                if sc.a[i2] then log("    arg" .. i2 .. ": " .. describeArg(sc.a[i2], sc.n)) end
            end
        end
        if #arr > 25 then log("... +" .. (#arr - 25) .. " more remotes") end
    end

    ------------------------------------------------------------------
    -- MODULE STATE WATCHER (state that lives in Lua tables / upvalues, invisible to Diff and Watch)
    ------------------------------------------------------------------
    local function safeRequire(m)
        local done, ok, res = false, nil, nil
        task.spawn(function()
            ok, res = pcall(require, m)
            done = true
        end)
        local t = os.clock()
        while not done and os.clock() - t < 3 do task.wait(0.05) end -- 3s: a module that yields forever must not hang the tool
        if not done then return nil, "TIMEOUT" end
        if not ok then return nil, tostring(res):sub(1, 200) end
        return true, res
    end

    local function flatten(root)
        local out, n = {}, 0
        local seen = {}
        local function put(k, v)
            if n >= 400 then return end
            if #modIgnore > 0 then
                local lk = k:lower()
                for _, w in ipairs(modIgnore) do
                    if lk:find(w, 1, true) then return end
                end
            end
            if out[k] == nil then n = n + 1 end
            out[k] = v
        end
        local walk
        local function walkFn(fn, prefix, depth)
            if type(debug) ~= "table" or type(debug.getupvalue) ~= "function" then return end
            for i = 1, 15 do
                -- executors differ: Roblox-style returns value only, Lua-style returns name, value
                local ok, a, b = pcall(debug.getupvalue, fn, i)
                if not ok or (a == nil and b == nil) then break end
                local name, val = "up" .. i, a
                if b ~= nil then name, val = tostring(a), b end
                local key = prefix .. "^" .. name
                if type(val) == "table" then walk(val, key, depth + 1)
                elseif type(val) ~= "function" then put(key, ser(val, 1)) end
            end
        end
        walk = function(v, prefix, depth)
            if type(v) == "function" then walkFn(v, prefix, depth) return end
            if type(v) ~= "table" then put(prefix, ser(v, 1)) return end
            if seen[v] or depth > 3 then put(prefix, "{...}") return end
            seen[v] = true
            for k, val in pairs(v) do
                local key = prefix .. "." .. tostring(k)
                local kt = type(val)
                if kt == "table" then walk(val, key, depth + 1)
                elseif kt == "function" then walkFn(val, key, depth)
                else put(key, ser(val, 1)) end
            end
            local mt = getmetatable(v)
            if type(mt) == "table" and type(mt.__index) == "table" and not seen[mt.__index] then
                walk(mt.__index, prefix .. "[mt]", depth + 1)
            end
        end
        walk(root, "", 0)
        return out
    end

    local function pollModules()
        for _, w in ipairs(modWatches) do
            local cur = flatten(w.tbl)
            if w.last then
                local changes = 0
                for k, v in pairs(cur) do
                    local o = w.last[k]
                    if o ~= v then
                        changes = changes + 1
                        if changes <= 30 then
                            log(string.format("[%.1fs] MODWATCH %s%s: %s -> %s", os.clock() - t0, w.name, k, o == nil and "(new)" or short(o), short(v)))
                        end
                    end
                end
                for k, o in pairs(w.last) do
                    if cur[k] == nil then
                        changes = changes + 1
                        if changes <= 30 then log(string.format("[%.1fs] MODWATCH %s%s: %s -> (gone)", os.clock() - t0, w.name, k, short(o))) end
                    end
                end
                if changes > 30 then log("(+" .. (changes - 30) .. " more module changes this poll)") end
            end
            w.last = cur
        end
    end

    local function actModWatch()
        local m, err = resolve(vals.path)
        if not m or not m:IsA("ModuleScript") then log("set Path to a ModuleScript" .. (err and (" | " .. err) or "")) return end
        if #modWatches >= 10 then log("module watch cap (10) reached: Stop module watches first") return end
        hdr("MODULE WATCH " .. P(m) .. " (requires the module: runs its init code)")
        local ok, res = safeRequire(m)
        if not ok then log("require failed: " .. tostring(res)) return end
        if type(res) ~= "table" and type(res) ~= "function" then log("module returned " .. typeof(res) .. ", nothing to watch") return end
        local w = { name = m.Name, tbl = res }
        w.last = flatten(res)
        modWatches[#modWatches + 1] = w
        local n = 0
        for _ in pairs(w.last) do n = n + 1 end
        log("watching " .. n .. " state entries, polling every " .. modInterval .. "s. play the game; changes print as MODWATCH lines.")
    end

    local function actModList()
        hdr("MODULE WATCHES")
        for _, w in ipairs(modWatches) do
            local n = 0
            for _ in pairs(w.last or {}) do n = n + 1 end
            log("  " .. w.name .. ": " .. n .. " entries")
        end
        log("active module watches: " .. #modWatches)
    end

    local function actModStop()
        modWatches = {}
        log("module watches stopped")
    end

    threads.mod = task.spawn(function()
        while true do
            task.wait(modInterval)
            if #modWatches > 0 then pcall(pollModules) end
        end
    end)

    ------------------------------------------------------------------
    -- CONNECTIONS + CLICK TRACER
    ------------------------------------------------------------------
    local GuiService = game:GetService("GuiService")

    local function fnInfo(fn)
        local parts = {}
        local scr
        pcall(function() scr = getfenv(fn).script end)
        if typeof(scr) == "Instance" then parts[#parts + 1] = "script=" .. P(scr) end
        if type(debug) == "table" and type(debug.getinfo) == "function" then
            local ok, i = pcall(debug.getinfo, fn)
            if ok and type(i) == "table" then
                if i.name and i.name ~= "" then parts[#parts + 1] = "name=" .. tostring(i.name) end
                local line = i.linedefined or i.currentline
                if line then parts[#parts + 1] = "line=" .. tostring(line) end
                if i.nups then parts[#parts + 1] = "nups=" .. tostring(i.nups) end
            end
        elseif type(debug) == "table" and type(debug.info) == "function" then
            local ok, name, line = pcall(function() return debug.info(fn, "n"), debug.info(fn, "l") end)
            if ok then
                if name and name ~= "" then parts[#parts + 1] = "name=" .. tostring(name) end
                if line then parts[#parts + 1] = "line=" .. tostring(line) end
            end
        end
        if #parts == 0 then return "(no debug info)" end
        return table.concat(parts, " ")
    end

    local function describeConns(inst, sigName, brief)
        if type(getconnections) ~= "function" then log("getconnections missing on this executor") return 0 end
        local okS, sig = pcall(function() return inst[sigName] end)
        if not okS or typeof(sig) ~= "RBXScriptSignal" then return 0 end
        local ok, list = pcall(getconnections, sig)
        if not ok or type(list) ~= "table" or #list == 0 then return 0 end
        log("  " .. sigName .. ": " .. #list .. " connection(s)")
        for i, c in ipairs(list) do
            if i > 12 then log("    ... +" .. (#list - 12) .. " more") break end
            local fn, en
            pcall(function() fn = c.Function end)
            pcall(function() en = c.Enabled end)
            log("    [" .. i .. "] enabled=" .. tostring(en) .. " " .. (type(fn) == "function" and fnInfo(fn) or "(no Lua function: C closure / foreign)"))
            if not brief and type(fn) == "function" then dumpUps(fn, "        ") end
        end
        return #list
    end

    local function sigNames(inst)
        local l = {}
        if inst:IsA("GuiButton") then l = { "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }
        elseif inst:IsA("RemoteEvent") or inst:IsA("UnreliableRemoteEvent") then l = { "OnClientEvent" }
        elseif inst:IsA("ClickDetector") then l = { "MouseClick" }
        elseif inst:IsA("ProximityPrompt") then l = { "Triggered", "TriggerEnded" }
        elseif inst:IsA("TextBox") then l = { "FocusLost", "Focused" }
        elseif inst:IsA("Humanoid") then l = { "Died", "HealthChanged" }
        end
        l[#l + 1] = "Changed"
        l[#l + 1] = "AttributeChanged"
        return l
    end

    local function actConnections()
        local inst, err = resolve(vals.path)
        if not inst then log("set a Path first" .. (err and (" | " .. err) or "")) return end
        hdr("CONNECTIONS " .. P(inst))
        local total = 0
        for _, sn in ipairs(sigNames(inst)) do total = total + describeConns(inst, sn, false) end
        if total == 0 then log("no Lua-visible connections on the common signals") end
    end

    local function overOwn(pos)
        local g = ui.win and ui.win._gui
        if not g or not g.Parent then return false end
        local ok, hits = pcall(function() return g.Parent:GetGuiObjectsAtPosition(pos.X, pos.Y) end)
        if not ok or type(hits) ~= "table" then return false end
        for _, h in ipairs(hits) do
            if h == g or h:IsDescendantOf(g) then return true end
        end
        return false
    end

    local function onClick(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local pos
        if input.UserInputType == Enum.UserInputType.Touch then
            pos = Vector2.new(input.Position.X, input.Position.Y)
        else
            pos = UIS:GetMouseLocation() - GuiService:GetGuiInset()
        end
        if overOwn(pos) then return end
        local pg = LP:FindFirstChild("PlayerGui")
        if not pg then return end
        local ok, hits = pcall(function() return pg:GetGuiObjectsAtPosition(pos.X, pos.Y) end)
        local shown = 0
        if ok and type(hits) == "table" then
            for _, g in ipairs(hits) do
                if not isOwnGui(g) then
                    shown = shown + 1
                    if shown == 1 then lastClick = { t = os.clock(), name = P(g) } end
                    if shown <= 3 then
                        log(string.format("[%.1fs] CLICK %s %s%s", os.clock() - t0, g.ClassName, P(g),
                            g:IsA("TextButton") and (" text=" .. ser(g.Text)) or ""))
                        if g:IsA("GuiButton") then
                            describeConns(g, "Activated", true)
                            describeConns(g, "MouseButton1Click", true)
                        end
                    end
                end
            end
        end
        if shown == 0 then
            local cam = workspace.CurrentCamera
            if cam then
                local vp = pos + GuiService:GetGuiInset()
                local ray = cam:ViewportPointToRay(vp.X, vp.Y)
                local res = workspace:Raycast(ray.Origin, ray.Direction * 1000)
                if res and res.Instance then
                    local inst = res.Instance
                    lastClick = { t = os.clock(), name = P(inst) }
                    local cd = inst:FindFirstChildWhichIsA("ClickDetector", true)
                    log(string.format("[%.1fs] CLICK world %s %s%s", os.clock() - t0, inst.ClassName, P(inst),
                        cd and ("  [ClickDetector: " .. P(cd) .. "]") or ""))
                end
            end
        end
    end

    local function setTracer(v)
        if v then
            addConn("click", UIS.InputBegan:Connect(function(input) pcall(onClick, input) end))
            log("CLICK TRACER ON: tap a UI element or part. turn Remote Spy on too to link clicks to remotes.")
        else
            clearConns("click")
            lastClick = nil
            log("CLICK TRACER OFF")
        end
    end

    ------------------------------------------------------------------
    -- chunked clipboard copy (phone clipboards truncate big writes)
    ------------------------------------------------------------------
    local function copyChunk()
        local total = #logBuf
        if total == 0 then toast("Log empty", "nothing to copy") return end
        local chunks = math.ceil(total / chunkSize)
        if chunkCursor > chunks then chunkCursor = 1 end
        local a = (chunkCursor - 1) * chunkSize + 1
        local b = math.min(total, chunkCursor * chunkSize)
        local ok = false
        if type(setclipboard) == "function" then
            ok = (pcall(setclipboard, table.concat(logBuf, "\n", a, b)))
        end
        toast(ok and "Copied" or "Copy failed", "chunk " .. chunkCursor .. "/" .. chunks .. " (lines " .. a .. "-" .. b .. ")")
        if ok then chunkCursor = chunkCursor + 1 end
    end

    local function run(name, fn)
        if busy then log("(busy, wait for the current job)") toast("Busy", "wait for the current job") return end
        busy = true
        task.spawn(function()
            local ok, err = pcall(fn)
            if not ok then log("ERR in " .. name .. ": " .. tostring(err)) end
            log("-- done: " .. name)
            busy = false
        end)
    end

    ------------------------------------------------------------------
    -- REMOTE SPY
    -- C>S: hookmetamethod(__namecall). S>C: OnClientEvent. Logging is deferred so the hook never yields.
    ------------------------------------------------------------------
    local function allow(key)
        counts[key] = (counts[key] or 0) + 1
        local c = counts[key]
        if c <= CFG.SPY_FREE then return true end
        if c == CFG.SPY_FREE + 1 then log("(rate limit: " .. key .. " now logged every 50th call)") end
        return c % 50 == 0
    end

    local function isRemote(r)
        return typeof(r) == "Instance" and (r:IsA("RemoteEvent") or r:IsA("RemoteFunction") or r:IsA("UnreliableRemoteEvent"))
    end

    local function passFilter(name)
        local ln = name:lower()
        if ignore[ln] then return false end
        if next(onlySet) ~= nil and not onlySet[ln] then return false end
        return true
    end

    local function record(entry)
        callId = callId + 1
        entry.id = callId
        history[callId] = entry
        history[callId - CFG.HISTORY_MAX] = nil
        return callId
    end

    local function spyLog(self, method, args, rets, cs, tb)
        if not spyOn or not isRemote(self) then return end
        if spyDir == "S>C" then return end
        if not passFilter(self.Name) then return end
        local path = P(self)
        method = method:sub(1, 1):upper() .. method:sub(2)
        local sig = serArgs(args)
        local now = os.clock()
        local prev = lastSig[path]
        if prev and prev.sig == sig and prev.m == method and now - prev.t < 0.003 then return end -- namecall + hookfunction double-hit
        lastSig[path] = { sig = sig, m = method, t = now }
        local key = "C>S " .. path
        totals[key] = (totals[key] or 0) + 1
        schemaAdd(key, args)
        if not allow(key) then return end
        local id = record({ dir = "C>S", method = method, remote = self, args = args, rets = rets })
        log(string.format("#%d [%.1fs] C>S %s  %s  args(%d): %s", id, now - t0, method, path, args.n, sig))
        if cs then log("      caller: " .. ser(cs)) end
        if rets then log("      <- returned: " .. serArgs(rets)) end
        if tb then log("      stack: " .. short((tb:gsub("%s*\n%s*", " | ")))) end
        if lastClick and now - lastClick.t < 2 then
            log(string.format("      ^ %.2fs after click on %s", now - lastClick.t, lastClick.name))
        end
    end
    env.UDebugSpyFn = spyLog

    -- shared capture used by both hooks. ns = true when called from the __namecall hook (restores the namecall method before the real call)
    local function onCall(old, self, method, ns, ...)
        local fn = env.UDebugSpyFn
        if fn then
            local cs, tb
            if getcallingscript then
                local okc, r = pcall(getcallingscript)
                if okc then cs = r end
            end
            if env.UDebugTrace and debug and debug.traceback then
                local okT, r = pcall(debug.traceback)
                if okT then tb = r end
            end
            local args = table.pack(...)
            if method == "InvokeServer" or method == "invokeServer" then
                if ns and setnamecallmethod then setnamecallmethod(method) end
                local rets = table.pack(old(self, ...))
                task.defer(fn, self, method, args, rets, cs, tb)
                return table.unpack(rets, 1, rets.n)
            end
            task.defer(fn, self, method, args, nil, cs, tb)
        end
        if ns and setnamecallmethod then setnamecallmethod(method) end
        return old(self, ...)
    end

    local function installHook()
        if env.UDebugHooked then return true end
        if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
            return false, "hookmetamethod / getnamecallmethod missing on this executor"
        end
        local old
        local handler = function(self, ...)
            local method = getnamecallmethod()
            if (method == "FireServer" or method == "InvokeServer" or method == "fireServer" or method == "invokeServer")
                and not (checkcaller and checkcaller()) then
                return onCall(old, self, method, true, ...)
            end
            return old(self, ...)
        end
        local ok, err = pcall(function()
            old = hookmetamethod(game, "__namecall", (type(newcclosure) == "function" and newcclosure(handler)) or handler)
        end)
        if not ok or not old then return false, tostring(err) end
        env.UDebugHooked = true
        return true
    end

    -- catches cached direct calls (local f = remote.FireServer; f(remote, ...)) that __namecall never sees.
    -- if InvokeServer misbehaves on your executor (yield across C boundary), turn the toggle off.
    local function installFnHook()
        if env.UDebugFnHooked then return true end
        if type(hookfunction) ~= "function" then return false, "hookfunction missing on this executor" end
        local hooks, errs, done = 0, {}, {}
        for _, cls in ipairs({ "RemoteEvent", "RemoteFunction", "UnreliableRemoteEvent" }) do
            local okC, err = pcall(function()
                local inst = Instance.new(cls)
                local isFn = cls == "RemoteFunction"
                local target = isFn and inst.InvokeServer or inst.FireServer
                local method = isFn and "InvokeServer" or "FireServer"
                if done[target] then inst:Destroy() return end
                done[target] = true
                local old
                local function h(self, ...)
                    if typeof(self) == "Instance" and not (checkcaller and checkcaller()) then
                        return onCall(old, self, method, false, ...)
                    end
                    return old(self, ...)
                end
                old = hookfunction(target, (type(newcclosure) == "function" and newcclosure(h)) or h)
                inst:Destroy()
                hooks = hooks + 1
            end)
            if not okC then errs[#errs + 1] = cls .. ": " .. tostring(err) end
        end
        if hooks == 0 then return false, table.concat(errs, "; ") end
        env.UDebugFnHooked = true
        return true
    end

    local function hookIncoming(r)
        if hooked[r] or not (r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent")) then return end
        local ok, c = pcall(function()
            return r.OnClientEvent:Connect(function(...)
                if not spyOn or spyDir == "C>S" then return end
                if not passFilter(r.Name) then return end
                local p = P(r)
                local key = "S>C " .. p
                local args = table.pack(...)
                totals[key] = (totals[key] or 0) + 1
                schemaAdd(key, args)
                if not allow(key) then return end
                local id = record({ dir = "S>C", method = "OnClientEvent", remote = r, args = args })
                log(string.format("#%d [%.1fs] S>C %s  args(%d): %s", id, os.clock() - t0, p, args.n, serArgs(args)))
            end)
        end)
        if ok and c then hooked[r] = true; addConn("spyIn", c) end
    end

    local function setSpy(v)
        if v then
            local ok, err = installHook()
            if not ok then log("SPY: C>S hook unavailable: " .. tostring(err) .. " (S>C incoming still works)") end
            if useFnHook then
                local okF, errF = installFnHook()
                if not okF then log("SPY: direct-call hook unavailable: " .. tostring(errF)) end
            end
            counts, totals, schema, lastSig = {}, {}, {}, {}
            spyStart = os.clock()
            spyOn = true
            task.spawn(function()
                for _, d in ipairs(game:GetDescendants()) do
                    yieldMaybe()
                    if spyOn then hookIncoming(d) end
                end
            end)
            addConn("spyIn", game.DescendantAdded:Connect(function(d) if spyOn then hookIncoming(d) end end))
            log("SPY ON. play / click something. first " .. CFG.SPY_FREE .. " calls per remote, then every 50th.")
        else
            spyOn = false
            clearConns("spyIn")
            hooked = {}
            log("SPY OFF (hook stays installed but inert until the session ends)")
        end
    end

    local function callToCode(e)
        local a = {}
        for i = 1, e.args.n do a[i] = code(e.args[i]) end
        if e.dir == "C>S" then
            return instCode(e.remote) .. ":" .. e.method .. "(" .. table.concat(a, ", ") .. ")"
        end
        return "-- S>C " .. P(e.remote) .. "\nlocal args = {" .. table.concat(a, ", ") .. "}"
    end

    local function actCopyCall()
        local id = tonumber(vals.callid) or callId
        local e = history[id]
        if not e then log("no call #" .. tostring(id) .. " in history (kept: last " .. CFG.HISTORY_MAX .. " logged calls)") return end
        local ok, s = pcall(callToCode, e)
        if not ok then log("code gen failed: " .. tostring(s)) return end
        hdr("CALL #" .. id .. " AS CODE")
        log(s)
        copyText(s, "call #" .. id)
    end

    local function actCopyRecent()
        if callId == 0 then log("no calls logged yet") return end
        local out = {}
        for id = math.max(1, callId - 24), callId do
            local e = history[id]
            if e then
                local ok, s = pcall(callToCode, e)
                out[#out + 1] = "-- #" .. id .. "\n" .. (ok and s or ("-- codegen failed: " .. tostring(s)))
            end
        end
        local s = table.concat(out, "\n")
        hdr("LAST " .. #out .. " CALLS AS CODE")
        log(s)
        copyText(s, #out .. " calls")
    end

    local function actRecent()
        hdr("RECENT SPY CALLS")
        if callId == 0 then log("no calls logged yet") return end
        for id = math.max(1, callId - 19), callId do
            local e = history[id]
            if e then log(string.format("#%d %s %s %s (%d args)", id, e.dir, e.method, P(e.remote), e.args.n)) end
        end
    end

    local function actSpyStats()
        hdr("SPY STATS")
        local dt = math.max(os.clock() - spyStart, 0.001)
        local arr = {}
        for k, c in pairs(totals) do arr[#arr + 1] = { k, c } end
        table.sort(arr, function(a, b) return a[2] > b[2] end)
        for i = 1, math.min(40, #arr) do
            log(string.format("  %6d  %6.2f/s  %s", arr[i][2], arr[i][2] / dt, arr[i][1]))
        end
        log("distinct remote streams: " .. #arr .. " over " .. string.format("%.1f", dt) .. "s")
    end

    ------------------------------------------------------------------
    -- OnyxUI
    ------------------------------------------------------------------
    local lib
    for _, url in ipairs(CFG.LIB_URLS) do
        local okG, src = pcall(function() return game:HttpGet(url) end)
        if okG and type(src) == "string" and #src > 0 then
            local fn = loadstring(src, "OnyxUI")
            if fn then
                local okR, res = pcall(fn)
                if okR and type(res) == "table" then lib = res break end
            end
        end
    end
    if not lib then error("OnyxUI failed to load from every URL in CFG.LIB_URLS") end
    ui.lib = lib

    local win = lib:CreateWindow({
        name = "UDebug",
        subtitle = "v4.0.0",
        toggleKey = Enum.KeyCode.RightShift,
        mobile = UIS.TouchEnabled or not UIS.KeyboardEnabled,
        configuration = { fileName = "UDebug", autoSave = false, autoLoad = false },
    })
    ui.win = win

    -- one Path box per tab, kept in sync
    local pathInputs = {}
    local function mkPath(sec)
        local el
        el = sec:CreateInput({
            name = "Path",
            placeholder = "ReplicatedStorage.X / workspace.Map / lp.PlayerGui",
            description = "aliases: game, workspace, lp. tap away from the box to commit.",
            callback = function(t)
                vals.path = t
                for _, o in ipairs(pathInputs) do
                    if o ~= el then pcall(function() o:Set(t, true) end) end
                end
            end,
        })
        pathInputs[#pathInputs + 1] = el
        return el
    end

    local function runBtn(sec, label, fn)
        sec:CreateButton({ name = label, callback = function() run(label, fn) end })
    end

    -- Dump tab
    local dump = win:CreateTab({ name = "Dump" })
    local target = dump:CreateSection({ name = "Target", side = "left" })
    mkPath(target)
    target:CreateInput({ name = "Find", placeholder = "name or class fragment (scoped to Path if set)",
        callback = function(t) vals.find = t end })
    target:CreateInput({ name = "Keywords", placeholder = "state scan: turn,clock,fen (empty = defaults)",
        callback = function(t) vals.kw = t end })
    target:CreateToggle({ name = "Deep trees", value = false, callback = function(v) deep = v end })

    local dumps = dump:CreateSection({ name = "Dumps", side = "right" })
    runBtn(dumps, "FULL DUMP", actFull)
    runBtn(dumps, "Capabilities", actCaps)
    runBtn(dumps, "Tree (Path)", actTree)
    runBtn(dumps, "Inspect (Path)", actInspect)
    runBtn(dumps, "List Remotes", actRemotes)
    runBtn(dumps, "Find", actFind)
    runBtn(dumps, "Scripts / Modules", actScripts)
    runBtn(dumps, "State Scan", actState)
    runBtn(dumps, "GUI Scan", actGui)
    runBtn(dumps, "Players", actPlayers)
    local danger = dump:CreateSection({ name = "Runs game code", side = "right" })
    runBtn(danger, "Require (Path = ModuleScript)", actRequire)

    -- Diff tab
    local diff = win:CreateTab({ name = "Diff" })
    local ds = diff:CreateSection({ name = "Snapshot diff", side = "left" })
    mkPath(ds)
    ds:CreateInput({ name = "Diff ignore", placeholder = "skip noisy keys: timer,fps,ping",
        description = "any key containing one of these words is left out of snapshots.",
        callback = function(t) vals.dignore = t end })
    ds:CreateToggle({ name = "Track instances", value = false, callback = function(v) trackInst = v end,
        description = "also report objects added / removed (slower, noisier in workspace)." })
    local da = diff:CreateSection({ name = "Actions", side = "right" })
    runBtn(da, "Snapshot baseline", actSnapBase)
    runBtn(da, "Diff vs baseline", actDiffBase)
    runBtn(da, "Diff vs last", actDiffLast)

    -- Spy tab
    local spy = win:CreateTab({ name = "Spy" })
    local spySec = spy:CreateSection({ name = "Remote Spy", side = "left" })
    spySec:CreateToggle({ name = "Remote Spy", value = false, callback = function(v) setSpy(v) end })
    spySec:CreateToggle({ name = "Log call stack", value = false, callback = function(v) env.UDebugTrace = v end,
        description = "adds a traceback to every C>S line (needs debug.traceback)." })
    spySec:CreateDropdown({ name = "Direction", options = { "Both", "C>S", "S>C" }, value = "Both",
        callback = function(v) spyDir = v or "Both" end })
    spySec:CreateInput({ name = "Ignore", placeholder = "hide remotes: name1,name2",
        callback = function(t) vals.ignore = t; ignore = parseSet(t) end })
    spySec:CreateInput({ name = "Only", placeholder = "show only these remotes: name1,name2",
        callback = function(t) vals.only = t; onlySet = parseSet(t) end })
    spySec:CreateSlider({ name = "Free calls per remote", range = { 5, 100 }, value = CFG.SPY_FREE, increment = 5,
        callback = function(v) CFG.SPY_FREE = v end })
    spySec:CreateToggle({ name = "Direct-call hook", value = false,
        description = "also hooks FireServer/InvokeServer themselves (hookfunction) to catch cached direct calls. a second detectable hook.",
        callback = function(v)
            useFnHook = v
            if v and spyOn then
                local okF, errF = installFnHook()
                log(okF and "direct-call hook installed" or ("direct-call hook unavailable: " .. tostring(errF)))
            end
        end })
    spySec:CreateButton({ name = "Reset counters", callback = function() counts, totals, schema, lastSig = {}, {}, {}, {}; spyStart = os.clock(); toast("Spy", "counters + schema reset") end })
    spySec:CreateButton({ name = "Remote schema", callback = function() run("schema", actSchema) end })
    spySec:CreateButton({ name = "Spy stats (calls/sec)", callback = function() run("spy stats", actSpyStats) end })

    local rep = spy:CreateSection({ name = "Copy as code", side = "right" })
    rep:CreateInput({ name = "Call #", placeholder = "id from the log (#12), empty = last",
        callback = function(t) vals.callid = t end })
    rep:CreateButton({ name = "Copy call as code", callback = function() run("copy call", actCopyCall) end })
    rep:CreateButton({ name = "Copy last 25 as code", callback = function() run("copy recent", actCopyRecent) end })
    rep:CreateButton({ name = "List recent calls", callback = function() run("recent", actRecent) end })

    -- Watch tab
    local watch = win:CreateTab({ name = "Watch" })
    local ws = watch:CreateSection({ name = "Watch & change log", side = "left" })
    mkPath(ws)
    ws:CreateInput({ name = "Extra props", placeholder = "Position,Anchored,Transparency",
        description = "watched on top of attributes, Value, Health, Text, Visible.",
        callback = function(t) vals.wprops = t end })
    ws:CreateToggle({ name = "Include descendants", value = false, callback = function(v) watchDesc = v end,
        description = "watches every value / attribute / text object under Path (cap " .. CFG.WATCH_CAP .. ")." })
    ws:CreateToggle({ name = "Log add / remove", value = true, callback = function(v) watchKids = v end })
    local wa = watch:CreateSection({ name = "Actions", side = "right" })
    runBtn(wa, "Watch Path", actWatch)
    runBtn(wa, "Watch my player", actWatchMe)
    runBtn(wa, "List watches", actWatchList)
    runBtn(wa, "Stop all watches", actUnwatch)
    local ms = watch:CreateSection({ name = "Module state", side = "left" })
    mkPath(ms)
    ms:CreateInput({ name = "Module ignore", placeholder = "skip noisy keys: clock,tick",
        callback = function(t)
            vals.mignore = t
            modIgnore = {}
            for w in t:gmatch("[^,%s]+") do modIgnore[#modIgnore + 1] = w:lower() end
        end })
    ms:CreateSlider({ name = "Poll seconds", range = { 0.25, 5 }, value = 1, increment = 0.25,
        callback = function(v) modInterval = v end })
    ms:CreateButton({ name = "Watch module (RUNS CODE)", callback = function() run("module watch", actModWatch) end })
    ms:CreateButton({ name = "List module watches", callback = function() run("module list", actModList) end })
    ms:CreateButton({ name = "Stop module watches", callback = function() run("module stop", actModStop) end })

    -- Trace tab
    local trace = win:CreateTab({ name = "Trace" })
    local tc = trace:CreateSection({ name = "Click tracer", side = "left" })
    tc:CreateToggle({ name = "Click tracer", value = false, callback = function(v) setTracer(v) end,
        description = "tap any UI element or world part: logs what it is and which scripts handle it. pair with Remote Spy." })
    local tn = trace:CreateSection({ name = "Connections", side = "right" })
    mkPath(tn)
    runBtn(tn, "Connections (Path)", actConnections)

    -- Log tab
    local logTab = win:CreateTab({ name = "Log" })
    local out = logTab:CreateSection({ name = "Output", side = "left" })
    local console = out:CreateConsole({ text = "", follow = true, maxLines = CFG.CONSOLE_LINES, height = 240 })
    ui.console = console
    out:CreateButton({ name = "Copy log (all)", callback = function()
        if type(setclipboard) ~= "function" then log("setclipboard missing on this executor, use Save log") return end
        local ok, err = pcall(setclipboard, table.concat(logBuf, "\n"))
        log(ok and ("copied " .. #logBuf .. " lines") or ("copy failed: " .. tostring(err)))
        toast(ok and "Copied" or "Copy failed", ok and (#logBuf .. " lines") or tostring(err))
    end })
    out:CreateSlider({ name = "Chunk size (lines)", range = { 100, 3000 }, value = chunkSize, increment = 100,
        callback = function(v) chunkSize = v; chunkCursor = 1 end })
    out:CreateButton({ name = "Copy next chunk", callback = copyChunk })
    out:CreateButton({ name = "Reset chunk cursor", callback = function() chunkCursor = 1; toast("Chunks", "cursor reset") end })
    out:CreateButton({ name = "Save log", callback = function()
        if type(writefile) ~= "function" then log("writefile missing on this executor") return end
        local ok, err = pcall(writefile, "UDebug_log.txt", table.concat(logBuf, "\n"))
        log(ok and "saved to workspace/UDebug_log.txt" or ("save failed: " .. tostring(err)))
        toast(ok and "Saved" or "Save failed", ok and "workspace/UDebug_log.txt" or tostring(err))
    end })
    out:CreateButton({ name = "Clear log", callback = function()
        logBuf, pending = {}, {}
        console:Clear()
    end })
    out:CreateToggle({ name = "Autoscroll", value = true, callback = function(v) console.follow = v end })

    -- Guide tab
    local guide = win:CreateTab({ name = "Guide" })
    local g1 = guide:CreateSection({ name = "Start here", side = "left" })
    g1:CreateParagraph({ title = "What this is", content = [[UDebug is a read-only toolkit for taking a Roblox game apart. It dumps the game's structure (like Dex), logs remote traffic (like SimpleSpy), diffs game state before and after an action, and watches values change live. It never fires a remote or edits game state.
Everything prints to the Log tab. Use Copy log or Save log to get it out of the game.]] })
    g1:CreateParagraph({ title = "Quick start", content = [[1. Dump tab -> Capabilities. This shows what your executor supports (hooks, clipboard, files).
2. Dump tab -> FULL DUMP for the big picture: remotes, scripts, state values, GUI.
3. Log tab -> Copy log. Paste it wherever you work.
RightShift toggles the menu (on mobile use the menu button).]] })
    g1:CreateParagraph({ title = "The Path box", content = [[Most tools take a Path: ReplicatedStorage.Remotes, workspace.Map, lp.PlayerGui.
Aliases: game, workspace, lp (your player). Names are case-sensitive and separated by dots, so instances with a dot in their name cannot be addressed.
Every tab has its own Path box and they stay in sync. Type, then tap away from the box so it commits.
A set Path also narrows scans (Find, Diff, Remotes, Watch), which makes them faster.]] })
    g1:CreateParagraph({ title = "Reading the log", content = [[#12 is a call id (use it with Copy call as code).
C>S = client to server (you fired it). S>C = server to client.
args(n) lists the arguments. A "<- returned" line is an InvokeServer reply.
caller: is the script that fired the remote. stack: is the traceback when Log call stack is on.
WATCH lines read old -> new. Diff lines read CHANGED / ADDED / REMOVED.]] })

    local g2 = guide:CreateSection({ name = "Debug playbooks", side = "right" })
    g2:CreateParagraph({ title = "Find the remote behind an action", content = [[Spy tab -> turn Remote Spy on. Do the action in game ONCE. Turn it off. Read the Log: the C>S lines are the remotes that fired, with their args.
Noisy remotes drown it? Put their names in Ignore. Want just one? Put it in Only.
Spy stats shows calls per second per remote, which exposes spam remotes (movement, pings).
Copy call as code turns a logged call into a runnable line for your own script.]] })
    g2:CreateParagraph({ title = "Find where game state lives", content = [[Diff tab. Snapshot baseline, do the thing (take a turn, buy an item, finish a round), then Diff vs baseline. Only what changed prints: values, attributes, GUI text, humanoid health.
Keys that change constantly (timers, fps) go in Diff ignore. Turn on Track instances to also see objects that appeared or vanished.
Set a Path first if the game is big. Diff vs last chains snapshots so each press compares to the previous one.]] })
    g2:CreateParagraph({ title = "Watch a value live", content = [[Set Path to the object (lp.leaderstats, a folder of values, a GUI label) and press Watch Path. Turn on Include descendants for a whole folder. Watch my player covers your attributes, leaderstats and humanoid.
Every change logs with a timestamp. Extra props adds properties like Position or Transparency.
Stop all watches clears them.]] })
    g2:CreateParagraph({ title = "Understand a UI or a feature", content = [[GUI Scan lists PlayerGui and any text that looks like a clock. Find locates objects by name or class. Inspect (with a Path) shows properties and children. Tree shows the hierarchy, Deep trees goes deeper.
Scripts / Modules lists scripts and loaded modules. Require (Path = ModuleScript) lists a module's exports and function upvalues, which is where match state often hides. It RUNS the module's code, so use it on modules that look like logic or data.]] })
    g2:CreateParagraph({ title = "Trace who sends a remote", content = [[In Spy, the caller: line names the script that fired the call. Turn on Log call stack for the full traceback. Then Inspect that script's path, or Require it if it is a ModuleScript, to read its structure.]] })

    g2:CreateParagraph({ title = "Track state hidden in module tables", content = [[Many games keep match state in Lua tables, not in Instances, so Diff and Watch never see it. Set Path to the ModuleScript and press Watch module (Watch tab). It requires the module (this RUNS its init code), then polls the returned table and the upvalues of its functions and logs MODWATCH key: old -> new.
Put noisy keys (clock, tick) in Module ignore. Raise Poll seconds if the game lags. Stop module watches clears them.]] })
    g2:CreateParagraph({ title = "Map a button to its remote", content = [[Trace tab: turn Click tracer on, and Remote Spy on. Tap a UI element in the game. The log shows the objects under your finger and the scripts connected to that button. Any remote fired within two seconds is tagged "after click on <object>".
Connections (Path) lists every handler connected to the object at Path, with script, function name and upvalues, so you can jump to the code that owns it.]] })
    g2:CreateParagraph({ title = "Document a remote's arguments", content = [[After spy has seen some traffic, Spy tab -> Remote schema. For every remote it prints each argument's type, whether it varies, enum-like string sets, numeric ranges and table keys. It reads like API docs.
Reset counters clears the schema.]] })
    g2:CreateParagraph({ title = "Copy big logs on mobile", content = [[Copy log (all) copies everything, which a phone clipboard can truncate. Copy next chunk copies the log in slices of Chunk size lines and advances each press; paste the slices in order. Reset chunk cursor starts over.]] })

    local g3 = guide:CreateSection({ name = "Limits and fixes", side = "left" })
    g3:CreateParagraph({ title = "Safety", content = [[Remote Spy hooks __namecall, which anti-cheats can detect. Use an alt and turn it off when done. Everything else only reads.
Calls fired by executor scripts are skipped by the hook, so you only see the game's own traffic.]] })
    g3:CreateParagraph({ title = "Troubleshooting", content = [[Hook unavailable: your executor lacks hookmetamethod. S>C logging still works. Check Capabilities.
Spy logs nothing: the game may call remotes through a cached function (turn on Direct-call hook), or the action never reached a remote. Try S>C, or Diff instead.
If InvokeServer calls hang with Direct-call hook on, turn it off.
Path not found: check spelling and case, and start from a service (ReplicatedStorage, workspace).
Big games are slow to scan: set a Path.
The on-screen log keeps the last 160 lines. Copy log and Save log always have the full history.]] })

    -- push batched lines into the console (one render per batch)
    threads.flush = task.spawn(function()
        while true do
            task.wait(0.3)
            if #pending > 0 then
                local batch = table.concat(pending, "\n")
                pending = {}
                pcall(function() console:Append(batch) end)
            end
        end
    end)

    ------------------------------------------------------------------
    -- cleanup
    ------------------------------------------------------------------
    env.UDebugCleanup = function()
        spyOn = false
        env.UDebugTrace = false
        for _, t in pairs(threads) do pcall(task.cancel, t) end
        for g in pairs(conns) do clearConns(g) end
        env.UDebugSpyFn = nil
        pcall(function() win:Unload() end)
        pcall(function() if type(lib.Destroy) == "function" then lib:Destroy() end end)
        env.UDebugCleanup = nil
    end

    log("UDebug v4.0.0 ready. PlaceId " .. game.PlaceId .. ". Read the Guide tab. RightShift toggles the menu.")
end)

if not okMain then
    warn("[UDebug] fatal: " .. tostring(errMain))
    if type(env.UDebugCleanup) == "function" then pcall(env.UDebugCleanup) end
end
