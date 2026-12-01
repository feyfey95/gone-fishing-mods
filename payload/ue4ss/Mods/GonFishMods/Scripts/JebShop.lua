local P = require("GonFishPlayers")
local Shop = {}
Shop.Items = {
    {id="musket", name="Musket", price=200, description="Pick up one musket at the shack counter", data="DA_MusketGun", icon="/Game/LakeMONSTER/Harpoon/musketPicNoBg.musketPicNoBg", path="/Game/LakeMONSTER/Harpoon/BP_MusketPickupable.BP_MusketPickupable_C"},
    {id="heart", name="Whole Heart", price=6666, description="Pick up one whole heart at the shack counter", data="DA_FishHeart", icon="/Game/Inventory/Pickups/Actors/FishesPhysical/OnhOok/Heart/HeartUI.HeartUI", path="/Game/Inventory/Pickups/Actors/FishesPhysical/BP_Fish_Heart.BP_Fish_Heart_C"},
}

local traderPath = "/Game/Characters/CabinCarpenter/BP_CabinMerchant.BP_CabinMerchant_C"
function Shop.IsJeb(actor)
    return P.Valid(actor) and P.Same(actor:GetClass(), StaticFindObject(traderPath))
end

local function nearbyCounter(ctx, world)
    local pos = ctx.Pawn:K2_GetActorLocation()
    for _, trader in ipairs(FindAllOf("BP_CabinMerchant_C") or {}) do
        if Shop.IsJeb(trader) and P.Same(trader:GetWorld(), world) then
            local sphere = P.Read(trader, "Sphere")
            local cabin = trader:GetParentActor()
            local spot = P.Read(cabin,"ItemDropPoint")
            if not P.Valid(spot) then
                for _, shack in ipairs(FindAllOf("BP_HideOutCabinMerchant_C") or {}) do
                    if P.Valid(shack) and P.Same(shack:GetWorld(),world)
                        and P.Same(P.Read(P.Read(shack,"BP_CabinMerchant"),"ChildActor"),trader) then
                        spot=P.Read(shack,"ItemDropPoint"); break
                    end
                end
            end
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
    if not ctx or not ctx.IsAuthority or not P.StillControls(ctx) then return "Waiting for host sync" end
    local item
    for _, entry in ipairs(Shop.Items) do
        if entry.id == id then item = entry end
    end
    if not item then return "Item not found" end
    local world = ctx.Pawn:GetWorld()
    local spot = nearbyCounter(ctx, world)
    if not spot then return "Move closer to Jeb's counter to buy" end
    local state = StaticFindObject("/Script/Engine.Default__GameplayStatics"):GetGameState(world)
    local gold = P.Read(state, "Gold")
    if type(gold) ~= "number" then return "Cannot read room gold" end
    if gold < item.price then return "Not enough gold: "..item.name.." costs "..item.price.." gold" end
    local class = StaticFindObject(item.path)
    if not P.Valid(class) then
        LoadAsset(item.path)
        class = StaticFindObject(item.path)
    end
    if not P.Valid(class) then return "Cannot load "..item.name end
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
        return "Purchase could not be completed"
    end
    pcall(function() state:OnRep_Gold() end)
    pcall(function() state:ForceNetUpdate() end)
    return "Bought "..item.name.." for "..item.price.." gold; pick it up at the counter"
end
return Shop
