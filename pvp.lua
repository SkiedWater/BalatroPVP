-- BalatroPvP core: networking client, account gate, lobby polling, chat, match lifecycle, events.
-- Every hook below is a wrapper that calls the original vanilla function; PvP behaviour only
-- runs while G.BALATRO_PVP.in_match is true.
local json = require('balatro_pvp.json')
local I = require('balatro_pvp.items')
local H = require('balatro_pvp.hud')

local P = {
  BASE_URL = 'https://balatro-pvp-web.vercel.app',
  CRED_FILE = 'pvp_credentials.json',
  in_match = false,
  since_event_id = 0,
  clock_offset = 0,
  chat_out = {}, chat_seen = {},
  net = { seq = 0, cb = {} },
}
G.BALATRO_PVP = P

---------------------------------------------------------------- files
local function find_mod_dir()
  local bases = {}
  local ok, lovely = pcall(require, 'lovely')
  if ok and type(lovely) == 'table' and lovely.mod_dir then bases[#bases + 1] = lovely.mod_dir end
  bases[#bases + 1] = love.filesystem.getSaveDirectory() .. '/Mods'
  for _, base in ipairs(bases) do
    for _, name in ipairs({ 'BalatroPVP', 'BalatroPvP', 'balatropvp' }) do
      local f = io.open(base .. '/' .. name .. '/net_thread.lua', 'rb')
      if f then f:close(); return base .. '/' .. name end
    end
  end
end

local function read_file(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local s = f:read('*a'); f:close()
  return s
end

---------------------------------------------------------------- network client
function P.start_net()
  if P.net.started ~= nil then return P.net.started end
  P.net.started = false
  local ok, err = pcall(function()
    local thread_src = assert(read_file(P.mod_dir .. '/net_thread.lua'), 'net_thread.lua missing')
    local json_src = assert(read_file(P.mod_dir .. '/json.lua'), 'json.lua missing')
    P.net.outbox = love.thread.getChannel('balatro_pvp_outbox')
    P.net.inbox = love.thread.getChannel('balatro_pvp_inbox')
    P.net.thread = love.thread.newThread(love.filesystem.newFileData(thread_src, 'net_thread.lua'))
    P.net.thread:start(json_src)
    P.net.started = true
  end)
  if not ok then print('[BalatroPvP] network thread failed: ' .. tostring(err)) end
  return P.net.started
end

-- cb(data, err, status): data is the decoded JSON on 2xx, otherwise nil with an error string.
function P.request(method, path, body, cb)
  if not P.start_net() then
    if cb then cb(nil, 'network unavailable') end
    return
  end
  P.net.seq = P.net.seq + 1
  local id = P.net.seq
  P.net.cb[id] = { fn = cb, t = love.timer.getTime() }
  P.net.outbox:push(json.encode({ id = id, method = method, url = P.BASE_URL .. path, body = body and json.encode(body) or nil }))
end

local function auth_body(t)
  t = t or {}
  t.secret_token = P.account and P.account.secret_token
  return t
end
P.auth_body = auth_body

function P.pump_net()
  if not P.net.started then return end
  local terr = P.net.thread:getError()
  if terr and not P.net.reported then P.net.reported = true; print('[BalatroPvP] net thread error: ' .. terr) end
  while true do
    local raw = P.net.inbox:pop()
    if not raw then break end
    local ok, r = pcall(json.decode, raw)
    local entry = ok and type(r) == 'table' and r.id and P.net.cb[r.id]
    if entry then
      P.net.cb[r.id] = nil
      local data
      if r.body and r.body ~= '' then
        local ok2, d = pcall(json.decode, r.body)
        if ok2 then data = d end
      end
      local err
      if not r.ok then
        err = (type(data) == 'table' and (data.error or data.details)) or r.error or ('HTTP ' .. tostring(r.status))
        data = nil
      end
      if entry.fn then
        local ok3, e3 = pcall(entry.fn, data, err, r.status)
        if not ok3 then print('[BalatroPvP] callback error: ' .. tostring(e3)) end
      end
    end
  end
  local now = love.timer.getTime()
  for id, entry in pairs(P.net.cb) do -- the worker gives up after ~45 s; never leave a caller hanging
    if now - entry.t > 60 then
      P.net.cb[id] = nil
      if entry.fn then pcall(entry.fn, nil, 'timeout') end
    end
  end
end

---------------------------------------------------------------- clock
local function days_from_civil(y, m, d)
  y = m <= 2 and y - 1 or y
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

-- Accepts ISO-8601 strings or epoch seconds / milliseconds; returns epoch seconds.
function P.to_epoch(v)
  if type(v) == 'number' then return v > 1e11 and v / 1000 or v end
  if type(v) ~= 'string' then return nil end
  local Y, M, D, h, mi, s, frac, tz = v:match('^(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)(%.?%d*)(.*)$')
  if not Y then return tonumber(v) and P.to_epoch(tonumber(v)) or nil end
  local t = days_from_civil(tonumber(Y), tonumber(M), tonumber(D)) * 86400
    + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(s) + (tonumber(frac) or 0)
  local sign, th, tm = tz:match('^([+-])(%d%d):?(%d%d)')
  if sign then
    local off = tonumber(th) * 3600 + tonumber(tm) * 60
    t = t - (sign == '+' and off or -off)
  end
  return t
end
assert(P.to_epoch('1970-01-02T00:00:00Z') == 86400 and P.to_epoch('2026-12-10T06:41:50.5+01:00') == 1796881310.5, 'to_epoch self-check')

function P.sync_clock(server_now)
  local t = P.to_epoch(server_now)
  if t then P.clock_offset = t - love.timer.getTime() end
end
function P.server_time() return love.timer.getTime() + P.clock_offset end

---------------------------------------------------------------- notices
-- In a lobby or match notices go to the chat feed; elsewhere they pop as Balatro attention text.
function P.toast(msg, colour)
  if P.polling or P.in_match then return H.system(msg, colour) end
  if G.ROOM_ATTACH then
    attention_text({ text = msg, scale = 0.5, hold = 2, colour = colour or G.C.WHITE, major = G.ROOM_ATTACH, align = 'bm', offset = { x = 0, y = -1.2 } })
  end
end

---------------------------------------------------------------- chat
-- Chat rides in public_state (no extra endpoint): each client publishes its last few lines tagged with a
-- per-launch session id + counter; receivers keep the last counter seen per (player, session).
P.chat_session = tostring(os.time() % 100000) .. tostring(math.random(100, 999))
function P.chat_send(text)
  text = tostring(text):sub(1, 60)
  P.chat_n = (P.chat_n or 0) + 1
  table.insert(P.chat_out, { n = P.chat_n, t = text })
  while #P.chat_out > 6 do table.remove(P.chat_out, 1) end
  local me = P.find_player(P.account and P.account.custom_id) or { seat = 1 }
  H.push({ name = P.account and P.account.display_name or 'You', text = text, colour = H.seat_colour(me) })
  P.poll_timer = 99 -- publish on the next frame
end

function P.chat_receive(players)
  local me = P.account and P.account.custom_id
  for _, p in ipairs(players) do
    local c = type(p.public_state) == 'table' and p.public_state.chat
    if p.custom_id ~= me and type(c) == 'table' and type(c.lines) == 'table' then
      local seen = P.chat_seen[p.custom_id]
      if not seen or seen.s ~= c.s then seen = { s = c.s, n = seen and 0 or (tonumber(c.lines[#c.lines] and c.lines[#c.lines].n) or 0) }; P.chat_seen[p.custom_id] = seen end
      for _, l in ipairs(c.lines) do
        local n = tonumber(l.n) or 0
        if n > seen.n and type(l.t) == 'string' then
          seen.n = n
          H.push({ name = tostring(p.display_name or p.custom_id), text = l.t:sub(1, 60), colour = H.seat_colour(p) })
          play_sound('paper1', 1.2, 0.5)
        end
      end
    end
  end
end

---------------------------------------------------------------- account gate
function P.load_credentials()
  if not love.filesystem.getInfo(P.CRED_FILE) then return nil end
  local raw = love.filesystem.read(P.CRED_FILE)
  local ok, c = pcall(json.decode, raw)
  if ok and type(c) == 'table' and c.custom_id and c.secret_token then return c end
  return nil
end

function P.save_credentials(c)
  love.filesystem.write(P.CRED_FILE, json.encode({ custom_id = c.custom_id, display_name = c.display_name, secret_token = c.secret_token }))
end

function P.register(display_name, cb)
  P.request('POST', '/api/auth/register', { display_name = display_name }, function(d, err)
    if d and d.custom_id and d.secret_token then
      P.save_credentials(d)
      P.account = { custom_id = d.custom_id, display_name = d.display_name, secret_token = d.secret_token }
      P.login(cb)
    else
      cb(false, err or 'registration failed')
    end
  end)
end

-- cb(ok, err, status). Only ok == true unlocks the room menu.
function P.login(cb)
  P.verified = false
  local c = P.account or P.load_credentials()
  if not c then return cb(false, 'no account') end
  P.account = c
  P.request('POST', '/api/auth/login', { custom_id = c.custom_id, secret_token = c.secret_token }, function(d, err, status)
    if d and d.ok == true then
      P.verified = true
      P.account.custom_id = d.custom_id or c.custom_id
      P.account.display_name = d.display_name or c.display_name
      cb(true)
    else
      cb(false, err or 'login failed', status)
    end
  end)
end

---------------------------------------------------------------- lobby / players
function P.find_player(id)
  for _, p in ipairs(P.players or {}) do if p.custom_id == id then return p end end
end
function P.player_name(id)
  local p = P.find_player(id)
  return p and (p.display_name or p.name) or id or '?'
end
function P.hearts_lost_of(p)
  if p.hearts_lost then return tonumber(p.hearts_lost) end
  local start = P.lobby and tonumber(P.lobby.starting_hearts or (P.lobby.settings and P.lobby.settings.starting_hearts))
  if start and p.hearts then return math.max(0, start - tonumber(p.hearts)) end
  return 0
end
function P.is_eliminated(p)
  return p and (p.eliminated == true or (p.hearts ~= nil and tonumber(p.hearts) <= 0))
end

function P.enter_lobby(lobby_id, is_host, seed)
  P.lobby_id, P.is_host, P.lobby_seed = lobby_id, is_host, seed
  P.lobby, P.players, P.me, P.round = nil, {}, nil, nil
  P.since_event_id = 0
  P.polling, P.poll_timer, P.poll_inflight = true, 0, false
  P.match_over_shown, P.eliminated = false, false
end

function P.leave_lobby()
  P.polling = false
  P.lobby_id = nil
end

function P.blind_label()
  if not (G.GAME and G.STATES) then return 'Menu' end
  if P.V and P.V.queued() then return 'Versus Ready' end
  if G.STATE == G.STATES.SHOP then return 'Shop' end
  local b = G.GAME.blind
  if b and b.name and b.name ~= '' and G.GAME.facing_blind then return b.name end
  local on_deck = G.GAME.blind_on_deck or 'Small'
  return on_deck == 'Boss' and 'Versus Blind' or (on_deck .. ' Blind')
end

function P.public_state()
  local jokers = {}
  for _, c in ipairs(G.jokers and G.jokers.cards or {}) do
    jokers[#jokers + 1] = { key = c.config.center.key, sell_value = c.sell_cost or 0 }
  end
  local shard = I.find('mirror_shard')[1]
  return {
    money = G.GAME.dollars or 0,
    jokers = jokers,
    flags = {
      leaky_faucet = I.has('leaky_faucet'),
      lockbox = I.has('lockbox'),
      mirror_shard_charges = shard and shard.ability.extra and shard.ability.extra.charges or 0,
      fog_lantern = I.has('fog_lantern'),
    },
  }
end

function P.poll()
  if P.poll_inflight or not P.lobby_id then return end
  P.poll_inflight = true
  local body = auth_body({ lobby_id = P.lobby_id, since_event_id = P.since_event_id })
  local in_run = P.in_match and G.STAGE == G.STAGES.RUN and G.GAME and G.GAME.round_resets
  body.public_state = in_run and P.public_state() or {}
  body.public_state.chat = { s = P.chat_session, lines = P.chat_out }
  if in_run then
    body.ante = math.max(1, G.GAME.round_resets.ante or 1)
    body.blind = P.blind_label()
  end
  local lobby_id = P.lobby_id
  P.request('POST', '/api/lobbies/state', body, function(d, err)
    P.poll_inflight = false
    if lobby_id ~= P.lobby_id then return end
    if d then P.on_state(d) else P.poll_errors = (P.poll_errors or 0) + 1; if P.poll_errors % 5 == 1 then P.toast('Sync error: ' .. tostring(err), G.C.RED) end end
  end)
end

function P.on_state(d)
  P.poll_errors = 0
  P.state = d
  if type(d.lobby) == 'table' then P.lobby = d.lobby end
  if type(d.players) == 'table' then
    for _, p in ipairs(d.players) do -- server nests the name: players(display_name)
      if not p.display_name and type(p.players) == 'table' then p.display_name = p.players.display_name end
    end
    P.players = d.players
    P.chat_receive(d.players)
  end
  local my_id = P.account and P.account.custom_id
  P.me = (type(d.me) == 'table' and d.me.custom_id and d.me) or P.find_player(my_id) or P.me
  if type(d.me) == 'table' and not d.me.custom_id then -- `me` may be a partial record
    P.me = setmetatable(d.me, { __index = P.find_player(my_id) })
  end
  P.sync_clock(d.server_now or (type(d.round) == 'table' and d.round.server_now))

  local evs = type(d.events) == 'table' and d.events or {}
  table.sort(evs, function(a, b) return (tonumber(a.id) or 0) < (tonumber(b.id) or 0) end)
  for _, ev in ipairs(evs) do
    local id = tonumber(ev.id) or 0
    if id > P.since_event_id then
      P.since_event_id = id
      local ok, e = pcall(P.handle_event, ev)
      if not ok then print('[BalatroPvP] event error: ' .. tostring(e)) end
    end
  end

  local status = P.lobby and P.lobby.status
  if not P.in_match then
    if status == 'active' and P.lobby_id then
      P.launch_match()
    elseif P.UI then
      P.UI.refresh_waiting()
    end
    return
  end

  P.round = type(d.round) == 'table' and d.round or nil
  if P.V then P.V.on_round(P.round) end
  P.check_match_end()
end

---------------------------------------------------------------- events
function P.send_event(etype, to, payload, round_id)
  if not P.lobby_id then return end
  P.request('POST', '/api/versus/event', auth_body({
    lobby_id = P.lobby_id, type = etype, to_custom_id = to, round_id = round_id,
    payload = (payload and next(payload)) and payload or nil,
  }))
end

local function in_run() return P.in_match and G.STAGE == G.STAGES.RUN and G.GAME and G.jokers end

function P.apply_hex(from)
  P.hex_pending = (P.hex_pending or 0) + 1
  P.toast('Hexed by ' .. P.player_name(from) .. ': -1 discard next Versus', G.C.PURPLE)
end

function P.handle_event(ev)
  local t = ev.type
  local pl = type(ev.payload) == 'table' and ev.payload or {}
  local from = ev.from_custom_id or ev.from or ev.custom_id
  local to = ev.to_custom_id or ev.to
  local subject = ev.custom_id or pl.custom_id or to or from
  local me = P.account.custom_id
  local mine = (to == me)

  if t == 'heart_lost' then
    H.juice(subject)
    if subject == me then H.notice('-1 Heart', G.C.RED) end
    P.toast((subject == me and 'You' or P.player_name(subject)) .. ' lost a heart', G.C.RED)
  elseif t == 'eliminated' then
    P.toast(P.player_name(subject) .. ' was eliminated', G.C.RED)
    if subject == me then P.on_eliminated() end
  elseif t == 'overtime' then
    P.toast('Tie: sudden death', G.C.RED)
  elseif t == 'overtime_resumed' then
    P.toast('Overtime resumed', G.C.ORANGE)
  elseif t == 'round_resolved' then
    local loser = pl.loser or ev.loser
    if loser then
      P.toast((loser == me and 'You' or P.player_name(loser)) .. ' lost the Versus round', G.C.ORANGE)
      if in_run() then H.notice(loser == me and 'You lose a heart' or (P.player_name(loser) .. ' loses a heart'), loser == me and G.C.RED or G.C.WHITE, 0.8) end
    end
  elseif t == 'second_wind' then
    if subject == me and P.V then P.V.second_wind() end
  elseif t == 'joker_sold' then
    if from ~= me and in_run() then
      for _, c in ipairs(I.find('scrap_collector')) do
        c.ability.extra = c.ability.extra or { mult = 0 }
        c.ability.extra.mult = (c.ability.extra.mult or 0) + 3
        card_eval_status_text(c, 'extra', nil, nil, nil, { message = localize('k_upgrade_ex'), colour = G.C.MULT })
      end
    end
  elseif t == 'static_hex' and mine and in_run() then
    local shard = I.find('mirror_shard')[1]
    if shard and (shard.ability.extra.charges or 0) > 0 then
      shard.ability.extra.charges = shard.ability.extra.charges - 1
      P.send_event('reflect', from)
      P.toast('Mirror Shard reflected a hex!', G.C.BLUE)
      card_eval_status_text(shard, 'extra', nil, nil, nil, { message = 'Reflect!', colour = G.C.BLUE })
      if shard.ability.extra.charges <= 0 then
        P.send_event('mirror_shattered')
        I.destroy(shard)
      end
    else
      P.apply_hex(from)
    end
  elseif t == 'reflect' and mine then
    P.apply_hex(from)
  elseif t == 'pickpocket' and mine and in_run() then
    if I.has('lockbox') then
      P.send_event('blocked', from)
      P.toast('Lockbox blocked ' .. P.player_name(from) .. '\'s Pickpocket', G.C.BLUE)
    else
      local amt = math.max(0, math.floor(tonumber(pl.amount) or 3))
      if I.has('leaky_faucet') then amt = amt * 2 end
      amt = math.min(amt, math.max(0, G.GAME.dollars or 0))
      if amt > 0 then ease_dollars(-amt) end
      P.send_event('pickpocket_paid', from, { amount = amt })
      P.toast(P.player_name(from) .. ' pickpocketed $' .. amt, G.C.RED)
    end
  elseif t == 'pickpocket_paid' and mine and in_run() then
    local amt = math.max(0, math.floor(tonumber(pl.amount) or 0))
    if amt > 0 then ease_dollars(amt) end
    P.toast('Pickpocket stole $' .. amt .. ' from ' .. P.player_name(from), G.C.MONEY)
  elseif t == 'blocked' and mine then
    P.toast(P.player_name(from) .. '\'s Lockbox blocked your Pickpocket', G.C.ORANGE)
  elseif t == 'mirror_shattered' and from ~= me then
    P.toast(P.player_name(from) .. '\'s Mirror Shard shattered', G.C.ORANGE)
  end
end

---------------------------------------------------------------- hearts
function P.lose_or_gain_heart(reason)
  P.request('POST', '/api/match/heart', auth_body({ lobby_id = P.lobby_id, reason = reason }), function(d, err)
    if not d then return P.toast('Heart sync failed: ' .. tostring(err), G.C.RED) end
    if P.me and d.hearts then P.me.hearts = d.hearts end
    H.juice(P.account.custom_id)
    if reason == 'spare_heart' then
      H.notice('+1 Heart', G.C.GREEN); P.toast('Spare Heart: ' .. tostring(d.hearts) .. ' hearts', G.C.GREEN)
    else
      H.notice('-1 Heart', G.C.RED); P.toast('Blind failed: ' .. tostring(d.hearts) .. ' hearts left', G.C.RED)
    end
    if d.eliminated then P.on_eliminated() end
  end)
end

-- Cash-out shows "Saved by Mr. Bones" for any unbeaten blind; in a match it reads the real outcome.
-- Pass nil to restore vanilla.
function P.eval_label(text)
  local d = G.localization and G.localization.misc and G.localization.misc.dictionary
  if not d then return end
  P.bones_text = P.bones_text or d.ph_mr_bones
  d.ph_mr_bones = text or P.bones_text
end

-- Called from the lovely patch in end_round() when a PvP blind was not beaten.
function P.blind_failed()
  local b = G.GAME.blind
  if b and b.config and b.config.blind and b.config.blind.key == 'bl_pvp_versus' then return end
  P.eval_label('Lost a heart')
  if b then b.dollars = 0 end
  P.lose_or_gain_heart('blind_failed')
end

---------------------------------------------------------------- match lifecycle
function P.launch_match()
  if P.in_match then return end
  P.in_match = true
  P.launching = true
  P.match_seed = (P.lobby and P.lobby.seed) or P.lobby_seed
  P.timer_seconds = P.lobby and tonumber(P.lobby.versus_timer_seconds or (P.lobby.settings and P.lobby.settings.versus_timer_seconds)) or 120
  P.post_versus_shop, P.hex_pending, P.versus_seed = false, 0, nil
  P.eliminated, P.match_over_shown = false, false
  I.register()
  if G.OVERLAY_MENU then G.FUNCS.exit_overlay_menu() end
  G.CONTROLLER.text_input_hook = nil
  P.toast('Match started', G.C.GREEN)
  G.FUNCS.start_run(nil, { seed = P.match_seed, stake = 1 })
end

function P.end_match_local()
  P.in_match, P.launching, P.versus_seed = false, false, nil
  P.post_versus_shop = false
  P.eval_label(nil)
  if P.V then P.V.reset() end
  I.unregister()
  P.leave_lobby()
end

function P.on_run_started()
  P.assign_slots(true)
  P.force_versus_boss()
end

-- get_new_boss is also replaced by other mods (e.g. Steamodded) and differs between game versions,
-- so the boss slot is set directly too. Only outside blind select, so a built blind screen never desyncs.
function P.force_versus_boss()
  local rr = G.GAME and G.GAME.round_resets
  if not (P.in_match and rr and rr.blind_choices and G.P_BLINDS.bl_pvp_versus) then return end
  if G.STATE == G.STATES.BLIND_SELECT and G.blind_select then return end
  if rr.blind_choices.Boss ~= 'bl_pvp_versus' then rr.blind_choices.Boss = 'bl_pvp_versus' end
end

local RANKS = { Ace = 1, ['2'] = 2, ['3'] = 3, ['4'] = 4, ['5'] = 5, ['6'] = 6, ['7'] = 7, ['8'] = 8, ['9'] = 9, ['10'] = 10, Jack = 11, Queen = 12, King = 13 }
local SUITS = { Clubs = 0, Diamonds = 1, Hearts = 2, Spades = 3 }

-- Stable per-card slot so every player draws the same order: starting deck 1-52, new cards take
-- the lowest free slot (53+ once 1-52 are full), deleted cards just leave a hole.
function P.assign_slots(initial)
  local used, todo = {}, {}
  for _, c in ipairs(G.playing_cards or {}) do
    local s = c.ability.pvp_slot
    if s and not used[s] then used[s] = true else c.ability.pvp_slot = nil; todo[#todo + 1] = c end
  end
  for _, c in ipairs(todo) do
    local slot
    if initial then
      local r, s = RANKS[c.base.value], SUITS[c.base.suit]
      if r and s and not used[s * 13 + r] then slot = s * 13 + r end
    end
    if not slot then
      slot = 1
      while used[slot] do slot = slot + 1 end
    end
    used[slot] = true
    c.ability.pvp_slot = slot
  end
end

function P.on_eliminated()
  if P.eliminated then return end
  P.eliminated = true
  P.toast('You were eliminated', G.C.RED)
  if P.UI then P.UI.show_spectator() end
end

function P.check_match_end()
  if P.lobby and P.lobby.status == 'finished' then
    if not P.match_over_shown then
      P.match_over_shown = true
      if P.UI then P.UI.show_match_over() end
    end
    return
  end
  if not P.eliminated and P.is_eliminated(P.me) then P.on_eliminated() end
  if P.eliminated and P.UI then P.UI.refresh_spectator() end
end

---------------------------------------------------------------- hearts display
-- Total heart slots for a player (starting hearts, or more after a Spare Heart) and hearts left.
P.max_hearts = {}
function P.heart_slots(p)
  local have = math.max(0, math.floor(tonumber(p.hearts) or 0))
  local id = p.custom_id or '?'
  local l = P.lobby or {}
  local start = tonumber(l.starting_hearts or (l.settings and l.settings.starting_hearts)) or 0
  P.max_hearts[id] = math.max(P.max_hearts[id] or 0, have, start)
  return math.min(11, math.max(1, P.max_hearts[id])), have
end

---------------------------------------------------------------- update
function P.update(dt)
  P.pump_net()
  P.force_versus_boss()
  if P.polling and P.lobby_id then
    P.poll_timer = (P.poll_timer or 0) + dt
    local interval = (P.V and P.V.fast_poll()) and 1 or 2
    if P.poll_timer >= interval then P.poll_timer = 0; P.poll() end
  end
  if P.in_match and P.V then P.V.update(dt) end
  H.update()
end

---------------------------------------------------------------- vanilla hooks
function P.install_hooks()
  local orig_menu_buttons = create_UIBox_main_menu_buttons
  function create_UIBox_main_menu_buttons(...)
    local t = orig_menu_buttons(...)
    local ok = pcall(function()
      -- keep vanilla bar width (so the Profile box beside it isn't crowded): PVP MODE stacks above OPTIONS | QUIT
      local row = t.nodes[1].nodes[1].nodes
      local ts = 0.45 * 1.1
      local small = { UIBox_button { button = 'options', colour = G.C.ORANGE, minw = 2.65, minh = 0.65, label = { localize('b_options_cap') }, scale = ts, col = true } }
      if G.F_QUIT_BUTTON then
        small[2] = { n = G.UIT.C, config = { align = 'cm', minw = 0.2 }, nodes = {} }
        small[3] = UIBox_button { button = 'quit', colour = G.C.RED, minw = 2.65, minh = 0.65, label = { localize('b_quit_cap') }, scale = ts, col = true }
      end
      row[2] = { n = G.UIT.C, config = { align = 'cm' }, nodes = {
        { n = G.UIT.R, config = { align = 'cm' }, nodes = {
          UIBox_button { id = 'main_menu_pvp', button = 'pvp_open', colour = G.C.PURPLE, minw = G.F_QUIT_BUTTON and 5.5 or 2.65, minh = 0.65, label = { 'PVP MODE' }, scale = ts, col = true } } },
        { n = G.UIT.R, config = { align = 'cm', minh = 0.2 }, nodes = {} },
        { n = G.UIT.R, config = { align = 'cm' }, nodes = small },
      } }
    end)
    if not ok then print('[BalatroPvP] could not add main menu button') end
    return t
  end

  local orig_start_run = Game.start_run
  function Game:start_run(args)
    args = args or {}
    if P.in_match and not P.launching then P.end_match_local() end -- player started another run
    if P.launching then
      P.launching = false
      args.savetext, args.challenge = nil, nil
      if self.GAME then self.GAME.viewed_back = { name = 'Red Deck' } end -- same deck for everyone
    end
    orig_start_run(self, args)
    if P.in_match then P.on_run_started() end
  end

  local orig_main_menu = Game.main_menu
  function Game:main_menu(...)
    if P.in_match then P.end_match_local() end
    return orig_main_menu(self, ...)
  end

  local orig_save_run = save_run
  function save_run(...)
    if P.in_match then return end -- PvP runs are never saved, the player's single-player save stays intact
    return orig_save_run(...)
  end

  local orig_new_boss = get_new_boss
  function get_new_boss(...)
    if P.in_match and G.P_BLINDS.bl_pvp_versus then return 'bl_pvp_versus' end
    return orig_new_boss(...)
  end

  local orig_render = Game.set_render_settings
  function Game:set_render_settings(...)
    local r = orig_render(self, ...)
    I.load_atlases(P.mod_dir)
    return r
  end

  local orig_init_loc = init_localization
  function init_localization(...)
    pcall(I.localize)
    return orig_init_loc(...)
  end

  local orig_update = love.update
  function love.update(dt)
    orig_update(dt)
    local ok, err = pcall(P.update, dt)
    if not ok and not P.update_err then P.update_err = true; print('[BalatroPvP] update error: ' .. tostring(err)) end
  end
end

---------------------------------------------------------------- init
function P.init()
  P.mod_dir = find_mod_dir()
  if not P.mod_dir then print('[BalatroPvP] mod folder not found; PvP disabled') end
  -- optional override for local testing, e.g. http://localhost:3000
  local custom = love.filesystem.getInfo('pvp_server.txt') and love.filesystem.read('pvp_server.txt')
  if custom and custom:match('^https?://') then P.BASE_URL = custom:gsub('%s+$', ''):gsub('/+$', '') end

  local atlas_info = {}
  if P.mod_dir then
    local ok, a = pcall(json.decode, read_file(P.mod_dir .. '/assets/atlas_positions.json'))
    if ok and type(a) == 'table' then atlas_info = a end
  end
  I.build(atlas_info)
  I.install_hooks()
  P.install_hooks()
  P.V = require('balatro_pvp.versus')
  P.V.install_hooks()
  P.I = I
  H.install()
  P.UI = require('balatro_pvp.ui')
  P.UI.install()
end

return P
