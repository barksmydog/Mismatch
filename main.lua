local mod = SMODS.current_mod
local config = mod.config
local MM = { seed = os.time(), categories = {}, order = {}, warned = {} }
_G.Mismatch = MM

local function warn(key, err)
  if MM.warned[key] then return end
  MM.warned[key] = true
  sendWarnMessage(key .. ": " .. tostring(err), "Mismatch")
end

function MM.on(name)
  local c = MM.categories[name]
  return config.enabled and config[name] and c and c.ready
end

local function rng(salt)
  return love.math.newRandomGenerator((MM.seed + salt * 7919) % 2147483647)
end

local function sorted_keys(t)
  local out = {}
  for k in pairs(t) do out[#out + 1] = k end
  table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
  return out
end

-- Sattolo shuffle: nothing maps to itself when there are 2+ items.
local function derange(list, r)
  local s, map = {}, {}
  for i, v in ipairs(list) do s[i] = v end
  for i = #s, 2, -1 do
    local j = r:random(1, i - 1)
    s[i], s[j] = s[j], s[i]
  end
  for i, v in ipairs(list) do map[v] = s[i] end
  return map
end

-- To add a category: register it here and add a config key and toggle.
local function category(name, apply, restore)
  MM.categories[name] = { apply = apply, restore = restore, ready = false }
  MM.order[#MM.order + 1] = name
end

function MM.apply()
  for _, name in ipairs(MM.order) do
    local c = MM.categories[name]
    c.ready = false
    local ok, err = pcall(c.restore)
    if not ok then warn(name .. " restore", err) end
    if config.enabled and config[name] then
      ok, err = pcall(c.apply)
      if ok then c.ready = true else
        warn(name .. " apply", err)
        pcall(c.restore)
      end
    end
  end
  MM.applied = true
end

---------------- Textures ----------------
local originals = {} -- atlas table -> original image

local function atlases()
  local list, seen = {}, {}
  for _, group in ipairs({ { G.ASSET_ATLAS, false }, { G.ANIMATION_ATLAS, true } }) do
    for _, key in ipairs(sorted_keys(group[1] or {})) do
      local a = group[1][key]
      if type(a) == "table" and not seen[a] and a.image and (a.px or 0) > 0 and (a.py or 0) > 0 then
        seen[a] = true
        list[#list + 1] = { atlas = a, key = key, animated = group[2] }
      end
    end
  end
  return list
end

local function compose(entry, pool, logo, r)
  local a = entry.atlas
  local src = a.image
  local w, h = src:getDimensions()
  local cols, rows = math.floor(w / a.px), math.floor(h / a.py)
  if cols < 1 or rows < 1 then return end
  local dpi = src:getDPIScale()
  local canvas = love.graphics.newCanvas(w, h, { dpiscale = dpi })

  love.graphics.push("all")
  local ok, err = pcall(function()
    love.graphics.setCanvas(canvas)
    love.graphics.origin()
    love.graphics.setScissor()
    love.graphics.setShader()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.clear(0, 0, 0, 0)
    for row = 0, rows - 1 do
      local row_tile
      for col = 0, cols - 1 do
        local tile
        if entry.animated and row_tile then
          tile = row_tile -- one source per animation, to avoid strobing
        elseif #logo > 0 and entry.key == "Joker" and r:random() < 0.12 then
          tile = logo[r:random(#logo)]
        else
          for _ = 1, 8 do
            tile = pool[r:random(#pool)]
            if tile.atlas ~= a then break end
          end
        end
        row_tile = tile
        local quad = love.graphics.newQuad(tile.x, tile.y, tile.w, tile.h, tile.img:getDimensions())
        love.graphics.draw(tile.img, quad, col * a.px, row * a.py, 0, a.px / tile.w, a.py / tile.h)
      end
    end
  end)
  love.graphics.pop()
  if not ok then error(err) end

  local image = love.graphics.newImage(canvas:newImageData(), { mipmaps = true, dpiscale = dpi })
  image:setFilter(src:getFilter())
  canvas:release()
  return image
end

category("textures", function()
  local list, pool, logo = atlases(), {}, {}
  for _, e in ipairs(list) do
    local a = e.atlas
    local w, h = a.image:getDimensions()
    for y = 0, math.floor(h / a.py) - 1 do
      for x = 0, math.floor(w / a.px) - 1 do
        pool[#pool + 1] = { atlas = a, img = a.image, x = x * a.px, y = y * a.py, w = a.px, h = a.py }
      end
    end
    if e.key == "balatro" then -- slice the title into letter-sized pieces
      for i = 0, 6 do
        local tile = { atlas = a, img = a.image, x = i * w / 7, y = 0, w = w / 7, h = h }
        logo[#logo + 1] = tile
        pool[#pool + 1] = tile
      end
    end
  end
  if #pool < 2 then return end
  local r, fresh = rng(1), {}
  -- Build everything from originals first, then swap.
  for _, e in ipairs(list) do
    local ok, result = pcall(compose, e, pool, logo, r)
    if ok then fresh[e.atlas] = result else warn("texture " .. tostring(e.key), result) end
  end
  for a, image in pairs(fresh) do
    originals[a] = { old = a.image, new = image }
    a.image = image
  end
end, function()
  -- Leave a sheet alone if another mod has replaced it since we scrambled it.
  for a, saved in pairs(originals) do
    if a.image == saved.new then a.image = saved.old end
  end
  originals = {}
end)

---------------- Sounds ----------------
local sound_map = {}
category("sounds", function()
  local names = {}
  for _, file in ipairs(love.filesystem.getDirectoryItems("resources/sounds")) do
    local n = file:match("^(.+)%.ogg$")
    if n and not n:match("^music") and not n:match("^ambient") and not n:match("^splash") then
      names[#names + 1] = n
    end
  end
  -- Sounds added by other mods (music tracks are left to the music category).
  local seen = {}
  for _, n in ipairs(names) do seen[n] = true end
  for key, sound in pairs(SMODS.Sounds or {}) do
    if type(key) == "string" and not seen[key] and not key:find("music") and not key:find("ambient")
      and type(sound) == "table" and not sound.select_music_track and not sound.replace then
      names[#names + 1] = key
    end
  end
  table.sort(names)
  assert(#names > 1, "no vanilla sounds found")
  sound_map = derange(names, rng(2))
end, function() sound_map = {} end)

---------------- Music ----------------
category("music", function() assert(SMODS.Sound.get_current_music, "music API missing") end, function() end)

---------------- Card values ----------------
local rank_map, chip_map = {}, {}
local NOMINAL = { [11] = 10, [12] = 10, [13] = 10, [14] = 11 }
category("values", function()
  local ids, seen, nominal = {}, {}, {}
  for i = 2, 14 do
    ids[#ids + 1], seen[i], nominal[i] = i, true, NOMINAL[i] or i
  end
  -- Ranks added by other mods
  for _, rank in pairs(SMODS.Ranks or {}) do
    if type(rank) == "table" and type(rank.id) == "number" and not seen[rank.id]
      and type(rank.nominal) == "number" then
      ids[#ids + 1], seen[rank.id], nominal[rank.id] = rank.id, true, rank.nominal
    end
  end
  table.sort(ids)
  rank_map = derange(ids, rng(3))
  local other = derange(ids, rng(4))
  for _, i in ipairs(ids) do chip_map[i] = nominal[other[i]] end
end, function() rank_map, chip_map = {}, {} end)

---------------- Text ----------------
local text_map = {}
category("text", function()
  local dict = G.localization.misc.dictionary
  local keys = {}
  for _, k in ipairs(sorted_keys(dict)) do
    local v = dict[k]
    if type(k) == "string" and type(v) == "string" and #v <= 20 and not v:find("#") then
      keys[#keys + 1] = k
    end
  end
  for k, other in pairs(derange(keys, rng(5))) do text_map[k] = dict[other] end
end, function() text_map = {} end)

---------------- Names ----------------
local renamed = {}
category("names", function()
  local list = {}
  local sets = { "Joker", "Tarot", "Planet", "Spectral", "Voucher", "Back", "Blind", "Tag", "Enhanced", "Edition" }
  for _, set in ipairs(sets) do
    local group = G.localization.descriptions[set] or {}
    for _, key in ipairs(sorted_keys(group)) do
      local e = group[key]
      if type(e) == "table" and e.name and e.name_parsed then list[#list + 1] = e end
    end
  end
  local map, fresh = derange(list, rng(6)), {}
  for i, e in ipairs(list) do fresh[i] = { map[e].name, map[e].name_parsed } end
  for i, e in ipairs(list) do
    renamed[e] = { e.name, e.name_parsed }
    e.name, e.name_parsed = fresh[i][1], fresh[i][2]
  end
end, function()
  for e, old in pairs(renamed) do e.name, e.name_parsed = old[1], old[2] end
  renamed = {}
end)

---------------- Suits ----------------
local suit_map = {}
category("suits", function()
  local suits = sorted_keys(SMODS.Suits)
  suit_map = derange(suits, rng(7))
end, function() suit_map = {} end)

---------------- Prices and background colours ----------------
category("prices", function() end, function() end)
category("colours", function() end, function() end)

---------------- Hooks (each falls through to the original) ----------------
local is_suit_ref = Card.is_suit
function Card:is_suit(suit, ...)
  if MM.on("suits") and self.base and self.ability
    and (self.ability.set == "Default" or self.ability.set == "Enhanced") then
    suit = suit_map[suit] or suit
  end
  return is_suit_ref(self, suit, ...)
end

local set_cost_ref = Card.set_cost
function Card:set_cost(...)
  local result = set_cost_ref(self, ...)
  if MM.on("prices") and type(self.cost) == "number" and self.cost > 0 then
    local key = self.config and self.config.center and self.config.center.key or ""
    local hash = MM.seed % 1000
    for i = 1, #key do hash = (hash * 31 + key:byte(i)) % 100003 end
    local factors = { 0.5, 1, 1.5, 2 }
    self.cost = math.max(1, math.floor(self.cost * factors[1 + hash % #factors]))
  end
  return result
end

local ease_ref = ease_background_colour
function ease_background_colour(args, ...)
  if MM.on("colours") and type(args) == "table" then
    MM.colour_count = (MM.colour_count or 0) + 1
    local r = rng(100 + MM.colour_count)
    local function any() return { r:random() * 0.8, r:random() * 0.8, r:random() * 0.8, 1 } end
    local copy = {}
    for k, v in pairs(args) do copy[k] = v end
    copy.new_colour, copy.special_colour, copy.tertiary_colour = any(), any(), any()
    args = copy
  end
  return ease_ref(args, ...)
end
local play_sound_ref = play_sound
function play_sound(code, ...)
  if MM.on("sounds") then code = sound_map[code] or code end
  return play_sound_ref(code, ...)
end

local music_ref = SMODS.Sound.get_current_music
if music_ref then
  SMODS.Sound.get_current_music = function(...)
    local track = music_ref(...) -- another mod's track wins
    if track or not MM.on("music") or G.STATE == G.STATES.SPLASH then return track end
    return "music" .. (1 + (MM.seed + (tonumber(G.STATE) or 0) * 3) % 5)
  end
end

-- LOW-LEVEL: the five vanilla tracks sound alike, so also bend the pitch.
local modulate_ref = modulate_sound
if modulate_ref then
  function modulate_sound(dt, ...)
    local old = G.PITCH_MOD
    if MM.on("music") and type(old) == "number" then
      local bends = { 0.65, 0.8, 1.25, 1.45 }
      G.PITCH_MOD = old * bends[1 + (MM.seed + (tonumber(G.STATE) or 0)) % #bends]
    end
    local ok, err = pcall(modulate_ref, dt, ...)
    G.PITCH_MOD = old
    if not ok then error(err, 0) end
  end
end

local function playing_card(card)
  local set = card.ability and card.ability.set
  return card.base and (set == "Default" or set == "Enhanced")
end

local get_id_ref = Card.get_id
function Card:get_id(...)
  local id = get_id_ref(self, ...)
  if MM.on("values") and playing_card(self) then return rank_map[id] or id end
  return id
end

local chip_ref = Card.get_chip_bonus
function Card:get_chip_bonus(...)
  local total = chip_ref(self, ...)
  if MM.on("values") and playing_card(self) and not self.debuff and type(total) == "number"
    and not (SMODS.has_no_rank and SMODS.has_no_rank(self)) then
    local new = chip_map[self.base.id]
    if new and type(self.base.nominal) == "number" then
      return total - self.base.nominal + new
    end
  end
  return total
end

local localize_ref = localize
function localize(args, misc_cat, ...)
  if type(args) == "string" and misc_cat == nil and MM.on("text") and text_map[args] then
    return text_map[args]
  end
  return localize_ref(args, misc_cat, ...)
end

local main_menu_ref = Game.main_menu
function Game:main_menu(...)
  if not MM.applied then MM.apply() end
  return main_menu_ref(self, ...)
end

local start_run_ref = Game.start_run
function Game:start_run(args, ...)
  local save = args and args.savetext
  local seed = save and save.GAME and save.GAME.mismatch_seed
  MM.seed = seed or (os.time() + math.floor(love.timer.getTime() * 1000)) % 2147483647
  MM.apply()
  local result = start_run_ref(self, args, ...)
  if G.GAME then G.GAME.mismatch_seed = MM.seed end
  return result
end

-- Changing graphics settings reloads the images, so scramble them again.
local render_ref = Game.set_render_settings
function Game:set_render_settings(...)
  local restored, err = pcall(MM.categories.textures.restore)
  if not restored then warn("textures restore", err) end
  local result = render_ref(self, ...)
  if MM.applied then MM.apply() end
  return result
end

---------------- Menu ----------------
local KEYS = { "textures", "sounds", "music", "values", "text", "names", "suits", "prices", "colours" }
local PROFILES = {
  Mild = { textures = true, sounds = true, music = true },
  Chaos = { textures = true, sounds = true, music = true, values = true, text = true },
  EVERYTHING = { textures = true, sounds = true, music = true, values = true, text = true,
    names = true, suits = true, prices = true, colours = true },
}

local function changed()
  MM.apply()
  SMODS.save_mod_config(mod)
end

local function use_profile(name)
  for _, k in ipairs(KEYS) do config[k] = PROFILES[name][k] or false end
  config.enabled, config.profile = true, name
  changed()
end

for name in pairs(PROFILES) do
  G.FUNCS["mismatch_profile_" .. name] = function() use_profile(name) end
end

G.FUNCS.mismatch_reroll = function()
  if G.STATE == G.STATES.HAND_PLAYED or G.STATE == G.STATES.DRAW_TO_HAND then return end
  MM.seed = (MM.seed + 104729) % 2147483647
  if G.STAGE == G.STAGES.RUN and G.GAME then G.GAME.mismatch_seed = MM.seed end
  MM.apply()
end

G.FUNCS.mismatch_disable = function()
  config.enabled = false
  changed()
end

mod.config_tab = function()
  local function toggle(label, key)
    return create_toggle({ label = label, ref_table = config, ref_value = key, scale = 0.7,
      callback = function()
        if key ~= "enabled" then config.profile = "Custom" end
        changed()
      end })
  end
  local function button(label, func)
    return UIBox_button({ label = { label }, button = func, minw = 3, minh = 0.45, scale = 0.35 })
  end
  local function column(nodes)
    return { n = G.UIT.C, config = { align = "cm", padding = 0.05 }, nodes = nodes }
  end
  return { n = G.UIT.ROOT, config = { align = "cm", padding = 0.05, colour = G.C.CLEAR }, nodes = {
    column({ toggle("Enabled", "enabled"), toggle("Textures", "textures"), toggle("Sounds", "sounds"),
      toggle("Music", "music"), toggle("Card values", "values") }),
    column({ toggle("Text", "text"), toggle("Names", "names"), toggle("Suits", "suits"),
      toggle("Prices", "prices"), toggle("Colours", "colours") }),
    column({
      { n = G.UIT.R, config = { align = "cm" }, nodes = {
        { n = G.UIT.T, config = { text = "Profile: ", scale = 0.35, colour = G.C.UI.TEXT_LIGHT } },
        { n = G.UIT.T, config = { ref_table = config, ref_value = "profile", scale = 0.35, colour = G.C.UI.TEXT_LIGHT } },
      } },
      button("Mild", "mismatch_profile_Mild"),
      button("Chaos", "mismatch_profile_Chaos"),
      button("EVERYTHING", "mismatch_profile_EVERYTHING"),
      button("Reroll", "mismatch_reroll"),
      button("Disable + restore", "mismatch_disable"),
    }),
  } }
end
