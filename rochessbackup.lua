local v_u_103 = game:GetService("Players")
local v104    = game:GetService("ReplicatedStorage")
local v_u_105 = game:GetService("HttpService")
local v_u_106 = game:GetService("UserInputService")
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

	-- ── eval overlay (v2) ──────────────────────────────────────────────────
	-- Adds bishop pair, rooks on open files, passed pawns, king shield,
	-- endgame king centralization. Verifies board layout; disables silently
	-- if anything doesn't line up.
	local vEvalMap = nil
	local ovT = { wP = {}, bP = {}, wPmax = {}, wPmin = {}, bPmax = {}, bPmin = {}, wRf = {}, bRf = {} }
	local function vEvalOverlay(pos)
		local M = vEvalMap
		if not M then return 0 end
		local b = pos.board
		if type(b) ~= "table" then return 0 end
		local ws = M.whiteSign
		local sq = M.sq
		local wP, bP, wPmax, wPmin, bPmax, bPmin = ovT.wP, ovT.bP, ovT.wPmax, ovT.wPmin, ovT.bPmax, ovT.bPmin
		for i = 1, 9 do
			wP[i] = 0; bP[i] = 0; wPmax[i] = 0; wPmin[i] = 9; bPmax[i] = 0; bPmin[i] = 9
		end
		local wB, bB = 0, 0
		local wKf, wKr, bKf, bKr = 0,0,0,0
		local wRf, bRf = ovT.wRf, ovT.bRf -- only indices <= wRn / bRn are read
		local wRn, bRn = 0, 0
		local heavy = 0
		for f = 1, 8 do
			for r = 1, 8 do
				local idx  = sq[f][r]
				local code = b[idx]
				if type(code) ~= "number" then return 0 end
				if code ~= 0 then
					local t     = code > 0 and code or -code
					local white = (code * ws) > 0
					if t == 1 then
						if white then
							wP[f] = wP[f] + 1
							if r > wPmax[f] then wPmax[f] = r end
							if r < wPmin[f] then wPmin[f] = r end
						else
							bP[f] = bP[f] + 1
							if r > bPmax[f] then bPmax[f] = r end
							if r < bPmin[f] then bPmin[f] = r end
						end
					elseif t == 6 then
						if white then wKf,wKr = f,r else bKf,bKr = f,r end
					elseif t == 3 then
						heavy = heavy + 335
						if white then wB = wB+1 else bB = bB+1 end
					elseif t == 4 then
						heavy = heavy + 500
						if white then wRn=wRn+1; wRf[wRn]=f
						else bRn=bRn+1; bRf[bRn]=f end
					elseif t == 2 then heavy = heavy + 320
					elseif t == 5 then heavy = heavy + 950
					end
				end
			end
		end
		local score = 0
		if wB >= 2 then score = score + 30 end
		if bB >= 2 then score = score - 30 end
		for i = 1, wRn do
			local f = wRf[i]
			if wP[f] == 0 then
				score = score + (bP[f] == 0 and 24 or 12)
			end
		end
		for i = 1, bRn do
			local f = bRf[i]
			if bP[f] == 0 then
				score = score - (wP[f] == 0 and 24 or 12)
			end
		end
		for f = 1, 8 do
			if wP[f] > 0 and wPmax[f] < 9 then
				local r = wPmax[f]
				local passed = true
				for ff = f-1, f+1 do
					if ff >= 1 and ff <= 8 and bPmax[ff] > r then passed = false; break end
				end
				if passed then score = score + 8 + 6*(r-1) end
			end
			if bP[f] > 0 and bPmin[f] < 9 then
				local r = bPmin[f]
				local passed = true
				for ff = f-1, f+1 do
					if ff >= 1 and ff <= 8 and wPmin[ff] < r then passed = false; break end
				end
				if passed then score = score - 8 - 6*(8-r) end
			end
		end
		if wKf > 0 then
			local shield = 0
			for ff = wKf-1, wKf+1 do
				if ff >= 1 and ff <= 8 then
					if wP[ff] == 0 then shield = shield - 10 end
					for rr = wKr+1, wKr+2 do
						local didx = (rr <= 8) and sq[ff][rr] or nil
						if didx then
							local code = b[didx]
							if type(code)=="number" and (code*ws)>0 and (code>0 and code or -code)==1 then
								shield = shield + 12
							end
						end
					end
				end
			end
			score = score + shield
		end
		if bKf > 0 then
			local shield = 0
			for ff = bKf-1, bKf+1 do
				if ff >= 1 and ff <= 8 then
					if bP[ff] == 0 then shield = shield - 10 end
					for rr = bKr-1, bKr-2, -1 do
						local didx = (rr >= 1) and sq[ff][rr] or nil
						if didx then
							local code = b[didx]
							if type(code)=="number" and (code*ws)<0 and (code>0 and code or -code)==1 then
								shield = shield + 12
							end
						end
					end
				end
			end
			score = score - shield
		end
		if heavy <= 2000 and wKf > 0 and bKf > 0 then
			local wc = math.max(v_u_117(wKf-4.5), v_u_117(wKr-4.5))
			local bc = math.max(v_u_117(bKf-4.5), v_u_117(bKr-4.5))
			score = score + math.floor((bc-wc)*8)
		end
		return score * pos.side * M.sideWhite
	end
	local function vEval(pos)
		local base = v_u_110.evaluate(pos)
		if vEvalMap then
			local extra = vEvalOverlay(pos)
			if extra ~= 0 then return base + extra end
		end
		return base
	end
	do
		local function build()
			local alg = v_u_109.algToIndex64
			if type(alg) ~= "function" then return nil end
			local ok, a1, b1, a2, h1s, a8 = pcall(function()
				return alg("a1"), alg("b1"), alg("a2"), alg("h1"), alg("a8")
			end)
			if not ok or type(a1)~="number" or type(b1)~="number" or type(a2)~="number" then return nil end
			if type(h1s)~="number" or type(a8)~="number" then return nil end
			local fv = b1 - a1
			local rv = a2 - a1
			local okF = (v_u_117(fv)==1 and v_u_117(rv)==8) or (v_u_117(fv)==8 and v_u_117(rv)==1)
			if not okF then return nil end
			if h1s ~= a1 + 7*fv or a8 ~= a1 + 7*rv then return nil end
			local sq, fileOf, rankOf = {}, {}, {}
			for f = 0, 7 do
				sq[f+1] = {}
				for r = 0, 7 do
					local idx = a1 + f*fv + r*rv
					sq[f+1][r+1] = idx
					fileOf[idx] = f+1
					rankOf[idx] = r+1
				end
			end
			local okS, pos = pcall(v_u_109.new, v_u_109.START_FEN)
			if not okS or not pos or type(pos.board)~="table" then return nil end
			local brd = pos.board
			local k1, k8 = brd[sq[5][1]], brd[sq[5][8]]
			local p2, p7 = brd[sq[5][2]], brd[sq[5][7]]
			local r1, q1 = brd[sq[1][1]], brd[sq[4][1]]
			if type(k1)~="number" or v_u_117(k1)~=6 then return nil end
			if type(k8)~="number" or v_u_117(k8)~=6 then return nil end
			if type(p2)~="number" or v_u_117(p2)~=1 then return nil end
			if type(p7)~="number" or v_u_117(p7)~=1 then return nil end
			if type(r1)~="number" or v_u_117(r1)~=4 then return nil end
			if type(q1)~="number" or v_u_117(q1)~=5 then return nil end
			if k1*p2 <= 0 or k8*p7 <= 0 or k1*k8 >= 0 then return nil end
			return { sq=sq, file=fileOf, rank=rankOf,
				whiteSign = k1>0 and 1 or -1, sideWhite = pos.side }
		end
		local ok2, map = pcall(function()
			local m = build()
			if not m then return nil end
			vEvalMap = m
			local p1 = v_u_109.new(v_u_109.START_FEN)
			vEvalOverlay(p1)
			local p2 = v_u_109.new("r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 2 3")
			vEvalOverlay(p2)
			return m
		end)
		if not ok2 or not map then vEvalMap = nil end
	end

	-- ── global persistent transposition table (v1) ────────────────────────
	local u_ttK1, u_ttK2, u_ttMove, u_ttScore, u_ttDepth, u_ttFlag = {},{},{},{},{},{}
	local u_ttMask = 131071  -- 2^17 - 1
	local u_hist   = {}
	local function u_ttIndex(h1, h2)
		return bit32.band(bit32.bxor(h1, bit32.rshift(h2, 11)), u_ttMask)
	end

	-- ── local search core (fallback engine) with vEval substituted ────────
	local function v_u_237(p_u_121, p_u_122)
		local v123    = v_u_120()
		local v_u_124 = v123 + p_u_122.seconds
		local v_u_125 = v123
		local v_u_126 = 0
		local v_u_127 = false
		local cancelled = p_u_122.cancelled or function() return false end
		local slice     = p_u_122.slice or 0.05
		local rootSide  = p_u_121.side
		local MATE      = 30000
		local MATE_BOUND = 29000
		local MAX_PLY   = 96

		local moveBuf, scoreBuf = {}, {}
		for i = 1, MAX_PLY + 2 do
			moveBuf[i]  = {}
			scoreBuf[i] = {}
		end
		local killerA, killerB = {}, {}

		local function tick()
			v_u_126 = v_u_126 + 1
			if v_u_126 % 256 ~= 0 then return not v_u_127 end
			local now = v_u_120()
			if now - v_u_125 >= slice and now < v_u_124 then
				task.wait(); now = v_u_120(); v_u_125 = now
			end
			v_u_127 = now >= v_u_124 or cancelled()
			return not v_u_127
		end

		local function isDraw()
			if p_u_121.halfmove >= 100 then return true end
			if p_u_121.halfmove >= 4 and p_u_121:repetitionCount() >= 3 then return true end
			return p_u_121:insufficientMaterial()
		end

		local function isCap(mv)
			if p_u_121.board[v_u_114(mv)] ~= 0 then return true end
			if v_u_115(mv) ~= 0 then return true end
			return v_u_116(mv) == v_u_109.F_EP
		end

		local function order(moves, scores, count, ttMove, ply)
			local kA   = killerA[ply]
			local kB   = killerB[ply]
			local side = p_u_121.side
			for i = 1, count do
				local mv = moves[i]
				local sc
				if mv == ttMove then
					sc = 3000000
				elseif mv == kA then
					sc = 2000000
				elseif mv == kB then
					sc = 1900000
				elseif isCap(mv) then
					local victim = v_u_117(p_u_121.board[v_u_114(mv)])
					if v_u_116(mv) == v_u_109.F_EP then victim = v_u_109.PAWN end
					sc = 1000000
						+ (v_u_112[victim] or 0) * 16
						+ (v_u_112[v_u_115(mv)] or 0)
						- (v_u_112[v_u_117(p_u_121.board[v_u_113(mv)])] or 0)
				else
					sc = u_hist[mv * side] or 0
				end
				scores[i] = sc
			end
		end

		local function nextMove(moves, scores, from, count)
			local best = from
			for i = from+1, count do
				if scores[i] > scores[best] then best = i end
			end
			if best ~= from then
				moves[from], moves[best]   = moves[best],   moves[from]
				scores[from], scores[best] = scores[best], scores[from]
			end
			return moves[from]
		end

		local function qsearch(alpha, beta, ply)
			if not tick() then return 0 end
			local me      = p_u_121.side
			local inCheck = p_u_121:inCheck()
			local standPat
			if not inCheck then
				standPat = vEval(p_u_121)
				if standPat >= beta then return standPat end
				if alpha < standPat then alpha = standPat end
			end
			if ply >= MAX_PLY then return standPat or vEval(p_u_121) end

			local buf   = moveBuf[ply+1]
			local sbuf  = scoreBuf[ply+1]
			table.clear(buf); table.clear(sbuf)
			local count = p_u_121:genPseudo(buf, false)

			local n = 0
			for i = 1, count do
				local mv = buf[i]
				if inCheck or isCap(mv) then
					local victim = v_u_117(p_u_121.board[v_u_114(mv)])
					if v_u_116(mv) == v_u_109.F_EP then victim = v_u_109.PAWN end
					n = n + 1
					buf[n] = mv
					if victim == 0 and v_u_115(mv) == 0 then
						sbuf[n] = 0
					else
						sbuf[n] = 1000000
							+ (v_u_112[victim] or 0) * 16
							+ (v_u_112[v_u_115(mv)] or 0)
							- (v_u_112[v_u_117(p_u_121.board[v_u_113(mv)])] or 0)
					end
				end
			end

			local legal = 0
			local best  = -32000
			for i = 1, n do
				local mv = nextMove(buf, sbuf, i, n)
				if not inCheck then
					local victim = v_u_117(p_u_121.board[v_u_114(mv)])
					if v_u_116(mv) == v_u_109.F_EP then victim = v_u_109.PAWN end
					if standPat + (v_u_112[victim] or 0) + 200 < alpha then break end
				end
				p_u_121:makeMove(mv)
				local legal2 = not p_u_121:isAttacked(p_u_121.kingSq[me], -me)
				local sc = nil
				if legal2 then
					legal = legal + 1
					sc = -qsearch(-beta, -alpha, ply+1)
				end
				p_u_121:undoMove()
				if v_u_127 then return 0 end
				if sc then
					if sc > best then best = sc end
					if sc > alpha then
						alpha = sc
						if sc >= beta then return sc end
					end
				end
			end
			if inCheck and legal == 0 then return -MATE + ply end
			if best > -32000 then return best end
			return standPat or vEval(p_u_121)
		end

		local function search(depth, alpha, beta, ply)
			if not tick() then return 0 end
			if isDraw() then return 0 end
			if ply >= MAX_PLY then return vEval(p_u_121) end
			if depth <= 0 then return qsearch(alpha, beta, ply) end

			local key1 = p_u_121.h1
			local key2 = p_u_121.h2 + p_u_121.halfmove * 2654435761
			local idx   = u_ttIndex(key1, key2)
			local ttMove = 0
			if u_ttK1[idx] == key1 and u_ttK2[idx] == key2 then
				ttMove = u_ttMove[idx]
				if u_ttDepth[idx] >= depth then
					local s = u_ttScore[idx]
					if s > MATE_BOUND  then s = s - ply
					elseif s < -MATE_BOUND then s = s + ply end
					local f = u_ttFlag[idx]
					if f == 0 or (f == 1 and s >= beta) or (f == 2 and s <= alpha) then
						return s
					end
				end
			end

			local inCheck = p_u_121:inCheck()
			if inCheck then depth = depth + 1 end

			local buf   = moveBuf[ply+1]
			local sbuf  = scoreBuf[ply+1]
			table.clear(buf); table.clear(sbuf)
			local count = p_u_121:genPseudo(buf, false)
			order(buf, sbuf, count, ttMove, ply)

			local alphaOrig  = alpha
			local best       = -32000
			local bestMove   = 0
			local legal      = 0
			local staticEval = nil
			local me         = p_u_121.side

			for i = 1, count do
				if v_u_127 then return 0 end
				local mv    = nextMove(buf, sbuf, i, count)
				local quiet = not isCap(mv)
				if depth == 1 and not inCheck and quiet and staticEval == nil then
					staticEval = vEval(p_u_121)
				end
				p_u_121:makeMove(mv)
				local legalMove = not p_u_121:isAttacked(p_u_121.kingSq[me], -me)
				local sc = nil
				if legalMove then
					legal = legal + 1
					local skip = depth == 1 and not inCheck and quiet and legal > 1
						and staticEval ~= nil and staticEval + 150 <= alpha
					if not skip then
						if legal == 1 then
							sc = -search(depth-1, -beta, -alpha, ply+1)
						else
							local r = 0
							if quiet and depth >= 3 and legal >= 4 then
								r = math.floor(0.75 + math.log(depth) * math.log(legal) / 2.25)
								if r > depth-2 then r = depth-2 end
								if r < 1 then r = 1 end
							end
							if r > 0 then
								sc = -search(depth-1-r, -alpha-1, -alpha, ply+1)
								if sc > alpha and not v_u_127 then
									sc = -search(depth-1, -beta, -alpha, ply+1)
								end
							else
								sc = -search(depth-1, -alpha-1, -alpha, ply+1)
								if sc > alpha and sc < beta and not v_u_127 then
									sc = -search(depth-1, -beta, -alpha, ply+1)
								end
							end
						end
					end
				end
				p_u_121:undoMove()
				if v_u_127 then return 0 end
				if sc then
					if sc > best then best = sc; bestMove = mv end
					if sc > alpha then
						alpha = sc
						if beta <= alpha then
							if quiet then
								if killerA[ply] ~= mv then
									killerB[ply] = killerA[ply]
									killerA[ply] = mv
								end
								local hidx = mv * me
								local h = (u_hist[hidx] or 0) + depth*depth
								if h > 8000 then h = 8000 end
								u_hist[hidx] = h
							end
							break
						end
					end
				end
			end

			if legal == 0 then
				return inCheck and (-MATE + ply) or 0
			end
			if best == -32000 then best = alpha end

			local flag = best <= alphaOrig and 2 or (best >= beta and 1 or 0)
			local storeScore = best
			if storeScore >  MATE_BOUND then storeScore = storeScore + ply
			elseif storeScore < -MATE_BOUND then storeScore = storeScore - ply end
			if u_ttK1[idx] ~= key1 or u_ttK2[idx] ~= key2 or (u_ttDepth[idx] or -1) <= depth then
				u_ttK1[idx]=key1; u_ttK2[idx]=key2; u_ttMove[idx]=bestMove
				u_ttScore[idx]=storeScore; u_ttDepth[idx]=depth; u_ttFlag[idx]=flag
			end
			return best
		end

		local function extractPv(move, maxLen)
			local pv   = {}
			local made = 0
			for _ = 1, maxLen do
				if not move or move == 0 then break end
				local uci = p_u_121:moveToUci(move)
				local me  = p_u_121.side
				p_u_121:makeMove(move)
				local ok = not p_u_121:isAttacked(p_u_121.kingSq[me], -me)
				if not ok then p_u_121:undoMove(); break end
				pv[#pv+1] = uci
				made = made + 1
				local k1  = p_u_121.h1
				local k2  = p_u_121.h2 + p_u_121.halfmove * 2654435761
				local tidx = u_ttIndex(k1, k2)
				if u_ttK1[tidx] == k1 and u_ttK2[tidx] == k2 then
					move = u_ttMove[tidx]
				else
					move = 0
				end
			end
			for _ = 1, made do p_u_121:undoMove() end
			return pv
		end

		local rootLegal = p_u_121:legalMoves()
		if #rootLegal == 0 then
			return {
				["terminal"] = p_u_121:inCheck() and "Checkmate" or "Stalemate",
				["nodes"]=0, ["depth"]=0, ["elapsed"]=0, ["lines"]={}
			}
		end
		if isDraw() then
			return { ["terminal"]="Draw", ["nodes"]=0, ["depth"]=0, ["elapsed"]=0, ["lines"]={} }
		end

		local rootMoves  = {}
		local rootScores = {}
		local rootCount  = #rootLegal
		for i = 1, rootCount do rootMoves[i] = rootLegal[i] end
		order(rootMoves, rootScores, rootCount, 0, 0)
		for i = 1, rootCount do
			p_u_121:makeMove(rootMoves[i])
			local sc = -vEval(p_u_121)
			p_u_121:undoMove()
			rootScores[i] = sc
		end

		local maxDepth  = p_u_122.depth or 32
		local lineCount = v_u_119(p_u_122.lines or 1, rootCount)
		local bestMove  = rootMoves[1]
		local bestScore = rootScores[1] or 0
		for i = 2, rootCount do
			if (rootScores[i] or -32000) > bestScore then
				bestScore = rootScores[i]; bestMove = rootMoves[i]
			end
		end

		local result = {
			["best"]    = p_u_121:moveToUci(bestMove),
			["score"]   = bestScore * rootSide,
			["depth"]   = 0, ["nodes"]=0, ["elapsed"]=0, ["lines"]={}
		}

		for d = 1, maxDepth do
			if v_u_120() >= v_u_124 or v_u_127 then break end
			local a, b = -32000, 32000
			if d >= 4 then
				a = math.max(-32000, bestScore - 40)
				b = math.min(32000,  bestScore + 40)
			end

			local iterBest, iterScore = nil, -32000
			local iterList = {}
			while true do
				iterBest, iterScore = nil, -32000
				iterList = {}
				local iterAlpha = a
				for i = 1, rootCount do
					if v_u_127 then break end
					local mv = nextMove(rootMoves, rootScores, i, rootCount)
					p_u_121:makeMove(mv)
					local sc
					if i == 1 then
						sc = -search(d-1, -b, -iterAlpha, 1)
					else
						sc = -search(d-1, -iterAlpha-1, -iterAlpha, 1)
						if sc > iterAlpha and sc < b and not v_u_127 then
							sc = -search(d-1, -b, -iterAlpha, 1)
						end
					end
					p_u_121:undoMove()
					if v_u_127 then break end
					rootScores[i] = sc
					iterList[#iterList+1] = { ["move"]=mv, ["score"]=sc }
					if sc > iterScore then iterScore=sc; iterBest=mv end
					if sc > iterAlpha then iterAlpha = sc end
					if iterAlpha >= b then break end
				end
				if v_u_127 or iterBest == nil then break end
				if iterScore <= a and a > -32000 then
					b = a; a = math.max(-32000, a-200)
				elseif iterScore >= b and b < 32000 then
					a = b; b = math.min(32000, b+200)
				else
					break
				end
			end

			if v_u_127 or iterBest == nil then break end
			bestMove  = iterBest
			bestScore = iterScore

			table.sort(iterList, function(x,y) return x.score > y.score end)
			for i = 2, #iterList do
				if iterList[i].move == bestMove then
					iterList[1], iterList[i] = iterList[i], iterList[1]; break
				end
			end

			local lastLines = {}
			for i = 1, math.min(lineCount, #iterList) do
				lastLines[i] = {
					["moves"] = extractPv(iterList[i].move, math.min(d, 12)),
					["score"] = iterList[i].score * rootSide
				}
			end

			result = {
				["best"]    = p_u_121:moveToUci(bestMove),
				["score"]   = bestScore * rootSide,
				["depth"]   = d,
				["nodes"]   = v_u_126,
				["elapsed"] = v_u_120() - v123,
				["lines"]   = lastLines
			}
			if p_u_122.progress then p_u_122.progress(result) end
			if v_u_117(bestScore) > MATE_BOUND then break end
		end

		if cancelled() then return nil end
		result.nodes   = v_u_126
		result.elapsed = v_u_120() - v123
		return result
	end

	-- ── rest of script (unchanged from base) ──────────────────────────────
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
		local v252 = math.clamp(v250.strength or 100, 25, 100)
		local v254 = v250.position or v_u_246(p247, p248)
		local v255 = {}
		v255.seconds   = math.clamp(v250.seconds or 3, 0.05, 45)
		v255.depth     = math.clamp(math.floor(v250.depth or 18), 1, 32)
		v255.lines     = math.clamp(math.floor(v250.lines or 1), v252 < 100 and 3 or 1, 3)
		v255.slice     = math.clamp(v250.slice or 0.01, 0.01, 0.1)
		v255.cancelled = v250.cancelled or function() return false end
		v255.progress  = v250.progress
		local v263 = v_u_237(v254, v255)
		if v263 and v252 < 100 and v_u_117(v263.score or 0) < 29000 then
			local v264 = (100 - v252) * 3
			local v265 = {}
			for _, v266 in ipairs(v263.lines) do
				if v_u_117(v266.score - v263.score) <= v264 then v265[#v265+1] = v266 end
			end
			if #v265 > 1 and math.random() < (100-v252)/75 then
				v263.best = v265[math.random(#v265)].moves[1]
			end
		end
		return v263
	end
	if ... == "engine-only" then return v_u_267 end

	local v268     = getgenv
	local v_u_269  = type(v268)=="function" and getgenv() or _G
	local v270     = v_u_269.NoicRoChessStandalone
	local v_u_271  = {
		["Preset"]="Quick",["Depth"]=10,["ThinkTime"]=0.3,["Strength"]=100,
		["Lines"]=1,["AutoPlay"]=false,["Hints"]=true,["AutoRematch"]=false,
		["SearchDelay"]=3,["MinDelay"]=0,["MaxDelay"]=0,["ClockAware"]=true,
		["OpponentAnalysis"]=false,["EngineAlerts"]=false,["AlertMinMoves"]=10,
		["AlertMatchRate"]=90,["PuzzleAutoSolve"]=false,
		["UnlockCosmetics"]=true,
	}
	if v270 then
		local s = v270.Settings
		if type(s)=="table" then
			for k,v in pairs(v_u_271) do
				if type(s[k])==type(v) then v_u_271[k]=s[k] end
			end
		end
		if type(v270.Unload)=="function" then pcall(v270.Unload) end
	end

	v_u_271.Depth = math.clamp(tonumber(v_u_271.Depth) or 10, 6, 15) -- saved 32 from the old Max preset
	-- ── stockfish.online primary engine, local luau search as fallback ────
	local SF_URL       = "https://stockfish.online/api/s/v2.php"
	-- FILL: "evaluation" POV isn't in the docs. analyse a position where black is
	-- clearly winning with black to move: if the panel shows a positive score, set false.
	local SF_WHITE_POV = true
	local sfFails, sfMuteUntil = 0, 0
	local sfLastSrc = "?"
	local v_u_267Local = v_u_267
	local sfReq = request or http_request or (syn and syn.request) or (http and http.request)
	local sfMethod, sfReqOK = "httpget", true -- decided by the startup net probe

	local function sfGet(url)
		if sfMethod == "request" and sfReq then
			local ok, r = pcall(sfReq, { Url = url, Method = "GET" })
			if ok and type(r) == "table" and type(r.Body) == "string" and r.Body ~= "" then
				if r.StatusCode and r.StatusCode ~= 200 then error("http " .. tostring(r.StatusCode)) end
				return r.Body
			end
		end
		return game:HttpGet(url, true)
	end

	-- hard timeout so a slow api never freezes a move
	local function sfFetch(url, timeout)
		local done, body, err = false, nil, nil
		task.spawn(function()
			local ok, r = pcall(sfGet, url)
			if ok then body = r else err = r end
			done = true
		end)
		local t0 = v_u_120()
		while not done and v_u_120() - t0 < timeout do task.wait(0.05) end
		if not done then error("timeout") end
		if err then error(err) end
		return body
	end

	local function sfRemote(fen, side, depth, timeout)
		local url = SF_URL .. "?fen=" .. v_u_105:UrlEncode(fen) .. "&depth=" .. depth
		local body = sfFetch(url, timeout or 4)
		local d = v_u_105:JSONDecode(body)
		if type(d) ~= "table" or d.success ~= true then
			error("sf: " .. tostring(body):sub(1, 120))
		end
		local best = tostring(d.bestmove):match("bestmove%s+(%S+)")
		if not best then error("sf: no bestmove") end
		local score
		if type(d.mate) == "number" then
			-- docs: mate > 0 = white mating, < 0 = black mating; 0 = already mated
			local sign = d.mate >= 0 and 1 or -1
			score = sign * (30000 - 2 * math.abs(d.mate))
		else
			local cp = math.floor((tonumber(d.evaluation) or 0) * 100)
			score = SF_WHITE_POV and cp or cp * side
		end
		local pv = {}
		for m in tostring(d.continuation or best):gmatch("%S+") do pv[#pv + 1] = m end
		if #pv == 0 then pv[1] = best end
		return best, score, pv
	end

	-- ── provider chain: Lichess cloud eval -> chess-api.com -> stockfish.online -> local ──
	local function withTimeout(fn, timeout)
		local done, ok, res = false, false, nil
		task.spawn(function()
			ok, res = pcall(fn)
			done = true
		end)
		local t0 = v_u_120()
		while not done and v_u_120() - t0 < timeout do task.wait(0.05) end
		if not done then error("timeout") end
		if not ok then error(res) end
		return res
	end

	-- Lichess cached analysis. 404 = position not cached (normal, not a failure).
	-- cp / mate are white-POV.
	local function lichessRemote(fen, side, depth, timeout, low)
		local body = sfFetch("https://lichess.org/api/cloud-eval?fen=" .. v_u_105:UrlEncode(fen) .. "&multiPv=1", timeout)
		local d = v_u_105:JSONDecode(body)
		local pv1 = type(d) == "table" and type(d.pvs) == "table" and d.pvs[1]
		if type(pv1) ~= "table" or type(pv1.moves) ~= "string" then error("lichess: no pv") end
		local pv = {}
		for m in pv1.moves:gmatch("%S+") do pv[#pv + 1] = m end
		if #pv == 0 then error("lichess: empty pv") end
		local score
		if type(pv1.mate) == "number" and pv1.mate ~= 0 then
			score = (pv1.mate > 0 and 1 or -1) * (30000 - 2 * math.abs(pv1.mate))
		else
			score = math.floor(tonumber(pv1.cp) or 0)
		end
		return pv[1], score, pv, tonumber(d.depth) or 0
	end

	-- chess-api.com: POST json. eval is in pawns, negative favours black (white-POV).
	local function chessApiRemote(fen, side, depth, timeout, low)
		local payload = v_u_105:JSONEncode({ fen = fen, depth = low and 12 or 18, variants = 1, maxThinkingTime = 100 })
		local r = withTimeout(function()
			local url, ct = "https://chess-api.com/v1", "application/json"
			if sfReq and sfReqOK then
				local rr = sfReq({ Url = url, Method = "POST", Headers = { ["Content-Type"] = ct }, Body = payload })
				if type(rr) == "table" and type(rr.Body) == "string" and rr.Body ~= "" then return rr end
			end
			-- executors without a working request(): try the game:Http* POST helpers
			local tries = {
				function() return game:HttpPostAsync(url, payload, ct) end,
				function() return game:HttpPost(url, payload, ct) end,
			}
			for _, f in ipairs(tries) do
				local okP, body = pcall(f)
				if okP and type(body) == "string" and body ~= "" then return { Body = body, StatusCode = 200 } end
			end
			error("no working POST method")
		end, timeout)
		if type(r) ~= "table" or type(r.Body) ~= "string" or r.Body == "" then error("chess-api: empty reply") end
		if r.StatusCode and r.StatusCode ~= 200 then error("http " .. tostring(r.StatusCode)) end
		local d = v_u_105:JSONDecode(r.Body)
		if type(d) ~= "table" or type(d.move) ~= "string" or #d.move < 4 then
			error("chess-api: " .. r.Body:sub(1, 100))
		end
		local score
		if type(d.mate) == "number" and d.mate ~= 0 then
			score = (d.mate > 0 and 1 or -1) * (30000 - 2 * math.abs(d.mate))
		else
			local pawns = tonumber(d.eval)
			if pawns then score = math.floor(pawns * 100)
			else score = math.floor(tonumber(d.centipawns) or 0) end
		end
		local pv = { d.move }
		if type(d.continuationArr) == "table" then
			local start = (d.continuationArr[1] == d.move) and 2 or 1
			for i = start, #d.continuationArr do
				if type(d.continuationArr[i]) == "string" then pv[#pv + 1] = d.continuationArr[i] end
			end
		end
		return d.move, score, pv, tonumber(d.depth) or 0
	end

	-- ChessDB cloud database (GET, plain text). "unknown" = position not stored: a miss, not a failure.
	-- score assumed side-to-move POV; calibrated at load (cdbSTM).
	local cdbSTM = true
	local function chessdbRemote(fen, side, depth, timeout, low)
		local body = sfFetch("https://www.chessdb.cn/cdb.php?action=querypv&board=" .. v_u_105:UrlEncode(fen), timeout)
		body = tostring(body)
		local sc = tonumber(body:match("score:(%-?%d+)"))
		local pvs = body:match("pv:([^,]+)")
		if not sc or not pvs then error("MISS chessdb: " .. body:sub(1, 30)) end
		local pv = {}
		for m in pvs:gmatch("[^|%s]+") do pv[#pv + 1] = m end
		if #pv == 0 then error("MISS chessdb: empty pv") end
		local score = math.clamp(cdbSTM and sc * side or sc, -30000, 30000)
		return pv[1], score, pv, tonumber(body:match("depth:(%d+)")) or 0
	end

	local function sfProvider(fen, side, depth, timeout, low)
		local b, s, p = sfRemote(fen, side, depth, timeout)
		return b, s, p, depth
	end

	local providers = {
		{ name = "LICHESS",  run = lichessRemote,  timeout = 2,   lowTimeout = 1.0, fails = 0, muteUntil = 0 },
		{ name = "CHESSDB",  run = chessdbRemote,  timeout = 3,   lowTimeout = 1.2, fails = 0, muteUntil = 0 },
		{ name = "CHESSAPI", run = chessApiRemote, timeout = 3,   lowTimeout = 1.5, fails = 0, muteUntil = 0, threshold = 1, muteFor = 180 },
		{ name = "SF",       run = sfProvider,     timeout = 8,   lowTimeout = 1.5, fails = 0, muteUntil = 0, threshold = 2, muteFor = 60 },
	}
	local function allMuted()
		local now = v_u_120()
		for _, P in ipairs(providers) do
			if now >= P.muteUntil then return false end
		end
		return true
	end
	local sfFenShown = false
	local sfLastWarn = -100
	local castleFix = { e1h1 = "e1g1", e1a1 = "e1c1", e8h8 = "e8g8", e8a8 = "e8c8" }

	-- Remote engines are primary. A short local search runs in parallel so hint
	-- arrows show instantly; the remote result replaces them when it answers.
	-- The local result is the fallback if every remote provider fails.
	v_u_267 = function(p247, p248, p249)
		local o = p249 or {}
		local why
		if (o.strength or 100) < 100 then why = "strength<100"
		elseif o.localOnly then why = "opponent analysis"
		elseif math.floor(o.lines or 1) > 1 then why = "multi-line"
		elseif allMuted() then why = "remote muted 60s" end
		if why then
			local oo = o
			if why == "remote muted 60s" then
				oo = table.clone(o)
				oo.seconds = math.max(o.seconds or 3, ((o.clock or math.huge) < 15) and 0.6 or 2)
			end
			local r = v_u_267Local(p247, p248, oo)
			sfLastSrc = "LOCAL d" .. tostring(r and r.depth or 0) .. " (" .. why .. ")"
			return r
		end

		local pos = o.position or v_u_246(p247, p248)
		if #pos:legalMoves() == 0 then
			return v_u_267Local(p247, p248, o) -- terminal: local reports it
		end
		local fen, side = pos:getFen(), pos.side
		if not sfFenShown then sfFenShown = true; print("[Noic RoChess] fen sample: " .. fen) end
		local t0 = v_u_120()

		local remoteDone, localRes, localFinished = false, nil, false
		local lo = table.clone(o)
		lo.position  = pos -- local search owns this object; remote only uses the fen string
		lo.seconds   = math.min(o.seconds or 3, 1.2)
		lo.depth     = math.min(o.depth or 12, 12)
		lo.cancelled = function() return remoteDone or (o.cancelled and o.cancelled()) or false end
		lo.progress  = function(p) if not remoteDone and o.progress then o.progress(p) end end
		task.spawn(function()
			local ok, r = pcall(v_u_267Local, p247, p248, lo)
			if ok then localRes = r end
			localFinished = true
		end)

		local depth = math.clamp(math.floor(v_u_271.Depth or 10), 1, 15)
		-- low clock: shallower search, short timeouts, local result is already running as backup
		local low = (o.clock or math.huge) < 15
		if low then depth = math.min(depth, 8) end

		local best, score, pv, err, src, rdepth
		for _, P in ipairs(providers) do
			if not best and v_u_120() >= P.muteUntil then
				if o.cancelled and o.cancelled() then break end
				local okA, a, b, c, dd = pcall(P.run, fen, side, depth, low and P.lowTimeout or P.timeout, low)
				if okA then
					local chk = v_u_109.new(fen)
					local mv = chk:moveFromUci(a)
					if (not mv or mv == 0) and castleFix[a] then
						a = castleFix[a]; c[1] = a
						mv = chk:moveFromUci(a)
					end
					if mv and mv ~= 0 then
						best, score, pv, rdepth, src = a, b, c, dd, P.name
						P.fails = 0
					else
						okA = false
						a = "illegal move " .. tostring(a) .. " @ " .. fen
					end
				end
				if not okA then
					err = P.name .. ": " .. tostring(a)
					-- 404 from lichess just means "not cached": not a failure
					if not (tostring(a):find("404", 1, true) or tostring(a):find("MISS", 1, true)) then
						if tostring(a):find("429", 1, true) then -- rate limited: back off hard
							P.fails = 0; P.muteUntil = v_u_120() + 90
						else
							P.fails = P.fails + 1
							if P.fails >= (P.threshold or 3) then
								P.fails = 0; P.muteUntil = v_u_120() + (P.muteFor or 60)
							end
						end
					end
				end
			end
		end

		if best then
			remoteDone = true
			if o.cancelled and o.cancelled() then return nil end
			sfLastSrc = src .. " d" .. tostring(rdepth or depth)
			local res = {
				best = best, score = score, depth = rdepth or depth, nodes = 0,
				elapsed = v_u_120() - t0,
				lines = { { moves = pv, score = score } },
			}
			if o.progress then o.progress(res) end
			return res
		end

		-- misses are normal (db has no such position): stay quiet. real failures: one line per 30s.
		local em = tostring(err)
		if not (em:find("MISS", 1, true) or em:find("404", 1, true)) and v_u_120() - sfLastWarn > 30 then
			sfLastWarn = v_u_120()
			warn("[Noic RoChess] remote engines failed, last: " .. em)
		end
		local w0 = v_u_120()
		while not localFinished and v_u_120() - w0 < 2 do task.wait(0.05) end
		remoteDone = true
		if o.cancelled and o.cancelled() then return nil end
		sfLastSrc = "LOCAL d" .. tostring(localRes and localRes.depth or 0) .. " (remote failed)"
		-- every remote source failed: give the local engine a real budget (tt is already warm)
		local o2 = table.clone(o)
		o2.position = nil
		o2.seconds = math.max(o.seconds or 3, low and 0.6 or 2)
		local r2 = v_u_267Local(p247, p248, o2)
		if r2 then return r2 end
		return localRes
	end

	-- net probe: tests game:HttpGet and request() once at load and picks the one that returns.
	-- look for the "[Noic RoChess] net probe" line in the console.
	task.spawn(function()
		local url = "https://lichess.org/api/cloud-eval?fen=" .. v_u_105:UrlEncode(v_u_109.START_FEN) .. "&multiPv=1"
		local res = {}
		local function try(name, fn)
			local t0 = v_u_120()
			local ok, body = pcall(withTimeout, fn, 6)
			res[name] = ok and string.format("ok %dms", math.floor((v_u_120() - t0) * 1000))
				or ("FAIL " .. tostring(body):sub(1, 50))
			return ok
		end
		local okGet = try("HttpGet", function() return game:HttpGet(url, true) end)
		local okReq = false
		if sfReq then
			okReq = try("request", function()
				local r = sfReq({ Url = url, Method = "GET" })
				if type(r) ~= "table" or type(r.Body) ~= "string" or r.Body == "" then error("empty reply") end
				return r.Body
			end)
		end
		sfReqOK = okReq
		sfMethod = okGet and "httpget" or (okReq and "request" or "httpget")
		print("[Noic RoChess] net probe | HttpGet: " .. res.HttpGet .. " | request: "
			.. tostring(res.request or "n/a") .. " | using " .. sfMethod)
	end)

	-- chessdb POV calibration: after 1.f3 e5 2.g4 black plays Qh4#, so black to move is winning.
	-- positive score => side-to-move POV.
	task.spawn(function()
		local fen = "rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2"
		local ok, body = pcall(sfFetch, "https://www.chessdb.cn/cdb.php?action=querypv&board=" .. v_u_105:UrlEncode(fen), 8)
		if not ok then print("[Noic RoChess] chessdb probe FAIL " .. tostring(body):sub(1, 50)); return end
		local sc = tonumber(tostring(body):match("score:(%-?%d+)"))
		if sc and sc ~= 0 then
			cdbSTM = sc > 0
			print("[Noic RoChess] chessdb POV: " .. (cdbSTM and "side-to-move" or "white") .. " (cal " .. sc .. ")")
		else
			print("[Noic RoChess] chessdb probe: " .. tostring(body):sub(1, 40))
		end
	end)

	-- warm the connection so the first real move doesn't pay the cold-start cost
	-- also calibrates the eval sign: black has rook vs bare king, black to move.
	-- white-POV api => negative; side-to-move-POV api => positive.
	task.spawn(function()
		local fen = "4k3/8/8/8/8/8/r7/4K3 b - - 0 1"
		local ok, body = pcall(sfFetch, SF_URL .. "?fen=" .. v_u_105:UrlEncode(fen) .. "&depth=6", 8)
		if not ok then return end
		local ok2, d = pcall(function() return v_u_105:JSONDecode(body) end)
		local ev = ok2 and type(d) == "table" and d.success == true and tonumber(d.evaluation)
		if ev and ev ~= 0 then
			SF_WHITE_POV = ev < 0
			print("[Noic RoChess] eval POV: " .. (SF_WHITE_POV and "white" or "side-to-move") .. " (cal " .. ev .. ")")
		end
	end)

	-- ── cosmetics unlock (client-side visuals, equips persist to disk) ────
	local Cos = { enabled = false }
	do
		local g = (getgenv and getgenv()) or _G
		local FILE = "rochess_cosmetics.json"
		local CosData, Shop
		local ids = {}

		local function saveEq(t)
			if type(writefile) ~= "function" or type(t) ~= "table" then return end
			pcall(function() writefile(FILE, v_u_105:JSONEncode(t)) end)
		end
		local function loadEq()
			if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
			local ok, raw = pcall(function()
				if isfile(FILE) then return readfile(FILE) end
			end)
			if ok and type(raw) == "string" and raw ~= "" then
				local ok2, dec = pcall(function() return v_u_105:JSONDecode(raw) end)
				if ok2 and type(dec) == "table" then return dec end
			end
			return nil
		end
		local function ready()
			if CosData and Shop then return true end
			pcall(function()
				CosData = require(v108:WaitForChild("Cosmetics", 5))
				Shop    = require(v107:WaitForChild("Shop", 5))
				require(v107:WaitForChild("Session", 5))
			end)
			return CosData ~= nil and Shop ~= nil
		end
		-- equipped set: live profile first, then the saved file wins
		local function desiredEq()
			if type(g.RoChessDesiredEq) ~= "table" then
				local t = {}
				local cur = (v_u_111.cos and v_u_111.cos.eq)
					or (v_u_111.profile and v_u_111.profile.cos and v_u_111.profile.cos.eq)
				if type(cur) == "table" then for k, v in pairs(cur) do t[k] = v end end
				if type(v_u_111.settings) == "table" and type(v_u_111.settings.theme) == "string" then
					t.board = v_u_111.settings.theme
				end
				local disk = loadEq()
				if disk then for k, v in pairs(disk) do t[k] = v end end
				g.RoChessDesiredEq = t
			end
			return g.RoChessDesiredEq
		end
		-- originals captured once per executor session so reloads never stack hooks
		local function capture()
			g.RoChessCosOrig = g.RoChessCosOrig or {}
			local o = g.RoChessCosOrig
			if o.done then return o end
			o.done = true
			if debug and debug.getupvalue then
				if type(Shop.equip) == "function" then
					local ok, fn = pcall(debug.getupvalue, Shop.equip, 2)
					if ok and type(fn) == "function" then o.equipUp = fn end
				end
				if type(v_u_111.handlers) == "table" and type(v_u_111.handlers.profile) == "function" then
					local ok, fn = pcall(debug.getupvalue, v_u_111.handlers.profile, 2)
					if ok and type(fn) == "function" then o.profileUp = fn end
				end
			end
			o.realSet    = o.equipUp or v_u_111.setCos
			o.setCos     = v_u_111.setCos
			o.request    = v_u_111.request
			o.loadoutFor = v_u_111.loadoutFor
			o.setSession = v_u_111.setSession
			o.owns, o.isVip, o.isElite = v_u_111.owns, v_u_111.isVip, v_u_111.isElite
			if type(v_u_111.profile) == "table" then
				o.vip, o.elite = v_u_111.profile.vip, v_u_111.profile.elite
			end
			return o
		end
		local function wrapSetCos(tbl)
			local o = g.RoChessCosOrig
			local S = desiredEq()
			local c = type(tbl) == "table" and tbl or {}
			c.inv = table.clone(ids)
			if type(c.eq) ~= "table" then c.eq = {} end
			for k, v in pairs(S) do c.eq[k] = v end
			if type(S.board) == "string" and type(v_u_111.settings) == "table" then
				v_u_111.settings.theme = S.board
				if type(v_u_111.applySettings) == "function" then pcall(v_u_111.applySettings) end
			end
			if o and type(o.realSet) == "function" then return o.realSet(c) end
		end

		function Cos.install()
			if not ready() then warn("[Noic RoChess] cosmetics modules not found"); return end
			ids = {}
			for _, v in ipairs(CosData.ITEMS or {}) do
				if type(v) == "table" and v.id then ids[#ids + 1] = v.id end
			end
			local o = capture()
			local S = desiredEq()
			if type(v_u_111.profile) == "table" then
				v_u_111.profile.vip = true; v_u_111.profile.elite = true
			end
			v_u_111.setCos = wrapSetCos
			if debug and debug.setupvalue then
				if type(Shop.equip) == "function" then pcall(debug.setupvalue, Shop.equip, 2, wrapSetCos) end
				if type(v_u_111.handlers) == "table" and type(v_u_111.handlers.profile) == "function" then
					pcall(debug.setupvalue, v_u_111.handlers.profile, 2, wrapSetCos)
				end
			end
			v_u_111.owns    = function() return true end
			v_u_111.isVip   = function() return true end
			v_u_111.isElite = function() return true end
			-- equip never reaches the server: stored locally, saved to file
			if type(o.request) == "function" then
				v_u_111.request = function(data, ...)
					if type(data) == "table" and data.type == "equip" and data.kind and data.id then
						S[data.kind] = data.id
						local cosTbl = v_u_111.cos or (v_u_111.profile and v_u_111.profile.cos) or { inv = {}, eq = {} }
						if type(cosTbl.eq) ~= "table" then cosTbl.eq = {} end
						cosTbl.eq[data.kind] = data.id
						if data.kind == "board" and type(v_u_111.settings) == "table" then
							v_u_111.settings.theme = data.id
							if type(v_u_111.applySettings) == "function" then pcall(v_u_111.applySettings) end
						end
						wrapSetCos(cosTbl)
						saveEq(S)
						return { ok = true, cos = v_u_111.cos }
					end
					return o.request(data, ...)
				end
			end
			-- own loadout always shows your equipped set in the match
			if type(o.loadoutFor) == "function" then
				v_u_111.loadoutFor = function(sess, side)
					if sess and not sess.othersGame and side == (sess.myColor or 1) then
						local my = (type(v_u_111.myLoadout) == "function" and v_u_111.myLoadout()) or {}
						local slot = side == 1 and sess.white or sess.black
						if type(slot) == "table" then slot.cos = table.clone(my) end
						return my
					end
					return o.loadoutFor(sess, side)
				end
			end
			-- new match -> reapply saved equips
			if type(o.setSession) == "function" then
				v_u_111.setSession = function(...)
					local res = { o.setSession(...) }
					task.defer(function()
						if not Cos.enabled then return end
						wrapSetCos(v_u_111.cos or (v_u_111.profile and v_u_111.profile.cos) or { inv = table.clone(ids), eq = S })
					end)
					return table.unpack(res)
				end
			end
			wrapSetCos(v_u_111.cos or (v_u_111.profile and v_u_111.profile.cos) or { inv = table.clone(ids), eq = S })
			if type(v_u_111.render) == "function" then pcall(v_u_111.render, { animate = false }) end
		end

		function Cos.uninstall()
			local o = g.RoChessCosOrig
			if not (o and o.done) then return end
			v_u_111.setCos, v_u_111.request = o.setCos, o.request
			v_u_111.loadoutFor, v_u_111.setSession = o.loadoutFor, o.setSession
			v_u_111.owns, v_u_111.isVip, v_u_111.isElite = o.owns, o.isVip, o.isElite
			if debug and debug.setupvalue and Shop then
				if o.equipUp and type(Shop.equip) == "function" then
					pcall(debug.setupvalue, Shop.equip, 2, o.equipUp)
				end
				if o.profileUp and type(v_u_111.handlers) == "table" and type(v_u_111.handlers.profile) == "function" then
					pcall(debug.setupvalue, v_u_111.handlers.profile, 2, o.profileUp)
				end
			end
			if type(v_u_111.profile) == "table" then
				v_u_111.profile.vip, v_u_111.profile.elite = o.vip, o.elite
			end
			if type(v_u_111.render) == "function" then pcall(v_u_111.render, { animate = false }) end
		end

		function Cos.setEnabled(v)
			Cos.enabled = v == true
			if Cos.enabled then
				task.spawn(function()
					local t0 = v_u_120()
					while not v_u_111.profile and v_u_120() - t0 < 8 do task.wait(0.2) end
					if Cos.enabled then Cos.install() end
				end)
			else
				Cos.uninstall()
			end
		end
	end
	Cos.setEnabled(v_u_271.UnlockCosmetics)

	local v_u_277 = {
		["Running"]=true,["Settings"]=v_u_271,["Connections"]={},
		["Generation"]=0,["Analyse"]=v_u_267,
		["AlienGambitBook"]={
			[""]="e2e4",
			["e2e4 c7c6"]="d2d4",
			["e2e4 c7c6 d2d4 d7d5"]="b1c3",
			["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4"]="c3e4",
			["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 g8f6"]="e4g5",
			["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 g8f6 e4g5 h7h6"]="g5f7",
			["e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 g8f6 e4g5 h7h6 g5f7 e8f7"]="g1f3",
		},
	}
	local v_u_278 = Color3.fromRGB(159,219,102)
	local v_u_279 = Color3.fromRGB(255,156,77)
	local v_u_280 = {["q"]=5,["r"]=4,["b"]=3,["n"]=2}
	local v_u_281={};local v_u_282={};local v_u_283=nil;local v_u_284=nil
	local v_u_285=nil;local v_u_286=nil;local v_u_287=nil;local v_u_288=nil
	local v_u_289=nil;local v_u_290=nil;local v_u_291=nil;local v_u_292=false

	local function v_u_294(p)
		if v_u_277.Status~=p then
			v_u_277.Status=p
			if v_u_284 then v_u_284:Set(p) end
		end
	end
	local function v_u_297()
		local prev=v_u_277.OpponentMarkedBoard
		v_u_277.OpponentMarkedBoard=nil; v_u_277.OpponentMarkedMove=nil
		if prev then pcall(function() prev:setArrow("noic-opponent-hint",nil) end) end
	end
	local function v_u_301(p298)
		if v_u_277.MarkedBoard then
			local prev=v_u_277.MarkedBoard
			v_u_277.MarkedBoard=nil; v_u_277.MarkedMove=nil
			pcall(function() prev:setArrow("noic-local-hint",nil); prev:setTint("noic-local-hint",nil) end)
		end
		if not p298 then v_u_297() end
	end
	local function v_u_307()
		v_u_277.Generation=v_u_277.Generation+1
		v_u_277.Result=nil;v_u_277.ResultFen=nil;v_u_277.AttemptedFen=nil
		v_u_277.OpponentResult=nil;v_u_277.OpponentFen=nil;v_u_277.OpponentAttemptedFen=nil
		v_u_277.OpponentSample=nil;v_u_277.LastReviewedReply=nil;v_u_277.PuzzleAttemptedFen=nil
		if v_u_287 then v_u_287:Set(v_u_271.OpponentAnalysis and "Waiting for opponent" or "Off") end
		if v_u_288 then v_u_288:Set("") end
		v_u_301()
	end
	local function v_u_313(p308)
		local board=v_u_111.board
		if not(board and p308) then return end
		if v_u_277.MarkedBoard and v_u_277.MarkedBoard~=board then v_u_301() end
		if v_u_277.MarkedBoard==board and v_u_277.MarkedMove==p308
			and (board.arrows and board.arrows["noic-local-hint"]) then return end
		local from=v_u_109.algToIndex64(p308:sub(1,2))
		local to  =v_u_109.algToIndex64(p308:sub(3,4))
		if from~=nil and to~=nil then
			if pcall(function()
				board:setTint("noic-local-hint",from,v_u_278,0.34)
				board:setArrow("noic-local-hint",from,to,v_u_278,0.15)
			end) then
				v_u_277.MarkedBoard=board; v_u_277.MarkedMove=p308
			end
		end
	end
	local function v_u_319(p314)
		if not(v_u_271.OpponentAnalysis and p314 and v_u_111.board) then return end
		local board=v_u_111.board
		if v_u_277.OpponentMarkedBoard~=board then v_u_297() end
		if v_u_277.OpponentMarkedMove==p314 and (board.arrows and board.arrows["noic-opponent-hint"]) then return end
		local from=v_u_109.algToIndex64(p314:sub(1,2))
		local to  =v_u_109.algToIndex64(p314:sub(3,4))
		if from~=nil and to~=nil then
			if pcall(function() board:setArrow("noic-opponent-hint",from,to,v_u_279,0.1) end) then
				v_u_277.OpponentMarkedBoard=board; v_u_277.OpponentMarkedMove=p314
			end
		end
	end
	local function v_u_323(p320)
		local ok=p320 and ((p320.kind=="bot" or p320.kind=="online") and
			((p320.myColor==v_u_109.WHITE or p320.myColor==v_u_109.BLACK) and p320.engine))
		if ok then ok=type(p320.ucis)=="table" and p320.viewPly==#p320.ucis end
		return ok
	end
	local function v_u_326(p324)
		local ok=v_u_323(p324) and not p324.over
		if ok then ok=p324:isMyTurn() end
		return ok
	end
	local function v_u_330(p327)
		if v_u_117(p327)<=29000 then return string.format("%+.2f",p327/100) end
		return (p327>0 and "White" or "Black").." mate "..math.ceil((30000-v_u_117(p327))/2)
	end
	local function v_u_350(p331,p332)
		if not v_u_271.EngineAlerts then return end
		local v333=v_u_277.OpponentSample
		if not v333 or v333.Session~=p331 or v333.Ply~=p332-1
			or v333.Fullmove<=6 or v333.LegalCount<=1 or v333.Search.depth<4 then return end
		local stats=v_u_277.OpponentStats
		if not stats or stats.Session~=p331 then
			stats={["Session"]=p331,["Samples"]={},["Seen"]={},["Notified"]=false}
			v_u_277.OpponentStats=stats
		end
		if stats.Seen[p332] then return end
		stats.Seen[p332]=true
		local played=p331.ucis[p332]; local search=v333.Search
		local match=played==search.best
		if not match then
			for _,ln in ipairs(search.lines) do
				if ln.moves[1]==played then
					match=v_u_118(0,(search.score-ln.score)*v333.Side)<=30; break
				end
			end
		end
		stats.Samples[#stats.Samples+1]=match
		if #stats.Samples>v_u_118(12,v_u_271.AlertMinMoves) then table.remove(stats.Samples,1) end
		local hits=0
		for _,v in ipairs(stats.Samples) do if v then hits=hits+1 end end
		stats.Matches=hits; stats.Rate=hits/#stats.Samples*100
		if v_u_289 then
			v_u_289:Set(string.format("Engine matches %d/%d (%d%%)",hits,#stats.Samples,math.floor(stats.Rate+0.5)))
		end
		if not stats.Notified and #stats.Samples>=v_u_271.AlertMinMoves and stats.Rate>=v_u_271.AlertMatchRate then
			local opp=p331[p331.myColor==v_u_109.WHITE and "black" or "white"]
			local name=type(opp)~="table" or opp.display or (opp.name or "Opponent")
			if pcall(function()
				v_u_283:Notify({["title"]="Engine-like play",
					["content"]=string.format("%s matched %d/%d analysed moves within 0.30 pawns.",
						tostring(name),hits,#stats.Samples),["duration"]=8})
			end) then stats.Notified=true end
		end
	end
	local function v_u_357(p351)
		v_u_277.Result=p351
		if v_u_285 then
			local nps=math.floor(p351.nodes/v_u_118(p351.elapsed,0.001))
			v_u_285:Set(string.format("Depth %d  |  %d nodes  |  %d n/s",p351.depth,p351.nodes,nps))
			for i,lbl in ipairs(v_u_282) do
				local ln=p351.lines[i]
				lbl:Set(not ln and "" or v_u_330(ln.score).."   "..
					table.concat(ln.moves," ",1,v_u_119(5,#ln.moves)))
			end
		end
	end
	local function v_u_361(p358)
		local t=p358.clocks and p358.clocks[p358.myColor]
		if type(t)~="number" then return math.huge end
		if type(p358.turnStart)=="number" then
			t=t-(workspace:GetServerTimeNow()-p358.turnStart)*1000
		end
		return v_u_118(0,t/1000)
	end
	local function v_u_365(p362,p363,p364)
		if not(v_u_326(p362) and v_u_111.session==p362 and p362.engine:getFen()==p363) then return end
		if p362.engine:moveFromUci(p364) then
			v_u_277.AttemptedFen=p363
			v_u_294(v_u_111.onBoardMove(
				v_u_109.algToIndex64(p364:sub(1,2)),
				v_u_109.algToIndex64(p364:sub(3,4)),
				v_u_280[p364:sub(5)] or 0,false)==true and ("Played "..p364.."  ["..sfLastSrc.."]") or "Move rejected")
		else v_u_294("Move invalidated") end
	end
	local function v_u_370(p366,p367)
		local ok,pos=pcall(v_u_246,p366.startFen or v_u_109.START_FEN,table.clone(p366.ucis))
		if ok and pos:getFen()==p367 then return pos end
		return v_u_109.new(p367)
	end
	local function v_u_375(p371)
		local ok=p371 and ((p371.kind=="puzzle" or p371.kind=="rush") and p371.engine)
		if ok then ok=type(p371.ucis)=="table" and type(p371.pz)=="table" and p371.viewPly==#p371.ucis end
		return ok
	end
	local function v_u_377(p376) if v_u_290 then v_u_290:Set(p376) end end
	function v_u_277.SolvePuzzle()
		local sess=v_u_111.session
		if not v_u_375(sess) then v_u_377("Open a puzzle first"); return false end
		if sess.pz.done or sess.pz.wrong or sess.over then
			v_u_377(sess.pz.done and "Solved" or "Puzzle ended"); return false
		end
		v_u_277.Manual=false; v_u_307(); v_u_277.PuzzleRequest=sess
		v_u_377("Ready to solve"); return true
	end
	local function v_u_395(p_u_379,p_u_380)
		local gen=v_u_277.Generation; local pz=p_u_379.pz
		local function cancelled()
			local bad=not v_u_277.Running or v_u_277.Generation~=gen
				or v_u_111.session~=p_u_379 or p_u_379.pz~=pz
				or p_u_379.over or pz.done or pz.wrong or pz.busy or not p_u_379:isMyTurn()
			if not bad then
				bad=p_u_379.engine:getFen()~=p_u_380
					or not(v_u_271.PuzzleAutoSolve or v_u_277.PuzzleRequest==p_u_379)
			end
			return bad
		end
		local sol=type(pz.sol)=="table" and pz.sol[pz.step] or false
		local function valid(m)
			if type(m)~="string" then return false end
			local mv=p_u_379.engine:moveFromUci(m)
			return mv~=nil and mv~=0
		end
		if not valid(sol) then
			v_u_377("Searching for solution")
			local res=v_u_267(p_u_380,nil,{
				["position"]=v_u_370(p_u_379,p_u_380),["seconds"]=v_u_271.ThinkTime,
				["depth"]=v_u_271.Depth,["strength"]=100,["lines"]=1,["cancelled"]=cancelled,
				["progress"]=function(p)
					if cancelled() then return end
					v_u_357(p); v_u_377("Searching depth "..p.depth)
					if v_u_271.Hints then v_u_313(p.best) end
				end
			})
			if not res or cancelled() then return end
			v_u_357(res); sol=res.best
		end
		if cancelled() then return end
		v_u_277.PuzzleAttemptedFen=p_u_380
		if valid(sol) then
			v_u_291:Set(sol); v_u_377("Playing "..sol)
			local r=v_u_111.onBoardMove(
				v_u_109.algToIndex64(sol:sub(1,2)),
				v_u_109.algToIndex64(sol:sub(3,4)),
				v_u_280[sol:sub(5)] or 0,false)
			v_u_301(); v_u_377(r==true and "Waiting for puzzle response" or "Move rejected")
		else v_u_377("No legal solution found") end
	end
	local function v_u_400(p396,p397,p398)
		if not p396.best then return end
		v_u_277.OpponentResult={["Search"]=p396,["Fen"]=p397,["Ply"]=p398}
		v_u_287:Set(string.format("Best reply %s   |   Depth %d",p396.best,p396.depth))
		local ln=p396.lines[1] and p396.lines[1].moves or {p396.best}
		v_u_288:Set(v_u_330(p396.score).."   "..table.concat(ln," ",1,v_u_119(5,#ln)))
		v_u_319(p396.best)
	end
	local function v_u_404(p401,p402)
		if not v_u_271.OpponentAnalysis then return end
		for _,ln in ipairs(p401.lines) do
			if ln.moves[1]==p401.best and ln.moves[2] then
				v_u_287:Set("After "..p401.best..", expect "..ln.moves[2])
				v_u_288:Set(v_u_330(ln.score).."   "..table.concat(ln.moves," ",2,v_u_119(5,#ln.moves)))
				v_u_277.OpponentResult={["Ply"]=p402+1,["Expected"]=ln.moves[2],["After"]=p401.best}
				return
			end
		end
	end
	local function v_u_417(p_u_405,p_u_406)
		local gen=v_u_277.Generation; local ply=#p_u_405.ucis
		local function cancelled()
			return not v_u_277.Running or gen~=v_u_277.Generation
				or not(v_u_271.OpponentAnalysis or v_u_271.EngineAlerts)
				or v_u_111.session~=p_u_405 or not v_u_323(p_u_405)
				or p_u_405.over or p_u_405:isMyTurn()
				or #p_u_405.ucis~=ply or p_u_405.engine:getFen()~=p_u_406
		end
		local pos=v_u_370(p_u_405,p_u_406)
		local legal=#pos:legalMoves(); local full=pos.fullmove; local side=pos.side
		if v_u_271.EngineAlerts and v_u_289 then
			if full<=6 then v_u_289:Set("Opening moves excluded")
			elseif legal<=1 then v_u_289:Set("Forced move excluded")
			elseif not v_u_277.OpponentStats then v_u_289:Set("Waiting for a depth-4 comparison") end
		end
		local function progress(p)
			if cancelled() then return end
			v_u_400(p,p_u_406,ply)
			if v_u_271.EngineAlerts and p.depth>=4 then
				v_u_277.OpponentSample={
					["Session"]=p_u_405,["Ply"]=ply,["Fullmove"]=full,
					["LegalCount"]=legal,["Side"]=side,["Search"]=p
				}
			end
		end
		local res=v_u_267(p_u_406,nil,{
			["position"]=pos,["lines"]=v_u_271.EngineAlerts and 3 or 1,
			["localOnly"]=true,["seconds"]=v_u_118(1,v_u_119(v_u_271.ThinkTime,2)),["depth"]=v_u_271.Depth,
			["cancelled"]=cancelled,["progress"]=progress
		})
		if res and not cancelled() then progress(res); v_u_277.OpponentFen=p_u_406 end
	end
	local function v_u_422(p418)
		local oRes=v_u_277.OpponentResult; local ply=#p418.ucis
		v_u_350(p418,ply)
		if ply<1 or v_u_277.LastReviewedReply==ply then return end
		v_u_277.LastReviewedReply=ply
		if oRes and oRes.Ply==ply-1 and (not oRes.After or p418.ucis[ply-1]==oRes.After) then
			v_u_287:Set("Played "..p418.ucis[ply].."   |   Expected "..(oRes.Expected or oRes.Search.best))
		else v_u_287:Set("Played "..p418.ucis[ply]); v_u_288:Set("") end
	end
	local function v_u_432(p_u_423,p_u_424)
		local gen=v_u_277.Generation
		local function cancelled()
			return not v_u_277.Running or gen~=v_u_277.Generation
				or v_u_111.session~=p_u_423 or not v_u_326(p_u_423)
				or p_u_423.engine:getFen()~=p_u_424
		end
		local think=v_u_271.ThinkTime
		if v_u_271.ClockAware then think=v_u_119(think,v_u_118(0.05,v_u_361(p_u_423)/18)) end
		local t0=v_u_120()
		local delay=v_u_271.MinDelay+math.random()*v_u_118(0,v_u_271.MaxDelay-v_u_271.MinDelay)
		if v_u_271.ClockAware then delay=v_u_119(delay,v_u_361(p_u_423)*0.12) end
		local res
		-- book first: no search, no api call, instant
		if v_u_271.AutoPlay and p_u_423.myColor==v_u_109.WHITE then
			local bm=v_u_277.AlienGambitBook[table.concat(p_u_423.ucis," ")]
			if bm then
				local mv=p_u_423.engine:moveFromUci(bm)
				if mv and mv~=0 then
					res={best=bm,score=0,depth=0,nodes=0,elapsed=0,lines={}}
					sfLastSrc="BOOK"
				end
			end
		end
		if not res then
			res=v_u_267(p_u_424,nil,{
				["position"]=v_u_370(p_u_423,p_u_424),["seconds"]=think,
				["depth"]=v_u_271.Depth,["strength"]=v_u_271.Strength,["lines"]=v_u_271.Lines,
				["clock"]=v_u_361(p_u_423),
				["cancelled"]=cancelled,
				["progress"]=function(p)
					if cancelled() then return end
					v_u_357(p); if v_u_271.Hints then v_u_313(p.best) end
				end
			})
		end
		if not(res and not cancelled()) then return end
		v_u_357(res); v_u_277.ResultFen=p_u_424
		v_u_294((res.best or res.terminal or "No move").."  ["..sfLastSrc.."]")
		if v_u_271.Hints and res.best then v_u_313(res.best) end
		v_u_404(res,#p_u_423.ucis)
		if v_u_271.AutoPlay and res.best then
			while v_u_120()-t0<delay and v_u_271.AutoPlay and not cancelled() do task.wait(0.05) end
			if v_u_271.AutoPlay and not cancelled() then v_u_365(p_u_423,p_u_424,res.best) end
		end
	end
	local function v_u_439(p_u_433,p_u_434)
		if v_u_277.Busy then v_u_294("Stop the current search first"); return end
		v_u_307(); v_u_277.Manual=true; v_u_277.Busy=true
		local gen=v_u_277.Generation; v_u_294("Analysing position")
		task.spawn(function()
			local ok,res=pcall(v_u_267,p_u_433,p_u_434,{
				["seconds"]=v_u_271.ThinkTime,["depth"]=v_u_271.Depth,["lines"]=v_u_271.Lines,
				["cancelled"]=function() return not v_u_277.Running or v_u_277.Generation~=gen end,
				["progress"]=function(p)
					if v_u_277.Running and v_u_277.Generation==gen then v_u_357(p) end
				end
			})
			v_u_277.Busy=false
			if not(v_u_277.Running and v_u_277.Generation==gen) then return end
			if ok and res then v_u_357(res); v_u_294(res.best or res.terminal or "No move")
			elseif not ok then v_u_294("Position search failed"); warn("[Noic RoChess] "..tostring(res)) end
		end)
	end
	local function v_u_455(p)
		local r,c,ca,ep,hm,fm=p:match(
			"^([prnbqkPRNBQK1-8/]+)%s+([wb])%s+([KQkq%-]+)%s+([a-h36%-]+)%s+(%d+)%s+(%d+)$")
		if not(r and c and ca and hm and fm) then return false end
		local ranks=string.split(r,"/")
		if #ranks~=8 or #fm>8 or #hm>8 or tonumber(fm)<1 then return false end
		if ca~="-" and (ca=="" or not ca:match("^K?Q?k?q?$")) then return false end
		if ep~="-" and not ep:match(c=="w" and "^[a-h]6$" or "^[a-h]3$") then return false end
		local kings={K=0,k=0}
		for ri,row in ipairs(ranks) do
			local cnt=0
			for i=1,#row do
				local ch=row:sub(i,i)
				cnt=cnt+(tonumber(ch) or 1)
				if kings[ch] then kings[ch]=kings[ch]+1 end
				if(ri==1 or ri==8) and (ch=="p" or ch=="P") then return false end
			end
			if cnt~=8 then return false end
		end
		return kings.K==1 and kings.k==1
	end
	local function v_u_458(s)
		if type(setclipboard)=="function" and pcall(setclipboard,s) then
			v_u_294("Copied")
		else v_u_294("Clipboard unavailable") end
	end
	local function v_u_461(sess)
		if not(v_u_111.session==sess and sess.over and not(v_u_111.searching or v_u_111.joining)) then return end
		if sess.kind=="online" then v_u_111.newGame()
		else
			local side=sess.myColor==v_u_109.BLACK and "black" or "white"
			v_u_111.startBotGame(sess.bot or v_u_111.selectedBot or "jasper",side)
		end
	end
	function v_u_277.Unload()
		if not v_u_277.Running then return end
		v_u_277.Running=false; v_u_307()
		pcall(Cos.uninstall)
		for _,c in ipairs(v_u_277.Connections) do c:Disconnect() end
		if v_u_283 then pcall(v_u_283.Unload,v_u_283) end
		if v_u_286 and type(v_u_286.Destroy)=="function" then pcall(v_u_286.Destroy,v_u_286) end
		if v_u_269.NoicRoChessStandalone==v_u_277 then v_u_269.NoicRoChessStandalone=nil end
	end
	local v_u_464={
		["Quick"] ={Depth=10,ThinkTime=0.3,Strength=100,Lines=1,MinDelay=0,  MaxDelay=0},
		["Balanced"]={Depth=12,ThinkTime=3,  Strength=85, Lines=1,MinDelay=0.3,MaxDelay=1},
		["Max"]  ={Depth=15,ThinkTime=12, Strength=100,Lines=1,MinDelay=0,  MaxDelay=0},
	}
	local function v_u_468(preset)
		if v_u_292 then return end; v_u_292=true; v_u_271.Preset=preset
		for k,v in pairs(v_u_464[preset] or {}) do
			v_u_271[k]=v; if v_u_281[k] then v_u_281[k]:Set(v,true) end
		end
		v_u_292=false; v_u_277.Manual=false; v_u_307()
	end
	local function v_u_472(key,val,dirty)
		if v_u_292 or v_u_271[key]==val then return end
		v_u_271[key]=val
		if key=="PuzzleAutoSolve" and not val then v_u_277.PuzzleRequest=nil end
		if key=="MinDelay" and v_u_271.MaxDelay<val then
			v_u_271.MaxDelay=val; if v_u_281.MaxDelay then v_u_281.MaxDelay:Set(val,true) end
		elseif key=="MaxDelay" and val<v_u_271.MinDelay then
			v_u_271.MinDelay=val; if v_u_281.MinDelay then v_u_281.MinDelay:Set(val,true) end
		end
		if dirty then
			v_u_271.Preset="Custom"; if v_u_281.Preset then v_u_281.Preset:Set("Custom",true) end
		end
		v_u_277.Manual=false; v_u_307()
	end
	local function v530()
		local v485=game:HttpGet("https://raw.githubusercontent.com/onyxuilibrary/onyx-ui/main/source.lua")
		local v486,v487=loadstring(v485,"OnyxUI")
		assert(v486,v487)
		v_u_286=v486()
		v_u_283=v_u_286:CreateWindow({
			["name"]="RoChess",
			["subtitle"]="Jake Hub",
			["toggleKey"]=Enum.KeyCode.RightShift,
			["mobile"]=v_u_106.TouchEnabled or not v_u_106.KeyboardEnabled,
			["configuration"]={["fileName"]="NoicRoChessLuau",["autoSave"]=false,["autoLoad"]=false}
		})
		local v488=v_u_103.LocalPlayer:WaitForChild("PlayerGui")
		if v_u_283._gui then
			v_u_283._gui.Name="NoicRoChessStandalone"
			v_u_283._gui.ResetOnSpawn=false
			v_u_283._gui.Parent=v488
		end
		local v_u_489=v_u_283.Unload
		function v_u_283.Unload(p490)
			if not v_u_277.Running then return v_u_489(p490) end
			v_u_277.Unload()
		end
		v_u_283.Destroy=v_u_283.Unload
		local v491=v_u_283:CreateTab({["name"]="Play"})
		local v492=v491:CreateSection({["name"]="Engine",["side"]="left"})
		local v493=v491:CreateSection({["name"]="Timing",["side"]="right"})
		local function v498(section,label,key)
			v_u_281[key]=section:CreateToggle({
				["name"]=label,["value"]=v_u_271[key],
				["callback"]=function(val) v_u_472(key,val==true) end
			})
		end
		local function v509Ex(section,label,key,lo,hi,step,suffix,isDirty)
			v_u_281[key]=section:CreateSlider({
				["name"]=label,["range"]={lo,hi},["value"]=v_u_271[key],
				["increment"]=step,["suffix"]=suffix or "",
				["callback"]=function(val,dragging)
					if not dragging then v_u_472(key,val,isDirty) end
				end
			})
			section:CreateInput({
				["name"]="["..lo.."\xe2\x80\x93"..hi.."]",
				["placeholder"]=tostring(v_u_271[key]),
				["callback"]=function(raw)
					local n=tonumber(raw); if not n then return end
					local steps=math.round((hi-lo)/step)
					local idx=math.clamp(math.round((n-lo)/step),0,steps)
					local snapped=lo+idx*step
					v_u_281[key]:Set(snapped); v_u_472(key,snapped,isDirty)
				end
			})
		end
		v_u_281.Preset=v492:CreateDropdown({
			["name"]="Preset",["options"]={"Quick","Balanced","Max","Custom"},
			["value"]=v_u_271.Preset,["callback"]=v_u_468
		})
		v498(v492,"Auto play","AutoPlay")
		v498(v492,"Board hints","Hints")
		v509Ex(v492,"Depth","Depth",6,15,1,"",true)
		v509Ex(v492,"Strength",   "Strength",25, 100,1,  "%", true)
		v509Ex(v493,"Think time", "ThinkTime",0.1,45,0.1,"s", true)
		v498(v493,"Clock-aware search","ClockAware")
		v509Ex(v493,"Min delay",  "MinDelay",  0,  30, 0.1,"s", true)
		v509Ex(v493,"Max delay",  "MaxDelay",  0,  30, 0.1,"s", true)
		v498(v493,"Auto search new game","AutoRematch")
		v509Ex(v493,"New game delay","SearchDelay",1,20,1,"s")
		v_u_284=v492:CreateLabel(v_u_277.Status or "Ready")
		local v510=v_u_283:CreateTab({["name"]="Puzzle"})
		local v511=v510:CreateSection({["name"]="Solver",["side"]="left"})
		local v512=v510:CreateSection({["name"]="Current puzzle",["side"]="right"})
		v498(v511,"Auto solve","PuzzleAutoSolve")
		v511:CreateButton({["name"]="Solve current puzzle",["callback"]=v_u_277.SolvePuzzle})
		v511:CreateButton({["name"]="Stop solving",["callback"]=function()
			v_u_281.PuzzleAutoSolve:Set(false); v_u_277.PuzzleRequest=nil; v_u_307(); v_u_377("Stopped")
		end})
		v_u_290=v512:CreateLabel("Open a puzzle")
		v_u_291=v512:CreateLabel("")
		local v513=v_u_283:CreateTab({["name"]="Analysis"})
		local v514=v513:CreateSection({["name"]="Position",["side"]="left"})
		local v515=v513:CreateSection({["name"]="Candidate lines",["side"]="right"})
		local fenBuf=""
		v514:CreateInput({["name"]="FEN",["placeholder"]="Paste a position",
			["callback"]=function(v) fenBuf=v end})
		v514:CreateButton({["name"]="Analyse FEN",["callback"]=function()
			local f=fenBuf:match("^%s*(.-)%s*$")
			if v_u_455(f) then v_u_439(f) else v_u_294("Enter a valid FEN") end
		end})
		v514:CreateButton({["name"]="Analyse board",["callback"]=function()
			local s=v_u_111.session
			if not(s and s.engine) then return end
			local ply=s.viewPly or #(s.ucis or {})
			local mv=table.create(ply)
			for i=1,ply do mv[i]=s.ucis[i] end
			v_u_439(s.startFen or v_u_109.START_FEN,mv)
		end})
		v514:CreateButton({["name"]="Stop search",["callback"]=function()
			v_u_307(); v_u_277.Manual=true; v_u_294("Stopped")
		end})
		v514:CreateButton({["name"]="Resume analysis",["callback"]=function()
			v_u_277.Manual=false; v_u_307()
		end})
		v514:CreateButton({["name"]="Copy FEN",["callback"]=function()
			local s=v_u_111.session
			if s and s.engine then v_u_458(s.engine:getFen()) end
		end})
		v509Ex(v515,"Candidate count","Lines",1,3,1)
		v_u_285=v515:CreateLabel("Search idle")
		for i=1,3 do v_u_282[i]=v515:CreateLabel("") end
		v515:CreateButton({["name"]="Copy variations",["callback"]=function()
			local out={}
			for _,ln in ipairs(v_u_277.Result and v_u_277.Result.lines or {}) do
				out[#out+1]=v_u_330(ln.score).."  "..table.concat(ln.moves," ")
			end
			if #out>0 then v_u_458(table.concat(out,"\n")) end
		end})
		local v527=v513:CreateSection({["name"]="Opponent",["side"]="right"})
		v498(v527,"Opponent analysis","OpponentAnalysis")
		v_u_287=v527:CreateLabel(v_u_271.OpponentAnalysis and "Waiting for opponent" or "Off")
		v_u_288=v527:CreateLabel("")
		local v528=v513:CreateSection({["name"]="Move-pattern alerts",["side"]="left"})
		v498(v528,"Engine-like play alerts","EngineAlerts")
		v509Ex(v528,"Minimum analysed moves","AlertMinMoves",8, 30, 1)
		v509Ex(v528,"Match threshold",       "AlertMatchRate",80,100,1,"%")
		v_u_289=v528:CreateLabel("Waiting for analysed moves")
		local vVis=v_u_283:CreateTab({["name"]="Visuals"})
		local vCos=vVis:CreateSection({["name"]="Cosmetics",["side"]="left"})
		v_u_281.UnlockCosmetics=vCos:CreateToggle({
			["name"]="Unlock all cosmetics",["value"]=v_u_271.UnlockCosmetics,
			["callback"]=function(val)
				val=val==true
				v_u_271.UnlockCosmetics=val
				Cos.setEnabled(val)
			end
		})
		vCos:CreateLabel("Client-side only")
		vCos:CreateLabel("Equips saved to rochess_cosmetics.json")
		local v529=v_u_283:CreateTab({["name"]="Hub"}):CreateSection("RoChess")
		v529:CreateLabel("Lichess + ChessDB + chess-api + Stockfish.online + local")
		v529:CreateLabel("Menu key: Right Shift")
		v529:CreateButton({["name"]="Unload",["callback"]=v_u_277.Unload})
	end
	local v531,v532=pcall(v530)
	if v531 then
		task.spawn(function()
			local lastSess,waitStart,rematchFired=nil,nil,nil
			while v_u_277.Running do
				local ok,err=pcall(function()
					local sess=v_u_111.session
					if lastSess~=sess then
						lastSess=sess; waitStart=nil; rematchFired=false
						v_u_277.OpponentStats=nil
						if v_u_289 then v_u_289:Set("Waiting for analysed moves") end
						if v_u_277.PuzzleRequest~=sess then v_u_277.PuzzleRequest=nil end
						if not v_u_277.Manual then v_u_307() end
					end
					if v_u_323(sess) and sess.over and v_u_271.AutoRematch
						and not(v_u_277.Manual or v_u_111.searching or v_u_111.joining) then
						waitStart=waitStart or v_u_120()
						if not rematchFired and not v_u_277.Busy
							and v_u_120()-waitStart>=v_u_271.SearchDelay then
							rematchFired=true; v_u_461(sess); return
						end
					else waitStart=nil end
					if v_u_277.Manual or v_u_277.Busy then return end
					if v_u_375(sess) then
						local pz=sess.pz
						if pz.done or pz.wrong or sess.over then
							v_u_277.PuzzleRequest=nil; v_u_301()
							v_u_377(pz.done and "Solved" or "Puzzle ended")
							v_u_294(pz.done and "Puzzle solved" or "Puzzle ended"); return
						elseif v_u_271.PuzzleAutoSolve or v_u_277.PuzzleRequest==sess then
							if pz.busy or not sess:isMyTurn() then v_u_377("Waiting for opponent"); return end
							local fen=sess.engine:getFen()
							if v_u_277.PuzzleAttemptedFen~=fen then
								v_u_277.Busy=true
								local sOk,sErr=pcall(v_u_395,sess,fen)
								v_u_277.Busy=false
								if not sOk then
									v_u_277.PuzzleAttemptedFen=fen; v_u_377("Solver error")
									warn("[Noic RoChess] "..tostring(sErr))
								end
							end
						else v_u_301(); v_u_377("Ready"); v_u_294("Puzzle ready"); return end
					elseif v_u_323(sess) then
						if sess.over then
							v_u_301()
							if(v_u_271.OpponentAnalysis or v_u_271.EngineAlerts)
								and sess.engine.side==sess.myColor then v_u_422(sess) end
							v_u_294("Game over"); return
						end
						local fen=sess.engine:getFen()
						if sess:isMyTurn() then
							v_u_297()
							if v_u_271.OpponentAnalysis or v_u_271.EngineAlerts then v_u_422(sess) end
							if v_u_271.AutoPlay or v_u_271.Hints then
								if v_u_277.ResultFen==fen then
									if v_u_271.Hints and v_u_277.Result then v_u_313(v_u_277.Result.best) end
									return
								elseif v_u_277.AttemptedFen~=fen then
									v_u_277.Busy=true; v_u_294("Searching")
									local sOk,sErr=pcall(v_u_432,sess,fen)
									v_u_277.Busy=false
									if not sOk then
										v_u_277.AttemptedFen=fen; v_u_294("Search error")
										warn("[Noic RoChess] "..tostring(sErr))
									end
								end
							else v_u_301(); v_u_294("Ready"); return end
						else
							v_u_301(true); v_u_294("Opponent's turn")
							local oRes=v_u_277.OpponentResult
							if not v_u_271.OpponentAnalysis or not oRes or oRes.Fen~=fen then v_u_297() end
							if v_u_271.OpponentAnalysis and oRes and oRes.Fen==fen then
								v_u_319(oRes.Search.best)
							end
							if(v_u_271.OpponentAnalysis or v_u_271.EngineAlerts)
								and v_u_277.OpponentFen~=fen and v_u_277.OpponentAttemptedFen~=fen then
								if not oRes or oRes.Ply~=#sess.ucis then
									v_u_287:Set("Analysing opponent"); v_u_288:Set("")
								end
								v_u_277.Busy=true
								local aOk,aErr=pcall(v_u_417,sess,fen)
								v_u_277.Busy=false
								if not aOk then
									v_u_277.OpponentAttemptedFen=fen
									v_u_287:Set("Opponent search failed")
									warn("[Noic RoChess] "..tostring(aErr))
								end
							end
							return
						end
					else v_u_301(); v_u_294("Ready"); return end
				end)
				if not ok then warn("[Noic RoChess] "..tostring(err)); task.wait(1) end
				task.wait(0.15)
			end
		end)
		print("[Noic RoChess]")
	else
		v_u_277.Unload()
		warn("[Noic RoChess] Menu failed: "..tostring(v532))
	end
	v_u_269.NoicRoChessStandalone=v_u_277
else
	warn("[Noic RoChess] Open RoChess before running this script.")
	return
end
