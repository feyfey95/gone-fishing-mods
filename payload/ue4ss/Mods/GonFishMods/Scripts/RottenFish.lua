local P=require("GonFishPlayers")
local path="/Game/Inventory/Pickups/Actors/FishesPhysical/BP_Fish.BP_Fish_C"

return function()
    local fish, nextFish, nextScan, lastWorld = {},1,0,nil
    local statics, fishClass, heartClass
    LoopInGameThreadWithDelay(250,function()
        local world,pc=P.LocalWorld()
        if not P.Valid(world) or not pc:HasAuthority() then
            fish,nextFish,nextScan,lastWorld={},1,0,nil
            return false
        end
        if not P.Same(lastWorld,world) then fish,nextFish,nextScan,lastWorld={},1,0,world end
        if nextFish>#fish and os.time()>=nextScan then
            if not P.Valid(statics) then statics=StaticFindObject("/Script/Engine.Default__GameplayStatics") end
            if not P.Valid(fishClass) then fishClass=StaticFindObject(path) end
            if not P.Valid(heartClass) then heartClass=StaticFindObject("/Game/Inventory/Pickups/Actors/FishesPhysical/BP_Fish_Heart.BP_Fish_Heart_C") end
            fish,nextFish,nextScan={},1,os.time()+10
            if P.Valid(fishClass) and P.Valid(statics) then statics:GetAllActorsOfClass(world,fishClass,fish) end
        end
        for i=nextFish,math.min(#fish,nextFish+11) do
            nextFish=i+1
            local actor=fish[i]
            if P.Valid(actor) and actor:HasAuthority() and P.Same(actor:GetWorld(),world) then
                local rot,value=P.Read(actor,"rotCount"),P.Read(actor,"PointValue")
                if type(rot)=="number" and rot>0 and type(value)=="number" and value<=30
                    and not (P.Valid(heartClass) and actor:IsA(heartClass))
                    and not P.Read(actor,"bPickedUp?") and not P.Read(actor,"inDog?") and not P.Read(actor,"impaled?")
                    and not P.Valid(actor:GetAttachParentActor()) then
                    actor:K2_DestroyActor()
                end
            end
        end
        return false
    end)
end
