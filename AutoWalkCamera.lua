-- Settings that are changed while the character autowalks.
-- The old values are saved and put back when autowalk ends.
-- Each "option" can be switched on or off in the settings window (/awcam).
local SETTINGS = {
  { name = "GamepadCameraFollowOnStick", on = "1", option = "follow" }, -- follow camera
  { name = "GamePadTankTurnSpeed",       on = "1", option = "tank" },   -- tank controls
  { name = "GamePadRunThreshold",        on = "0", option = "run" },    -- always run, never walk
}

local DEADZONE = 0.25         -- stick push below this value counts as "released"
local LEFT_X, LEFT_Y = 1, 2   -- axis numbers of the left stick (check with /awcam axes)
local ENTER_DELAY = 0.3       -- seconds of autowalk before the settings change
local EXIT_DELAY = 0.3        -- seconds of stop before the settings are restored

local db
local active = false
local enterT, exitT = 0, 0
local debug = false

local function Log(...)
  if debug then print("AutoWalkCamera:", ...) end
end

-- Returns false if the game refused the change (some settings are locked in combat).
local function SetCVarSafe(name, v)
  local ok, res = pcall(SetCVar, name, v)
  return ok and res ~= false
end

-- An optional setting is on unless the user switched it off.
local function Wanted(s)
  if s.option and db then return db[s.option] ~= false end
  return true
end

-- Values the game refused stay saved and are tried again when combat ends.
local function RestoreSaved()
  if db and db.saved then
    local left = nil
    for name, v in pairs(db.saved) do
      if not SetCVarSafe(name, v) then
        left = left or {}
        left[name] = v
      end
    end
    db.saved = left
  end
end

local function Enter()
  if active then return end
  active = true
  enterT = 0
  if db then db.saved = {} end
  for _, s in ipairs(SETTINGS) do
    if Wanted(s) then
      local old = GetCVar(s.name)
      if db and old ~= nil then db.saved[s.name] = old end
      SetCVarSafe(s.name, s.on)
      Log("ON", s.name, "saved", old)
    end
  end
end

local function Leave()
  if not active then return end
  active = false
  exitT = 0
  RestoreSaved()
  Log("OFF, old values restored")
end

-- Apply a changed option at once if autowalk mode is active now.
local function ApplyLive(s)
  if not (active and db and db.saved) then return end
  if Wanted(s) then
    if db.saved[s.name] == nil then db.saved[s.name] = GetCVar(s.name) end
    SetCVarSafe(s.name, s.on)
  elseif db.saved[s.name] ~= nil then
    SetCVarSafe(s.name, db.saved[s.name])
    db.saved[s.name] = nil
  end
end

local function StickAxes()
  if not (C_GamePad and C_GamePad.GetActiveDeviceID) then return 0, 0 end
  local id = C_GamePad.GetActiveDeviceID()
  if not id then return 0, 0 end
  local s = C_GamePad.GetDeviceMappedState(id)
  local a = s and s.axes
  if not a then return 0, 0 end
  local x, y = a[LEFT_X] or 0, a[LEFT_Y] or 0
  if issecretvalue and (issecretvalue(x) or issecretvalue(y)) then return 0, 0 end
  return x, y
end

local RegisterOptionsPanel  -- defined in the Settings section below

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_REGEN_DISABLED")  -- entering combat
f:RegisterEvent("PLAYER_REGEN_ENABLED")   -- leaving combat
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "PLAYER_REGEN_DISABLED" then
    -- Combat starts: end autowalk mode now. This event comes just before
    -- the game locks settings, so the old values can still be put back.
    enterT = 0
    Leave()
  elseif event == "PLAYER_REGEN_ENABLED" then
    -- Combat ends: put back any value the game refused during combat.
    if not active then RestoreSaved() end
  elseif event == "ADDON_LOADED" and arg1 == "AutoWalkCamera" then
    AutoWalkCameraDB = AutoWalkCameraDB or {}
    db = AutoWalkCameraDB
    RegisterOptionsPanel()
  elseif event == "PLAYER_LOGIN" and db then
    -- A reload during autowalk: put the old values back
    RestoreSaved()
    -- Old version of this addon saved one value in db.previous
    if db.previous then
      SetCVarSafe("GamepadCameraFollowOnStick", db.previous)
      db.previous = nil
    end
  end
