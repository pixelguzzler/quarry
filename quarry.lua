-- chunk_quarry.lua (CC:Tweaked Turtle)
-- Mines a 16x16 chunk as vertical columns down to a given depth.
-- Start at a *corner* of the chunk, facing INTO the chunk.
-- Put an "ore chest" directly BEHIND the turtle at the start position.
--
-- Behavior:
--  - Keeps ores/valuables (vanilla + modded)
--  - Immediately drops junk blocks (downwards) as it mines
--  - Returns to start to deposit ores when inventory gets tight
--  - Returns to start and STOPS before it runs out of fuel
--
-- Run:
--   chunk_quarry <depth>
-- Example:
--   chunk_quarry 64

local CHUNK = 16
local DEPOSIT_SLOT_THRESHOLD = 14
local FUEL_BUFFER = 100
local DROP_JUNK_DOWN = true

local depth = tonumber(({ ... })[1] or "")
if not depth or depth < 1 then
  print("Usage: chunk_quarry <depth>")
  print("Example: chunk_quarry 64")
  return
end

-- State (relative to start)
local pos = { x = 0, y = 0, z = 0 }
local dir = 0 -- 0=+x, 1=+z, 2=-x, 3=-z

-------------------------
-- Item classification
-------------------------

-- Keep any item whose id contains one of these substrings.
-- This catches most modded metals/gems (osmium, tin, lead, uranium, etc.)
local KEEP_NAME_SUBSTRINGS = {
  -- vanilla valuables
  "diamond", "emerald", "lapis", "redstone", "quartz", "ancient_debris", "netherite", "coal",
  "raw_iron", "raw_gold", "raw_copper", "amethyst",

  -- broad modded patterns
  "ore",        -- "*_ore", "poor_ore", etc.
  "raw_",       -- "raw_osmium", "raw_tin", etc.
  "ingot",      -- "osmium_ingot", etc.
  "nugget",
  "dust",
  "gem",
  "crystal",
  "shard",
  "clump",      -- Mekanism clumps
  "dirty_",     -- Mekanism dirty dust
  "fragment",
  "piece",

  -- common modded material names (explicit catches)
  "osmium", "tin", "lead", "silver", "nickel", "aluminum", "aluminium",
  "uranium", "plutonium", "thorium",
  "zinc", "copper", "iron", "gold",
  "cobalt", "ardite", "tungsten", "wolfram",
  "iridium", "platinum", "mithril", "adamantite",
  "sulfur", "saltpeter", "niter", "apatite", "fluorite",
  "certus", "fluix", -- AE2
}

local function isKeptItem(name)
  if not name then return false end
  for _, s in ipairs(KEEP_NAME_SUBSTRINGS) do
    if string.find(name, s) then return true end
  end
  return false
end

local function isFuelSlot(slot)
  local prev = turtle.getSelectedSlot()
  turtle.select(slot)
  local ok = turtle.refuel(0) -- test fuel without consuming
  turtle.select(prev)
  return ok
end

local function shouldDropAsJunk(slot, detail)
  -- Drop only if it's NOT valuable AND NOT fuel
  if not detail then return false end
  if isKeptItem(detail.name) then return false end
  if isFuelSlot(slot) then return false end
  return true
end

local function shouldDeposit(slot, detail)
  -- Deposit only valuables, but NEVER fuel
  if not detail then return false end
  if not isKeptItem(detail.name) then return false end
  if isFuelSlot(slot) then return false end
  return true
end

-------------------------
-- Fuel/movement
-------------------------
local function fuelLevel() return turtle.getFuelLevel() end
local function manhattanToHome()
  return math.abs(pos.x) + math.abs(pos.y) + math.abs(pos.z)
end
local function ensureFuelForReturnOrStop()
  local f = fuelLevel()
  if f == "unlimited" then return true end
  local need = manhattanToHome() + FUEL_BUFFER
  if f < need then
    print("Low fuel (" .. f .. "). Returning home and stopping (need >= " .. need .. ").")
    return false
  end
  return true
end

local function digForward()
  while turtle.detect() do
    if not turtle.dig() then turtle.attack(); sleep(0.1) end
  end
end
local function digDown()
  while turtle.detectDown() do
    if not turtle.digDown() then
      turtle.attackDown()
      sleep(0.1)
      break
    end
  end
end
local function digUp()
  while turtle.detectUp() do
    if not turtle.digUp() then turtle.attackUp(); sleep(0.1) end
  end
end

local function forward()
  digForward()
  while not turtle.forward() do
    turtle.attack()
    digForward()
    sleep(0.1)
  end
  if dir == 0 then pos.x = pos.x + 1
  elseif dir == 1 then pos.z = pos.z + 1
  elseif dir == 2 then pos.x = pos.x - 1
  elseif dir == 3 then pos.z = pos.z - 1 end
end

local function up()
  digUp()
  while not turtle.up() do
    turtle.attackUp()
    digUp()
    sleep(0.1)
  end
  pos.y = pos.y + 1
end

