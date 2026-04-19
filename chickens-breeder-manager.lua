local SLEEP_DURATION = 0.05
local WAIT_USER_DURATION = 1

local breeder = peripheral.wrap("top")
local storage = peripheral.wrap("back")
local proxy = peripheral.wrap("front")

local turtleReader = nil
local storageReader = nil

-- Peripheral checks

if breeder == nil or not peripheral.hasType(breeder, "chickens:breeder") then
    error("Top peripheral is not a chickens:breeder.", 2)
end

if storage == nil or not peripheral.hasType(storage, "inventory") then
    error("Back peripheral is not of type \"inventory\".")
end

if proxy == nil or not peripheral.hasType(proxy, "inventory") then
    error("Front peripheral is not of type \"inventory\".")
end

local blockReaderCount = 0

for _, name in ipairs(peripheral.getNames()) do
    local p = peripheral.wrap(name)
    assert(p)
    if peripheral.hasType(p, "blockReader") then
        if p.getBlockName() == "computercraft:turtle_advanced" then
            turtleReader = p
        else
            storageReader = p
        end
        blockReaderCount = blockReaderCount + 1
    end
end

if blockReaderCount ~= 2 then
    error("Too many block readers attached to the network.")
end

if turtleReader == nil then
    error("turtle's block reader not found.")
end

if storageReader == nil then
    error("Storage's block reader not found.")
end

local breederName = peripheral.getName(breeder)
local storageName = peripheral.getName(storage)

-- Peripheral specific helper methods

---Break the chickens:breeder.
---@return boolean success
---@return string? errorMessage
function turtle.digBreeder() return turtle.digUp() end

---Place the chickens:breeder.
---@return boolean
function turtle.placeBreeder() return turtle.placeUp() end

---Pull an item from the chickens:breeder's inventory.
---@param count integer?
---@return boolean
function turtle.suckBreeder(count) return turtle.suckUp(count) end

---Push the current stack into the proxy's inventory.
---@param count integer?
---@return boolean success
---@return string? errorMessage
function turtle.dropProxy(count) return turtle.drop(count) end

---Pull an item from the proxy's inventory.
---@param count integer?
---@return boolean success
---@return string? errorMessage
function turtle.suckProxy(count) return turtle.suck(count) end

---Dump the current stack.
---@param count integer?
---@return boolean success
---@return string? errorMessage
function turtle.dropDump(count) return turtle.dropDown(count) end

-- Helper methods

local function dig(t, ...)
    for i = 1, select("#", ...) do
        if type(t) ~= "table" then return nil end
        t = t[select(i, ...)]
    end
    return t
end

---Size of the turtle's inventory.
---@return integer
function turtle.size() return 16 end

---List items in the turtle's inventory.
---@return table inventory
function turtle.list()
    local items = {}
    for slot = 1, turtle.size() do
        local item = turtle.getItemDetail(slot)
        if item then
            items[slot] = item
        end
    end
    return items
end

---Select an empty slot.
---@return integer? slot
function turtle.selectEmpty()
    for slot = 1, turtle.size() do
        local item = turtle.getItemDetail(slot)
        if item == nil then
            turtle.select(slot)
            return slot
        end
    end
end

---Push items from the turtle's inventory to another connected one.
---@param toName string
---@param fromSlot integer
---@param limit integer?
---@param toSlot integer?
function turtle.pushItems(toName, fromSlot, limit, toSlot)
    turtle.select(fromSlot)
    turtle.dropProxy(limit)
    proxy.pushItems(toName, 1, limit, toSlot)
end

-- NBT helpers with Advanced Peripherals Block Readers

---Get the item's NBT data at the given slot.
---@param slot integer?
---@return table? nbt
function turtle.getItemNbt(slot)
    if slot == nil then slot = turtle.getSelectedSlot() end

    local data = turtleReader.getBlockData()
    local nbtItems = dig(data, "Items")

    if nbtItems == nil then
        return nil
    end

    for _, item in pairs(nbtItems) do
        if item.Slot + 1 == slot then
            return item.tag
        end
    end
