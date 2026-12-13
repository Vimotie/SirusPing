SirusPingDB = SirusPingDB or {}
SirusPing = SirusPing or {}
local TEX = "Interface\\AddOns\\SirusPing\\Textures\\"
local ru = (GetLocale() == "ruRU")
local atan2 = math.atan2 or atan2
local HOLD, DEADZONE, RADIUS, LIFE = 0.2, 28, 80, 8
local STICK_H, ICON_S = 80, 42

BINDING_HEADER_SIRUSPING = ru and "Пинги" or "Pings"
BINDING_NAME_SIRUSPING_KEY = ru and "Пинг (зажать — колесо выбора)" or "Ping (hold for wheel)"

local ITEMS = {
  { icon = "ping",   wedge = "wedge_up",    c = {0.24, 0.67, 1},  label = ru and "Пинг" or "Ping",          ang = 90,  la = {"BOTTOM", "TOP", 0, 4} },
  { icon = "warn",   wedge = "wedge_left",  c = {0.95, 0.22, 0.2}, label = ru and "Опасность" or "Warning",  ang = 180, la = {"RIGHT", "LEFT", -6, 0} },
  { icon = "attack", wedge = "wedge_right", c = {1, 0.59, 0.12},  label = ru and "Атака" or "Attack",       ang = 0,   la = {"LEFT", "RIGHT", 6, 0} },
  { icon = "omw",    wedge = "wedge_down",  c = {0.24, 0.67, 1},  label = ru and "Иду сюда" or "On my way", ang = 270, la = {"TOP", "BOTTOM", 0, -4} },
}
SirusPing.ITEMS = ITEMS
local DEFAULT = ITEMS[1]

local function CursorUI()
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  return x / s, y / s
end

-- ===== Marker factory (markers anchored to nameplates) =====
local function easeOut(u) u = math.min(1, math.max(0, u)); return 1 - (1 - u) * (1 - u) end
local function easeBack(u)
  u = math.min(1, math.max(0, u)) - 1
  return 1 + 2.70158 * u * u * u + 1.70158 * u * u
end

local NSPOT = 3
local markerCount = 0
local function MarkerUpdate(self, dt)
  local t = self.t + dt; self.t = t
  -- stick grows from the bottom up
  local g = easeOut(t / 0.3)
  self.stick:SetHeight(math.max(0.01, STICK_H * g))
  self.stick:SetAlpha(math.min(1, t / 0.12))
  -- icon pops when the tip arrives
  local s = math.max(0.01, ICON_S * easeBack((t - 0.18) / 0.26))
  self.icon:SetWidth(s); self.icon:SetHeight(s)
  -- glow sweeping clockwise around the contour, once
  local sw = (t - 0.26) / 0.6
  if sw > 0 and sw < 1 then
    local R = s * 0.42
    local fade = math.min(1, sw * 8) * math.min(1, (1 - sw) * 5)
    for i = 1, NSPOT do
      local th = sw * 2 * math.pi - (i - 1) * 0.3
      local sp = self.spot[i]
      if th >= 0 then
        sp:ClearAllPoints()
        sp:SetPoint("CENTER", self.icon, "CENTER", R * math.sin(th), R * math.cos(th))
        local sz = 30 - (i - 1) * 7
        sp:SetWidth(sz); sp:SetHeight(sz)
        sp:SetAlpha(fade * (1 - (i - 1) * 0.3)); sp:Show()
      else
        sp:Hide()
      end
    end
  else
    for i = 1, NSPOT do self.spot[i]:Hide() end
  end
  self:SetAlpha(t > LIFE - 0.8 and math.max(0, (LIFE - t) / 0.8) or 1)
  if t >= LIFE then self:Hide() end
end

local function NewMarker()
  markerCount = markerCount + 1
  local f = CreateFrame("Frame", "SirusPingMarker" .. markerCount, UIParent)
  f:SetFrameStrata("HIGH"); f:SetWidth(2); f:SetHeight(2); f:Hide()
  f.stick = f:CreateTexture(nil, "ARTWORK"); f.stick:SetTexture(TEX .. "stick")
  f.stick:SetWidth(12); f.stick:SetPoint("BOTTOM", f, "CENTER")
  f.icon = f:CreateTexture(nil, "OVERLAY"); f.icon:SetTexture(TEX .. "ping")
  f.icon:SetPoint("BOTTOM", f.stick, "TOP", 0, -4)
  f.spot = {}
  for i = 1, NSPOT do
    local sp = f:CreateTexture(nil, "OVERLAY"); sp:SetTexture(TEX .. "glow"); sp:SetBlendMode("ADD"); sp:Hide()
    f.spot[i] = sp
  end
  f.t = 0
  f:SetScript("OnUpdate", MarkerUpdate)
  return f
end

