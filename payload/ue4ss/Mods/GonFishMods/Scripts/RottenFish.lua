local P=require("GonFishPlayers")
local fishPath="/Game/Inventory/Pickups/Actors/FishesPhysical/BP_Fish.BP_Fish_C"

return function()
    local marked,activeWorld,currentDay={},nil,nil
    local bound={}
    local function hostFish(param)
        if not IsInGameThread() then return end
        local actor=param:get()
        local world,pc=P.LocalWorld()
        if not P.Valid(pc) or not pc:HasAuthority() or not P.Valid(actor) or not actor:HasAuthority()
            or not P.Same(actor:GetWorld(),world) then return end
        if not P.Same(activeWorld,world) then marked,activeWorld,currentDay={},world,nil end
        return actor
    end
    local function day(param,oldDay,newDay)
        local actor=hostFish(param)
        if not actor or newDay:get()<=oldDay:get() then return end
        local dayNumber=newDay:get()
        if currentDay~=dayNumber then marked,currentDay={},dayNumber end
        marked[P.Id(actor)]={actor=actor,day=dayNumber}
    end
    local function finish(param)
        local actor=hostFish(param)
        local key=P.Id(actor)
        local entry=key and marked[key]
        if not entry or not P.Same(entry.actor,actor) then return end
        marked[key]=nil
        -- Let the original event and its multicast finish before destroying a pickup.
        ExecuteInGameThreadWithDelay(1,function()
            local world,pc=P.LocalWorld()
            if currentDay~=entry.day or not P.Valid(pc) or not pc:HasAuthority() or not P.Valid(actor) or not actor:HasAuthority()
                or not P.Same(world,actor:GetWorld()) then return end
            local value,rot=P.Read(actor,"PointValue"),P.Read(actor,"rotCount")
            local cooked=P.Read(actor,"isCooked?")
            if type(cooked)~="boolean" or type(value)~="number" or type(rot)~="number" or rot<=0 then return end
            if value >= (cooked and 60 or 40) then return end
            local heart=StaticFindObject("/Game/Inventory/Pickups/Actors/FishesPhysical/BP_Fish_Heart.BP_Fish_Heart_C")
            if (P.Valid(heart) and actor:IsA(heart)) or P.Read(actor,"bPickedUp?") or P.Read(actor,"bDogPickup?")
                or P.Read(actor,"inDog?") or P.Read(actor,"impaled?") or P.Valid(actor:GetAttachParentActor()) then return end
            actor:K2_DestroyActor()
        end)
    end
    local function bind()
        local ready=true
        for name,callback in pairs({["New Day _ Rot"]=day,FishRotSvr=finish}) do
            local path=fishPath..":"..name
            local fn=StaticFindObject(path)
            local id=P.Id(fn)
            if not id then ready=false
            elseif bound[name]~=id then
                local ok=pcall(RegisterHook,path,callback)
                if ok then bound[name]=id else ready=false end
            end
        end
        return ready
    end
    -- Only look up unloaded UFunctions until both hooks are registered.
    -- No timer enumerates fish or reads their value.
    local generation=0
    local function arm()
        generation=generation+1
        local mine=generation
        local function attempt()
            if mine==generation and not bind() then ExecuteInGameThreadWithDelay(3000,attempt) end
        end
        ExecuteInGameThreadWithDelay(100,attempt)
    end
    RegisterLoadMapPostHook(function() marked,activeWorld,currentDay={},nil,nil;arm() end)
    arm()
end