end)

f:SetScript("OnUpdate", function(_, elapsed)
  -- No autowalk mode in combat: end it and do not start it.
  -- Also not when the addon is turned off in the settings.
  if UnitAffectingCombat("player") or (db and db.enabled == false) then
    enterT, exitT = 0, 0
    if active then Leave() end
    return
  end

  -- The speed can be a "secret" value that addons cannot compare.
  -- Then end autowalk mode and wait until the speed is readable again.
  local speed = GetUnitSpeed("player")
  if issecretvalue and issecretvalue(speed) then
    enterT, exitT = 0, 0
    if active then Leave() end
    return
  end
  local moving = speed > 0 and not UnitOnTaxi("player")

  local x, y = StickAxes()
  local pushedAny = math.sqrt(x * x + y * y) > DEADZONE
  local pushedVertical = math.abs(y) > DEADZONE

  -- Start: the character moves and the stick is released.
  -- Stay: the character moves and the stick is not pushed forward or back.
  -- (With tank controls, left and right on the stick turn the character,
  -- so they do not end it.)
  local enterOK = moving and not pushedAny
  local keep = moving and not pushedVertical

  if active then
    if keep then
      exitT = 0
    else
      exitT = exitT + elapsed
      if exitT >= EXIT_DELAY then Leave() end
    end
  else
    if enterOK then
      enterT = enterT + elapsed
      if enterT >= ENTER_DELAY then Enter() end
    else
      enterT = 0
    end
  end
end)

---------------------------------------------------------------------------
-- Settings window
---------------------------------------------------------------------------

-- All options are on unless switched off (nil counts as on).
local function IsOn(key) return not db or db[key] ~= false end

local OPTIONS = {
  { key = "enabled", label = "Enable AutoWalkCamera",
    tip = "Change the settings below while your character autowalks. Off: the addon does nothing." },
  { header = "While autowalking" },
  { key = "follow", parent = "enabled", label = "Follow camera",
    tip = "The camera follows behind your character (GamepadCameraFollowOnStick)." },
  { key = "tank", parent = "enabled", label = "Tank controls",
    tip = "Left and right on the stick turn the character (GamePadTankTurnSpeed)." },
  { key = "run", parent = "enabled", label = "Always run",
    tip = "Never walk, always run (GamePadRunThreshold)." },
}

-- Saves one option and applies it at once.
local function SetOption(key, value)
  if not db then return end
  db[key] = value
  if key == "enabled" then
    if not value then enterT = 0; Leave() end
    return
  end
  for _, s in ipairs(SETTINGS) do
    if s.option == key then ApplyLive(s) end
  end
end

-- Puts the checkboxes in "parent". Returns the height used.
local function BuildOptions(parent, x, y)
  local boxes = {}
  local startY = y

  local function Refresh()
    for _, b in ipairs(boxes) do
      b:SetChecked(IsOn(b.opt.key))
      local on = not b.opt.parent or IsOn(b.opt.parent)
      b:SetEnabled(on and true or false)
      if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(0.5, 0.5, 0.5) end
    end
  end

  for _, o in ipairs(OPTIONS) do
    if o.header then
      if y ~= startY then y = y - 8 end
      local h = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
      h:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
      h:SetText(o.header)
      y = y - 20
    else
      local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
      cb:SetSize(26, 26)
      cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x + (o.parent and 22 or 0), y)
      if cb.Text then cb.Text:SetText("") end
      cb.opt = o
      cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
      cb.label:SetText(o.label)
      cb:SetScript("OnClick", function(self)
        SetOption(o.key, self:GetChecked() and true or false)
        Refresh()
      end)
      cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(o.label, 1, 1, 1)
        GameTooltip:AddLine(o.tip, nil, nil, nil, true)
        GameTooltip:Show()
      end)
      cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
      boxes[#boxes + 1] = cb
      y = y - 26
    end
  end

  local reset = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  reset:SetSize(140, 22)
  reset:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 10)
  reset:SetText("Reset to defaults")
  reset:SetScript("OnClick", function()
    for _, o in ipairs(OPTIONS) do
      if o.key then SetOption(o.key, true) end
    end
    Refresh()
  end)
  y = y - 42

  parent:HookScript("OnShow", Refresh)
  Refresh()
  return startY - y
