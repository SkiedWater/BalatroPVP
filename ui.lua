-- BalatroPvP menus: account gate, PvP menu, create/join room, waiting room, spectator and end screens.
local U = { form = { name = '', seed = '', code = '', hearts = 3, timer = 2 } }
local P
local H = require('balatro_pvp.hud')
U.CHAT_LINES, U.CHAT_W = 6, 5.2


---------------------------------------------------------------- node helpers
local function txt(str, scale, colour)
  return { n = G.UIT.R, config = { align = 'cm', padding = 0.04 }, nodes = {
    { n = G.UIT.T, config = { text = tostring(str), scale = scale or 0.45, colour = colour or G.C.UI.TEXT_LIGHT, shadow = true } } } }
end

local function btn(label, func, colour, ref, minw)
  return { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
    UIBox_button { button = func or 'nil', label = { label }, colour = func and (colour or G.C.BLUE) or G.C.UI.BACKGROUND_INACTIVE, minw = minw or 4.5, minh = 0.75, scale = 0.45, ref_table = ref } } }
end

local function col(node) return { n = G.UIT.C, config = { align = 'cm', padding = 0.05 }, nodes = { node } } end
local function row(nodes) return { n = G.UIT.R, config = { align = 'cm', padding = 0.08 }, nodes = nodes } end
local function small_btn(label, func, colour)
  return UIBox_button { button = func, label = { label }, colour = colour or G.C.ORANGE, minw = 1.6, minh = 0.6, scale = 0.4, col = true }
end

-- [label]  [-]  value  [+]  : plain buttons + text, re-rendered on click
local function stepper(label, value, dec, inc, colour)
  return row({
    { n = G.UIT.C, config = { align = 'cl', minw = 2.6 }, nodes = { { n = G.UIT.T, config = { text = label, scale = 0.45, colour = G.C.UI.TEXT_LIGHT, shadow = true } } } },
    small_btn('-', dec, colour),
    { n = G.UIT.C, config = { align = 'cm', minw = 1.8, minh = 0.6, r = 0.1, colour = G.C.BLACK }, nodes = { { n = G.UIT.T, config = { text = value, scale = 0.5, colour = G.C.WHITE, shadow = true } } } },
    small_btn('+', inc, colour),
  })
end

local input_row = H.input_row

