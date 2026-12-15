-- BalatroPvP items: 16 jokers, 3 vouchers, 1 tarot and the Versus blind.
-- Centers/blind are only inserted into G.P_CENTERS / G.P_BLINDS while a match is running,
-- and never into G.P_CENTER_POOLS, so vanilla pools, collection and saves never see them.
local I = {}

local J = {
  -- key, title, rarity, cost, sabotage, description lines, config.extra
  { 'static_hex', 'Static Hex', 2, 6, true, { 'When the {C:attention}Versus Blind{} starts,', 'hex the healthiest opponent:', 'they get {C:red}-1{} discard', 'in their next Versus round' } },
  { 'leaky_faucet', 'Leaky Faucet', 1, 4, false, { 'Earn {C:money}$3{} at end of round', '{C:red}Pickpockets steal double', '{C:red}from you' } },
  { 'fog_lantern', 'Fog Lantern', 2, 6, false, { 'Your Versus score stays', '{C:attention}hidden{} from opponents', 'until the round resolves' } },
  { 'pickpocket', 'Pickpocket', 2, 6, true, { 'When the {C:attention}Versus Blind{} starts,', 'steal {C:money}$3{} from the', 'richest opponent' } },
  { 'lockbox', 'Lockbox', 1, 4, false, { 'Blocks {C:attention}Pickpocket{}', 'thefts against you' } },
  { 'mirror_shard', 'Mirror Shard', 2, 5, false, { 'Reflects {C:attention}Static Hex{}', 'back at the caster', '{C:inactive}(2 charges)' }, { charges = 2 } },
  { 'second_wind', 'Second Wind', 3, 8, false, { 'If you would lose a heart', 'in a Versus round, gain', '{C:blue}+1{} hand and {C:attention}30s{} more', '{C:inactive}(destroyed after use)' } },
  { 'underdog', 'Underdog', 2, 6, false, { '{X:mult,C:white} X0.5 {} Mult for each', 'heart you have lost' } },
  { 'last_stand', 'Last Stand', 2, 7, false, { '{X:mult,C:white} X3 {} Mult while you', 'have exactly {C:red}1{} heart' } },
  { 'scrap_collector', 'Scrap Collector', 1, 5, false, { 'Gains {C:mult}+3{} Mult whenever', 'an opponent sells a Joker' }, { mult = 0 } },
  { 'photo_finish', 'Photo Finish', 2, 6, false, { 'In Versus, if your score is', 'within {C:attention}90%{} of the top', 'score, you cannot be the loser' } },
  { 'early_bird', 'Early Bird', 1, 4, false, { 'Earn {C:money}$4{} if you play the', 'first hand of a Versus round' } },
  { 'pressure_cooker', 'Pressure Cooker', 2, 6, false, { '{X:mult,C:white} X2 {} Mult when {C:attention}30s{} or', 'less remain in a Versus round' } },
  { 'spyglass', 'Spyglass', 1, 4, false, { 'Shows opponents\' money', 'and Joker count in the', 'PvP standings' } },
  { 'tell', 'Tell', 1, 5, false, { '{C:mult}+15{} Mult if an opponent', 'already has a higher Versus', 'score than you this round' } },
  { 'trophy_case', 'Trophy Case', 2, 6, false, { '{C:mult}+3{} Mult for each', 'Versus round you survived' } },
}

local V = {
  { 'spare_heart', 'Spare Heart', { 'Gain {C:red}+1{} heart', '{C:inactive}(once per match)' } },
  { 'home_turf', 'Home Turf', { '{C:blue}+1{} hand and {C:red}+1{} discard', 'in every Versus round' } },
  { 'soul_scout', 'Soul Scout', { '{C:attention}1%{} chance for {C:spectral}The Soul{}', 'in each shop slot after', 'a Versus round' } },
}

I.joker_keys, I.voucher_keys = {}, {}
I.centers = {}

local function atlas_pos(sheet, key)
  local s = I.atlas_info and I.atlas_info[sheet]
  local it = s and s.items and s.items[key]
  return it and { x = it.x, y = it.y } or { x = 0, y = 0 }
end