end

-- A panel in the game's Options > AddOns list.
RegisterOptionsPanel = function()
  local panel = CreateFrame("Frame")
  panel.name = "AutoWalkCamera"
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("AutoWalkCamera")
  BuildOptions(panel, 16, -48)
  local ok = pcall(function()
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
      local cat = Settings.RegisterCanvasLayoutCategory(panel, "AutoWalkCamera")
      Settings.RegisterAddOnCategory(cat)
    elseif InterfaceOptions_AddCategory then
      InterfaceOptions_AddCategory(panel)
    end
  end)
  if not ok then panel:Hide() end
end

-- A small window of its own, opened with /awcam.
local win
local function ToggleWindow()
  if not win then
    win = CreateFrame("Frame", "AutoWalkCameraOptions", UIParent,
      BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetFrameStrata("DIALOG")
    win:SetPoint("CENTER")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    if win.SetBackdrop then
      win:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
      })
    else
      local bg = win:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints()
      bg:SetColorTexture(0, 0, 0, 0.85)
    end

    local title = win:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("AutoWalkCamera")

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    local h = BuildOptions(win, 22, -46)
    win:SetSize(290, 46 + h + 12)
    tinsert(UISpecialFrames, "AutoWalkCameraOptions")  -- closes with Escape
    win:Show()
    return
  end
  win:SetShown(not win:IsShown())
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function Help()
  print("AutoWalkCamera commands:")
  print("  /awcam            open the settings window")
  print("  /awcam status     show the state, the current values and the saved values")
  print("  /awcam help       show this list")
  print("  /awcam tank       switch tank controls during autowalk on or off")
  print("  /awcam tank on    turn tank controls on")
  print("  /awcam tank off   turn tank controls off")
  print("  /awcam debug      switch debug messages on or off")
  print("  /awcam axes       show the stick axis numbers (push the left stick for 4 seconds)")
end

SLASH_AWCAM1 = "/awcam"
SlashCmdList["AWCAM"] = function(msg)
  local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
  if cmd == "" or cmd == "config" or cmd == "options" then
    ToggleWindow()
  elseif cmd == "help" or cmd == "?" then
    Help()
  elseif cmd == "debug" then
    debug = not debug
    print("AutoWalkCamera debug:", debug)
  elseif cmd == "tank" then
    if not db then return end
    local now = db.tank ~= false
    if arg == "on" then now = true
    elseif arg == "off" then now = false
    else now = not now end
    SetOption("tank", now)
    print("AutoWalkCamera: tank controls during autowalk:", now and "ON" or "OFF")
  elseif cmd == "axes" then
    print("Push the left stick now, for 4 seconds.")
    C_Timer.After(4, function()
      local id = C_GamePad.GetActiveDeviceID()
      local s = id and C_GamePad.GetDeviceMappedState(id)
      if not (s and s.axes) then print("no axes") return end
      for i, v in pairs(s.axes) do print("axis", i, v) end
    end)
  elseif cmd ~= "status" then
    print("AutoWalkCamera: unknown command '" .. cmd .. "'.")
    Help()
  else
    print("AutoWalkCamera: enabled", IsOn("enabled") and "ON" or "OFF", "| active", active)
    print("  follow", IsOn("follow") and "ON" or "OFF", "| tank", IsOn("tank") and "ON" or "OFF",
          "| always run", IsOn("run") and "ON" or "OFF")
    for _, s in ipairs(SETTINGS) do
      print(" ", s.name, GetCVar(s.name), "saved", db and db.saved and db.saved[s.name])
    end
    print("Type /awcam help for all commands.")
  end
end
