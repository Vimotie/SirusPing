-- Unit-anchored pings: the marker follows the unit's nameplate; shared with party/raid.
SirusPingDB = SirusPingDB or {}
SirusPing = SirusPing or {}
local TEX = "Interface\\AddOns\\SirusPing\\Textures\\"
local PREFIX, LIFE, MINGAP = "SIRUSPING", SirusPing.LIFE or 8, 0.5
local ru = (GetLocale() == "ruRU")

local function opt(k) if SirusPingDB[k] == nil then return true end return SirusPingDB[k] end
local function say(s) print("|cff55aaffSirusPing|r: " .. s) end
local function Me() return UnitName("player") end

local pings, lastRecv, lastSend = {}, {}, 0

local function FindPlate(guid)
  local list = C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates()
  if not list then return end
  for i = 1, #list do
    local pl = list[i]
    local tok = pl.namePlateUnitToken or (pl.UnitFrame and pl.UnitFrame.unit)
    if tok and UnitGUID(tok) == guid then return pl, tok end
  end
end


-- badge at the top of the screen: shown while the unit has no nameplate (too far / out of sight)
SirusPing.FindPlate = FindPlate

local badgeCount = 0
local function MakeBadge()
  badgeCount = badgeCount + 1
  local f = CreateFrame("Frame", "SirusPingBadge" .. badgeCount, UIParent)
  f:SetFrameStrata("HIGH"); f:SetWidth(210); f:SetHeight(40); f:Hide()
  f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(0, 0, 0, 0.7)
  f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetWidth(30); f.icon:SetHeight(30); f.icon:SetPoint("LEFT", f, "LEFT", 6, 0)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.text:SetPoint("LEFT", f.icon, "RIGHT", 6, 0); f.text:SetPoint("RIGHT", f, "RIGHT", -6, 0); f.text:SetJustifyH("LEFT")
  return f
end

local function Remove(s)
  local p = pings[s]; if not p then return end
  if p.marker then p.marker:Hide() end
  if p.badge then p.badge:Hide() end
  pings[s] = nil
end

local function AddUnit(sender, idx, guid, name, loc)
  local p = pings[sender]; if not p then p = {}; pings[sender] = p end
  p.idx, p.guid, p.name, p.exp = idx, guid, name, GetTime() + LIFE
  p.plate, p.tok, p.loc = nil, nil, loc
  if not p.marker then p.marker = SirusPing.NewMarker() end
  p.marker:Hide(); p.marker:ClearAllPoints()
  SirusPing.StartMarker(p.marker, SirusPing.ITEMS[idx])
  p.marker:Hide() -- shown by the update loop once a plate is found
  local it = SirusPing.ITEMS[idx]
  if not p.badge then p.badge = MakeBadge() end
  p.badge.icon:SetTexture(TEX .. it.icon)
  p.badge:SetBackdropBorderColor(it.c[1], it.c[2], it.c[3], 1)
  p.badge.text:SetText(it.label .. (name ~= "" and (": " .. name) or ""))
  p.badge:Hide()
end

local acc = 0
local upd = CreateFrame("Frame")
upd:SetScript("OnUpdate", function(_, dt)
  acc = acc + dt; if acc < 0.1 then return end; acc = 0
  local now, n = GetTime(), 0
  for s, p in pairs(pings) do
    if now >= p.exp then
      Remove(s)
    else
      local pl, tok = FindPlate(p.guid)
      if pl and p.marker.t < LIFE then
        if p.plate ~= pl then
          p.marker:ClearAllPoints(); p.marker:SetPoint("BOTTOM", pl, "TOP", 0, 6)
          p.plate, p.tok = pl, tok
        end
        if not p.marker:IsShown() then p.marker:Show() end
        p.badge:Hide()
      else
        p.plate, p.tok = nil, nil; p.marker:Hide()
        n = n + 1
        p.badge:ClearAllPoints(); p.badge:SetPoint("TOP", UIParent, "TOP", 0, -110 - (n - 1) * 46)
        p.badge:SetAlpha(math.max(0, math.min(1, (p.exp - now) / 0.8)))
        p.badge:Show()
      end
    end
  end
end)

