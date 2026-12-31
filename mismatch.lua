-- Mismatch Lite 0.2 by Hansdev. No mod loader. All heavy work happens on load/reroll.
-- Controls: hold SELECT, then press Y = next profile, X = reroll.
local PROFILES = { "Off", "Mild", "Chaos", "EVERYTHING" }
local ON = {
  Off = {},
  Mild = { textures = true, sounds = true, music = true },
  Chaos = { textures = true, sounds = true, music = true, values = true, text = true },
  EVERYTHING = { textures = true, sounds = true, music = true, values = true, text = true,
    names = true, suits = true, prices = true, colours = true },
}
local SAVE = "mismatch_profile.txt"
local profile = love.filesystem.read(SAVE)
if not ON[profile] then profile = "Chaos" end

local seed = os.time() % 2147483647
local flags = {} -- what is active right now; hooks only look at this
local originals, renamed = {}, {}
local rank_map, chip_map, suit_map, sound_map, text_map = {}, {}, {}, {}, {}
local notice, notice_until = "", 0

local function rng(salt) return love.math.newRandomGenerator((seed + salt * 7919) % 2147483647) end

local function keys(t)
  local out = {}
  for k in pairs(t or {}) do out[#out + 1] = k end
  table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
  return out
end

local function derange(list, salt)
  local r, s, map = rng(salt), {}, {}
  for i, v in ipairs(list) do s[i] = v end
  for i = #s, 2, -1 do
    local j = r:random(1, i - 1)
    s[i], s[j] = s[j], s[i]
  end
  for i, v in ipairs(list) do map[v] = s[i] end
  return map
end

---------------- Textures (only a few sheets unless EVERYTHING) ----------------
local SMALL = { "Joker", "Tarot", "cards_1", "cards_2", "centers" }

local function restore_textures()
  for a, saved in pairs(originals) do
    if a.image == saved.new then a.image = saved.old; saved.new:release() end
  end
  originals = {}
end

local function scramble_textures()
  local names = profile == "EVERYTHING" and keys(G.ASSET_ATLAS) or SMALL
  local sheets, pool = {}, {}
  local function add(key, is_target)
    local a = G.ASSET_ATLAS[key]
    if not (a and a.image and a.px and a.py) then return end
    local w, h = a.image:getDimensions()
    local cols, rows = math.floor(w / a.px), math.floor(h / a.py)
    for y = 0, rows - 1 do
      for x = 0, cols - 1 do
        pool[#pool + 1] = { img = a.image, x = x * a.px, y = y * a.py, w = a.px, h = a.py }
      end
    end
    if key == "balatro" then -- title letters
      for i = 0, 6 do pool[#pool + 1] = { img = a.image, x = i * w / 7, y = 0, w = w / 7, h = h } end
    end
    if is_target then sheets[#sheets + 1] = { a = a, w = w, h = h, cols = cols, rows = rows } end
  end
  for _, key in ipairs(names) do add(key, true) end
  if profile ~= "EVERYTHING" then add("balatro", false) end
  if #pool < 2 then return end

  local r, fresh = rng(1), {}
  local quad = love.graphics.newQuad(0, 0, 1, 1, 1, 1)
  for _, s in ipairs(sheets) do
    local a, dpi = s.a, s.a.image:getDPIScale()
    local canvas, data
    love.graphics.push("all")
    local ok, err = pcall(function()
      canvas = love.graphics.newCanvas(s.w, s.h, { dpiscale = dpi })
      love.graphics.setCanvas(canvas)
      love.graphics.origin()
      love.graphics.setScissor()
      love.graphics.setShader()
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.clear(0, 0, 0, 0)
      for row = 0, s.rows - 1 do
        for col = 0, s.cols - 1 do
          local t = pool[r:random(#pool)]
          quad:setViewport(t.x, t.y, t.w, t.h, t.img:getDimensions())
          love.graphics.draw(t.img, quad, col * a.px, row * a.py, 0, a.px / t.w, a.py / t.h)
        end
      end
    end)
    love.graphics.pop()
    if ok then
      ok, err = pcall(function()
        data = canvas:newImageData()
        local image = love.graphics.newImage(data, { dpiscale = dpi }) -- no mipmaps: less memory
        image:setFilter(a.image:getFilter())
        fresh[a] = image
      end)
    end
    if data then data:release() end
    if canvas then canvas:release() end
    if not ok then print("[Mismatch] sheet skipped: " .. tostring(err)) end
  end
  for a, image in pairs(fresh) do
    originals[a] = { old = a.image, new = image }
    a.image = image
  end
end

---------------- Everything else ----------------
local function scramble_sounds()
  local names = {}
  for _, f in ipairs(love.filesystem.getDirectoryItems("resources/sounds")) do
    local n = f:match("^(.+)%.ogg$")
    if n and not n:match("^music") and not n:match("^ambient") and not n:match("^splash") then
      names[#names + 1] = n
    end
  end
  table.sort(names)
  sound_map = derange(names, 2)
end

local NOMINAL = { [11] = 10, [12] = 10, [13] = 10, [14] = 11 }
local function scramble_values()
  local ids = {}
  for i = 2, 14 do ids[#ids + 1] = i end
  rank_map, chip_map = derange(ids, 3), derange(ids, 4)
  for id, other in pairs(chip_map) do chip_map[id] = NOMINAL[other] or other end
end

local function scramble_text()
  local dict, list = G.localization.misc.dictionary, {}
  for _, k in ipairs(keys(dict)) do
    local v = dict[k]
    if type(k) == "string" and type(v) == "string" and #v <= 20 and not v:find("#") then
      list[#list + 1] = k
    end
  end
  text_map = {}
  for k, other in pairs(derange(list, 5)) do text_map[k] = dict[other] end
end

local function restore_names()
  for e, old in pairs(renamed) do e.name, e.name_parsed = old[1], old[2] end
  renamed = {}
end

local function scramble_names()
  local list = {}
  for _, set in ipairs({ "Joker", "Tarot", "Planet", "Spectral", "Voucher", "Back", "Blind", "Tag" }) do
    local group = G.localization.descriptions[set]
    for _, k in ipairs(keys(group)) do
      local e = group[k]
      if e.name and e.name_parsed then list[#list + 1] = e end
    end
  end
  local map, fresh = derange(list, 6), {}
  for i, e in ipairs(list) do fresh[i] = { map[e].name, map[e].name_parsed } end
  for i, e in ipairs(list) do
    renamed[e] = { e.name, e.name_parsed }
    e.name, e.name_parsed = fresh[i][1], fresh[i][2]
  end
end

local applied = false
local function apply()
  applied = true
  flags = {}
  pcall(restore_textures)
  pcall(restore_names)
  collectgarbage("collect")
  local steps = {
    textures = scramble_textures, sounds = scramble_sounds, values = scramble_values,
    text = scramble_text, names = scramble_names,
    suits = function() suit_map = derange({ "Clubs", "Diamonds", "Hearts", "Spades" }, 7) end,
  }
  for name in pairs(ON[profile]) do
    local ok, err = true, nil
    if steps[name] then ok, err = pcall(steps[name]) end
    if ok then flags[name] = true else print("[Mismatch] " .. name .. ": " .. tostring(err)) end
  end
  collectgarbage("collect")
end

---------------- Hooks ----------------
local function hook(owner, name, wrap)
  local ref = owner[name]
  if ref then owner[name] = wrap(ref) else print("[Mismatch] missing " .. name) end
end

hook(_G, "play_sound", function(ref)
  return function(code, ...)
    if flags.sounds then code = sound_map[code] or code end
    return ref(code, ...)
  end
end)

local BENDS = { 0.65, 0.8, 1.25, 1.45 }
hook(_G, "modulate_sound", function(ref)
  return function(dt, ...)
    if not flags.music or type(G.PITCH_MOD) ~= "number" then return ref(dt, ...) end
    local old = G.PITCH_MOD
    G.PITCH_MOD = old * BENDS[1 + (seed + (tonumber(G.STATE) or 0)) % #BENDS]
    ref(dt, ...)
    G.PITCH_MOD = old
  end
end)

local function playing(c)
  local set = c.ability and c.ability.set
  return c.base and (set == "Default" or set == "Enhanced") and c.ability.effect ~= "Stone Card"
end

hook(Card, "get_id", function(ref)
  return function(self, ...)
    local id = ref(self, ...)
    if flags.values and playing(self) then return rank_map[id] or id end
    return id
  end
end)

hook(Card, "get_chip_bonus", function(ref)
  return function(self, ...)
    local total = ref(self, ...)
    if flags.values and not self.debuff and playing(self) and chip_map[self.base.id] then
      return total - self.base.nominal + chip_map[self.base.id]
    end
    return total
  end
end)

hook(Card, "is_suit", function(ref)
  return function(self, suit, ...)
    if flags.suits and playing(self) then suit = suit_map[suit] or suit end
    return ref(self, suit, ...)
  end
end)

hook(Card, "set_cost", function(ref)
  return function(self, ...)
    ref(self, ...)
    if flags.prices and type(self.cost) == "number" and self.cost > 0 then
      local key = self.config and self.config.center and self.config.center.key or ""
      local n = seed % 1000
      for i = 1, #key do n = (n * 31 + key:byte(i)) % 100003 end
      self.cost = math.max(1, math.floor(self.cost * (({ 0.5, 1, 1.5, 2 })[1 + n % 4])))
    end
  end
end)

local colour_count = 0
hook(_G, "ease_background_colour", function(ref)
  return function(args, ...)
    if flags.colours and type(args) == "table" then
      colour_count = colour_count + 1
      local r = rng(100 + colour_count)
      local function any() return { r:random() * 0.8, r:random() * 0.8, r:random() * 0.8, 1 } end
      local copy = {}
      for k, v in pairs(args) do copy[k] = v end
      copy.new_colour, copy.special_colour, copy.tertiary_colour = any(), any(), any()
      args = copy
    end
    return ref(args, ...)
  end
end)

hook(_G, "localize", function(ref)
  return function(args, cat, ...)
    if flags.text and cat == nil and type(args) == "string" and text_map[args] then
      return text_map[args]
    end
    return ref(args, cat, ...)
  end
end)

hook(Game, "main_menu", function(ref)
  return function(self, ...)
    if not applied then apply() end
    return ref(self, ...)
  end
end)

hook(Game, "start_run", function(ref)
  return function(self, args, ...)
    local save = args and args.savetext
    seed = save and save.GAME and save.GAME.mismatch_seed or os.time() % 2147483647
    apply()
    ref(self, args, ...)
    if G.GAME then G.GAME.mismatch_seed = seed end
  end
end)

hook(Game, "set_render_settings", function(ref)
  return function(self, ...)
    restore_textures()
    ref(self, ...)
    if applied then apply() end
  end
end)

local function announce(text)
  notice, notice_until = "Mismatch: " .. text, love.timer.getTime() + 2.5
end

hook(love, "gamepadpressed", function(ref)
  return function(pad, button, ...)
    local busy = G.STATE == G.STATES.HAND_PLAYED or G.STATE == G.STATES.DRAW_TO_HAND
    if pad:isGamepadDown("back") and (button == "x" or button == "y") then
      if busy then return end
      if button == "y" then
        for i, name in ipairs(PROFILES) do
          if name == profile then profile = PROFILES[i % #PROFILES + 1]; break end
        end
        love.filesystem.write(SAVE, profile)
        announce(profile)
      else
        seed = (seed + 104729) % 2147483647
        if G.STAGE == G.STAGES.RUN and G.GAME then G.GAME.mismatch_seed = seed end
        announce("rerolled")
      end
      apply()
      return
    end
    return ref(pad, button, ...)
  end
end)

hook(love, "draw", function(ref)
  return function(...)
    ref(...)
    if notice_until > 0 then
      if love.timer.getTime() > notice_until then notice_until = 0 return end
      love.graphics.push("all")
      love.graphics.origin()
      love.graphics.setShader()
      love.graphics.setColor(0, 0, 0, 0.8)
      love.graphics.rectangle("fill", 8, 8, 260, 24)
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.print(notice, 14, 12)
      love.graphics.pop()
    end
  end
end)
