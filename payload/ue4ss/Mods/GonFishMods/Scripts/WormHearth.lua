local P=require("GonFishPlayers")
local wormPath="/Game/Items/WormHorn/BP_WormEat.BP_WormEat_C:SetPointValueOfFishSvr"
-- The outdoor grill owns the assetsLargeGrill mesh and its own landing marker.
local function landing(world,origin)
    local best,nearest
    for _,grill in ipairs(FindAllOf("BP_StoveLarge_C") or {}) do
        if P.Valid(grill) and P.Same(grill:GetWorld(),world) and not P.Read(grill,"bHidden") then
            local marker=P.Read(grill,"fishLandingLocation")
            if P.Valid(marker) then
                local pos=marker:K2_GetComponentLocation()
                local distance=(pos.X-origin.X)^2+(pos.Y-origin.Y)^2+(pos.Z-origin.Z)^2
                if not nearest or distance<nearest then
                    best,nearest={X=pos.X,Y=pos.Y,Z=pos.Z+45},distance
                end
            end
        end
    end
    return best
end

local function delivered(context,points,scaled,target)
    local worm,fish=context:get(),target:get()
    local world,pc=P.LocalWorld()
    if not P.Valid(pc) or not pc:HasAuthority() or not P.Valid(worm) or not worm:HasAuthority()
        or not P.Same(worm:GetWorld(),world) or not P.Valid(fish) or not fish:HasAuthority()
        or not P.Same(fish:GetWorld(),world) then return end
    local pos=landing(world,fish:K2_GetActorLocation())
    if not pos or P.Valid(fish:GetAttachParentActor()) then return end
    local mesh=P.Read(fish,"FishStatic")
    fish:K2_SetActorLocation(pos,false,{},true)
    local none=FName("None")
    if P.Valid(mesh) and mesh:IsSimulatingPhysics(none) then
        if not P.Same(mesh,P.Read(fish,"RootComponent")) and not P.Valid(P.Read(mesh,"AttachParent")) then
            mesh:K2_SetWorldLocation(pos,false,{},true)
        end
        mesh:SetPhysicsLinearVelocity({X=0,Y=0,Z=0},false,none)
    end
    fish:ForceNetUpdate()
end

return function()
    local bound,generation=nil,0
    local function arm()
        generation=generation+1
        local current=generation
        local function bind()
            if current~=generation then return end
            local id=P.Id(StaticFindObject(wormPath))
            if id and bound==id then return end
            if id and pcall(RegisterHook,wormPath,function(...)
                local ok,err=pcall(delivered,...)
                if not ok then print("[WormHearth] "..tostring(err).."\n") end
            end) then bound=id;return end
            ExecuteInGameThreadWithDelay(1500,bind)
        end
        ExecuteInGameThreadWithDelay(50,bind)
    end
    RegisterLoadMapPostHook(arm)
    arm()
end