function SirusPing.GetPings() return pings end -- [senderName] = { idx, guid, name, exp, marker, badge, plate }

local function Channel()
  if GetNumRaidMembers() > 0 then return "RAID" end
  if GetNumPartyMembers() > 0 then return "PARTY" end
end

local function Clean(name) return string.sub((string.gsub(name or "", "[;|%c]", "")), 1, 40) end

function SirusPing.PlaceOnUnit(item, guid, name, loc)
  local idx
  for i, it in ipairs(SirusPing.ITEMS) do if it == item then idx = i end end
  if not idx then return end
  name = Clean(name)
  AddUnit(Me(), idx, guid, name, loc)
  PlaySound("MapPing")
  local ch = Channel()
  if ch and opt("share") and GetTime() - lastSend >= MINGAP then
    lastSend = GetTime()
    SendAddonMessage(PREFIX, string.format("4;%d;%d;%.4f;%.4f;%s;%s", idx, loc and loc[1] or 0, loc and loc[2] or 0, loc and loc[3] or 0, guid, name), ch)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "NAME_PLATE_UNIT_REMOVED" then
    for _, p in pairs(pings) do
      if p.tok == a1 then p.plate, p.tok = nil, nil; p.marker:Hide() end
    end
    return
  end
  local prefix, msg, channel, sender = a1, a2, a3, a4
  if prefix ~= PREFIX or sender == Me() or not opt("share") then return end
  if channel ~= "PARTY" and channel ~= "RAID" then return end
  local now = GetTime()
  if lastRecv[sender] and now - lastRecv[sender] < MINGAP then return end
  local i, m, x, y, guid, name = string.match(msg or "", "^4;(%d);(%d+);(%d%.?%d*);(%d%.?%d*);([%w%-]+);(.*)$")
  i, m, x, y = tonumber(i), tonumber(m), tonumber(x), tonumber(y)
  if not i or not SirusPing.ITEMS[i] or not guid or #guid > 40 or not m or not x or not y then return end
  local loc
  if m > 0 and SirusPing_Maps and SirusPing_Maps[m] and x >= 0 and x <= 1 and y >= 0 and y <= 1 then loc = { m, x, y } end
  name = Clean(name)
  lastRecv[sender] = now
  AddUnit(sender, i, guid, name, loc)
  PlaySound("MapPing")
  say(sender .. ": " .. SirusPing.ITEMS[i].label .. (name ~= "" and (" — " .. name) or ""))
end)

SLASH_SIRUSPING1 = "/sping"
SlashCmdList["SIRUSPING"] = function(msg)
  msg = string.lower(msg or "")
  if msg == "share" then
    SirusPingDB.share = not opt("share"); say("share: " .. (opt("share") and "on" or "off"))
  elseif msg == "plates" then
    SetCVar("nameplateShowEnemies", 1); SetCVar("nameplateShowFriends", 1)
    pcall(SetCVar, "nameplateMaxDistance", 200)
    say(ru and "Плашки включены." or "Nameplates enabled.")
  elseif msg == "arrowdebug" then
    if SirusPing.ArrowDebug then SirusPing.ArrowDebug() end
  elseif msg == "est" then
    SirusPingDB.arrowEst = not (SirusPingDB.arrowEst ~= false)
    say("arrow estimate: " .. ((SirusPingDB.arrowEst ~= false) and "on" or "off"))
  elseif string.match(msg, "^fov %d+$") then
    SirusPingDB.arrowFov = tonumber(string.match(msg, "%d+"))
    say("fov: " .. SirusPingDB.arrowFov)
  elseif msg == "arrowtest" then
    if SirusPing.TestArrow then SirusPing.TestArrow(15) end
    say(ru and "Тестовая стрелка на 15 секунд." or "Test arrow for 15 seconds.")
  elseif msg == "clear" then
    for s in pairs(pings) do Remove(s) end
  else
    say("/sping share | plates | arrowtest | arrowdebug | est | fov N | clear")
  end
end