end

function turtle.iter()
    local data = turtleReader.getBlockData()
    local itemsNbt = dig(data, "Items") or {}

    local index = 0
    local count = 0

    for _ in pairs(itemsNbt) do
        count = count + 1
    end

    return function()
        if index < count then
            local elem = itemsNbt[index]
            index = index + 1

            local slot = elem.Slot + 1
            local item = {
                name = elem.id,
                count = elem.Count,
                nbt = elem.tag or {},
            }

            return slot, item
        end
    end
end

function storage.iter()
    local data = storageReader.getBlockData()
    local itemsNbt = dig(data, "Items")                                  -- vanilla
        or dig(data, "storageWrapper", "contents", "inventory", "Items") -- Sophisticated Storage
        or {}

    local index = 0
    local count = 0

    for _ in pairs(itemsNbt) do
        count = count + 1
    end

    return function()
        if index < count then
            local elem = itemsNbt[index]
            index = index + 1

            local slot = elem.Slot + 1
            local item = {
                name = elem.id,
                count = elem.Count,
                nbt = elem.tag or {},
            }

            return slot, item
        end
    end
end

-- Program

local function reset()
    turtle.digBreeder()
    turtle.placeBreeder()

    for slot, _ in pairs(turtle.list()) do
        turtle.pushItems(storageName, slot)
    end

    turtle.select(1)
end

local function hasOutput()
    local items = breeder.list()
    return items[4] ~= nil or items[5] ~= nil or items[6] ~= nil
end

---Gets the seeds slot from the storage's inventory.
---@return integer? slot
local function getSeedsSlot()
    for slot, item in pairs(storage.list()) do
        if item.name == "minecraft:wheat_seeds" then
            return slot
        end
    end
end

---Wait for seeds in the storage's inventory.
---@return integer slot
local function waitGetSeedsSlot()
    local seedsSlot = nil
    local isWaiting = false

    while seedsSlot == nil do
        seedsSlot = getSeedsSlot()
        if seedsSlot == nil and not isWaiting then
            print("No seeds are available, waiting for supply...")
            isWaiting = true
        end
        sleep(WAIT_USER_DURATION)
    end

    return seedsSlot
end

