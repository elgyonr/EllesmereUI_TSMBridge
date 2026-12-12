local _, bridge = ...

-- The Forever Essentials version this bridge was last checked against. Raise it
-- after checking the bridge with a newer one.
local TESTED_FE_VERSION = "10.1.2"

local function warn(text)
    print("EllesmereUI TSM Bridge: " .. text)
end

-- An update to Forever Essentials can change the internals patched below
-- without removing them. Say so once for each version that was not checked.
local function CheckVersion()
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local version = meta and meta("EllesmereUIForeverEssentials", "Version")
    if not version or version == TESTED_FE_VERSION then return end
    local db = EllesmereUI_TSMBridgeDB
    if type(db) ~= "table" then
        db = {}
        EllesmereUI_TSMBridgeDB = db
    end
    if db.warnedVersion == version then return end
    db.warnedVersion = version
    warn(("Forever Essentials %s is installed, but this bridge was checked with %s. "
        .. "Check that TSM prices still show in Loot Feed and Junk Items."):format(version, TESTED_FE_VERSION))
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    if not TSM_API or type(TSM_API.ToItemString) ~= "function"
        or type(TSM_API.GetCustomPriceValue) ~= "function" then return end
    CheckVersion()

    local ui = EllesmereUI
    local fe = ui and ui._ModuleNS and ui._ModuleNS.EllesmereUIForeverEssentials
    local feed = ui and ui._LootFeed
    if not (fe and feed and type(feed.Get) == "function"
        and type(fe.PRICE_SOURCES) == "table" and type(fe.PRICE_SOURCE_ORDER) == "table"
        and type(fe.AuctionAPI) == "function" and type(fe.AuctionPrice) == "function"
        and type(fe.PriceSource) == "function" and type(fe.PriceSourceLoaded) == "function"
        and type(fe.Broker) == "function") then
        warn("incompatible Forever Essentials API.")
        return
    end

    local nativeAPI, nativePrice = fe.AuctionAPI, fe.AuctionPrice
    local nativeLoaded = fe.PriceSourceLoaded
    local hasAuctionator = nativeAPI() ~= nil
    local hasBroker = fe.Broker() ~= nil

    -- Both settings pages check only AUCTIONATOR or BBB before enabling the
    -- menu. When neither exists, use the first slot as the availability flag
    -- and omit the unavailable Auctionator entry from the dropdown.
    if not hasAuctionator and not hasBroker then
        for i, key in ipairs(fe.PRICE_SOURCE_ORDER) do
            if key == "AUCTIONATOR" then table.remove(fe.PRICE_SOURCE_ORDER, i) break end
        end
    end
    for _, entry in ipairs(bridge.sources) do
        fe.PRICE_SOURCES[entry[1]] = entry[2]
        table.insert(fe.PRICE_SOURCE_ORDER, entry[1])
    end

    local function resolve(choice)
        if bridge.isTSM(choice) then return choice end
        if not hasAuctionator and not hasBroker then return "DBRecent" end
        if hasBroker and (choice == "BBB" or not hasAuctionator) then return "BBB" end
        return "AUCTIONATOR"
    end
    fe.PriceSource = resolve
    function fe.PriceSourceLoaded(key)
        if bridge.isTSM(key) then return true end
        if key == "AUCTIONATOR" then return hasAuctionator or not hasBroker end
        return nativeLoaded(key)
    end

    -- LootFeed captured the original AuctionPrice before this addon loaded.
    -- It still asks fe.AuctionAPI for a provider on every item. Keep the
    -- adapter local to Forever Essentials, leaving Auctionator globals alone.
    local adapter = {}
    local probing, probeHit = false, false
    local function feedSource()
        return resolve(feed.Get("priceSource"))
    end
    function adapter.GetAuctionPriceByItemLink(_, link)
        if probing then
            probeHit = true
            return
        end
        return bridge.price(link, feedSource())
    end
    if hasAuctionator then adapter.RegisterForDBUpdate = nativeAPI().RegisterForDBUpdate end

    local nativeLookup = false
    function fe.AuctionAPI()
        if probing or (not nativeLookup and bridge.isTSM(feedSource())) then return adapter end
        return nativeAPI()
    end

    -- Junk Items calls the exported function and has its own price choice.
    function fe.AuctionPrice(link, choice)
        local source = resolve(choice)
        if bridge.isTSM(source) then return bridge.price(link, source) end
        local previous = nativeLookup
        nativeLookup = true
        local ok, value = pcall(nativePrice, link, source)
        nativeLookup = previous
        if ok then return value end
    end

    -- Loot Feed prices through the original AuctionPrice it captured, so TSM
    -- prices reach it only while that function asks fe.AuctionAPI. Call it
    -- once with a TSM choice: if it never reaches the adapter, an update
    -- changed that path and Loot Feed would quietly fall back to other prices.
    probing, probeHit = true, false
    pcall(nativePrice, "item:2589", "DBRecent")
    probing = false
    if not probeHit then
        warn("Loot Feed no longer reaches TSM prices after a Forever Essentials update. "
            .. "It shows Auctionator, BootyBayBroker or vendor prices instead.")
    end
end)
