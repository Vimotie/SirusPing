-- Blue arrow on the minimap ring pointing towards the place a ping came from.
-- Parented to the ring frame (SirusHUD_MinimapRing if present, else Minimap) so it follows the ring's size/scale/position.
SirusPingDB = SirusPingDB or {}
SirusPing = SirusPing or {}
local TEX = "Interface\\AddOns\\SirusPing\\Textures\\"
local MAPS = SirusPing_Maps or {}
local function opt(k, d) local v = SirusPingDB[k]; if v == nil then return d end return v end

-- ===== positions =====
local lastPos = {}
local function PlayerPos()
  if WorldMapFrame and WorldMapFrame:IsShown() then return lastPos.m, lastPos.x, lastPos.y end
  SetMapToCurrentZone()
  local x, y = GetPlayerMapPosition("player")
  local m = GetCurrentMapAreaID()
  lastPos.m, lastPos.x, lastPos.y = m, x, y
  return m, x, y
end

local function GroupToken(unit)
  if UnitIsUnit(unit, "player") then return "player" end
  for i = 1, GetNumRaidMembers() do
    local t = "raid" .. i; if UnitIsUnit(unit, t) then return t end
  end
  for i = 1, GetNumPartyMembers() do
    local t = "party" .. i; if UnitIsUnit(unit, t) then return t end
  end
end

-- horizontal bearing estimate (yards east/north, ~20 yd) from the unit's nameplate position on screen,
-- assuming the camera looks along the player's facing (camera behind the character)
local function EstimateShift(plate)
  local cx = plate.GetCenter and plate:GetCenter()
  if not cx then return end
  local px = cx * plate:GetEffectiveScale()
  local W = GetScreenWidth() * UIParent:GetEffectiveScale()
  if not W or W <= 0 then return end
  local u = (px - W / 2) / (W / 2)
  if u < -1.2 or u > 1.2 then return end
  local fov = opt("arrowFov", nil)
  if not fov then
    local d = GetCameraFOVDefaults and GetCameraFOVDefaults()
    fov = (type(d) == "number" and d > 30 and d < 150) and d or 90
  end
  local rel = math.atan(u * math.tan(math.rad(fov) / 2))
  local h = (GetPlayerFacing() or 0) - rel -- counter-clockwise heading, 0 = north
  local D = 20
  return -math.sin(h) * D, math.cos(h) * D
end

-- map, x, y of a unit: exact for group members; otherwise the player's position moved ~20 yd towards the unit
-- (estimated from where its nameplate is on screen), or just the player's position when no estimate is possible
function SirusPing.Locate(unit)
  local m, x, y = PlayerPos()
  if not m or not MAPS[m] or (x == 0 and y == 0) then return end
  local tok = GroupToken(unit)
  if tok == "player" then return m, x, y end
  if tok and not (WorldMapFrame and WorldMapFrame:IsShown()) then
    local ux, uy = GetPlayerMapPosition(tok)
    if ux and (ux ~= 0 or uy ~= 0) then return m, ux, uy end
  end
  if opt("arrowEst", true) and SirusPing.FindPlate then
    local plate = SirusPing.FindPlate(UnitGUID(unit))
    if plate then
      local dE, dN = EstimateShift(plate)
      local d = MAPS[m]
      if dE then
        x = x + dE / math.abs(d[1] - d[2])
        y = y - dN / math.abs(d[3] - d[4])
      end
    end
  end
  return m, math.min(1, math.max(0, x)), math.min(1, math.max(0, y))
end

local function Offset(m1, x1, y1, m2, x2, y2) -- (east, south) yards of point 2 from point 1
  if not m1 or m1 ~= m2 then return end
  local d = MAPS[m1]; if not d then return end
  return (x2 - x1) * math.abs(d[1] - d[2]), (y2 - y1) * math.abs(d[3] - d[4])
end

-- ===== ring reference =====
local function Ring()
  local H = _G.SirusHUD
  local r = (H and H.minimap and H.minimap.ring) or _G.SirusHUD_MinimapRing
  if r and r.GetWidth and r:IsShown() and (r:GetWidth() or 0) > 0 then return r, true end -- SirusHUD ring if installed and visible
  return Minimap, false -- otherwise the standard game minimap
end

-- rotate a square texture so a glyph pointing up points towards angle th (radians, clockwise from up)
local function RotateTex(tex, th)
  local c, s = math.cos(th), math.sin(th)
  local function g(dx, dy) return 0.5 + (dx * c - dy * s), 0.5 - (dx * s + dy * c) end
  local ULx, ULy = g(-0.5, 0.5)
  local LLx, LLy = g(-0.5, -0.5)
  local URx, URy = g(0.5, 0.5)
  local LRx, LRy = g(0.5, -0.5)
  tex:SetTexCoord(ULx, ULy, LLx, LLy, URx, URy, LRx, LRy)