local function StartMarker(f, item)
  local c = item.c
  f.stick:SetVertexColor(c[1], c[2], c[3])
  for i = 1, NSPOT do
    f.spot[i]:SetVertexColor(c[1] + (1 - c[1]) * 0.45, c[2] + (1 - c[2]) * 0.45, c[3] + (1 - c[3]) * 0.45)
    f.spot[i]:Hide()
  end
  f.icon:SetTexture(TEX .. item.icon)
  f.t = 0; f:SetAlpha(1); f:Show()
end

SirusPing.NewMarker, SirusPing.StartMarker, SirusPing.LIFE = NewMarker, StartMarker, LIFE

-- ===== Wheel =====
local wheel
local function BuildWheel()
  wheel = CreateFrame("Frame", "SirusPingWheel", UIParent)
  wheel:SetFrameStrata("DIALOG"); wheel:SetWidth(256); wheel:SetHeight(256); wheel:Hide()
  local bg = wheel:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetTexture(TEX .. "wheel")
  wheel.btn = {}
  for i, it in ipairs(ITEMS) do
    local w = wheel:CreateTexture(nil, "BORDER"); w:SetAllPoints(); w:SetTexture(TEX .. it.wedge); w:Hide()
    local t = wheel:CreateTexture(nil, "ARTWORK"); t:SetTexture(TEX .. it.icon); t:SetWidth(44); t:SetHeight(44)
    local a = math.rad(it.ang)
    t:SetPoint("CENTER", wheel, "CENTER", math.cos(a) * RADIUS, math.sin(a) * RADIUS)
    local fs = wheel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetText(it.label); fs:SetPoint(it.la[1], t, it.la[2], it.la[3], it.la[4])
    wheel.btn[i] = { tex = t, fs = fs, wedge = w }
  end
end

local state = {}
local function Select(idx)
  state.sel = idx
  for i, b in ipairs(wheel.btn) do
    local on = (i == idx)
    b.tex:SetWidth(on and 54 or 44); b.tex:SetHeight(on and 54 or 44)
    b.tex:SetAlpha(on and 1 or 0.65); b.fs:SetAlpha(on and 1 or 0.55)
    if on then b.wedge:Show() else b.wedge:Hide() end
  end
end

local driver = CreateFrame("Frame"); driver:Hide()
driver:SetScript("OnUpdate", function()
  if not state.down then return end
  if not wheel then BuildWheel() end
  if not wheel:IsShown() then
    if GetTime() - state.t0 < HOLD then return end
    wheel:ClearAllPoints(); wheel:SetPoint("CENTER", UIParent, "BOTTOMLEFT", state.x, state.y)
    state.shownAt = GetTime(); wheel:SetAlpha(0); wheel:Show(); Select(nil)
  end
  wheel:SetAlpha(math.min(1, (GetTime() - state.shownAt) / 0.12))
  local x, y = CursorUI()
  local dx, dy = x - state.x, y - state.y
  if math.sqrt(dx * dx + dy * dy) < DEADZONE then
    if state.sel then Select(nil) end
    return
  end
  local ang = math.deg(atan2(dy, dx)) % 360
  local best, bd = nil, 999
  for i, it in ipairs(ITEMS) do
    local d = math.abs(ang - it.ang); if d > 180 then d = 360 - d end
    if d < bd then bd, best = d, i end
  end
  if best ~= state.sel then Select(best) end
end)

function SirusPing_OnKey(keystate)
  if keystate == "down" then
    if state.down then return end
    local unit = UnitExists("mouseover") and "mouseover" or (UnitExists("target") and "target") or nil
    if not unit then return end
    state.down = true; state.sel = nil; state.t0 = GetTime()
    state.x, state.y = CursorUI()
    state.guid, state.name = UnitGUID(unit), UnitName(unit)
    local lm, lx, ly
    if SirusPing.Locate then lm, lx, ly = SirusPing.Locate(unit) end
    state.loc = lm and { lm, lx, ly } or nil
    driver:Show()
  else
    if not state.down then return end
    state.down = false; driver:Hide()
    local item = DEFAULT
    if wheel and wheel:IsShown() then
      item = state.sel and ITEMS[state.sel] or nil -- center = cancel
      wheel:Hide()
    end
    if item and state.guid and SirusPing.PlaceOnUnit then
      SirusPing.PlaceOnUnit(item, state.guid, state.name, state.loc)
    end
  end
end

-- ===== Default bind: ` (tilde / ё key) =====
local ev = CreateFrame("Frame"); ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if not SirusPingDB.boundV2 then
    SirusPingDB.boundV2 = true
    -- same physical key on English (`) and Russian (Ё) layouts
    for _, key in ipairs({ "`", "Ё", "ё" }) do
      local ok, cur = pcall(GetBindingAction, key)
      if ok and (cur == nil or cur == "" or cur == "SIRUSPING_KEY") then pcall(SetBinding, key, "SIRUSPING_KEY") end
    end
    SaveBindings(GetCurrentBindingSet())
  end
end)