local function down()
  digDown()
  if turtle.detectDown() then
    return false -- likely bedrock/unbreakable
  end
  while not turtle.down() do
    turtle.attackDown()
    digDown()
    if turtle.detectDown() then return false end
    sleep(0.1)
  end
  pos.y = pos.y - 1
  return true
end

local function turnLeft() turtle.turnLeft(); dir = (dir + 3) % 4 end
local function turnRight() turtle.turnRight(); dir = (dir + 1) % 4 end
local function turnTo(targetDir)
  targetDir = targetDir % 4
  local delta = (targetDir - dir) % 4
  if delta == 1 then turnRight()
  elseif delta == 2 then turnRight(); turnRight()
  elseif delta == 3 then turnLeft() end
end

-------------------------
-- Inventory
-------------------------
local function dropJunkInSlot(slot)
  turtle.select(slot)
  if DROP_JUNK_DOWN then turtle.dropDown() else turtle.drop() end
end

local function purgeJunkKeepOres()
  for i = 1, 16 do
    local d = turtle.getItemDetail(i)
    if d and shouldDropAsJunk(i, d) then
      turtle.select(i)
      if DROP_JUNK_DOWN then turtle.dropDown() else turtle.drop() end
    end
  end
  turtle.select(1)
end

local function keptSlotsCount()
  local used = 0
  for i = 1, 16 do
    local d = turtle.getItemDetail(i)
    if d and isKeptItem(d.name) then used = used + 1 end
  end
  return used
end

local function dumpKeptToChestBehind()
  -- At home (0,0,0) facing into chunk (dir=0). Chest is behind.
  turnTo(2)
  for i = 1, 16 do
    local d = turtle.getItemDetail(i)
    if d and shouldDeposit(i, d) then
      turtle.select(i)
      turtle.drop()
    end
  end
  turtle.select(1)
  turnTo(0)
end

-------------------------
-- Navigation
-------------------------
local function goTo(x, y, z)
  while pos.y < y do if not ensureFuelForReturnOrStop() then return false end; up() end
  while pos.y > y do
    if not ensureFuelForReturnOrStop() then return false end
    if not down() then
      digDown()
      if turtle.detectDown() then return false end
    end
  end

  if pos.x < x then turnTo(0); while pos.x < x do if not ensureFuelForReturnOrStop() then return false end; forward() end
  elseif pos.x > x then turnTo(2); while pos.x > x do if not ensureFuelForReturnOrStop() then return false end; forward() end end

  if pos.z < z then turnTo(1); while pos.z < z do if not ensureFuelForReturnOrStop() then return false end; forward() end
  elseif pos.z > z then turnTo(3); while pos.z > z do if not ensureFuelForReturnOrStop() then return false end; forward() end end

  return true
end

local function returnHomeAndDeposit()
  purgeJunkKeepOres()
  if not goTo(0, 0, 0) then return false end
  turnTo(0)
  dumpKeptToChestBehind()
  return true
end

-------------------------
-- Mining
-------------------------
local function mineColumn(maxDown)
  purgeJunkKeepOres()
  local stepsDown = 0

  while stepsDown < maxDown do
    if not ensureFuelForReturnOrStop() then return false end

    local ok = down()
    if not ok then break end
    stepsDown = stepsDown + 1

    purgeJunkKeepOres()

    if keptSlotsCount() >= DEPOSIT_SLOT_THRESHOLD then
      -- return to surface at this column
      for i = 1, stepsDown do if not ensureFuelForReturnOrStop() then return false end; up() end

      local saveX, saveZ = pos.x, pos.z
      if not returnHomeAndDeposit() then return false end
      if not goTo(saveX, 0, saveZ) then return false end
      turnTo(0)

      -- go back down to continue where we left off
      local target = stepsDown
      stepsDown = 0
      while stepsDown < target do
        if not ensureFuelForReturnOrStop() then return false end
        if not down() then break end
        stepsDown = stepsDown + 1
      end
    end
  end

  -- back to y=0
  for i = 1, stepsDown do if not ensureFuelForReturnOrStop() then return false end; up() end
  return true
end

-------------------------
-- Main: serpentine 16x16
-------------------------
print("Starting chunk quarry. Depth = " .. depth)
print("Keeps modded valuables too (osmium, etc). Chest behind start.")

purgeJunkKeepOres()

for z = 0, CHUNK - 1 do
  local xStart, xEnd, xStep
  if (z % 2) == 0 then xStart, xEnd, xStep = 0, CHUNK - 1, 1
  else xStart, xEnd, xStep = CHUNK - 1, 0, -1 end

  for x = xStart, xEnd, xStep do
    if not ensureFuelForReturnOrStop() then
      returnHomeAndDeposit()
      print("Stopped due to low fuel.")
      return
    end

    if not goTo(x, 0, z) then
      returnHomeAndDeposit()
      print("Navigation failed; stopped at home.")
      return
    end
    turnTo(0)

    if not mineColumn(depth) then
      returnHomeAndDeposit()
      print("Stopped due to low fuel while mining.")
      return
    end
  end

  if keptSlotsCount() > 0 then
    if not returnHomeAndDeposit() then
      print("Could not return home to deposit; stopped.")
      return
    end
  end
end

returnHomeAndDeposit()
print("Done. Chunk mined.")
