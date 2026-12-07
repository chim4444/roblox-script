local v_u_103 = game:GetService("Players")
local v104 = game:GetService("ReplicatedStorage")
local v_u_105 = game:GetService("HttpService")
local v_u_106 = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local evalTweenInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local v107 = v104:FindFirstChild("ChessClient")
local v108 = v104:FindFirstChild("Chess")
if game.PlaceId == 130878180532794 and (v108 and v107) then
	local v_u_109 = require(v108:WaitForChild("Engine"))
	local v_u_110 = require(v108:WaitForChild("Bot"))
	local v_u_111 = require(v107:WaitForChild("App"))
	local v_u_112 = { 100, 320, 335, 500, 950, 20000 }
	local v_u_113 = v_u_109.moveFrom
	local v_u_114 = v_u_109.moveTo
	local v_u_115 = v_u_109.movePromo
	local v_u_116 = v_u_109.moveFlag
	local v_u_117 = math.abs
	local v_u_118 = math.max
	local v_u_119 = math.min
	local v_u_120 = os.clock
	local function v_u_237(p_u_121, p_u_122)
		local v123 = v_u_120()
		local v_u_124 = v123 + p_u_122.seconds
		local v_u_125 = v123
		local v_u_126 = 0
		local v_u_127 = false
		local v_u_128 = {}
		local v_u_129 = {}
		local v_u_130 = {}
		local v_u_131 = {}
		local v_u_132 = {}
		local function v_u_134()
			v_u_126 = v_u_126 + 1
			if v_u_126 % 32 ~= 0 then return not v_u_127 end
			local v133 = v_u_120()
			if v133 - v_u_125 >= p_u_122.slice and v133 < v_u_124 then
				task.wait()
				v133 = v_u_120()
				v_u_125 = v133
			end
			v_u_127 = v_u_124 <= v133 and true or p_u_122.cancelled()
			return not v_u_127
		end
		local function v_u_135()
			return p_u_121.halfmove >= 100 and true or (p_u_121:repetitionCount() >= 3 and true or p_u_121:insufficientMaterial())
		end
		local function v_u_138(p136)
			local v137
			if p_u_121.board[v_u_114(p136)] == 0 and v_u_116(p136) ~= v_u_109.F_EP then
				v137 = v_u_115(p136) == 0
			else
				v137 = false
			end
			return v137
		end
		local function v_u_148(p139, p140, p141)
			local v142 = table.create(#p139)
			for v143, v144 in ipairs(p139) do
				local v145 = v_u_117(p_u_121.board[v_u_114(v144)])
				if v_u_116(v144) == v_u_109.F_EP then v145 = v_u_109.PAWN end
				local v146 = v_u_115(v144)
				if v144 == p140 then
					v142[v143] = 1000000
				elseif v145 == 0 and v146 == 0 then
					if v144 == v_u_130[p141] then
						v142[v143] = 10000
					elseif v144 == v_u_131[p141] then
						v142[v143] = 9000
					else
						v142[v143] = v_u_129[v144 * p_u_121.side] or 0
					end
				else
					local v147 = v_u_117(p_u_121.board[v_u_113(v144)])
					v142[v143] = 12000 + (v_u_112[v145] or 0) * 16 - (v_u_112[v147] or 0) + (v_u_112[v146] or 0)
				end
			end
			return v142
		end
		local function v_u_158(p149, p150, p151)
			local v152 = p151
			for v153 = p151 + 1, #p149 do
				if p150[v153] > p150[p151] then p151 = v153 end
			end
			local v154 = p149[v152]; local v155 = p149[p151]
			p149[p151] = v154; p149[v152] = v155
			local v156 = p150[v152]; local v157 = p150[p151]
			p150[p151] = v156; p150[v152] = v157
			return p149[v152]
		end
		local function v_u_178(p159, p160, p161, p162)
			if not v_u_134() then return 0 end
			local v163 = p_u_121:inCheck()
			local v164
			if v163 then
				v164 = p_u_121:legalMoves()
				if #v164 == 0 then return -30000 + p161 end
			else
				v164 = v_u_132[p161]
				if v164 then table.clear(v164) else v164 = {}; v_u_132[p161] = v164 end
				local v165 = p_u_121:genPseudo(v164, false)
				local v166 = p_u_121.side
				local v167 = false
				for v168 = 1, v165 do
					p_u_121:makeMove(v164[v168])
					v167 = not p_u_121:isAttacked(p_u_121.kingSq[v166], -v166)
					p_u_121:undoMove()
					if v167 then break end
				end
				if not v167 then return 0 end
			end
			if v_u_135() then return 0 end
			if p161 >= 80 then return v_u_110.evaluate(p_u_121) end
			if not v163 then
				local v169 = v_u_110.evaluate(p_u_121)
				if p160 <= v169 then return v169 end
				p159 = v_u_118(p159, v169)
				if p162 <= 0 then return p159 end
				local v170 = 0
				for _, v171 in ipairs(v164) do
					if not v_u_138(v171) then v170 = v170 + 1; v164[v170] = v171 end
				end
				for v172 = #v164, v170 + 1, -1 do v164[v172] = nil end
			end
			local v173 = v_u_148(v164, nil, p161)
			for v174 = 1, #v164 do
				local v175 = v_u_158(v164, v173, v174)
				local v176 = p_u_121.side
				p_u_121:makeMove(v175)
				local v177
				if v163 or not p_u_121:isAttacked(p_u_121.kingSq[v176], -v176) then
					v177 = -v_u_178(-p160, -p159, p161 + 1, p162 - 1)
				else
					v177 = nil
				end
				p_u_121:undoMove()
				if v_u_127 then return 0 end
				if v177 then
					if p160 <= v177 then return v177 end
					p159 = v_u_118(p159, v177)
				end
			end
			return p159
		end
		local function v_u_207(p179, p180, p181, p182)
			if p179 <= 0 then return v_u_178(p180, p181, p182, 10) end
			if not v_u_134() then return 0 end
			local v183 = p_u_121.h1
			local v184 = p_u_121.h2
			local v185 = p_u_121.halfmove
			local v186 = bit32.band(v183, 65535)
			local v187 = v_u_128[v186]
			local v188 = p_u_121:repetitionCount()
			if v187 and (v187.h1 ~= v183 or (v187.h2 ~= v184 or (v187.half ~= v185 or v188 > 1))) then v187 = nil end
			if v187 and p179 <= v187.depth then
				local v189 = v187.score
				if v189 > 29000 then v189 = v189 - p182
				elseif v189 < -29000 then v189 = v189 + p182 end
				if v187.bound == 0 or v187.bound == 1 and p181 <= v189 or v187.bound == -1 and v189 <= p180 then
					return v189
				end
			end
			local v190 = p_u_121:inCheck()
			local v191 = p_u_121:legalMoves()
			if #v191 == 0 then return v190 and -30000 + p182 or 0 end
			if v185 >= 100 or (v188 >= 3 or p_u_121:insufficientMaterial()) then return 0 end
			local v192 = v_u_148
			local v193 = v187 and v187.best or v187
			local v194 = v192(v191, v193, p182)
			local v195 = v191[1]
			local v196 = p180
			local v197 = -32000
			for v198 = 1, #v191 do
				local v199 = v_u_158(v191, v194, v198)
				local v200 = v_u_138(v199)
				p_u_121:makeMove(v199)
				local v201 = nil
				if v198 == 1 then
					v201 = -v_u_207(p179 - 1, -p181, -v196, p182 + 1)
				else
					local v202 = p179 >= 3 and v198 >= 5 and (v200 and not (v190 or p_u_121:inCheck()))
					if v202 then
						v202 = v199 ~= v_u_130[p182] and p181 == v196 + 1
					end
					if v202 then
						v201 = -v_u_207(p179 - 2, -v196 - 1, -v196, p182 + 1)
					end
					if not v_u_127 and (v201 == nil or v196 < v201) then
						v201 = -v_u_207(p179 - 1, -v196 - 1, -v196, p182 + 1)
						if not v_u_127 and (v196 < v201 and v201 < p181) then
							v201 = -v_u_207(p179 - 1, -p181, -v196, p182 + 1)
						end
					end
				end
				p_u_121:undoMove()
				if v_u_127 then return 0 end
				if v197 < v201 then v195 = v199; v197 = v201 end
				v196 = v_u_118(v196, v201)
				if p181 <= v196 then
					if v200 then
						if v_u_130[p182] ~= v199 then
							v_u_131[p182] = v_u_130[p182]
							v_u_130[p182] = v199
						end
						local v204 = v199 * p_u_121.side
						v_u_129[v204] = v_u_119(8000, (v_u_129[v204] or 0) + p179 * p179)
					end
					break
				end
			end
			if v188 < 2 and (not v187 or v187.depth <= p179) then
				local v205
				if v197 > 29000 then v205 = v197 + p182
				elseif v197 < -29000 then v205 = v197 - p182
				else v205 = v197 end
				local v206 = v_u_128[v186] or {}
				v206.h1 = v183; v206.h2 = v184; v206.half = v185
				v206.depth = p179; v206.best = v195; v206.score = v205
				v206.bound = v197 <= p180 and -1 or (p181 <= v197 and 1 or 0)
				v_u_128[v186] = v206
			end
			return v197
		end
		local function v213(p208, p209)
			local v210 = {}
			for _ = 1, p209 do
				if not (p208 and table.find(p_u_121:legalMoves(), p208)) then break end
				v210[#v210 + 1] = p_u_121:moveToUci(p208)
				p_u_121:makeMove(p208)
				local v212 = p_u_121.h1
				p208 = v_u_128[bit32.band(v212, 65535)]
				if p208 then
					if p208.h1 == p_u_121.h1 and p208.h2 == p_u_121.h2 and p208.half == p_u_121.halfmove then
						p208 = p208.best
					else
						p208 = false
					end
				end
			end
			for _ = 1, #v210 do p_u_121:undoMove() end
			return v210
		end
		local v214 = p_u_121:legalMoves()
		if #v214 == 0 then
			return {
				["terminal"] = p_u_121:inCheck() and "Checkmate" or "Stalemate",
				["nodes"] = 0, ["depth"] = 0, ["elapsed"] = 0, ["lines"] = {}
			}
		end
		if v_u_135() then
			return { ["terminal"] = "Draw", ["nodes"] = 0, ["depth"] = 0, ["elapsed"] = 0, ["lines"] = {} }
		end
		local v215 = p_u_121.side
		local v216 = v_u_119(p_u_122.lines, #v214)
		local v217 = v214[1]
		local v218 = v_u_207
		local v219 = v_u_127
		local v220 = v_u_126
		local v221 = -32000
		for _, v222 in ipairs(v214) do
			p_u_121:makeMove(v222)
			local v223 = -v_u_110.evaluate(p_u_121)
			p_u_121:undoMove()
			if v221 < v223 then v217 = v222; v221 = v223 end
		end
		local v224 = {
			["best"] = p_u_121:moveToUci(v217),
			["score"] = v221 * v215,
			["depth"] = 0, ["nodes"] = 0, ["elapsed"] = 0, ["lines"] = {}
		}
		for v225 = 1, p_u_122.depth do
			if v_u_124 <= v_u_120() or p_u_122.cancelled() then break end
			local v226 = v_u_148(v214, v217, 0)
			local v227 = {}
			for v228 = 1, #v214 do
				local v229 = v_u_158(v214, v226, v228)
				local v230 = v227[v216] and (v227[v216].score or -32000) or -32000
				p_u_121:makeMove(v229)
				local v231 = -v218(v225 - 1, -32000, -v230, 1)
				p_u_121:undoMove()
				if v219 then break end
				if #v227 < v216 or v230 < v231 then
					v227[#v227 + 1] = { ["move"] = v229, ["score"] = v231 }
					table.sort(v227, function(p232, p233) return p232.score > p233.score end)
					if v216 < #v227 then table.remove(v227) end
				end
			end
			if v219 then break end
			local v234 = {}
			for _, v235 in ipairs(v227) do
				v234[#v234 + 1] = {
					["moves"] = v213(v235.move, v_u_119(v225, 12)),
					["score"] = v235.score * v215
				}
			end
			v217 = v227[1].move
			v224 = {
				["best"] = p_u_121:moveToUci(v217),
				["score"] = v227[1].score * v215,
				["depth"] = v225, ["nodes"] = v220,
				["elapsed"] = v_u_120() - v123, ["lines"] = v234
			}
			if p_u_122.progress then p_u_122.progress(v224) end
			if v_u_117(v227[1].score) > 29000 then break end
		end
		if p_u_122.cancelled() then return nil end
		v224.nodes = v220
		v224.elapsed = v_u_120() - v123
		return v224
	end
	local function v_u_246(p238, p239)
		local v240 = v_u_109.new(p238)
		for v241, v242 in ipairs(p239 or {}) do
			local v243 = v240:moveFromUci(v242)
			local v244 = v243 and v243 ~= 0 or v243
			assert(v244, "Invalid recorded move at ply " .. v241)
			v240:makeMove(v243)
		end
		return v240
	end
	local function v_u_267(p247, p248, p249)
		local v250 = p249 or {}
		local v251 = v250.strength or 100
		local v252 = math.clamp(v251, 25, 100)
		local v253 = v_u_237
		local v254 = v250.position or v_u_246(p247, p248)
		local v255 = {}
		v255.seconds = math.clamp(v250.seconds or 3, 0.05, 45)
		v255.depth   = math.clamp(math.floor(v250.depth or 18), 1, 32)
		local v261 = v252 < 100 and 3 or 1
		v255.lines   = math.clamp(math.floor(v250.lines or 1), v261, 3)
		v255.slice   = math.clamp(v250.slice or 0.007, 0.002, 0.014)
		v255.cancelled = v250.cancelled or function() return false end
		v255.progress  = v250.progress
		local v263 = v253(v254, v255)
		if v263 and (v252 < 100 and v_u_117(v263.score or 0) < 29000) then
			local v264 = (100 - v252) * 3
			local v265 = {}
			for _, v266 in ipairs(v263.lines) do
				if v_u_117(v266.score - v263.score) <= v264 then v265[#v265 + 1] = v266 end
			end
			if #v265 > 1 and math.random() < (100 - v252) / 75 then
				v263.best = v265[math.random(#v265)].moves[1]
			end
		end
		return v263
	end
	if ... == "engine-only" then
		return v_u_267
	else
		local v268 = getgenv
		local v_u_269 = type(v268) == "function" and getgenv() or _G
		local v270 = v_u_269.NoicRoChessStandalone
		local v_u_271 = {
			["Preset"]          = "Max",
			["Depth"]           = 32,
			["ThinkTime"]       = 12,
			["Strength"]        = 100,
			["Lines"]           = 1,
			["AutoPlay"]        = false,
			["Hints"]           = true,
			["AutoRematch"]     = false,
			["SearchDelay"]     = 3,
			["MinDelay"]        = 0,
			["MaxDelay"]        = 0,
			["ClockAware"]      = true,
			["OpponentAnalysis"]= false,
			["EngineAlerts"]    = false,
			["AlertMinMoves"]   = 10,
			["AlertMatchRate"]  = 90,
			["PuzzleAutoSolve"] = false,
			["ShowEvalBar"]     = true,
		}
		if v270 then
			local v272 = v270.Settings
			if type(v272) == "table" then
				for v273, v274 in pairs(v_u_271) do
					local v275 = v270.Settings[v273]
					if type(v275) == type(v274) then v_u_271[v273] = v275 end
				end
			end
		end
		if v270 then
			local v276 = v270.Unload
			if type(v276) == "function" then pcall(v270.Unload) end
		end
		local v_u_277 = {
			["Running"]     = true,
			["Settings"]    = v_u_271,
			["Connections"] = {},
			["Generation"]  = 0,
			["Analyse"]     = v_u_267,
			["EvalBar"]     = nil,
			-- alien gambit book: active whenever AutoPlay is on and playing white
			["AlienGambitBook"] = {
				[""]                                          = "e2e4",
				["e2e4 c7c6"]                                 = "d2d4",
				["e2e4 c7c6 d2d4 d7d5"]                      = "b1c3",
				["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4"]            = "f1c4",
				["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 f1c4 g8f6"] = "e1g1",
			},
		}
		local v_u_278 = Color3.fromRGB(159, 219, 102)
		local v_u_279 = Color3.fromRGB(255, 156, 77)
		local v_u_280 = { ["q"] = 5, ["r"] = 4, ["b"] = 3, ["n"] = 2 }
		local v_u_281 = {}
		local v_u_282 = {}
		local v_u_283 = nil
		local v_u_284 = nil
		local v_u_285 = nil
		local v_u_286 = nil
		local v_u_287 = nil
		local v_u_288 = nil
		local v_u_289 = nil
		local v_u_290 = nil
		local v_u_291 = nil
		local v_u_292 = false
		local function v_u_294(p293)
			if v_u_277.Status ~= p293 then
				v_u_277.Status = p293
				if v_u_284 then v_u_284:Set(p293) end
			end
		end
		local function v_u_297()
			local v_u_295 = v_u_277.OpponentMarkedBoard
			v_u_277.OpponentMarkedBoard = nil
			v_u_277.OpponentMarkedMove  = nil
			if v_u_295 then
				pcall(function() v_u_295:setArrow("noic-opponent-hint", nil) end)
			end
		end
		local function v_u_301(p298)
			if v_u_277.MarkedBoard then
				local v_u_299 = v_u_277.MarkedBoard
				v_u_277.MarkedBoard = nil
				v_u_277.MarkedMove  = nil
				pcall(function()
					v_u_299:setArrow("noic-local-hint", nil)
					v_u_299:setTint("noic-local-hint", nil)
				end)
			end
			if not p298 then v_u_297() end
		end
		local function v_u_307()
			v_u_277.Generation = v_u_277.Generation + 1
			v_u_277.Result             = nil
			v_u_277.ResultFen          = nil
			v_u_277.AttemptedFen       = nil
			v_u_277.OpponentResult     = nil
			v_u_277.OpponentFen        = nil
			v_u_277.OpponentAttemptedFen = nil
			v_u_277.OpponentSample     = nil
			v_u_277.LastReviewedReply  = nil
			v_u_277.PuzzleAttemptedFen = nil
			if v_u_287 then v_u_287:Set(v_u_271.OpponentAnalysis and "Waiting for opponent" or "Off") end
			if v_u_288 then v_u_288:Set("") end
			v_u_301()
		end
		local function v_u_313(p308)
			local v_u_309 = v_u_111.board
			if v_u_309 and p308 then
				if v_u_277.MarkedBoard and v_u_277.MarkedBoard ~= v_u_309 then v_u_301() end
				if v_u_277.MarkedBoard == v_u_309 and v_u_277.MarkedMove == p308 and
					(v_u_309.arrows and v_u_309.arrows["noic-local-hint"]) then return end
				local v_u_310 = v_u_109.algToIndex64(p308:sub(1, 2))
				local v_u_311 = v_u_109.algToIndex64(p308:sub(3, 4))
				if v_u_310 ~= nil and v_u_311 ~= nil then
					if pcall(function()
						v_u_309:setTint("noic-local-hint", v_u_310, v_u_278, 0.34)
						v_u_309:setArrow("noic-local-hint", v_u_310, v_u_311, v_u_278, 0.15)
					end) then
						v_u_277.MarkedBoard = v_u_309
						v_u_277.MarkedMove  = p308
					end
				end
			end
		end
		local function v_u_319(p314)
			if v_u_271.OpponentAnalysis and p314 and v_u_111.board then
				local v_u_315 = v_u_111.board
				if v_u_277.OpponentMarkedBoard ~= v_u_315 then v_u_297() end
				if v_u_277.OpponentMarkedMove == p314 and
					(v_u_315.arrows and v_u_315.arrows["noic-opponent-hint"]) then return end
				local v_u_316 = v_u_109.algToIndex64(p314:sub(1, 2))
				local v_u_317 = v_u_109.algToIndex64(p314:sub(3, 4))
				if v_u_316 ~= nil and v_u_317 ~= nil then
					if pcall(function()
						v_u_315:setArrow("noic-opponent-hint", v_u_316, v_u_317, v_u_279, 0.1)
					end) then
						v_u_277.OpponentMarkedBoard = v_u_315
						v_u_277.OpponentMarkedMove  = p314
					end
				end
			end
		end
		local function v_u_323(p320)
			local v321 = p320 and ((p320.kind == "bot" or p320.kind == "online") and
				((p320.myColor == v_u_109.WHITE or p320.myColor == v_u_109.BLACK) and p320.engine))
			if v321 then
				v321 = type(p320.ucis) == "table" and p320.viewPly == #p320.ucis
			end
			return v321
		end
		local function v_u_326(p324)
			local v325 = v_u_323(p324) and not p324.over
			if v325 then v325 = p324:isMyTurn() end
			return v325
		end
		local function v_u_330(p327)
			if v_u_117(p327) <= 29000 then
				return string.format("%+.2f", p327 / 100)
			end
			local v328 = p327 > 0 and "White" or "Black"
			local v329 = (30000 - v_u_117(p327)) / 2
			return v328 .. " mate " .. math.ceil(v329)
		end
		local function v_u_350(p331, p332)
			if not v_u_271.EngineAlerts then return end
			local v333 = v_u_277.OpponentSample
			if not v333 or v333.Session ~= p331 or v333.Ply ~= p332 - 1 or
				v333.Fullmove <= 6 or v333.LegalCount <= 1 or v333.Search.depth < 4 then return end
			local v_u_334 = v_u_277.OpponentStats
			if not v_u_334 or v_u_334.Session ~= p331 then
				v_u_334 = { ["Session"] = p331, ["Samples"] = {}, ["Seen"] = {}, ["Notified"] = false }
				v_u_277.OpponentStats = v_u_334
			end
			if v_u_334.Seen[p332] then return end
			v_u_334.Seen[p332] = true
			local v335 = p331.ucis[p332]
			local v336 = v333.Search
			local v337 = v335 == v336.best
			if not v337 then
				for _, v338 in ipairs(v336.lines) do
					if v338.moves[1] == v335 then
						v337 = v_u_118(0, (v336.score - v338.score) * v333.Side) <= 30
						break
					end
				end
			end
			v_u_334.Samples[#v_u_334.Samples + 1] = v337
			if #v_u_334.Samples > v_u_118(12, v_u_271.AlertMinMoves) then
				table.remove(v_u_334.Samples, 1)
			end
			local v_u_339 = 0
			for _, v340 in ipairs(v_u_334.Samples) do if v340 then v_u_339 = v_u_339 + 1 end end
			v_u_334.Matches = v_u_339
			v_u_334.Rate    = v_u_339 / #v_u_334.Samples * 100
			if v_u_289 then
				v_u_289:Set(string.format("Engine matches %d/%d (%d%%)",
					v_u_339, #v_u_334.Samples, math.floor(v_u_334.Rate + 0.5)))
			end
			if not v_u_334.Notified and #v_u_334.Samples >= v_u_271.AlertMinMoves
				and v_u_334.Rate >= v_u_271.AlertMatchRate then
				local v345 = p331[p331.myColor == v_u_109.WHITE and "black" or "white"]
				local v_u_346 = type(v345) ~= "table" or v345.display or (v345.name or "Opponent")
				if pcall(function()
					v_u_283:Notify({
						["title"]    = "Engine-like play",
						["content"]  = string.format(
							"%s matched %d/%d analysed moves within 0.30 pawns. This pattern alone cannot establish cheating.",
							tostring(v_u_346), v_u_339, #v_u_334.Samples),
						["duration"] = 8
					})
				end) then
					v_u_334.Notified = true
				end
			end
		end
		-- eval bar update helper
		local function updateEvalBar(score, depth)
			local eb = v_u_277.EvalBar
			if not eb then return end
			if not v_u_271.ShowEvalBar then return end
			-- t: 0 = black winning, 1 = white winning
			-- white fill grows from right, so Size.X.Scale = t
			local t = math.clamp(math.atan(score / 400) / math.pi + 0.5, 0, 1)
			TweenService:Create(eb.whiteFill, evalTweenInfo, {
				Size = UDim2.new(t, 0, 1, 0)
			}):Play()
			eb.score.Text = v_u_330(score)
			eb.depth.Text = "d" .. tostring(depth or 0)
		end
		local function v_u_357(p351)
			v_u_277.Result = p351
			if v_u_285 then
				local nps = math.floor(p351.nodes / v_u_118(p351.elapsed, 0.001))
				v_u_285:Set(string.format("Depth %d  |  %d nodes  |  %d n/s", p351.depth, p351.nodes, nps))
				for v354, v355 in ipairs(v_u_282) do
					local v356 = p351.lines[v354]
					v355:Set(not v356 and "" or
						v_u_330(v356.score) .. "   " ..
						table.concat(v356.moves, " ", 1, v_u_119(5, #v356.moves)))
				end
			end
			updateEvalBar(p351.score or 0, p351.depth)
		end
		local function v_u_361(p358)
			local v359 = p358.clocks and p358.clocks[p358.myColor]
			if type(v359) ~= "number" then return math.huge end
			if type(p358.turnStart) == "number" then
				v359 = v359 - (workspace:GetServerTimeNow() - p358.turnStart) * 1000
			end
			return v_u_118(0, v359 / 1000)
		end
		local function v_u_365(p362, p363, p364)
			if v_u_326(p362) and v_u_111.session == p362 and p362.engine:getFen() == p363 then
				if p362.engine:moveFromUci(p364) then
					v_u_277.AttemptedFen = p363
					v_u_294(
						v_u_111.onBoardMove(
							v_u_109.algToIndex64(p364:sub(1, 2)),
							v_u_109.algToIndex64(p364:sub(3, 4)),
							v_u_280[p364:sub(5)] or 0, false
						) == true and ("Played " .. p364) or "Move rejected")
				else
					v_u_294("Move invalidated")
				end
			end
		end
		local function v_u_370(p366, p367)
			local ok, pos = pcall(v_u_246, p366.startFen or v_u_109.START_FEN, table.clone(p366.ucis))
			if ok and pos:getFen() == p367 then return pos end
			return v_u_109.new(p367)
		end
		local function v_u_375(p371)
			local v372 = p371 and ((p371.kind == "puzzle" or p371.kind == "rush") and p371.engine)
			if v372 then
				v372 = type(p371.ucis) == "table" and type(p371.pz) == "table" and p371.viewPly == #p371.ucis
			end
			return v372
		end
		local function v_u_377(p376)
			if v_u_290 then v_u_290:Set(p376) end
		end
		function v_u_277.SolvePuzzle()
			local v378 = v_u_111.session
			if not v_u_375(v378) then v_u_377("Open a puzzle first"); return false end
			if v378.pz.done or v378.pz.wrong or v378.over then
				v_u_377(v378.pz.done and "Solved" or "Puzzle ended"); return false
			end
			v_u_277.Manual = false
			v_u_307()
			v_u_277.PuzzleRequest = v378
			v_u_377("Ready to solve")
			return true
		end
		local function v_u_395(p_u_379, p_u_380)
			local v_u_381 = v_u_277.Generation
			local v_u_382 = p_u_379.pz
			local function v_u_385()
				local bad = not v_u_277.Running
					or v_u_277.Generation ~= v_u_381
					or v_u_111.session ~= p_u_379
					or p_u_379.pz ~= v_u_382
					or p_u_379.over
					or v_u_382.done or v_u_382.wrong or v_u_382.busy
					or not p_u_379:isMyTurn()
				if not bad then
					if p_u_379.engine:getFen() == p_u_380 then
						bad = not (v_u_271.PuzzleAutoSolve or v_u_277.PuzzleRequest == p_u_379)
					else
						bad = true
					end
				end
				return bad
			end
			local v387 = type(v_u_382.sol) == "table" and v_u_382.sol[v_u_382.step] or false
			local function v391(p388)
				if type(p388) ~= "string" then return false end
				local mv = p_u_379.engine:moveFromUci(p388)
				return mv ~= nil and mv ~= 0
			end
			if not v391(v387) then
				v_u_377("Searching for solution")
				local v393 = v_u_267(p_u_380, nil, {
					["position"]  = v_u_370(p_u_379, p_u_380),
					["seconds"]   = v_u_271.ThinkTime,
					["depth"]     = v_u_271.Depth,
					["strength"]  = 100,
					["lines"]     = 1,
					["cancelled"] = v_u_385,
					["progress"]  = function(p392)
						if not v_u_385() then
							v_u_357(p392)
							v_u_377("Searching depth " .. p392.depth)
							if v_u_271.Hints then v_u_313(p392.best) end
						end
					end
				})
				if not v393 or v_u_385() then return end
				v_u_357(v393)
				v387 = v393.best
			end
			if v_u_385() then return end
			v_u_277.PuzzleAttemptedFen = p_u_380
			if v391(v387) then
				v_u_291:Set(v387)
				v_u_377("Playing " .. v387)
				local res = v_u_111.onBoardMove(
					v_u_109.algToIndex64(v387:sub(1, 2)),
					v_u_109.algToIndex64(v387:sub(3, 4)),
					v_u_280[v387:sub(5)] or 0, false)
				v_u_301()
				v_u_377(res == true and "Waiting for puzzle response" or "Move rejected")
			else
				v_u_377("No legal solution found")
			end
		end
		local function v_u_400(p396, p397, p398)
			if p396.best then
				v_u_277.OpponentResult = { ["Search"] = p396, ["Fen"] = p397, ["Ply"] = p398 }
				v_u_287:Set(string.format("Best reply %s   |   Depth %d", p396.best, p396.depth))
				local v399 = p396.lines[1] and p396.lines[1].moves or { p396.best }
				v_u_288:Set(v_u_330(p396.score) .. "   " ..
					table.concat(v399, " ", 1, v_u_119(5, #v399)))
				v_u_319(p396.best)
			end
		end
		local function v_u_404(p401, p402)
			if v_u_271.OpponentAnalysis then
				for _, v403 in ipairs(p401.lines) do
					if v403.moves[1] == p401.best and v403.moves[2] then
						v_u_287:Set("After " .. p401.best .. ", expect " .. v403.moves[2])
						v_u_288:Set(v_u_330(v403.score) .. "   " ..
							table.concat(v403.moves, " ", 2, v_u_119(5, #v403.moves)))
						v_u_277.OpponentResult = {
							["Ply"]      = p402 + 1,
							["Expected"] = v403.moves[2],
							["After"]    = p401.best
						}
						return
					end
				end
			end
		end
		local function v_u_417(p_u_405, p_u_406)
			local v_u_407 = v_u_277.Generation
			local v_u_408 = #p_u_405.ucis
			local function v_u_409()
				return not v_u_277.Running
					or v_u_407 ~= v_u_277.Generation
					or not (v_u_271.OpponentAnalysis or v_u_271.EngineAlerts)
					or v_u_111.session ~= p_u_405
					or not v_u_323(p_u_405)
					or p_u_405.over
					or p_u_405:isMyTurn()
					or #p_u_405.ucis ~= v_u_408
					or p_u_405.engine:getFen() ~= p_u_406
			end
			local v410     = v_u_370(p_u_405, p_u_406)
			local v_u_411  = #v410:legalMoves()
			local v_u_412  = v410.fullmove
			local v_u_413  = v410.side
			if v_u_271.EngineAlerts and v_u_289 then
				if v_u_412 <= 6 then v_u_289:Set("Opening moves excluded")
				elseif v_u_411 <= 1 then v_u_289:Set("Forced move excluded")
				elseif not v_u_277.OpponentStats then v_u_289:Set("Waiting for a depth-4 comparison") end
			end
			local function v415(p414)
				if not v_u_409() then
					v_u_400(p414, p_u_406, v_u_408)
					if v_u_271.EngineAlerts and p414.depth >= 4 then
						v_u_277.OpponentSample = {
							["Session"]    = p_u_405,
							["Ply"]        = v_u_408,
							["Fullmove"]   = v_u_412,
							["LegalCount"] = v_u_411,
							["Side"]       = v_u_413,
							["Search"]     = p414
						}
					end
				end
			end
			local v416 = v_u_267(p_u_406, nil, {
				["position"]  = v410,
				["lines"]     = v_u_271.EngineAlerts and 3 or 1,
				["seconds"]   = v_u_119(v_u_271.ThinkTime, 2),
				["depth"]     = v_u_271.Depth,
				["cancelled"] = v_u_409,
				["progress"]  = v415
			})
			if v416 and not v_u_409() then
				v415(v416)
				v_u_277.OpponentFen = p_u_406
			end
		end
		local function v_u_422(p418)
			local v419 = v_u_277.OpponentResult
			local v420 = #p418.ucis
			v_u_350(p418, v420)
			if v420 < 1 or v_u_277.LastReviewedReply == v420 then return end
			v_u_277.LastReviewedReply = v420
			if v419 and v419.Ply == v420 - 1 and (not v419.After or p418.ucis[v420 - 1] == v419.After) then
				local v421 = v419.Expected or v419.Search.best
				v_u_287:Set("Played " .. p418.ucis[v420] .. "   |   Expected " .. v421)
			else
				v_u_287:Set("Played " .. p418.ucis[v420])
				v_u_288:Set("")
			end
		end
		local function v_u_432(p_u_423, p_u_424)
			local v_u_425 = v_u_277.Generation
			local function v_u_426()
				return not v_u_277.Running
					or v_u_425 ~= v_u_277.Generation
					or v_u_111.session ~= p_u_423
					or not v_u_326(p_u_423)
					or p_u_423.engine:getFen() ~= p_u_424
			end
			local v427 = v_u_271.ThinkTime
			if v_u_271.ClockAware then
				v427 = v_u_119(v427, v_u_118(0.05, v_u_361(p_u_423) / 18))
			end
			local v428 = v_u_120()
			local v429 = v_u_271.MinDelay + math.random() * v_u_118(0, v_u_271.MaxDelay - v_u_271.MinDelay)
			if v_u_271.ClockAware then
				v429 = v_u_119(v429, v_u_361(p_u_423) * 0.12)
			end
			local v431 = v_u_267(p_u_424, nil, {
				["position"]  = v_u_370(p_u_423, p_u_424),
				["seconds"]   = v427,
				["depth"]     = v_u_271.Depth,
				["strength"]  = v_u_271.Strength,
				["lines"]     = v_u_271.Lines,
				["cancelled"] = v_u_426,
				["progress"]  = function(p430)
					if not v_u_426() then
						v_u_357(p430)
						if v_u_271.Hints then v_u_313(p430.best) end
					end
				end
			})
			if v431 and not v_u_426() then
				v_u_357(v431)
				v_u_277.ResultFen = p_u_424
				-- alien gambit: active automatically whenever AutoPlay is on and playing white
				if v_u_271.AutoPlay and p_u_423.myColor == v_u_109.WHITE and v431.best then
					local key = table.concat(p_u_423.ucis, " ")
					local bm  = v_u_277.AlienGambitBook[key]
					if bm then
						local mv = p_u_423.engine:moveFromUci(bm)
						if mv and mv ~= 0 then
							v431.best = bm
						end
					end
				end
				v_u_294(v431.best or v431.terminal or "No move")
				if v_u_271.Hints and v431.best then v_u_313(v431.best) end
				v_u_404(v431, #p_u_423.ucis)
				if v_u_271.AutoPlay and v431.best then
					while v_u_120() - v428 < v429 and v_u_271.AutoPlay and not v_u_426() do
						task.wait(0.05)
					end
					if v_u_271.AutoPlay and not v_u_426() then
						v_u_365(p_u_423, p_u_424, v431.best)
					end
				end
			end
		end
		local function v_u_439(p_u_433, p_u_434)
			if v_u_277.Busy then
				v_u_294("Stop the current search first")
				return
			end
			v_u_307()
			v_u_277.Manual = true
			v_u_277.Busy   = true
			local v_u_435  = v_u_277.Generation
			v_u_294("Analysing position")
			task.spawn(function()
				local ok, res = pcall(v_u_267, p_u_433, p_u_434, {
					["seconds"]   = v_u_271.ThinkTime,
					["depth"]     = v_u_271.Depth,
					["lines"]     = v_u_271.Lines,
					["cancelled"] = function()
						return not v_u_277.Running or v_u_277.Generation ~= v_u_435
					end,
					["progress"]  = function(p436)
						if v_u_277.Running and v_u_435 == v_u_277.Generation then
							v_u_357(p436)
						end
					end
				})
				v_u_277.Busy = false
				if v_u_277.Running and v_u_435 == v_u_277.Generation then
					if ok and res then
						v_u_357(res)
						v_u_294(res.best or res.terminal or "No move")
					elseif not ok then
						v_u_294("Position search failed")
						warn("[Noic RoChess] " .. tostring(res))
					end
				end
			end)
		end
		local function v_u_455(p456)
			local v441, v442, v443, v444, v445, v446 =
				p456:match("^([prnbqkPRNBQK1-8/]+)%s+([wb])%s+([KQkq%-]+)%s+([a-h36%-]+)%s+(%d+)%s+(%d+)$")
			if not (v441 and v442 and v443 and v445 and v446) then return false end
			local v447 = string.split(v441, "/")
			if #v447 ~= 8 or #v446 > 8 or #v445 > 8 or tonumber(v446) < 1 then return false end
			if v443 ~= "-" and (v443 == "" or not v443:match("^K?Q?k?q?$")) then return false end
			if v444 ~= "-" and not v444:match(v442 == "w" and "^[a-h]6$" or "^[a-h]3$") then return false end
			local v448 = { ["K"] = 0, ["k"] = 0 }
			for v449, v450 in ipairs(v447) do
				local v451 = 0
				for v452 = 1, #v450 do
					local v453 = v450:sub(v452, v452)
					v451 = v451 + (tonumber(v453) or 1)
					if v448[v453] then v448[v453] = v448[v453] + 1 end
					if (v449 == 1 or v449 == 8) and (v453 == "p" or v453 == "P") then return false end
				end
				if v451 ~= 8 then return false end
			end
			return v448.K == 1 and v448.k == 1
		end
		local function v_u_458(p456)
			if type(setclipboard) == "function" and pcall(setclipboard, p456) then
				v_u_294("Copied")
			else
				v_u_294("Clipboard unavailable")
			end
		end
		local function v_u_461(p459)
			if v_u_111.session == p459 and p459.over and not (v_u_111.searching or v_u_111.joining) then
				if p459.kind == "online" then
					v_u_111.newGame()
				else
					local side = p459.myColor == v_u_109.BLACK and "black" or "white"
					v_u_111.startBotGame(p459.bot or v_u_111.selectedBot or "jasper", side)
				end
			end
		end
		function v_u_277.Unload()
			if v_u_277.Running then
				v_u_277.Running = false
				v_u_307()
				for _, c in ipairs(v_u_277.Connections) do c:Disconnect() end
				if v_u_283 then pcall(v_u_283.Unload, v_u_283) end
				if v_u_286 then
					if type(v_u_286.Destroy) == "function" then
						pcall(v_u_286.Destroy, v_u_286)
					end
				end
				if v_u_269.NoicRoChessStandalone == v_u_277 then
					v_u_269.NoicRoChessStandalone = nil
				end
			end
		end
		local v_u_464 = {
			["Quick"]    = { ["Depth"]=10,  ["ThinkTime"]=0.6, ["Strength"]=100, ["Lines"]=1, ["MinDelay"]=0,   ["MaxDelay"]=0 },
			["Balanced"] = { ["Depth"]=20,  ["ThinkTime"]=3,   ["Strength"]=85,  ["Lines"]=1, ["MinDelay"]=0.3, ["MaxDelay"]=1 },
			["Max"]      = { ["Depth"]=32,  ["ThinkTime"]=12,  ["Strength"]=100, ["Lines"]=1, ["MinDelay"]=0,   ["MaxDelay"]=0 },
		}
		local function v_u_468(p465)
			if not v_u_292 then
				v_u_292 = true
				v_u_271.Preset = p465
				for v466, v467 in pairs(v_u_464[p465] or {}) do
					v_u_271[v466] = v467
					if v_u_281[v466] then v_u_281[v466]:Set(v467, true) end
				end
				v_u_292 = false
				v_u_277.Manual = false
				v_u_307()
			end
		end
		local function v_u_472(p469, p470, p471)
			if not v_u_292 and v_u_271[p469] ~= p470 then
				v_u_271[p469] = p470
				if p469 == "PuzzleAutoSolve" and not p470 then v_u_277.PuzzleRequest = nil end
				if p469 == "MinDelay" and v_u_271.MaxDelay < p470 then
					v_u_271.MaxDelay = p470
					if v_u_281.MaxDelay then v_u_281.MaxDelay:Set(p470, true) end
				elseif p469 == "MaxDelay" and p470 < v_u_271.MinDelay then
					v_u_271.MinDelay = p470
					if v_u_281.MinDelay then v_u_281.MinDelay:Set(p470, true) end
				end
				if p469 == "ShowEvalBar" then
					local eb = v_u_277.EvalBar
					if eb then eb.gui.Enabled = p470 end
				end
				if p471 then
					v_u_271.Preset = "Custom"
					if v_u_281.Preset then v_u_281.Preset:Set("Custom", true) end
				end
				v_u_277.Manual = false
				v_u_307()
			end
		end
		local function v_u_484()
			local v473 = v_u_269.__NoicRoChessHideDiscord == true
			if type(readfile) == "function" then
				local ok, pref = pcall(function()
					return v_u_105:JSONDecode(readfile("NoicHub_RoChess_preferences.json"))
				end)
				if ok and type(pref) == "table" then v473 = pref.hideDiscordPopup == true end
			end
			pcall(v_u_283.OpenDiscord, v_u_283, "https://discord.gg/MPrZfv753z", true)
			if v473 then return end
			local v_u_477 = v_u_283:ShowDiscordPrompt({
				["invite"]          = "https://discord.gg/MPrZfv753z",
				["title"]           = "Fuck noic!",
				["content"]         = "Join my discord server, for more content",
				["joinDelay"]       = 0,
				["continueDelay"]   = 0
			})
			if v_u_477 and v_u_477._continue then
				local v478 = v_u_477._continue.Parent.Parent.Parent.Parent
				local v479 = Instance.new("TextButton")
				v479.Name             = "DontShowAgain"
				v479.Size             = UDim2.new(1, 0, 0, 28)
				v479.LayoutOrder      = 5
				v479.BackgroundColor3 = Color3.fromRGB(38, 38, 48)
				v479.BorderSizePixel  = 0
				v479.Text             = "Don't show again"
				v479.TextColor3       = Color3.fromRGB(220, 220, 230)
				v479.Font             = Enum.Font.GothamMedium
				v479.TextSize         = 12
				v479.Parent           = v478
				table.insert(v_u_277.Connections, v479.Activated:Connect(function()
					v_u_269.__NoicRoChessHideDiscord = true
					if type(writefile) == "function" then
						pcall(writefile, "NoicHub_RoChess_preferences.json",
							v_u_105:JSONEncode({ ["hideDiscordPopup"] = true }))
					end
					v_u_477:Close()
				end))
			end
		end
		local function v530()

local v485 = game:HttpGet("https://raw.githubusercontent.com/onyxuilibrary/onyx-ui/main/source.lua")

			local v486, v487 = loadstring(v485, "OnyxUI")
			assert(v486, v487)
			v_u_286 = v486()
			v_u_283 = v_u_286:CreateWindow({
				["name"]          = "RoChess",
				["subtitle"]      = "Noic Hub",
				["toggleKey"]     = Enum.KeyCode.RightShift,
				["mobile"]        = v_u_106.TouchEnabled or not v_u_106.KeyboardEnabled,
				["discord"]       = "https://discord.gg/MPrZfv753z",
				["configuration"] = {
					["fileName"] = "NoicRoChessLuau",
					["autoSave"] = false,
					["autoLoad"] = false
				}
			})
			local v488 = v_u_103.LocalPlayer:WaitForChild("PlayerGui")
			if v_u_283._gui then
				v_u_283._gui.Name         = "NoicRoChessStandalone"
				v_u_283._gui.ResetOnSpawn = false
				v_u_283._gui.Parent       = v488
			end

			-- ── horizontal eval bar (top of screen, left=black, right=white) ──
			local evalGui = Instance.new("ScreenGui")
			evalGui.Name           = "NoicRoChessEval"
			evalGui.ResetOnSpawn   = false
			evalGui.IgnoreGuiInset = false   -- respects topbar; bar sits at top of safe area
			evalGui.DisplayOrder   = 10
			evalGui.Enabled        = v_u_271.ShowEvalBar
			evalGui.Parent         = v488

			-- outer container: full width, 14px tall, flush to top
			local barOuter = Instance.new("Frame")
			barOuter.Size             = UDim2.new(1, 0, 0, 14)
			barOuter.Position         = UDim2.new(0, 0, 0, 0)
			barOuter.BackgroundColor3 = Color3.fromRGB(28, 28, 28)   -- black side background
			barOuter.BorderSizePixel  = 0
			barOuter.ClipsDescendants = true
			barOuter.Parent           = evalGui

			-- white fill: anchored to right edge, grows leftward as white gains
			local whiteFill = Instance.new("Frame")
			whiteFill.AnchorPoint      = Vector2.new(1, 0)
			whiteFill.Size             = UDim2.new(0.5, 0, 1, 0)   -- default = equal
			whiteFill.Position         = UDim2.new(1, 0, 0, 0)
			whiteFill.BackgroundColor3 = Color3.fromRGB(230, 230, 230)
			whiteFill.BorderSizePixel  = 0
			whiteFill.Parent           = barOuter

			-- centre divider
			local divider = Instance.new("Frame")
			divider.Size             = UDim2.new(0, 1, 1, 0)
			divider.Position         = UDim2.new(0.5, 0, 0, 0)
			divider.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
			divider.BorderSizePixel  = 0
			divider.ZIndex           = 2
			divider.Parent           = barOuter

			-- score label (left side, inside bar)
			local scoreLbl = Instance.new("TextLabel")
			scoreLbl.Size                   = UDim2.new(0, 70, 1, 0)
			scoreLbl.Position               = UDim2.new(0, 4, 0, 0)
			scoreLbl.BackgroundTransparency = 1
			scoreLbl.TextColor3             = Color3.fromRGB(200, 200, 200)
			scoreLbl.TextSize               = 10
			scoreLbl.Font                   = Enum.Font.GothamMedium
			scoreLbl.Text                   = "+0.00"
			scoreLbl.TextXAlignment         = Enum.TextXAlignment.Left
			scoreLbl.ZIndex                 = 3
			scoreLbl.Parent                 = barOuter

			-- depth label (right side, inside bar)
			local depthLbl = Instance.new("TextLabel")
			depthLbl.Size                   = UDim2.new(0, 40, 1, 0)
			depthLbl.Position               = UDim2.new(1, -44, 0, 0)
			depthLbl.BackgroundTransparency = 1
			depthLbl.TextColor3             = Color3.fromRGB(120, 120, 120)
			depthLbl.TextSize               = 10
			depthLbl.Font                   = Enum.Font.Gotham
			depthLbl.Text                   = "d0"
			depthLbl.TextXAlignment         = Enum.TextXAlignment.Right
			depthLbl.ZIndex                 = 3
			depthLbl.Parent                 = barOuter

			v_u_277.EvalBar = { whiteFill = whiteFill, score = scoreLbl, depth = depthLbl, gui = evalGui }

			-- patch Unload to destroy the bar
			local _origUnload = v_u_277.Unload
			function v_u_277.Unload()
				if v_u_277.EvalBar then
					pcall(function() v_u_277.EvalBar.gui:Destroy() end)
					v_u_277.EvalBar = nil
				end
				_origUnload()
			end
			-- ─────────────────────────────────────────────────────────────────

			local v_u_489 = v_u_283.Unload
			function v_u_283.Unload(p490)
				if not v_u_277.Running then return v_u_489(p490) end
				v_u_277.Unload()
			end
			v_u_283.Destroy = v_u_283.Unload

			-- ── tabs ──────────────────────────────────────────────────────────
			local v491 = v_u_283:CreateTab({ ["name"] = "Play" })
			local v492 = v491:CreateSection({ ["name"] = "Engine", ["side"] = "left" })
			local v493 = v491:CreateSection({ ["name"] = "Timing", ["side"] = "right" })

			local function v498(section, label, key)
				v_u_281[key] = section:CreateToggle({
					["name"]     = label,
					["value"]    = v_u_271[key],
					["callback"] = function(val) v_u_472(key, val == true) end
				})
			end

			local function v509Ex(section, label, key, lo, hi, step, suffix, isDirty)
				v_u_281[key] = section:CreateSlider({
					["name"]      = label,
					["range"]     = { lo, hi },
					["value"]     = v_u_271[key],
					["increment"] = step,
					["suffix"]    = suffix or "",
					["callback"]  = function(val, dragging)
						if not dragging then v_u_472(key, val, isDirty) end
					end
				})
				section:CreateInput({
					["name"]        = label .. "  [" .. lo .. " \xe2\x80\x93 " .. hi .. "]",
					["placeholder"] = tostring(v_u_271[key]),
					["callback"]    = function(raw)
						local n = tonumber(raw)
						if not n then return end
						local steps   = math.round((hi - lo) / step)
						local idx     = math.clamp(math.round((n - lo) / step), 0, steps)
						local snapped = lo + idx * step
						v_u_281[key]:Set(snapped)
						v_u_472(key, snapped, isDirty)
					end
				})
			end

			v_u_281.Preset = v492:CreateDropdown({
				["name"]     = "Preset",
				["options"]  = { "Quick", "Balanced", "Max", "Custom" },
				["value"]    = v_u_271.Preset,
				["callback"] = v_u_468
			})
			v498(v492, "Auto play  (Alien Gambit vs Caro-Kann when White)", "AutoPlay")
			v498(v492, "Board hints", "Hints")
			v509Ex(v492, "Depth limit", "Depth",    1,   32,  1,   "",  true)
			v509Ex(v492, "Strength",    "Strength", 25,  100, 1,   "%", true)
			v509Ex(v493, "Think time",  "ThinkTime", 0.1, 45, 0.1, "s", true)
			v498(v493, "Clock-aware search", "ClockAware")
			v509Ex(v493, "Min delay",      "MinDelay",    0, 30, 0.1, "s", true)
			v509Ex(v493, "Max delay",      "MaxDelay",    0, 30, 0.1, "s", true)
			v498(v493, "Auto search new game", "AutoRematch")
			v509Ex(v493, "New game delay", "SearchDelay", 1, 20, 1, "s")
			v_u_284 = v492:CreateLabel(v_u_277.Status or "Ready")

			local v510 = v_u_283:CreateTab({ ["name"] = "Puzzle" })
			local v511 = v510:CreateSection({ ["name"] = "Solver",         ["side"] = "left" })
			local v512 = v510:CreateSection({ ["name"] = "Current puzzle", ["side"] = "right" })
			v498(v511, "Auto solve", "PuzzleAutoSolve")
			v511:CreateButton({ ["name"] = "Solve current puzzle", ["callback"] = v_u_277.SolvePuzzle })
			v511:CreateButton({
				["name"]     = "Stop solving",
				["callback"] = function()
					v_u_281.PuzzleAutoSolve:Set(false)
					v_u_277.PuzzleRequest = nil
					v_u_307()
					v_u_377("Stopped")
				end
			})
			v_u_290 = v512:CreateLabel("Open a puzzle")
			v_u_291 = v512:CreateLabel("")

			local v513 = v_u_283:CreateTab({ ["name"] = "Analysis" })
			local v514 = v513:CreateSection({ ["name"] = "Position",        ["side"] = "left" })
			local v515 = v513:CreateSection({ ["name"] = "Candidate lines", ["side"] = "right" })
			local v_u_516 = ""
			v514:CreateInput({
				["name"]        = "FEN",
				["placeholder"] = "Paste a position",
				["callback"]    = function(p517) v_u_516 = p517 end
			})
			v514:CreateButton({
				["name"]     = "Analyse FEN",
				["callback"] = function()
					local fen = v_u_516:match("^%s*(.-)%s*$")
					if v_u_455(fen) then v_u_439(fen)
					else v_u_294("Enter a valid FEN") end
				end
			})
			v514:CreateButton({
				["name"]     = "Analyse board",
				["callback"] = function()
					local sess = v_u_111.session
					if sess and sess.engine then
						local ply = sess.viewPly or #(sess.ucis or {})
						local moves = table.create(ply)
						for i = 1, ply do moves[i] = sess.ucis[i] end
						v_u_439(sess.startFen or v_u_109.START_FEN, moves)
					end
				end
			})
			v514:CreateButton({
				["name"]     = "Stop search",
				["callback"] = function() v_u_307(); v_u_277.Manual = true; v_u_294("Stopped") end
			})
			v514:CreateButton({
				["name"]     = "Resume analysis",
				["callback"] = function() v_u_277.Manual = false; v_u_307() end
			})
			v514:CreateButton({
				["name"]     = "Copy FEN",
				["callback"] = function()
					local sess = v_u_111.session
					if sess and sess.engine then v_u_458(sess.engine:getFen()) end
				end
			})
			-- eval bar toggle lives here
			v498(v514, "Show evaluation bar", "ShowEvalBar")

			v509Ex(v515, "Candidate count", "Lines", 1, 3, 1)
			v_u_285 = v515:CreateLabel("Search idle")
			for i = 1, 3 do v_u_282[i] = v515:CreateLabel("") end
			v515:CreateButton({
				["name"]     = "Copy variations",
				["callback"] = function()
					local lines = {}
					for _, v526 in ipairs(v_u_277.Result and v_u_277.Result.lines or {}) do
						lines[#lines + 1] = v_u_330(v526.score) .. "  " .. table.concat(v526.moves, " ")
					end
					if #lines > 0 then v_u_458(table.concat(lines, "\n")) end
				end
			})
			local v527 = v513:CreateSection({ ["name"] = "Opponent", ["side"] = "right" })
			v498(v527, "Opponent analysis", "OpponentAnalysis")
			v_u_287 = v527:CreateLabel(v_u_271.OpponentAnalysis and "Waiting for opponent" or "Off")
			v_u_288 = v527:CreateLabel("")
			local v528 = v513:CreateSection({ ["name"] = "Move-pattern alerts", ["side"] = "left" })
			v498(v528, "Engine-like play alerts", "EngineAlerts")
			v509Ex(v528, "Minimum analysed moves", "AlertMinMoves", 8,  30,  1)
			v509Ex(v528, "Match threshold",        "AlertMatchRate", 80, 100, 1, "%")
			v_u_289 = v528:CreateLabel("Waiting for analysed moves")

			local v529 = v_u_283:CreateTab({ ["name"] = "Hub" }):CreateSection("RoChess")
			v529:CreateLabel("Local Luau engine")
			v529:CreateLabel("Menu key: Right Shift")
			v529:CreateButton({
				["name"]     = "Join Discord",
				["callback"] = function() v_u_283:OpenDiscord("https://discord.gg/MPrZfv753z") end
			})
			v529:CreateButton({ ["name"] = "Unload", ["callback"] = v_u_277.Unload })
		end

		local v531, v532 = pcall(v530)
		if v531 then
			task.defer(function()
				if v_u_277.Running then pcall(v_u_484) end
			end)
			task.spawn(function()
				local v_u_533, v_u_534, v_u_535 = nil, nil, nil
				while v_u_277.Running do
					local ok, err = pcall(function()
						local v536 = v_u_111.session
						if v_u_534 ~= v536 then
							v_u_534 = v536
							v_u_533 = nil
							v_u_535 = false
							v_u_277.OpponentStats = nil
							if v_u_289 then v_u_289:Set("Waiting for analysed moves") end
							if v_u_277.PuzzleRequest ~= v536 then v_u_277.PuzzleRequest = nil end
							if not v_u_277.Manual then v_u_307() end
						end
						if v_u_323(v536) and v536.over and v_u_271.AutoRematch
							and not (v_u_277.Manual or v_u_111.searching or v_u_111.joining) then
							v_u_533 = v_u_533 or v_u_120()
							if not v_u_535 and not v_u_277.Busy and v_u_120() - v_u_533 >= v_u_271.SearchDelay then
								v_u_535 = true
								v_u_461(v536)
								return
							end
						else
							v_u_533 = nil
						end
						if v_u_277.Manual or v_u_277.Busy then return end
						if v_u_375(v536) then
							local pz = v536.pz
							if pz.done or pz.wrong or v536.over then
								v_u_277.PuzzleRequest = nil
								v_u_301()
								v_u_377(pz.done and "Solved" or "Puzzle ended")
								v_u_294(pz.done and "Puzzle solved" or "Puzzle ended")
								return
							elseif v_u_271.PuzzleAutoSolve or v_u_277.PuzzleRequest == v536 then
								if pz.busy or not v536:isMyTurn() then
									v_u_377("Waiting for opponent"); return
								end
								local fen = v536.engine:getFen()
								if v_u_277.PuzzleAttemptedFen ~= fen then
									v_u_277.Busy = true
									local pok, perr = pcall(v_u_395, v536, fen)
									v_u_277.Busy = false
									if not pok then
										v_u_277.PuzzleAttemptedFen = fen
										v_u_377("Solver error")
										warn("[Noic RoChess] " .. tostring(perr))
									end
								end
							else
								v_u_301(); v_u_377("Ready"); v_u_294("Puzzle ready"); return
							end
						elseif v_u_323(v536) then
							if v536.over then
								v_u_301()
								if (v_u_271.OpponentAnalysis or v_u_271.EngineAlerts)
									and v536.engine.side == v536.myColor then
									v_u_422(v536)
								end
								v_u_294("Game over"); return
							end
							local fen = v536.engine:getFen()
							if v536:isMyTurn() then
								v_u_297()
								if v_u_271.OpponentAnalysis or v_u_271.EngineAlerts then v_u_422(v536) end
								if v_u_271.AutoPlay or v_u_271.Hints then
									if v_u_277.ResultFen == fen then
										if v_u_271.Hints and v_u_277.Result then v_u_313(v_u_277.Result.best) end
										return
									elseif v_u_277.AttemptedFen ~= fen then
										v_u_277.Busy = true
										v_u_294("Searching")
										local sok, serr = pcall(v_u_432, v536, fen)
										v_u_277.Busy = false
										if not sok then
											v_u_277.AttemptedFen = fen
											v_u_294("Search error")
											warn("[Noic RoChess] " .. tostring(serr))
										end
									end
								else
									v_u_301(); v_u_294("Ready"); return
								end
							else
								v_u_301(true)
								v_u_294("Opponent's turn")
								local oRes = v_u_277.OpponentResult
								if not v_u_271.OpponentAnalysis or not oRes or oRes.Fen ~= fen then v_u_297() end
								if v_u_271.OpponentAnalysis and oRes and oRes.Fen == fen then
									v_u_319(oRes.Search.best)
								end
								if (v_u_271.OpponentAnalysis or v_u_271.EngineAlerts)
									and v_u_277.OpponentFen ~= fen and v_u_277.OpponentAttemptedFen ~= fen then
									if not v_u_277.OpponentResult or v_u_277.OpponentResult.Ply ~= #v536.ucis then
										v_u_287:Set("Analysing opponent"); v_u_288:Set("")
									end
									v_u_277.Busy = true
									local aok, aerr = pcall(v_u_417, v536, fen)
									v_u_277.Busy = false
									if not aok then
										v_u_277.OpponentAttemptedFen = fen
										v_u_287:Set("Opponent search failed")
										warn("[Noic RoChess] " .. tostring(aerr))
									end
								end
								return
							end
						else
							v_u_301(); v_u_294("Ready"); return
						end
					end)
					if not ok then
						warn("[Noic RoChess] " .. tostring(err))
						task.wait(1)
					end
					task.wait(0.15)
				end
			end)
			print("[Noic RoChess]")
		else
			v_u_277.Unload()
			warn("[Noic RoChess] Menu failed: " .. tostring(v532))
		end
	end
else
	warn("[Noic RoChess] Open RoChess before running this script.")
	return
end