function I.build(atlas_info)
  I.atlas_info = atlas_info
  for i, j in ipairs(J) do
    local key = 'j_pvp_' .. j[1]
    I.joker_keys[#I.joker_keys + 1] = key
    I.centers[key] = {
      order = 900 + i, unlocked = true, discovered = true, alerted = true, blueprint_compat = false,
      eternal_compat = true, perishable_compat = true, rarity = j[3], cost = j[4],
      name = 'PvP ' .. j[2], pos = atlas_pos('pvp_jokers', j[1]), set = 'Joker',
      config = { extra = j[7] and copy_table(j[7]) or nil }, key = key, atlas = 'pvp_jokers',
      pvp = true, pvp_id = j[1], is_sabotage = j[5] or nil,
    }
  end
  for i, v in ipairs(V) do
    local key = 'v_pvp_' .. v[1]
    I.voucher_keys[#I.voucher_keys + 1] = key
    I.centers[key] = {
      order = 900 + i, unlocked = true, discovered = true, alerted = true, available = true, cost = 10,
      name = v[2], pos = atlas_pos('pvp_vouchers', v[1]), set = 'Voucher', config = {},
      key = key, atlas = 'pvp_vouchers', pvp = true, pvp_id = v[1],
    }
  end
  I.centers.c_pvp_the_tithe = {
    order = 900, unlocked = true, discovered = true, alerted = true, cost = 3, consumeable = true,
    name = 'The Tithe', pos = atlas_pos('pvp_tarots', 'the_tithe'), set = 'Tarot', effect = '',
    cost_mult = 1.0, config = {}, key = 'c_pvp_the_tithe', atlas = 'pvp_tarots', pvp = true, pvp_id = 'the_tithe',
  }
  I.blind = {
    name = 'Versus', defeated = false, order = 900, dollars = 5, mult = 1, vars = {}, debuff = {},
    pos = { x = 0, y = 20 }, boss = { min = 999, max = 999 }, boss_colour = HEX('c2185b'),
    key = 'bl_pvp_versus', discovered = true, pvp = true,
  }
end

function I.localize()
  local d = G.localization and G.localization.descriptions
  if not d then return end
  for _, j in ipairs(J) do d.Joker['j_pvp_' .. j[1]] = { name = j[2], text = j[6] } end
  for _, v in ipairs(V) do d.Voucher['v_pvp_' .. v[1]] = { name = v[2], text = v[3] } end
  d.Tarot.c_pvp_the_tithe = { name = 'The Tithe', text = { 'Earn {C:money}$2{} for each heart', 'your opponents have lost', '{C:inactive}(Max {C:money}$20{C:inactive})' } }
  d.Blind.bl_pvp_versus = { name = 'Versus', text = { 'Highest round score wins', 'Lowest score loses a heart' } }
end

function I.register()
  for k, v in pairs(I.centers) do G.P_CENTERS[k] = v end
  G.P_BLINDS.bl_pvp_versus = I.blind
end

function I.unregister()
  for k in pairs(I.centers) do G.P_CENTERS[k] = nil end
  G.P_BLINDS.bl_pvp_versus = nil
end

---------------------------------------------------------------- atlases
function I.load_atlases(mod_dir)
  if not mod_dir or not G.ASSET_ATLAS then return end
  local scale = G.SETTINGS.GRAPHICS.texture_scaling or 2
  for name, info in pairs(I.atlas_info or {}) do
    local ok, err = pcall(function()
      local f = assert(io.open(mod_dir .. '/assets/' .. scale .. 'x/' .. name .. '.png', 'rb'))
      local bytes = f:read('*a'); f:close()
      local data = love.image.newImageData(love.filesystem.newFileData(bytes, name .. '.png'))
      G.ASSET_ATLAS[name] = {
        name = name, type = 'asset_atli', px = info.px, py = info.py,
        image = love.graphics.newImage(data, { mipmaps = true, dpiscale = scale }),
      }
    end)
    if not ok then print('[BalatroPvP] atlas ' .. name .. ' failed: ' .. tostring(err)) end
  end
end

---------------------------------------------------------------- helpers
function I.find(id)
  local out = {}
  if G.jokers then
    for _, c in ipairs(G.jokers.cards) do
      if c.config.center.pvp_id == id and not c.debuff then out[#out + 1] = c end
    end
  end
  return out
end
function I.has(id) return #I.find(id) > 0 end

local function holds_sabotage()
  for _, c in ipairs(G.jokers and G.jokers.cards or {}) do
    if c.config.center.is_sabotage then return true end
  end
  return false
end

function I.destroy(card)
  if not card or card.getting_sliced then return end
  card.getting_sliced = true
  G.E_MANAGER:add_event(Event({ func = function()
    play_sound('tarot1'); card:start_dissolve(); return true end }))
end

local function pick_joker()
  local pool, sab = {}, holds_sabotage()
  for _, key in ipairs(I.joker_keys) do
    local c = I.centers[key]
    if not (sab and c.is_sabotage) and not I.has(c.pvp_id) then pool[#pool + 1] = key end
  end
  if #pool == 0 then return nil end
  return (pseudorandom_element(pool, pseudoseed('pvp_joker_pick')))
end

local function pick_voucher()
  local pool = {}
  for _, key in ipairs(I.voucher_keys) do
    if not G.GAME.used_vouchers[key] then pool[#pool + 1] = key end
  end
  if #pool == 0 then return nil end
  return (pseudorandom_element(pool, pseudoseed('pvp_voucher_pick')))
end

---------------------------------------------------------------- joker effects
local function xmult(x) return { message = localize { type = 'variable', key = 'a_xmult', vars = { x } }, Xmult_mod = x } end
local function amult(m) return { message = localize { type = 'variable', key = 'a_mult', vars = { m } }, mult_mod = m } end

function I.calculate(card, context)
  local P = G.BALATRO_PVP
  if not (P and P.in_match) then return nil end
  local id, me = card.config.center.pvp_id, P.me or {}
  if context.joker_main then
    if id == 'underdog' then
      local lost = tonumber(me.hearts_lost) or 0
      if lost > 0 then return xmult(1 + 0.5 * lost) end
    elseif id == 'last_stand' then
      if tonumber(me.hearts) == 1 then return xmult(3) end
    elseif id == 'pressure_cooker' then
      local rem = P.versus_remaining and P.versus_remaining()
      if rem and rem <= 30 then return xmult(2) end
    elseif id == 'trophy_case' then
      local w = tonumber(me.versus_wins) or 0
      if w > 0 then return amult(3 * w) end
    elseif id == 'scrap_collector' then
      local m = card.ability.extra and card.ability.extra.mult or 0
      if m > 0 then return amult(m) end
    elseif id == 'tell' then
      if P.opponent_ahead and P.opponent_ahead() then return amult(15) end
    end
  end
  return nil
end

---------------------------------------------------------------- collection page
-- Display-only page under Collection -> "PvP Items". Cards are built straight from I.centers,
-- so the PvP centers still never enter G.P_CENTERS / pools / profile outside a match.
local function card_row(keys)
  local area = CardArea(G.ROOM.T.x + 0.2 * G.ROOM.T.w / 2, G.ROOM.T.h, #keys * G.CARD_W, 0.95 * G.CARD_H,
    { card_limit = #keys, type = 'title', highlight_limit = 0, collection = true })
  for _, k in ipairs(keys) do
    local card = Card(area.T.x + area.T.w / 2, area.T.y, G.CARD_W, G.CARD_H, nil, I.centers[k])
    area:emplace(card)
  end
  G.your_collection[#G.your_collection + 1] = area
  return { n = G.UIT.O, config = { object = area } }
end

local function label(text)
  return { n = G.UIT.R, config = { align = 'cm', padding = 0.03, minh = 0.45 }, nodes = {
    { n = G.UIT.T, config = { text = text, scale = 0.4, colour = G.C.UI.TEXT_LIGHT, shadow = true } } } }
end

function I.collection_page()
  G.your_collection = {}
  local j1, j2 = {}, {}
  for i, k in ipairs(I.joker_keys) do local r = i <= 8 and j1 or j2; r[#r + 1] = k end
  local misc = {}
  for _, k in ipairs(I.voucher_keys) do misc[#misc + 1] = k end
  misc[#misc + 1] = 'c_pvp_the_tithe'

  local chip = AnimatedSprite(0, 0, 1.3, 1.3, G.ANIMATION_ATLAS['blind_chips'], I.blind.pos)
  chip:define_draw_steps({ { shader = 'dissolve', shadow_height = 0.05 }, { shader = 'dissolve' } })
  local blind = { n = G.UIT.C, config = { align = 'cm', padding = 0.1, r = 0.1, colour = G.C.L_BLACK, minw = 3.4 }, nodes = {
    { n = G.UIT.R, config = { align = 'cm' }, nodes = { { n = G.UIT.O, config = { object = chip } } } },
    { n = G.UIT.R, config = { align = 'cm' }, nodes = { { n = G.UIT.T, config = { text = 'Versus Blind', scale = 0.4, colour = I.blind.boss_colour, shadow = true } } } },
    { n = G.UIT.R, config = { align = 'cm' }, nodes = { { n = G.UIT.T, config = { text = 'Highest round score wins', scale = 0.28, colour = G.C.UI.TEXT_LIGHT } } } },
    { n = G.UIT.R, config = { align = 'cm' }, nodes = { { n = G.UIT.T, config = { text = 'Lowest score loses a heart', scale = 0.28, colour = G.C.UI.TEXT_LIGHT } } } },
  } }

  local box = { n = G.UIT.R, config = { align = 'cm', r = 0.1, colour = G.C.BLACK, emboss = 0.05, padding = 0.05 }, nodes = {
    { n = G.UIT.C, config = { align = 'cm' }, nodes = {
      label('PvP Jokers'),
      { n = G.UIT.R, config = { align = 'cm', padding = 0.07, no_fill = true }, nodes = { card_row(j1) } },
      { n = G.UIT.R, config = { align = 'cm', padding = 0.07, no_fill = true }, nodes = { card_row(j2) } },
      label('Vouchers, Tarot & Blind'),
      { n = G.UIT.R, config = { align = 'cm', padding = 0.05, no_fill = true }, nodes = {
        { n = G.UIT.C, config = { align = 'cm' }, nodes = { card_row(misc) } },
        { n = G.UIT.C, config = { align = 'cm', minw = 0.3 }, nodes = {} },
        blind,
      } },
    } },
  } }
  INIT_COLLECTION_CARD_ALERTS()
  return create_UIBox_generic_options({ back_func = 'your_collection', contents = { box } })
end

-- Collection button list holding the node whose own id (or its button child's id) is `id`.
local function find_button(node, id)
  local list = node.nodes
  if type(list) ~= 'table' then return nil end
  for i = 1, table.maxn(list) do
    local c = list[i]
    if type(c) == 'table' then
      local inner = c.nodes and c.nodes[1]
      if (c.config and c.config.id == id) or (inner and inner.config and inner.config.id == id) then return list, i end
      local l, j = find_button(c, id)
      if l then return l, j end
    end
  end
end

---------------------------------------------------------------- vanilla wrappers
function I.install_hooks()
  local orig_calc = Card.calculate_joker
  function Card:calculate_joker(context)
    if self.config.center.pvp and self.ability.set == 'Joker' then
      if self.debuff then return nil end
      return I.calculate(self, context)
    end
    return orig_calc(self, context)
  end

  -- vanilla set_sprites ignores center.atlas for Jokers/consumables/Vouchers; point PvP cards at their own sheet
  local orig_sprites = Card.set_sprites
  function Card:set_sprites(_center, _front)
    orig_sprites(self, _center, _front)
    local c = _center or (self.config and self.config.center)
    local atlas = c and c.pvp and c.atlas and G.ASSET_ATLAS[c.atlas]
    if atlas and self.children.center and c.discovered ~= false then
      self.children.center.atlas = atlas
      self.children.center:set_sprite_pos(c.pos)
    end
  end

  local orig_dollar = Card.calculate_dollar_bonus
  function Card:calculate_dollar_bonus()
    if self.config.center.pvp_id == 'leaky_faucet' and not self.debuff then return 3 end
    return orig_dollar(self)
  end

  local orig_can_use = Card.can_use_consumeable
  function Card:can_use_consumeable(any_state, skip_check)
    if self.config.center.pvp_id == 'the_tithe' then
      if not skip_check and ((G.play and #G.play.cards > 0) or G.CONTROLLER.locked or (G.GAME.STOP_USE and G.GAME.STOP_USE > 0)) then return false end
      return true
    end
    return orig_can_use(self, any_state, skip_check)
  end

  local orig_use = Card.use_consumeable
  function Card:use_consumeable(area, copier)
    if self.config.center.pvp_id == 'the_tithe' then
      stop_use()
      if not copier then set_consumeable_usage(self) end
      local P, lost = G.BALATRO_PVP, 0
      for _, p in ipairs(P and P.players or {}) do
        if p.custom_id ~= (P.account and P.account.custom_id) then lost = lost + (P.hearts_lost_of(p) or 0) end
      end
      local amt = math.min(20, 2 * lost)
      G.E_MANAGER:add_event(Event({ trigger = 'after', delay = 0.4, func = function()
        play_sound('timpani'); (copier or self):juice_up(0.3, 0.5)
        if amt > 0 then ease_dollars(amt) end
        return true end }))
      delay(0.6)
      return
    end
    return orig_use(self, area, copier)
  end

  local orig_apply = Card.apply_to_run
  function Card:apply_to_run(center)
    local name = center and center.name or (self and self.ability and self.ability.name)
    local P = G.BALATRO_PVP
    if name == 'Spare Heart' and P and P.in_match then P.lose_or_gain_heart('spare_heart') end
    return orig_apply(self, center)
  end

  local orig_sell = Card.sell_card
  function Card:sell_card()
    local P = G.BALATRO_PVP
    if P and P.in_match and self.ability.set == 'Joker' then
      P.send_event('joker_sold', nil, { key = self.config.center.key })
    end
    return orig_sell(self)
  end

  local orig_create = create_card
  function create_card(_type, area, legendary, _rarity, skip_materialize, soulable, forced_key, key_append)
    local P = G.BALATRO_PVP
    if P and P.in_match and P.post_versus_shop and not forced_key and area and area == G.shop_jokers then
      if G.GAME.used_vouchers.v_pvp_soul_scout and pseudorandom('pvp_soul_scout') < 0.01 then
        forced_key = 'c_soul'
      elseif _type == 'Joker' and pseudorandom('pvp_joker_rate') < 0.35 then
        forced_key = pick_joker()
      elseif _type == 'Tarot' and pseudorandom('pvp_tithe_rate') < 0.25 then
        forced_key = 'c_pvp_the_tithe'
      end
    end
    return orig_create(_type, area, legendary, _rarity, skip_materialize, soulable, forced_key, key_append)
  end

  local orig_voucher = get_next_voucher_key
  function get_next_voucher_key(_from_tag)
    local P = G.BALATRO_PVP
    if P and P.in_match and P.post_versus_shop and not _from_tag and pseudorandom('pvp_voucher_rate') < 0.5 then
      local k = pick_voucher()
      if k then return k end
    end
    return orig_voucher(_from_tag)
  end

  local orig_discover = discover_card
  function discover_card(card)
    if card and card.pvp then return end -- never write PvP keys into the profile
    return orig_discover(card)
  end

  local orig_your_collection = create_UIBox_your_collection
  function create_UIBox_your_collection(...)
    local t = orig_your_collection(...)
    pcall(function()
      local list, i = find_button(t, 'your_collection_blinds')
      if list then
        local n = #I.joker_keys + #I.voucher_keys + 1
        table.insert(list, i + 1, UIBox_button({ button = 'your_collection_pvp', label = { 'PvP Items' }, count = { tally = n, of = n }, minw = 5, colour = G.C.RED, id = 'your_collection_pvp' }))
      end
    end)
    return t
  end
  G.FUNCS.your_collection_pvp = function()
    G.SETTINGS.paused = true
    G.FUNCS.overlay_menu { definition = I.collection_page() }
  end

  local orig_collection = create_UIBox_your_collection_blinds
  function create_UIBox_your_collection_blinds(...)
    local b = G.P_BLINDS.bl_pvp_versus
    G.P_BLINDS.bl_pvp_versus = nil
    local ok, res = pcall(orig_collection, ...)
    G.P_BLINDS.bl_pvp_versus = b
    if not ok then error(res, 0) end
    return res
  end
end

return I
