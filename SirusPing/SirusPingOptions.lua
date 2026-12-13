-- Options panel (Interface -> AddOns -> SirusPing): bind several keys to the ping action.
local ru = (GetLocale() == "ruRU")
local ACTION, MAXKEYS = "SIRUSPING_KEY", 8
local L = {
  title   = "SirusPing",
  desc    = ru and "Пинг на существе. Нажать — пинг по умолчанию, зажать — колесо выбора."
                 or "Ping on a unit. Tap = default ping, hold = selection wheel.",
  keys    = ru and "Клавиши пинга:" or "Ping keys:",
  none    = ru and "(нет клавиш)" or "(no keys)",
  add     = ru and "Добавить клавишу" or "Add key",
  reset   = ru and "По умолчанию" or "Defaults",
  press   = ru and "Нажми клавишу или кнопку мыши (Esc — отмена)" or "Press a key or mouse button (Esc to cancel)",
  busy    = ru and "Клавиша уже занята: " or "Key already used by: ",
  already = ru and "Эта клавиша уже назначена на пинг." or "This key is already bound to ping.",
  full    = ru and "Достигнут предел клавиш." or "Key limit reached.",
  fail    = ru and "Не удалось назначить клавишу." or "Could not bind the key.",
}

local panel = CreateFrame("Frame", "SirusPingOptionsPanel", UIParent)
panel.name = "SirusPing"

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16); title:SetText(L.title)
local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8); desc:SetWidth(520); desc:SetJustifyH("LEFT"); desc:SetText(L.desc)
local label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
label:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18); label:SetText(L.keys)
local msg = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
msg:SetTextColor(1, 0.4, 0.4)

local function KeyText(k)
  local ok, t = pcall(GetBindingText, k, "KEY_")
  return (ok and t and t ~= "") and t or k
end

local function Keys() return { GetBindingKey(ACTION) } end
local function Save() SaveBindings(GetCurrentBindingSet()) end

local rows = {}
local Refresh
for i = 1, MAXKEYS do
  local row = CreateFrame("Frame", "SirusPingKeyRow" .. i, panel)
  row:SetWidth(260); row:SetHeight(24)
  row:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6 - (i - 1) * 26)
  row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  row.text:SetPoint("LEFT", 4, 0)
  row.del = CreateFrame("Button", "SirusPingKeyDel" .. i, row, "UIPanelButtonTemplate")
  row.del:SetWidth(24); row.del:SetHeight(22); row.del:SetPoint("RIGHT", 0, 0); row.del:SetText("X")
  row.del:SetScript("OnClick", function()
    if row.key then SetBinding(row.key); Save(); msg:SetText(""); Refresh() end
  end)
  row:Hide(); rows[i] = row
end

local empty = panel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
empty:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 4, -10); empty:SetText(L.none)

local addBtn = CreateFrame("Button", "SirusPingAddKeyButton", panel, "UIPanelButtonTemplate")
addBtn:SetWidth(170); addBtn:SetHeight(24); addBtn:SetText(L.add)
addBtn:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 280, -6)
local resetBtn = CreateFrame("Button", "SirusPingResetKeysButton", panel, "UIPanelButtonTemplate")
resetBtn:SetWidth(170); resetBtn:SetHeight(24); resetBtn:SetText(L.reset)
resetBtn:SetPoint("TOPLEFT", addBtn, "BOTTOMLEFT", 0, -6)
msg:SetPoint("TOPLEFT", resetBtn, "BOTTOMLEFT", 0, -10); msg:SetWidth(260); msg:SetJustifyH("LEFT")

Refresh = function()
  local keys = Keys()
  for i = 1, MAXKEYS do
    local k, row = keys[i], rows[i]
    if k then row.key = k; row.text:SetText(KeyText(k)); row:Show() else row.key = nil; row:Hide() end
  end
  if #keys == 0 then empty:Show() else empty:Hide() end
end

local function TryAdd(key)
  local cur = GetBindingAction(key)
  if cur == ACTION then msg:SetText(L.already); return end
  if cur and cur ~= "" then msg:SetText(L.busy .. (_G["BINDING_NAME_" .. cur] or cur)); return end
  if #Keys() >= MAXKEYS then msg:SetText(L.full); return end
  SetBinding(key, ACTION)
  if GetBindingAction(key) == ACTION then Save(); msg:SetText("") else msg:SetText(L.fail) end
  Refresh()
