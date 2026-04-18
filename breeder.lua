local BREEDER = peripheral.wrap("top")
local STORAGE = peripheral.wrap("front")
local DUMP = peripheral.wrap("bottom")

local function selectItem(name)
    for i = 1, 16 do
        local item = turtle.getItemDetail(i)
        if item and item.name == name then
            turtle.select(i)
            return true
        end
    end
    return false
end

local breeder = {
    pick = function()
        while turtle.suckUp() do end
        turtle.digUp()
        while turtle.suckUp() do end
    end,
    place = function()
        selectItem("chickens:breeder")
        turtle.placeUp()
    end,
    push = function(name, slot, count)
        selectItem(name)
        if count then
            turtle.drop(count)
        else
            turtle.drop()
        end
        BREEDER.pullItems(peripheral.getName(STORAGE), 1, count or 64, slot)
    end,
    hasOutput = function()
        for i = 4, 6 do
            if BREEDER.getItemDetail(i) then
                return true
            end
        end
        return false
    end,
}

local dump = {
    push = function(name, count)
        selectItem(name)
        turtle.dropDown(count)
    end,
}

local function main()
    local cycle = 0

    while true do
        cycle = cycle + 1
        print("Cycle: " .. cycle)

        turtle.select(1)

        breeder.pick()
        breeder.place()

        breeder.push("chickens:chicken_item", 1, 1)
        breeder.push("chickens:chicken_item", 2, 1)
        breeder.push("minecraft:wheat_seeds", 3)

        dump.push("chickens:chicken_item", 1)

        while not breeder.hasOutput() do sleep(0.5) end
    end
end

main()
