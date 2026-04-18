local market = {
    pick = function()
        turtle.digDown()
    end,
    place = function()
        turtle.placeDown()
    end,
}

local function main()
    while true do
        market.pick()
        market.place()
        sleep(1)
    end
end

main()