end

-- full-screen key / mouse capture
local cap = CreateFrame("Frame", "SirusPingKeyCapture", UIParent)
cap:SetFrameStrata("FULLSCREEN_DIALOG"); cap:SetAllPoints(UIParent)
cap:EnableMouse(true); cap:EnableKeyboard(true); cap:Hide()
cap.bg = cap:CreateTexture(nil, "BACKGROUND"); cap.bg:SetAllPoints(); cap.bg:SetTexture(0, 0, 0, 0.65)
cap.text = cap:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
cap.text:SetPoint("CENTER"); cap.text:SetText(L.press)

local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1 }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
local function Combine(key)
  local p = ""
  if IsAltKeyDown() then p = p .. "ALT-" end
  if IsControlKeyDown() then p = p .. "CTRL-" end
  if IsShiftKeyDown() then p = p .. "SHIFT-" end
  return p .. key
end
cap:SetScript("OnKeyDown", function(self, key)
  if MODS[key] then return end
  self:Hide()
  if key ~= "ESCAPE" then TryAdd(Combine(key)) end
end)
cap:SetScript("OnMouseDown", function(self, btn)
  local k = MOUSE[btn]; if not k then return end
  self:Hide(); TryAdd(Combine(k))
end)

addBtn:SetScript("OnClick", function() msg:SetText(""); cap:Show() end)
resetBtn:SetScript("OnClick", function()
  for _, k in ipairs(Keys()) do SetBinding(k) end
  for _, k in ipairs({ "`", "Ё" }) do
    local cur = GetBindingAction(k)
    if cur == nil or cur == "" then SetBinding(k, ACTION) end
  end
  Save(); msg:SetText(""); Refresh()
end)

panel.refresh = Refresh
panel.default = function() resetBtn:Click() end
panel:SetScript("OnShow", Refresh)

-- ===== minimap arrow settings =====
SirusPingDB = SirusPingDB or {}
local arrowCheck = CreateFrame("CheckButton", "SirusPingArrowCheck", panel, "InterfaceOptionsCheckButtonTemplate")
arrowCheck:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -2, -6 - MAXKEYS * 26 - 36)
_G["SirusPingArrowCheckText"]:SetText(ru and "Стрелка на миникарте (направление на пинг)" or "Minimap arrow (direction of the ping)")
arrowCheck:SetScript("OnClick", function(self) SirusPingDB.arrow = self:GetChecked() and true or false end)

local function MakeSlider(name, text, minv, maxv, step, key, default, anchor)
  local sl = CreateFrame("Slider", name, panel, "OptionsSliderTemplate")
  sl:SetWidth(220); sl:SetMinMaxValues(minv, maxv); sl:SetValueStep(step)
  sl:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 6, -26)
  _G[name .. "Low"]:SetText(tostring(minv)); _G[name .. "High"]:SetText(tostring(maxv))
  sl.label = text; sl.key = key; sl.default = default
  sl:SetScript("OnValueChanged", function(self, v)
    if not self.loading then SirusPingDB[self.key] = v end
    _G[self:GetName() .. "Text"]:SetText(self.label .. ": " .. string.format("%.2f", v))
  end)
  return sl
end
local rSlider = MakeSlider("SirusPingArrowRadius", ru and "Расстояние от центра (доля)" or "Distance from centre", 0.4, 1.0, 0.01, "arrowR", 0.70, arrowCheck)
local sSlider = MakeSlider("SirusPingArrowSize", ru and "Размер стрелки" or "Arrow size", 10, 40, 1, "arrowSize", 18, rSlider)

local baseRefresh = panel.refresh
panel.refresh = function()
  baseRefresh()
  arrowCheck:SetChecked(SirusPingDB.arrow ~= false)
  local H = _G.SirusHUD
  local hud = (H and H.minimap and H.minimap.ring) or _G.SirusHUD_MinimapRing
  rSlider.loading, sSlider.loading = true, true
  rSlider:SetValue(SirusPingDB.arrowR or (hud and 0.63 or 0.88))
  sSlider:SetValue(SirusPingDB.arrowSize or sSlider.default)
  rSlider.loading, sSlider.loading = false, false
end
panel:SetScript("OnShow", panel.refresh)

if InterfaceOptions_AddCategory then InterfaceOptions_AddCategory(panel) end
