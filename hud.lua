-- BalatroPvP in-run interface, built only from Balatro's own UIBox pieces (DYN_UI panels, pixel
-- hearts, DynaText, attention_text) so it reads as part of the game: standings, chat/feed, waiting panel.
local H = { feed = {}, chat = { text = '' } }
local P

local HEART = 0.26
local LINE_CHARS = 30
-- one colour per seat, from Balatro's own palette
local function seat_colour(p)
  local cols = { G.C.BLUE, G.C.RED, G.C.GREEN, G.C.PURPLE, G.C.ORANGE, G.C.GOLD }
  return cols[((tonumber(p and p.seat) or 1) - 1) % #cols + 1]
end
H.seat_colour = seat_colour

local function T(text, scale, colour, extra)
  local c = { text = tostring(text), scale = scale or 0.32, colour = colour or G.C.UI.TEXT_LIGHT, shadow = true }
  for k, v in pairs(extra or {}) do c[k] = v end
  return { n = G.UIT.T, config = c }
end

local function heart(full, size)
  local atlas = G.ASSET_ATLAS.pvp_ui
  local s = atlas and Sprite(0, 0, size, size, atlas, { x = full and 0 or 1, y = 0 })
    or Sprite(0, 0, size, size, G.ASSET_ATLAS['ui_1'], { x = 0, y = 1 })
  s.states.drag.can = false
  return { n = G.UIT.O, config = { object = s } }
end

function H.hearts_row(p, size)
  local total, have = P.heart_slots(p)
  local dead = P.is_eliminated(p)
  local n = {}
  for i = 1, total do n[#n + 1] = heart(not dead and i <= have, size or HEART) end
  return { n = G.UIT.R, config = { align = 'cm' }, nodes = n }
end

-- Wrap on spaces so long chat lines stay inside the panel.
local function wrap(text, width)
  local lines, cur = {}, ''
  for word in tostring(text):gmatch('%S+') do
    while #word > width do
      if cur ~= '' then lines[#lines + 1] = cur; cur = '' end
      lines[#lines + 1] = word:sub(1, width); word = word:sub(width + 1)
    end
    if cur == '' then cur = word elseif #cur + 1 + #word <= width then cur = cur .. ' ' .. word
    else lines[#lines + 1] = cur; cur = word end
  end
  if cur ~= '' then lines[#lines + 1] = cur end
  return lines
end
H.wrap = wrap
do local w = wrap('aaa bbb ccccccccc', 7); assert(#w == 3 and w[1] == 'aaa bbb' and w[3] == 'cc', 'hud wrap self-check') end

---------------------------------------------------------------- feed (chat + match events)
function H.push(line)
  H.feed[#H.feed + 1] = line
  while #H.feed > 40 do table.remove(H.feed, 1) end
  H.log_dirty = true
end

-- `colour` = system line (heart lost, sabotage...), otherwise a player's chat line
function H.system(text, colour) H.push({ text = text, colour = colour or G.C.UI.TEXT_INACTIVE }) end

function H.log_def(max_lines, width)
  local rows = {}
  for i = #H.feed, 1, -1 do
    local m = H.feed[i]
    local chunks = wrap(m.name and (m.name .. ': ' .. m.text) or m.text, math.floor(width * 8.4))
    for j = #chunks, 1, -1 do
      local nodes
      if m.name and j == 1 then
        local rest = chunks[1]:sub(#m.name + 3)
        nodes = { T(m.name .. ': ', 0.3, m.colour), T(rest, 0.3, G.C.UI.TEXT_LIGHT) }
      else
        nodes = { T(chunks[j], 0.3, m.name and G.C.UI.TEXT_LIGHT or m.colour) }
      end
      table.insert(rows, 1, { n = G.UIT.R, config = { align = 'cl', padding = 0.015 }, nodes = nodes })
      if #rows >= max_lines then break end
    end
    if #rows >= max_lines then break end
  end
  if #rows == 0 then rows[1] = { n = G.UIT.R, config = { align = 'cl' }, nodes = { T('Say hi to the table', 0.3, G.C.UI.TEXT_INACTIVE) } } end
  return { n = G.UIT.ROOT, config = { align = 'bl', colour = G.C.CLEAR, minw = width, minh = max_lines * 0.27 }, nodes = {
    { n = G.UIT.C, config = { align = 'bl' }, nodes = rows } } }
end

-- Balatro text inputs register draw layers that hide earlier siblings, so each input gets its own child UIBox.
function H.input_row(input_args, extra)
  local nodes = { create_text_input(input_args) }
  if extra then
    nodes[#nodes + 1] = { n = G.UIT.C, config = { align = 'cm', minw = 0.15 }, nodes = {} }
    nodes[#nodes + 1] = extra
  end
  return { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
    { n = G.UIT.O, config = { object = UIBox {
      definition = { n = G.UIT.ROOT, config = { align = 'cm', colour = G.C.CLEAR }, nodes = {
        { n = G.UIT.C, config = { align = 'cm' }, nodes = nodes } } },
      config = { offset = { x = 0, y = 0 } },
    } } } } }
end

function H.send_chat()
  local text = tostring(H.chat.text or ''):gsub('^%s+', ''):gsub('%s+$', '')
  H.chat.text = ''
  H.input_dirty = true
  if text ~= '' then P.chat_send(text) end
end

-- Log + input, embeddable in any menu. The log is its own O node so new lines never reset typing.
function H.chat_block(lines, width)
  return { n = G.UIT.C, config = { align = 'cm' }, nodes = {
    { n = G.UIT.R, config = { align = 'cl', colour = G.C.DYN_UI.BOSS_DARK or G.C.BLACK, r = 0.1, padding = 0.1, minw = width + 0.2 }, nodes = {
      { n = G.UIT.O, config = { id = 'pvp_chat_log', object = UIBox { definition = H.log_def(lines, width), config = { offset = { x = 0, y = 0 } } } } },
    } },
    H.input_row { w = width - 0.1, h = 0.5, max_length = 40, text_scale = 0.3, prompt_text = 'Chat', ref_table = H.chat, ref_value = 'text', extended_corpus = true, callback = H.send_chat },
  } }
end

local function refresh_log_in(box, lines, width)
  local e = box and not box.REMOVED and box:get_UIE_by_ID('pvp_chat_log')
  if not e then return end
  e.config.object:remove()
  e.config.object = UIBox { definition = H.log_def(lines, width), config = { offset = { x = 0, y = 0 }, parent = e } }
  e.UIBox:recalculate()
end

---------------------------------------------------------------- standings + chat panel (right side of the run)
local PANEL_W = 3.4

local function player_row(p, me, spy)
  local dead = P.is_eliminated(p)
  local name = tostring(p.display_name or p.custom_id or '?')
  if #name > 12 then name = name:sub(1, 11) .. '.' end
  local top = { T(name, 0.34, dead and G.C.UI.TEXT_INACTIVE or seat_colour(p), { maxw = 1.9 }) }
  if p.custom_id == me then top[#top + 1] = T('  you', 0.28, G.C.UI.TEXT_INACTIVE) end
  local rows = {
    { n = G.UIT.R, config = { align = 'cl' }, nodes = top },
    H.hearts_row(p),
  }
  if spy and p.custom_id ~= me and type(p.public_state) == 'table' then
    local js = type(p.public_state.jokers) == 'table' and #p.public_state.jokers or 0
    rows[#rows + 1] = { n = G.UIT.R, config = { align = 'cl' }, nodes = {
      T('$' .. tostring(p.public_state.money or 0), 0.28, G.C.MONEY), T('   ' .. js .. ' jokers', 0.28, G.C.UI.TEXT_INACTIVE) } }
  end
  return { n = G.UIT.R, config = { align = 'cm', padding = 0.06, r = 0.1, minw = PANEL_W, colour = G.C.DYN_UI.BOSS_DARK, id = 'pvp_row_' .. tostring(p.custom_id) }, nodes = {
    { n = G.UIT.C, config = { align = 'cl' }, nodes = rows } } }
end

function H.panel_def()
  local me = P.account and P.account.custom_id
  local spy = P.I and P.I.has('spyglass')
  local rows = {}
  for _, p in ipairs(P.players or {}) do rows[#rows + 1] = player_row(p, me, spy) end
  rows[#rows + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0.02 }, nodes = { H.chat_block(5, PANEL_W - 0.2) } }
  return { n = G.UIT.ROOT, config = { align = 'cm', colour = G.C.CLEAR }, nodes = {
    { n = G.UIT.C, config = { align = 'cm', padding = 0.08, r = 0.1, colour = G.C.DYN_UI.MAIN, emboss = 0.05 }, nodes = rows } } }
end

local function panel_sig()
  local parts = { tostring(P.I and P.I.has('spyglass')) }
  for _, p in ipairs(P.players or {}) do
    local t, h = P.heart_slots(p)
    parts[#parts + 1] = table.concat({ tostring(p.custom_id), tostring(p.display_name), t, h, tostring(P.is_eliminated(p)),
      type(p.public_state) == 'table' and tostring(p.public_state.money) .. '/' .. tostring(type(p.public_state.jokers) == 'table' and #p.public_state.jokers) or '' }, ':')
  end
  return table.concat(parts, '|')
end

local function remove_panel()
  if H.panel then H.panel:remove() end
  H.panel, H.panel_sig = nil, nil
end

local function build_panel()
  if H.panel then H.panel:remove() end
  -- sits in the strip right of the blind cards / play area, above the deck
  H.panel = UIBox { definition = H.panel_def(), config = { align = 'cri', offset = { x = 0.6, y = -0.35 }, major = G.ROOM_ATTACH, bond = 'Weak' } }
  H.panel_sig = panel_sig()
  H.log_dirty = false
end

-- Pulse a player's row (heart lost / gained).
function H.juice(custom_id)
  local e = H.panel and not H.panel.REMOVED and H.panel:get_UIE_by_ID('pvp_row_' .. tostring(custom_id))
  if e then e:juice_up(0.3, 0.3) end
end

---------------------------------------------------------------- big notices (Balatro's own pop text)
function H.notice(text, colour, scale)
  if not (G.play and G.STAGE == G.STAGES.RUN) then return end
  attention_text({ text = text, scale = scale or 1.1, hold = 1.6, colour = colour or G.C.WHITE, major = G.play, align = 'cm', offset = { x = 0, y = -2.6 }, noisy = true })
  play_sound('highlight2', 0.9, 0.6)
end

---------------------------------------------------------------- waiting panel (queued / finished hands)
local function wait_def(title, sub, rows)
  local nodes = {
    { n = G.UIT.R, config = { align = 'cm', padding = 0.05 }, nodes = {
      { n = G.UIT.O, config = { object = DynaText({ string = { title }, colours = { G.C.UI.TEXT_LIGHT }, shadow = true, float = true, scale = 0.6, silent = true }) } } } },
    { n = G.UIT.R, config = { align = 'cm', padding = 0.02 }, nodes = { T(sub, 0.32, G.C.UI.TEXT_LIGHT) } },
  }
  for _, r in ipairs(rows) do
    nodes[#nodes + 1] = { n = G.UIT.R, config = { align = 'cm', padding = 0.07, r = 0.1, minw = 4.2, colour = G.C.DYN_UI.BOSS_DARK or G.C.BLACK }, nodes = {
      { n = G.UIT.C, config = { align = 'cl', minw = 2.4 }, nodes = { T(r.name, 0.34, r.colour, { maxw = 2.3 }) } },
      { n = G.UIT.C, config = { align = 'cr', minw = 1.6 }, nodes = { T(r.status, 0.32, r.status_colour) } },
    } }
  end
  return { n = G.UIT.ROOT, config = { align = 'cm', colour = G.C.CLEAR }, nodes = {
    { n = G.UIT.C, config = { align = 'cm', padding = 0.12, r = 0.1, colour = G.C.DYN_UI.MAIN, emboss = 0.05 }, nodes = nodes } } }
end

-- spec = { title, sub, rows = {{name, colour, status, status_colour}} } or nil to hide
function H.set_wait(spec)
  local sig = spec and (spec.title .. spec.sub .. table.concat((function()
    local t = {}; for _, r in ipairs(spec.rows) do t[#t + 1] = r.name .. r.status end; return t end)(), '|')) or nil
  if sig == H.wait_sig and (H.wait == nil) == (spec == nil) then return end
  if H.wait then H.wait:remove(); H.wait = nil end
  H.wait_sig = sig
  if spec then
    H.wait = UIBox { definition = wait_def(spec.title, spec.sub, spec.rows), config = { align = 'tmi', offset = { x = -1.2, y = 1.1 }, major = G.ROOM_ATTACH, bond = 'Weak' } }
  end
end

---------------------------------------------------------------- Versus timer inside the vanilla blind panel
local function find_text(node, text)
  if node.config and node.config.text == text then return node end
  for _, c in ipairs(node.children or {}) do
    local f = find_text(c, text)
    if f then return f end
  end
end

local function set_node_text(node, text)
  node.config.text = text
  if node.config.text_drawable then node.config.text_drawable:set(text) end
  if node.UIBox then node.UIBox:recalculate() end
end

-- label = 'Time left' during a Versus round, nil to restore "Score at least"
function H.blind_label(label)
  if not label and not H.label_text then return end -- nothing to restore
  local box = G.HUD_blind
  if not (box and box.UIRoot) then return end
  local orig = localize('ph_blind_score_at_least')
  H.label_node = (H.label_node and H.label_node.UIBox == box and H.label_node) or find_text(box.UIRoot, H.label_text or orig) or find_text(box.UIRoot, orig)
  local want = label or orig
  if H.label_node and H.label_node.config.text ~= want then set_node_text(H.label_node, want) end
  H.label_text = label and want or nil
end

---------------------------------------------------------------- frame update
function H.update()
  local in_run = P.in_match and G.STAGE == G.STAGES.RUN and G.ROOM_ATTACH and not P.eliminated
  if H.panel and H.panel.REMOVED then H.panel, H.panel_sig = nil, nil end
  if H.wait and H.wait.REMOVED then H.wait, H.wait_sig = nil, nil end
  local typing = G.CONTROLLER.text_input_hook ~= nil
  if not in_run then
    remove_panel()
    if H.wait then H.set_wait(nil) end
    local U = P.UI
    local menu = G.OVERLAY_MENU and U and (U.current == 'waiting' or U.current == 'spectator')
    if menu and H.input_dirty and not typing then H.input_dirty, H.log_dirty = false, false; U.rerender()
    elseif menu and H.log_dirty then H.log_dirty = false; refresh_log_in(G.OVERLAY_MENU, U.CHAT_LINES, U.CHAT_W) end
    return
  end
  if not H.panel or (not typing and (H.input_dirty or panel_sig() ~= H.panel_sig)) then
    build_panel()
    H.input_dirty = false
  elseif H.log_dirty then
    refresh_log_in(H.panel, 5, PANEL_W - 0.2)
    H.log_dirty = false
  end
end

function H.install()
  P = G.BALATRO_PVP
end

return H