local function show(name, contents, opts)
  opts = opts or {}
  U.current = name
  G.CONTROLLER.text_input_hook = nil
  local packed = {} -- drop optional (nil) rows so the node list has no holes
  for i = 1, table.maxn(contents) do if contents[i] then packed[#packed + 1] = contents[i] end end
  contents = packed
  G.FUNCS.overlay_menu {
    definition = create_UIBox_generic_options { contents = contents, back_func = opts.back or 'pvp_close', no_back = opts.no_back },
    config = { no_esc = opts.no_esc },
  }
end

local function message(title, lines, buttons, opts)
  local c = { txt(title, 0.7, G.C.RED) }
  for _, l in ipairs(lines or {}) do c[#c + 1] = txt(l, 0.4) end
  for _, b in ipairs(buttons or {}) do c[#c + 1] = b end
  show('message', c, opts)
end
U.message = message

local function clean(s, max)
  return (tostring(s or ''):upper():gsub('[^A-Z0-9]', '')):sub(1, max)
end

-- Room codes are 3 letters + 3 digits; Balatro's text input turns "0" into "O", undo that for the digits.
local function clean_code(s)
  local c = clean(s, 6)
  return c:sub(1, 3) .. c:sub(4):gsub('O', '0')
end
assert(clean_code('jmb4o2') == 'JMB402' and clean('k9-m4 p2tx', 8) == 'K9M4P2TX', 'ui clean self-check')

local function clipboard()
  return (G.F_LOCAL_CLIPBOARD and G.CLIPBOARD or love.system.getClipboardText()) or ''
end

---------------------------------------------------------------- screens
function U.open()
  if not P.mod_dir or not P.start_net() then
    return message('PvP unavailable', { 'The network worker could not start.', 'Check the BalatroPVP mod folder.' })
  end
  if not P.load_credentials() then return U.show_register() end
  if P.verified then return U.show_menu() end
  message('Verifying account...', { 'Contacting ' .. P.BASE_URL })
  P.login(function(ok, err, status)
    if U.current ~= 'message' then return end
    if ok then return U.show_menu() end
    if status == 401 or status == 400 then
      message('Account not valid', { tostring(err), 'Create a new PvP account to continue.' }, {
        btn('Create New Account', 'pvp_show_register', G.C.GREEN), btn('Retry', 'pvp_open') })
    else
      message('Cannot reach PvP server', { tostring(err) }, { btn('Retry', 'pvp_open') })
    end
  end)
end

function U.show_register(err)
  show('register', {
    txt('Create PvP Account', 0.7, G.C.RED),
    txt('An account is required to create or join rooms.', 0.35),
    input_row { w = 5, max_length = 16, prompt_text = 'Display name', ref_table = U.form, ref_value = 'name', extended_corpus = true },
    err and txt(err, 0.35, G.C.RED) or nil,
    btn('Register', 'pvp_register', G.C.GREEN),
  })
end

function U.show_menu()
  local a = P.account
  show('menu', {
    txt('PvP Mode', 0.8, G.C.RED),
    txt('Logged in as ' .. tostring(a.display_name), 0.4),
    row({ col({ n = G.UIT.T, config = { text = 'Your ID: ' .. tostring(a.custom_id), scale = 0.5, colour = G.C.GOLD, shadow = true } }), small_btn('Copy', 'pvp_copy_id') }),
    btn('Create Room', 'pvp_show_create', G.C.GREEN),
    btn('Join Room Code', 'pvp_show_join', G.C.BLUE),
  })
end

function U.show_create(err)
  U.form.seed = clean(U.form.seed, 8)
  show('create', {
    txt('Create Room', 0.7, G.C.RED),
    stepper('Hearts', tostring(U.form.hearts), 'pvp_hearts_dec', 'pvp_hearts_inc', G.C.RED),
    stepper('Round Timer', U.form.timer .. ' min', 'pvp_timer_dec', 'pvp_timer_inc', G.C.BLUE),
    txt('Seed (optional, blank = random)', 0.35),
    input_row({ w = 4, max_length = 8, all_caps = true, prompt_text = 'Random', ref_table = U.form, ref_value = 'seed' }, small_btn('Paste', 'pvp_paste_seed')),
    err and txt(err, 0.35, G.C.RED) or nil,
    btn('Create', 'pvp_create', G.C.GREEN),
  }, { back = 'pvp_back_menu' })
end

function U.show_join(err)
  U.form.code = clean_code(U.form.code)
  local c = {
    txt('Join Room Code', 0.7, G.C.RED),
    input_row({ w = 3.5, max_length = 6, all_caps = true, prompt_text = 'ABC123', ref_table = U.form, ref_value = 'code' }, small_btn('Paste', 'pvp_paste_code')),
    err and txt(err, 0.35, G.C.RED) or nil,
    btn('Join', 'pvp_join', G.C.GREEN),
    txt('Open rooms', 0.45, G.C.GOLD),
  }
  if U.lobbies == nil then
    c[#c + 1] = txt('Loading...', 0.35)
  elseif #U.lobbies == 0 then
    c[#c + 1] = txt('No open rooms right now', 0.35)
  else
    for i = 1, math.min(5, #U.lobbies) do
      local l = U.lobbies[i]
      c[#c + 1] = btn(string.format('%s (%s)', tostring(l.host_name or '?'), tostring(l.host_custom_id)), 'pvp_join_listed', G.C.BLUE, { code = l.host_custom_id }, 5.5)
    end
  end
  c[#c + 1] = btn('Refresh', 'pvp_refresh_lobbies', G.C.ORANGE, nil, 3)
  show('join', c, { back = 'pvp_back_menu' })
end

local function roster_signature()
  local parts = { tostring(P.lobby and P.lobby.status) }
  for _, p in ipairs(P.players or {}) do
    parts[#parts + 1] = tostring(p.custom_id) .. ':' .. tostring(p.hearts) .. ':' .. tostring(p.eliminated) .. ':' .. tostring(p.ante)
  end
  return table.concat(parts, '|')
end

local function standings()
  local c = {}
  for _, p in ipairs(P.players or {}) do
    local dead = P.is_eliminated(p)
    c[#c + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0.07, r = 0.1, minw = 5.4, colour = G.C.BLACK }, nodes = {
      { n = G.UIT.C, config = { align = 'cl', minw = 2.6 }, nodes = {
        { n = G.UIT.T, config = { text = tostring(p.display_name or p.custom_id or '?'), scale = 0.4, colour = dead and G.C.UI.TEXT_INACTIVE or H.seat_colour(p), shadow = true } } } },
      { n = G.UIT.C, config = { align = 'cr', minw = 2.6 }, nodes = { H.hearts_row(p, 0.3) } },
    } }
  end
  return c
end

function U.show_waiting()
  U.roster_sig = roster_signature()
  local l = P.lobby or {}
  local s = l.settings or l
  local c = {
    txt('Waiting Room', 0.7, G.C.RED),
    txt('Room code: ' .. tostring(l.host_custom_id or (P.is_host and P.account.custom_id) or U.joined_code or '...'), 0.5, G.C.GOLD),
    txt(string.format('Hearts %s   Timer %s', tostring(s.starting_hearts or '?'),
      s.versus_timer_seconds and (math.floor(s.versus_timer_seconds / 60) .. ' min') or '?'), 0.35),
    txt('Players (' .. #(P.players or {}) .. '/' .. tostring(s.max_players or 6) .. ')', 0.45),
  }
  for _, p in ipairs(P.players or {}) do
    c[#c + 1] = txt(string.format('%s. %s  (%s)', tostring(p.seat or '-'), tostring(p.display_name or '?'), tostring(p.custom_id)), 0.4)
  end
  if P.is_host then
    local can = #(P.players or {}) >= 2
    c[#c + 1] = btn(can and 'Start Match' or 'Start Match (need 2+ players)', can and 'pvp_start' or nil, G.C.GREEN)
  else
    c[#c + 1] = txt('Waiting for the host to start...', 0.35)
  end
  c[#c + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0.1 }, nodes = { H.chat_block(U.CHAT_LINES, U.CHAT_W) } }
  c[#c + 1] = btn('Leave Room', 'pvp_leave', G.C.RED, nil, 3)
  show('waiting', c, { no_back = true, no_esc = true })
end

-- Re-render the current lobby screen (after sending chat, to clear the input).
function U.rerender()
  if U.current == 'waiting' then U.show_waiting() elseif U.current == 'spectator' then U.show_spectator() end
end

function U.refresh_waiting()
  if U.current == 'waiting' and G.OVERLAY_MENU and roster_signature() ~= U.roster_sig then U.show_waiting() end
end

function U.show_spectator()
  U.spec_sig = roster_signature()
  local c = { txt('ELIMINATED', 0.9, G.C.RED), txt('You are out of hearts. Spectating...', 0.4) }
  for _, n in ipairs(standings()) do c[#c + 1] = n end
  c[#c + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0.1 }, nodes = { H.chat_block(U.CHAT_LINES, U.CHAT_W) } }
  c[#c + 1] = btn('Return to Menu', 'pvp_go_menu', G.C.RED)
  show('spectator', c, { no_back = true, no_esc = true })
end

function U.refresh_spectator()
  if U.current == 'spectator' and roster_signature() ~= U.spec_sig then U.show_spectator() end
end

function U.show_match_over()
  local winner = P.lobby and (P.lobby.winner_custom_id or P.lobby.winner)
  local won = winner and winner == P.account.custom_id
  local c = {
    txt(won and 'VICTORY!' or 'MATCH OVER', 1, won and G.C.GOLD or G.C.RED),
    txt(winner and ('Winner: ' .. P.player_name(winner)) or 'No winner', 0.5),
  }
  for _, n in ipairs(standings()) do c[#c + 1] = n end
  c[#c + 1] = btn('Return to Menu', 'pvp_go_menu', G.C.RED)
  show('match_over', c, { no_back = true, no_esc = true })
end

---------------------------------------------------------------- actions
local function require_verified()
  if P.verified then return true end
  U.open()
  return false
end

function U.install()
  P = G.BALATRO_PVP
  local F = G.FUNCS
  F.pvp_open = function() U.open() end
  F.pvp_close = function() U.current = nil; F.exit_overlay_menu() end
  F.pvp_back_menu = function() if require_verified() then U.show_menu() end end
  F.pvp_show_register = function() U.show_register() end
  F.pvp_show_create = function() if require_verified() then U.show_create() end end
  F.pvp_show_join = function()
    if not require_verified() then return end
    U.lobbies = nil
    U.show_join()
    F.pvp_refresh_lobbies()
  end

  F.pvp_register = function()
    local name = tostring(U.form.name or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #name < 1 or #name > 32 then return U.show_register('Name must be 1-32 characters') end
    message('Registering...', { name })
    P.register(name, function(ok, err)
      if U.current ~= 'message' then return end
      if ok then U.show_menu() else U.show_register(tostring(err)) end
    end)
  end

  F.pvp_copy_id = function()
    local id = P.account and P.account.custom_id or ''
    if G.F_LOCAL_CLIPBOARD then G.CLIPBOARD = id else love.system.setClipboardText(id) end
    P.toast('Copied ' .. id, G.C.GREEN)
  end

  local function step(field, d, lo, hi)
    return function() U.form[field] = math.max(lo, math.min(hi, U.form[field] + d)); U.show_create() end
  end
  F.pvp_hearts_dec, F.pvp_hearts_inc = step('hearts', -1, 3, 10), step('hearts', 1, 3, 10)
  F.pvp_timer_dec, F.pvp_timer_inc = step('timer', -1, 2, 10), step('timer', 1, 2, 10)
  F.pvp_paste_seed = function() U.form.seed = clean(clipboard(), 8); U.show_create() end
  F.pvp_paste_code = function() U.form.code = clean_code(clipboard()); U.show_join() end

  F.pvp_create = function()
    if not require_verified() then return end
    local seed = clean(U.form.seed, 8)
    message('Creating room...', {})
    P.request('POST', '/api/lobbies/create', P.auth_body({
      starting_hearts = U.form.hearts, versus_timer_seconds = U.form.timer * 60, max_players = 6, seed = seed,
    }), function(d, err)
      if U.current ~= 'message' then return end
      if not (d and d.lobby_id) then return U.show_create(tostring(err)) end
      P.enter_lobby(d.lobby_id, true, d.seed)
      P.lobby = { host_custom_id = P.account.custom_id, seed = d.seed, settings = d.settings, status = 'waiting' }
      P.players = { { custom_id = P.account.custom_id, display_name = P.account.display_name, seat = 1 } }
      U.show_waiting()
      P.poll_timer = 99
    end)
  end

  local function join(code)
    if not require_verified() then return end
    code = clean_code(code)
    if #code ~= 6 then return U.show_join('Room code must be 6 characters') end
    message('Joining ' .. code .. '...', {})
    P.request('POST', '/api/lobbies/join', P.auth_body({ host_custom_id = code }), function(d, err, status)
      if U.current ~= 'message' then return end
      if not (d and d.lobby_id) then
        local msg = tostring(err)
        if status == 404 then msg = 'No open room for ' .. code elseif status == 409 then msg = 'Room is full or already started' end
        return U.show_join(msg)
      end
      U.joined_code = d.host_custom_id or code
      P.enter_lobby(d.lobby_id, false, d.seed)
      P.lobby = { host_custom_id = U.joined_code, seed = d.seed, settings = d.settings, status = 'waiting' }
      U.show_waiting()
      P.poll_timer = 99
    end)
  end
  F.pvp_join = function() join(U.form.code) end
  F.pvp_join_listed = function(e) join(e.config.ref_table and e.config.ref_table.code) end

  F.pvp_refresh_lobbies = function()
    P.request('GET', '/api/lobbies', nil, function(d)
      U.lobbies = type(d) == 'table' and d or {}
      if U.current == 'join' then U.show_join() end
    end)
  end

  F.pvp_start = function()
    if not P.is_host or not P.lobby_id then return end
    P.request('POST', '/api/lobbies/start', P.auth_body({ lobby_id = P.lobby_id }), function(d, err)
      if d then P.poll_timer = 99 else P.toast('Start failed: ' .. tostring(err), G.C.RED) end
    end)
  end

  F.pvp_leave = function()
    P.leave_lobby()
    U.show_menu()
  end

  F.pvp_go_menu = function(e)
    U.current = nil
    if G.OVERLAY_MENU then F.exit_overlay_menu() end
    if P.in_match then F.go_to_menu(e) end
  end
end

return U
