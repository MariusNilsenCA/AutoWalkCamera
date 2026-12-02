-- Settings that are changed while the character autowalks.
-- The old values are saved and put back when autowalk ends.
-- A setting with an "option" can be switched on or off with a chat command.
local SETTINGS = {
  { name = "GamepadCameraFollowOnStick", on = "1" },                  -- follow camera
  { name = "GamePadTankTurnSpeed",       on = "1", option = "tank" }, -- tank controls (/awcam tank)
  { name = "GamePadRunThreshold",        on = "0" },                  -- always run, never walk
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
  if UnitAffectingCombat("player") then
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

local function Help()
  print("AutoWalkCamera commands:")
  print("  /awcam            show the state, the current values and the saved values")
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
  if cmd == "help" or cmd == "?" then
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
    db.tank = now
    for _, s in ipairs(SETTINGS) do
      if s.option == "tank" then ApplyLive(s) end
    end
    print("AutoWalkCamera: tank controls during autowalk:", now and "ON" or "OFF")
  elseif cmd == "axes" then
    print("Push the left stick now, for 4 seconds.")
    C_Timer.After(4, function()
      local id = C_GamePad.GetActiveDeviceID()
      local s = id and C_GamePad.GetDeviceMappedState(id)
      if not (s and s.axes) then print("no axes") return end
      for i, v in pairs(s.axes) do print("axis", i, v) end
    end)
  elseif cmd ~= "" then
    print("AutoWalkCamera: unknown command '" .. cmd .. "'.")
    Help()
  else
    print("AutoWalkCamera: active", active,
          "| tank option", (db and db.tank ~= false) and "ON" or "OFF")
    for _, s in ipairs(SETTINGS) do
      print(" ", s.name, GetCVar(s.name), "saved", db and db.saved and db.saved[s.name])
    end
    print("Type /awcam help for all commands.")
  end
end
