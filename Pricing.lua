local _, bridge = ...

bridge.sources = {
    { "DBRecent", "TSM - Recent" },
    { "DBMinBuyout", "TSM - Min Buyout" },
    { "DBMarket", "TSM - Market" },
    { "DBRegionMarketAvg", "TSM - Region Avg" },
}

local chains = {}
for _, entry in ipairs(bridge.sources) do
    local source = entry[1]
    local chain = { source }
    if source ~= "DBMarket" then chain[#chain + 1] = "DBMarket" end
    if source ~= "DBRegionMarketAvg" then chain[#chain + 1] = "DBRegionMarketAvg" end
    chains[source] = chain
end

function bridge.isTSM(source)
    return chains[source] ~= nil
end

function bridge.price(link, source)
    local api = TSM_API
    if not api or not chains[source] then return end
    local ok, item = pcall(api.ToItemString, link)
    if not ok or not item then return end
    for _, key in ipairs(chains[source]) do
        local success, value = pcall(api.GetCustomPriceValue, key, item)
        if success and type(value) == "number" and value > 0 and value < math.huge then
            return value
        end
    end
    -- nil lets EllesmereUI apply its own vendor / bound item rules.
end