local function breed(count, maxedCount, isMaxed)
    if not maxedCount then maxedCount = 0 end
    if not isMaxed then isMaxed = false end

    while true do
        while not hasOutput() do sleep(SLEEP_DURATION) end

        if isMaxed then
            turtle.suckBreeder()
            maxedCount = maxedCount + 1
            if maxedCount >= count then
                break
            end
        else
            turtle.digBreeder()

            maxedCount = 0
            local chickens = {}
            local breederSlot, seedsSlot

            for slot, item in turtle.iter() do
                if item.name == "chickens:chicken_item" then
                    local stats = item.nbt.growth + item.nbt.gain + item.nbt.strength

                    if stats >= 30 then
                        maxedCount = maxedCount + item.count
                    end

                    for _ = 1, item.count do
                        table.insert(chickens, {
                            slot = slot,
                            stats = stats,
                        })
                    end
                elseif item.name == "chickens:breeder" then
                    breederSlot = slot
                elseif item.name == "minecraft:wheat_seeds" then
                    seedsSlot = slot
                end
            end

            table.sort(chickens, function(a, b) return a.stats > b.stats end)

            local chickenSlot1 = assert(chickens[1].slot)
            local chickenSlot2 = assert(chickens[2].slot)

            local dumpSlot = assert(chickens[#chickens].slot)

            turtle.select(assert(breederSlot))
            turtle.placeBreeder()

            if seedsSlot ~= nil then
                turtle.pushItems(breederName, seedsSlot, 64, 3)
            else
                seedsSlot = waitGetSeedsSlot()
                breeder.pullItems(storageName, seedsSlot, 64, 3)
            end

            turtle.select(dumpSlot)
            turtle.dropDump(1)

            turtle.pushItems(breederName, chickenSlot1, 1, 1)
            turtle.pushItems(breederName, chickenSlot2, 1, 2)

            if maxedCount >= 2 then
                isMaxed = true
            end
        end
    end
end

while true do
    reset()

    local selectedSlot = turtle.selectEmpty()
    -- we've just reset the turtle and emptied its inventory
    assert(selectedSlot)

    local seedsSlot = waitGetSeedsSlot()

    local chickenSlot = nil
    local chickenType = nil
    local otherChickenSlot = nil
    local otherChickenType = nil
    local maxedCount = 0
    local isMaxed = false
    local isSingle = false

    for slot, item in storage.iter() do
        if item.name == "chickens:chicken_item" then
            local stats = item.nbt.growth + item.nbt.gain + item.nbt.strength
            local type = item.nbt.ChickenType.id

            if chickenSlot == nil and stats < 30 then
                chickenSlot = slot
                chickenType = type
                maxedCount = 0
                isMaxed = false
                isSingle = item.count == 1

                if otherChickenSlot ~= nil and type == otherChickenType then
                    otherChickenSlot = nil
                end
            elseif otherChickenSlot == nil and type ~= chickenType then
                otherChickenSlot = slot
                otherChickenType = type
            else
                break
            end
        end
    end

    if chickenSlot == nil then
        print("No chicken found in storage.")
        return
    end

    if isSingle then
        if otherChickenSlot == nil then
            print("No other chicken found in storage.")
            return
        end

        breeder.pullItems(storageName, seedsSlot, 64, 3)

        breeder.pullItems(storageName, chickenSlot, 1, 1)
        breeder.pullItems(storageName, otherChickenSlot, 1, 2)

        while true do
            while not hasOutput() do sleep(SLEEP_DURATION) end

            local selectedSlot = turtle.selectEmpty()
            turtle.suckBreeder()

            -- we've just pulled the output from the breeder
            local itemNbt = assert(turtle.getItemNbt(selectedSlot))

            if itemNbt.ChickenType.id ~= chickenType then
                turtle.dropDump()
            else
                break
            end
        end

        turtle.digBreeder()

        local chickens = {}
        local breederSlot, seedsSlot

        for slot, item in turtle.iter() do
            if item.name == "chickens:chicken_item" then
                for _ = 1, item.count do
                    table.insert(chickens, {
                        slot = slot,
                        type = item.nbt.ChickenType.id,
                    })
                end
            elseif item.name == "chickens:breeder" then
                breederSlot = slot
            elseif item.name == "minecraft:wheat_seeds" then
                seedsSlot = slot
            end
        end

        table.sort(chickens, function(a, b)
            local am = a.type == chickenType
            local bm = b.type == chickenType
            if am ~= bm then return am end
            return false
        end)

        local chickenSlot1 = assert(chickens[1].slot)
        local chickenSlot2 = assert(chickens[2].slot)

        local otherChickenSlot = assert(chickens[#chickens].slot)

        turtle.select(assert(breederSlot))
        turtle.placeBreeder()

        if seedsSlot ~= nil then
            turtle.pushItems(breederName, seedsSlot, 64, 3)
        else
            seedsSlot = waitGetSeedsSlot()
            breeder.pullItems(storageName, seedsSlot, 64, 3)
        end

        turtle.pushItems(breederName, chickenSlot1, 1, 1)
        turtle.pushItems(breederName, chickenSlot2, 1, 2)

        turtle.pushItems(storageName, otherChickenSlot, 1)
    else
        breeder.pullItems(storageName, seedsSlot, 64, 3)

        breeder.pullItems(storageName, chickenSlot, 1, 1)
        breeder.pullItems(storageName, chickenSlot, 1, 2)
    end

    breed(18, maxedCount, isMaxed)
end