end

-- ===== arrows =====
local arrows, count = {}, 0
local testUntil = 0
function SirusPing.TestArrow(sec) testUntil = GetTime() + (sec or 12) end

local function MakeArrow(ring)
  count = count + 1
  local a = CreateFrame("Frame", "SirusPingArrow" .. count, ring)
  a:SetFrameLevel(ring:GetFrameLevel() + 6)
  a.tex = a:CreateTexture(nil, "OVERLAY"); a.tex:SetAllPoints(); a.tex:SetTexture(TEX .. "arrow")
  a:Hide()
  return a
end

-- ring radius at which the arrow centre sits
local function ArrowRadius(ring, isHud, size)
  local half = ring:GetWidth() / 2
  local r = opt("arrowR", nil)
  if r then return half * r end
  if isHud then return half * 0.7305 - size / 2 - 1 end -- inside the hole of the SirusHUD ring (inner edge = 0.7305 * D/2)
  return half * 0.88
end

local function PutArrow(key, ring, isHud, th, alpha)
  local a = arrows[key]
  if not a then a = MakeArrow(ring); arrows[key] = a end
  if a:GetParent() ~= ring then a:SetParent(ring); a:SetFrameLevel(ring:GetFrameLevel() + 6) end
  local size = opt("arrowSize", 18)
  local R = ArrowRadius(ring, isHud, size)
  a:SetWidth(size); a:SetHeight(size)
  a:ClearAllPoints(); a:SetPoint("CENTER", ring, "CENTER", R * math.sin(th), R * math.cos(th))
  RotateTex(a.tex, th)
  a:SetAlpha(alpha)
  a.seen = true; a:Show()
end

local acc = 0
local upd = CreateFrame("Frame")
upd:SetScript("OnUpdate", function(_, dt)
  acc = acc + dt; if acc < 0.05 then return end; acc = 0
  for _, a in pairs(arrows) do a.seen = false end
  local now = GetTime()
  if opt("arrow", true) then
    local ring, isHud = Ring()
    if now < testUntil then
      PutArrow("__test", ring, isHud, (now * 0.8) % (2 * math.pi), 1)
    end
    local pings = SirusPing.GetPings and SirusPing.GetPings()
    if pings and next(pings) then
      local got, m, x, y, rot, cf, sf
      for s, p in pairs(pings) do
        if p.loc and now < p.exp then
          if not got then
            got = true
            m, x, y = PlayerPos()
            rot = (GetCVar("rotateMinimap") == "1")
            local f = GetPlayerFacing() or 0
            cf, sf = math.cos(f), math.sin(f)
          end
          local e, so = Offset(m, x, y, p.loc[1], p.loc[2], p.loc[3])
          if e and math.sqrt(e * e + so * so) >= 2 then
            local ex, ny = e, -so
            if rot then ex, ny = ex * cf + ny * sf, -ex * sf + ny * cf end
            PutArrow(s, ring, isHud, math.atan2(ex, ny), math.min(1, math.max(0, (p.exp - now) / 0.8)))
          end
        end
      end
    end
  end
  for _, a in pairs(arrows) do if not a.seen then a:Hide() end end
end)

function SirusPing.ArrowDebug()
  local pings = SirusPing.GetPings and SirusPing.GetPings()
  local m, x, y = PlayerPos()
  local f = GetPlayerFacing() or 0
  print(string.format("|cff55aaffSirusPing|r me: map %s %.4f %.4f facing %.0f deg, rotateMinimap=%s", tostring(m), x or 0, y or 0, math.deg(f), tostring(GetCVar("rotateMinimap"))))
  if not pings or not next(pings) then print("  no pings"); return end
  for s, p in pairs(pings) do
    if p.loc then
      local e, so = Offset(m, x, y, p.loc[1], p.loc[2], p.loc[3])
      if e then
        local bearing = math.deg(math.atan2(e, -so)) % 360
        print(string.format("  %s: loc map %d %.4f %.4f | east %.0f north %.0f yd | dist %.0f | bearing from north %.0f deg (cw)", s, p.loc[1], p.loc[2], p.loc[3], e, -so, math.sqrt(e * e + so * so), bearing))
      else
        print("  " .. s .. ": different map or no data")
      end
    else
      print("  " .. s .. ": no location")
    end
  end
end
