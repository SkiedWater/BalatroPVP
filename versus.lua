-- BalatroPvP Versus Blind: queue (wait for every living player) -> ready -> shared-seed deal ->
-- timed hands scored by round total -> resolve / overtime / second wind.
local I = require('balatro_pvp.items')
local H = require('balatro_pvp.hud')
local V = { s = nil }
local P -- set in install_hooks

local function is_versus_blind()
  local b = G.GAME and G.GAME.blind
  return b and b.config and b.config.blind and b.config.blind.key == 'bl_pvp_versus'
end

function V.reset() V.s = nil; H.set_wait(nil) end

-- Clicked the Versus Blind but the round has not started yet (published as blind = 'Versus Ready').
function V.queued() return V.s ~= nil and not V.s.started end

function V.my_entry(r)
  local me = P.account and P.account.custom_id
  for _, e in ipairs(r and type(r.entries) == 'table' and r.entries or {}) do
    if e.custom_id == me then return e end
  end
end

function V.remaining()
  local s = V.s
  local r = s and s.round
  if not r then return nil end
  local me = V.my_entry(r)
  local dl = P.to_epoch(me and me.personal_deadline) or P.to_epoch(r.deadline)
  if not dl then return nil end
  return dl - P.server_time()
end

function V.fast_poll() return V.s ~= nil and not V.s.done end

local function round_from(d)
  if type(d) ~= 'table' then return nil end
  if type(d.round) == 'table' then return d.round end
  if d.round_id then return d end
end

