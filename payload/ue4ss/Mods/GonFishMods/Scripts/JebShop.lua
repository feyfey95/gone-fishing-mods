local P = require("GonFishPlayers")
local Shop = {}
Shop.Items = {
    {id="musket", name="火槍", price=200, path="/Game/LakeMONSTER/Harpoon/BP_MusketPickupable.BP_MusketPickupable_C"},
    {id="heart", name="完整心臟", price=6666, path="/Game/Inventory/Pickups/Actors/FishesPhysical/BP_Fish_Heart.BP_Fish_Heart_C"},
}

local traderPath = "/Game/Characters/Trader/BP_Trader.BP_Trader_C"
function Shop.IsJeb(actor)
    return P.Valid(actor) and P.Same(actor:GetClass(), StaticFindObject(traderPath))
end

local function nearbyCounter(ctx, world)
    local pos = ctx.Pawn:K2_GetActorLocation()
    for _, trader in ipairs(FindAllOf("BP_Trader_C") or {}) do
        if Shop.IsJeb(trader) and P.Same(trader:GetWorld(), world) then
            local sphere = P.Read(trader, "Sphere")
            local spot = P.Read(trader, "ItemSpawnPoint_SMALL")
            if not P.Valid(spot) then spot = P.Read(trader, "ItemSpawnPoint") end
            if P.Valid(sphere) and P.Valid(spot) then
                local center = sphere:K2_GetComponentLocation()
                local radius = sphere:GetScaledSphereRadius() + 100
                local distance2 = (pos.X-center.X)^2 + (pos.Y-center.Y)^2 + (pos.Z-center.Z)^2
                if distance2 <= radius^2 then return spot end
            end
        end
    end
end

function Shop.Buy(ctx, id)
    if not ctx or not ctx.IsAuthority or not P.StillControls(ctx) then return "請等待房主同步" end
    local item
    for _, entry in ipairs(Shop.Items) do
        if entry.id == id then item = entry end
    end
    if not item then return "商品不存在" end
    local world = ctx.Pawn:GetWorld()
    local spot = nearbyCounter(ctx, world)
    if not spot then return "請靠近杰布的櫃台再購買" end
    local state = StaticFindObject("/Script/Engine.Default__GameplayStatics"):GetGameState(world)
    local gold = P.Read(state, "Gold")
    if type(gold) ~= "number" then return "無法讀取房間金幣" end
    if gold < item.price then return "金幣不足，"..item.name.."需要 "..item.price.." 金幣" end
    local class = StaticFindObject(item.path)
    if not P.Valid(class) then
        LoadAsset(item.path)
        class = StaticFindObject(item.path)
    end
    if not P.Valid(class) then return "無法載入"..item.name end
    local pos, rotation = spot:K2_GetComponentLocation(), spot:K2_GetComponentRotation()
    -- All purchases execute synchronously on the host game thread. Finish creating
    -- a replicated pickup before committing the debit or notifying any gold UI.
    local pickup
    local ok, err = pcall(function()
        pickup = world:SpawnActor(class, pos, rotation)
        assert(P.Valid(pickup), "spawn failed")
        if not P.Read(pickup, "bReplicates") then pickup:SetReplicates(true) end
        assert(P.Read(pickup, "bReplicates"), "pickup replication disabled")
        local current = state.Gold
        assert(current >= item.price, "balance changed")
        state.Gold = current - item.price
        assert(state.Gold == current - item.price, "balance write failed")
    end)
    if not ok then
        if P.Valid(pickup) then pickup:K2_DestroyActor() end
        print("[JebShop] "..tostring(err).."\n")
        return "未能完成交易"
    end
    pcall(function() state:OnRep_Gold() end)
    pcall(function() state:ForceNetUpdate() end)
    return "已花 "..item.price.." 金幣購買"..item.name.."，請到櫃台取貨"
end
return Shop