---------------------------------------------------------------- ready
local function living_opponents()
  local out, me = {}, P.account.custom_id
  for _, p in ipairs(P.players or {}) do
    if p.custom_id ~= me and not P.is_eliminated(p) then out[#out + 1] = p end
  end
  return out
end

local function best_by(list, fn)
  local best, bv
  for _, p in ipairs(list) do
    local v = fn(p)
    if v and (not bv or v > bv) then best, bv = p, v end
  end
  return best
end

local function at_versus(p, ante)
  return tonumber(p.ante) == ante and (p.blind == 'Versus Ready' or p.blind == 'Versus')
end

-- Away = not polled for 45 s, measured against our own last_seen (both are server timestamps).
local function away(p)
  local mine = P.to_epoch((P.find_player(P.account.custom_id) or {}).last_seen)
  local theirs = P.to_epoch(p.last_seen)
  return mine and theirs and mine - theirs > 45
end

function V.begin_ready(e)
  V.s = { ante = G.GAME.round_resets.ante, select_e = e, overtime_index = 0, hand_index = 0, total = 0, tick_t = 0 }
  P.poll_timer = 99 -- publish 'Versus Ready' right away
  V.check_queue()
end

-- The server would start the round 20 s after the first ready, so nobody readies until every living
-- player has reached the Versus Blind (or a round for this ante already exists).
function V.check_queue()
  local s = V.s
  if not s or s.ready_sent or (s.retry_at and love.timer.getTime() < s.retry_at) then return end
  local r = P.round
  local committed = r and tonumber(r.ante) == s.ante
  for _, p in ipairs(living_opponents()) do
    if not committed and not at_versus(p, s.ante) and not away(p) then return end
  end
  V.send_ready()
end

function V.send_ready()
  local s, ante = V.s, V.s.ante
  s.ready_sent = true
  local turf = G.GAME.used_vouchers.v_pvp_home_turf and 1 or 0
  P.request('POST', '/api/versus/ready', P.auth_body({
    lobby_id = P.lobby_id, ante = ante, extra_hands = turf, extra_discards = turf,
    fogged = I.has('fog_lantern'), photo_finish = I.has('photo_finish'), second_wind = I.has('second_wind'),
  }), function(d, err)
    if V.s ~= s then return end
    if not d then
      P.toast('Ready failed, retrying: ' .. tostring(err), G.C.RED)
      s.ready_sent, s.retry_at = false, love.timer.getTime() + 3
      return
    end
    V.on_round(round_from(d))
  end)
  -- sabotage jokers fire as the Versus Blind starts
  local opps = living_opponents()
  if I.has('static_hex') then
    local t = best_by(opps, function(p) return tonumber(p.hearts) or 0 end)
    if t then P.send_event('static_hex', t.custom_id); P.toast('Static Hex sent to ' .. P.player_name(t.custom_id), G.C.PURPLE) end
  end
  if I.has('pickpocket') then
    local t = best_by(opps, function(p) return type(p.public_state) == 'table' and tonumber(p.public_state.money) or 0 end)
    if t then P.send_event('pickpocket', t.custom_id, { amount = 3 }) end
  end
end

-- Rows for the waiting panel.
local function queue_rows(s)
  local rows, me = {}, P.account.custom_id
  for _, p in ipairs(P.players or {}) do
    if not P.is_eliminated(p) then
      local ready = p.custom_id == me or at_versus(p, s.ante)
      local status = ready and 'Ready' or (away(p) and 'Away') or (p.blind == 'Shop' and 'In shop') or tostring(p.blind or '...')
      rows[#rows + 1] = { name = tostring(p.display_name or p.custom_id), colour = H.seat_colour(p), status = status,
        status_colour = ready and G.C.GREEN or G.C.UI.TEXT_INACTIVE }
    end
  end
  return rows
end

local function finish_rows(r)
  local rows = {}
  for _, e in ipairs(r and r.entries or {}) do
    local p = P.find_player(e.custom_id) or { custom_id = e.custom_id }
    rows[#rows + 1] = { name = tostring(p.display_name or e.custom_id), colour = H.seat_colour(p),
      status = e.finished and 'Done' or string.format('%s / %s hands', tostring(e.hands_used or 0), tostring(e.hands_allowed or '?')),
      status_colour = e.finished and G.C.GREEN or G.C.UI.TEXT_LIGHT }
  end
  return rows
end

---------------------------------------------------------------- round state machine
local function resolved_for_good(r)
  if r.status ~= 'resolved' then return false end
  if r.loser then return true end
  local res = tostring(r.result or '')
  return res ~= '' and not res:find('tie') and not res:find('overtime')
end

function V.on_round(r)
  local s = V.s
  if s and not s.ready_sent then V.check_queue() end
  if not s or not r or s.done then return end
  if tonumber(r.ante) and tonumber(r.ante) ~= s.ante then return end
  s.round = r
  if r.server_now then P.sync_clock(r.server_now) end
  local me = V.my_entry(r)

  if not s.started then
    if r.status == 'active' and me and r.seed then V.start_main(r) end
    return
  end

  local ot = tonumber(r.overtime_index) or 0
  if ot > s.overtime_index and r.round_id ~= s.round_id then
    if me and r.status == 'active' and r.seed then return V.start_overtime(r) end
    if resolved_for_good(r) then return V.finish() end
    return -- not in this overtime (or it is paused): keep waiting / ticking
  end

  if resolved_for_good(r) then return V.finish() end

  -- Second Wind (or any server-granted extra hand) while we sit out of hands
  if s.out and r.round_id == s.round_id and me and r.status == 'active' and not me.finished
    and (tonumber(me.hands_allowed) or 0) > s.hand_index and (V.remaining() or 0) > 0 then
    V.resume((tonumber(me.hands_allowed) or 0) - s.hand_index)
  end
end

function V.start_main(r)
  local s = V.s
  s.started, s.round_id, s.overtime_index, s.hand_index = true, r.round_id, tonumber(r.overtime_index) or 0, 0
  P.versus_seed = r.seed
  V.orig_select_blind(s.select_e) -- vanilla flow continues; new_round wrapper applies server limits
end

function V.apply_limits()
  local s = V.s
  local me = s and V.my_entry(s.round)
  if not me then return end
  local hands = tonumber(me.hands_allowed) or tonumber(s.round.base_hands) or 3
  local discards = tonumber(me.discards_allowed) or tonumber(s.round.base_discards) or 2
  discards = math.max(0, discards - (P.hex_pending or 0))
  P.hex_pending = 0
  G.GAME.current_round.hands_left = hands
  G.GAME.current_round.discards_left = discards
end

function V.start_overtime(r)
  local s = V.s
  s.round_id, s.overtime_index, s.hand_index, s.out, s.tick_t, s.total = r.round_id, tonumber(r.overtime_index) or 1, 0, false, 0, 0
  P.versus_seed = r.seed
  H.notice('Sudden Death', G.C.RED, 1.3)
  P.toast('Sudden death: 1 hand, no discards, 30 seconds', G.C.RED)
  for _, c in ipairs(G.hand and G.hand.cards or {}) do draw_card(G.hand, G.deck, 90, 'down', nil, c, 0.04) end
  for _, c in ipairs(G.discard and G.discard.cards or {}) do draw_card(G.discard, G.deck, 90, 'down', nil, c, 0.02) end
  G.E_MANAGER:add_event(Event({ func = function()
    G.deck:shuffle('pvp_ot' .. s.overtime_index)
    G.deck:hard_set_T()
    local me = V.my_entry(s.round) or {}
    G.GAME.current_round.hands_left = tonumber(me.hands_allowed) or 1
    G.GAME.current_round.discards_left = tonumber(me.discards_allowed) or 0
    G.STATE = G.STATES.DRAW_TO_HAND
    G.STATE_COMPLETE = false
    return true end }))
end

function V.resume(hands)
  local s = V.s
  s.out, s.tick_t = false, 0
  G.GAME.current_round.hands_left = hands
  H.notice('Second Wind', G.C.GREEN)
  P.toast('Second Wind: +1 hand', G.C.GREEN)
  local sw = I.find('second_wind')[1]
  if sw then I.destroy(sw) end
  G.STATE = G.STATES.DRAW_TO_HAND
  G.STATE_COMPLETE = false
end

function V.second_wind()
  -- the next poll/tick carries the extra hand; just make sure we look soon
  if V.s then V.s.tick_t = 99 end
end

function V.finish()
  local s = V.s
  s.done = true
  H.set_wait(nil)
  P.eval_label(s.round and s.round.loser == P.account.custom_id and 'Lost a heart' or 'Survived the Versus')
  P.versus_seed = nil
  P.post_versus_shop = true
  if G.STATE == G.STATES.SELECTING_HAND then G.STATE = G.STATES.NEW_ROUND; G.STATE_COMPLETE = false end
end

-- `score` is the running round total, so the server's per-entry "best" is the round score.
function V.submit_hand(round_id, idx, score)
  P.request('POST', '/api/versus/hand', P.auth_body({ round_id = round_id, hand_index = idx, score = string.format('%.0f', score) }), function(d, err)
    if not d then return P.toast('Hand rejected: ' .. tostring(err), G.C.RED) end
    if d.first_hand == true and I.has('early_bird') and P.in_match then
      ease_dollars(4); P.toast('Early Bird: +$4', G.C.MONEY)
    end
    local r = round_from(d)
    if r and r.round_id then V.on_round(r) end
  end)
end

function V.tick()
  local s = V.s
  local rid = s.round and s.round.round_id or s.round_id
  if not rid or s.tick_inflight then return end
  s.tick_inflight = true
  P.request('POST', '/api/versus/tick', P.auth_body({ round_id = rid }), function(d)
    if V.s ~= s then return end
    s.tick_inflight = false
    local r = round_from(d)
    if r then V.on_round(r) end
  end)
end

local function fmt_time(t)
  t = math.max(0, math.floor(t))
  return string.format('%d:%02d', math.floor(t / 60), t % 60)
end
V.fmt_time = fmt_time

local function update_timer(rem, out)
  local b = G.GAME and G.GAME.blind
  if not b then return end
  b.chip_text = out and 'Done' or fmt_time(rem or 0)
  H.blind_label('Time left')
  local e = G.HUD_blind and G.HUD_blind:get_UIE_by_ID('HUD_blind_count')
  if e then
    local hot = rem and rem <= 10 and not out
    e.config.colour = hot and G.C.RED or G.C.UI.TEXT_LIGHT
    local sec = rem and math.ceil(rem)
    if hot and sec ~= V.last_sec then V.last_sec = sec; e:juice_up(0.3, 0.2); play_sound('tarot2', 1.5, 0.35) end
  end
end

function V.update(dt)
  local s = V.s
  if not s then return H.blind_label(nil) end
  if not s.started then
    if not P.eliminated then H.set_wait({ title = 'Versus', sub = 'Waiting for every player to reach the blind', rows = queue_rows(s) }) end
    if not s.ready_sent then V.check_queue() end
    return
  end
  if s.done then
    if G.STATE == G.STATES.SELECTING_HAND and is_versus_blind() then G.STATE = G.STATES.NEW_ROUND; G.STATE_COMPLETE = false end
    return
  end
  local rem = V.remaining()
  update_timer(rem, s.out)
  if rem and rem <= 0 and G.STATE == G.STATES.SELECTING_HAND then
    H.notice('Time', G.C.RED, 1.3)
    G.STATE = G.STATES.NEW_ROUND
    G.STATE_COMPLETE = false
  end
  if s.out then
    local r = s.round or {}
    H.set_wait({ title = (tonumber(r.overtime_index) or 0) > 0 and 'Sudden Death' or 'Versus',
      sub = r.status == 'paused' and 'Sudden death is paused until a tied player returns' or 'Waiting for the table to finish', rows = finish_rows(r) })
  else
    H.set_wait(nil)
  end
  if s.out then
    s.tick_t = s.tick_t + dt
    local interval = (s.round and s.round.status == 'paused') and 2 or 1
    if s.tick_t >= interval then s.tick_t = 0; V.tick() end
  end
end

local function opponent_ahead()
  local s = V.s
  if not (s and s.round) then return false end
  local me = P.account.custom_id
  for _, e in ipairs(s.round.entries or {}) do
    if e.custom_id ~= me and tonumber(e.best_score) and tonumber(e.best_score) > (s.total or 0) then return true end
  end
  return false
end

---------------------------------------------------------------- vanilla hooks
function V.install_hooks()
  P = G.BALATRO_PVP
  P.versus_remaining = function() if V.s and V.s.started and not V.s.done then return V.remaining() end end
  P.opponent_ahead = opponent_ahead

  V.orig_select_blind = G.FUNCS.select_blind
  G.FUNCS.select_blind = function(e)
    if P.in_match then
      local blind = e and e.config and e.config.ref_table
      P.post_versus_shop = false
      if blind and blind.key == 'bl_pvp_versus' then
        if P.eliminated or V.s then return end -- eliminated, or already readied and waiting
        return V.begin_ready(e)
      end
    end
    return V.orig_select_blind(e)
  end

  local orig_new_round = new_round
  function new_round(...)
    local r = orig_new_round(...)
    if P.in_match and V.s and V.s.started and not V.s.limits_applied then
      V.s.limits_applied = true
      G.E_MANAGER:add_event(Event({ trigger = 'immediate', func = function() V.apply_limits(); return true end }))
    end
    return r
  end

  local orig_set_blind = Blind.set_blind
  function Blind:set_blind(blind, reset, silent)
    local r = orig_set_blind(self, blind, reset, silent)
    if P.in_match and self.config.blind and self.config.blind.key == 'bl_pvp_versus' then
      self.chips = 1e300 -- never "beaten": the round ends on hands/time, the server picks the loser
      self.chip_text = fmt_time(P.timer_seconds or 120)
    end
    return r
  end

  local orig_chip_scale = G.FUNCS.blind_chip_UI_scale
  G.FUNCS.blind_chip_UI_scale = function(e)
    if P.in_match and is_versus_blind() then e.config.scale = 0.7; return end
    return orig_chip_scale(e)
  end

  -- Versus card on the blind-select screen: "Round timer 2:00" instead of a chip target.
  local orig_choice = create_UIBox_blind_choice
  function create_UIBox_blind_choice(btype, run_info)
    local t = orig_choice(btype, run_info)
    if P.in_match and btype == 'Boss' and G.GAME.round_resets.blind_choices.Boss == 'bl_pvp_versus' then
      pcall(function()
        local amt = number_format(get_blind_amount(G.GAME.round_resets.blind_ante) * I.blind.mult * G.GAME.starting_params.ante_scaling)
        local label = localize('ph_blind_score_at_least')
        local function walk(n)
          if type(n) ~= 'table' then return end
          local c = n.config
          if c and c.text == label then c.text = 'Round timer' end
          if c and c.text == amt then c.text, c.colour, c.scale = fmt_time(P.timer_seconds or 120), G.C.UI.TEXT_LIGHT, 0.8 end
          for _, k in ipairs(n.nodes or {}) do walk(k) end
        end
        walk(t)
      end)
    end
    return t
  end

  local orig_shuffle = CardArea.shuffle
  function CardArea:shuffle(_seed)
    if P.in_match and P.versus_seed and self == G.deck then
      P.assign_slots(false)
      local seed, keys = P.versus_seed, {}
      for _, c in ipairs(self.cards) do keys[c] = pseudohash(seed .. '|' .. tostring(c.ability.pvp_slot)) end
      table.sort(self.cards, function(a, b)
        if keys[a] == keys[b] then return (a.ability.pvp_slot or 0) < (b.ability.pvp_slot or 0) end
        return keys[a] < keys[b]
      end)
      self:set_ranks()
      return
    end
    return orig_shuffle(self, _seed)
  end

  local orig_eval = G.FUNCS.evaluate_play
  G.FUNCS.evaluate_play = function(e)
    local s = V.s
    local track = P.in_match and s and s.started and not s.done and is_versus_blind()
    local before = G.GAME.chips or 0
    local r = orig_eval(e)
    if track then
      s.hand_index = s.hand_index + 1
      local idx, rid = s.hand_index, s.round_id
      G.E_MANAGER:add_event(Event({ func = function()
        if V.s == s then
          s.total = (s.total or 0) + math.max(0, (G.GAME.chips or 0) - before)
          V.submit_hand(rid, idx, s.total)
        end
        return true end }))
    end
    return r
  end

  local orig_unr = Game.update_new_round
  function Game:update_new_round(dt)
    if P.in_match and V.s and V.s.started and is_versus_blind() then
      if not V.s.done then
        if self.buttons then self.buttons:remove(); self.buttons = nil end
        V.s.out = true -- hold here (input locked) until the server resolves the round
        return
      end
      V.s = nil
    end
    return orig_unr(self, dt)
  end
end

return V
