local P = require("GonFishPlayers")
local lanternPath = "/Game/Inventory/Pickups/Actors/Lantern/BP_Lantern.BP_Lantern_C"
local function apart(a,b)
    return (a.X-b.X)^2 + (a.Y-b.Y)^2 + (a.Z-b.Z)^2 > 1
end

return function()
    local world, controller, waterClass, collisionClass, system, lampClass, none
    local lamps, lakes = {}, {}
    local tick, previousError = 0, nil

    local function refresh()
        controller, world = nil, nil
        for _,ctx in ipairs(P.Contexts()) do
            if ctx.IsLocal then
                controller, world = ctx.Controller, ctx.Pawn:GetWorld()
                break
            end
        end
        lamps, lakes = {}, {}
        if not P.Valid(world) then return end
        lampClass = StaticFindObject(lanternPath)
        if not P.Valid(lampClass) then return end
        for _,lamp in ipairs(FindAllOf("BP_Lantern_C") or {}) do
            if P.Valid(lamp) and P.Same(lamp:GetClass(),lampClass) and P.Same(lamp:GetWorld(),world) then
                lamps[#lamps+1] = lamp
            end
        end
        if #lamps==0 then return end
        waterClass = StaticFindObject("/Script/Water.WaterBody")
        collisionClass = StaticFindObject("/Script/Water.LakeCollisionComponent")
        system = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        none = FName("None")
        if P.Valid(collisionClass) then
            for _,lake in ipairs(FindAllOf("WaterBodyLake") or {}) do
                if P.Valid(lake) and P.Same(lake:GetWorld(),world) then
                    local shape = lake:GetComponentByClass(collisionClass)
                    if P.Valid(shape) then lakes[#lakes+1] = {body=lake, shape=shape} end
                end
            end
        end
    end

    local function surface(body,pos)
        local water = body:GetWaterBodyComponent()
        if not P.Valid(water) then return end
        local location = {}
        water:GetWaterSurfaceInfoAtLocation(pos,location,{},{},{},false)
        local z = location.Z
        if type(z)=="number" and z==z and math.abs(z)<1e8 then return z end
    end
    local function waterAt(lamp,pos)
        local bodies = {}
        if P.Valid(waterClass) and P.Valid(system) and
            system:SphereOverlapActors(lamp,pos,18,{0,1},waterClass,{},bodies) then
            for _,body in ipairs(bodies) do
                if P.Valid(body) and P.Same(body:GetWorld(),world) then
                    local z = surface(body,pos)
                    if z then return z end
                end
            end
        end
        -- Authored lakes can use a custom object channel. Test their real
        -- collision hull rather than projecting the water plane onto dry land.
        for _,lake in ipairs(lakes) do
            if P.Valid(lake.body) and P.Valid(lake.shape) then
                local distance = lake.shape:GetClosestPointOnCollision(pos,{},none)
                if distance >= 0 and distance <= 18 then return surface(lake.body,pos) end
            end
        end
    end

    local function support(lamp)
        if not P.Valid(lamp) or not P.Same(lamp:GetWorld(),world) or P.Read(lamp,"bHidden")
            or P.Read(lamp,"isLocked?") or P.Valid(lamp:GetAttachParentActor()) then return end
        local root,mesh = P.Read(lamp,"RootComponent"),P.Read(lamp,"StaticMesh")
        if not P.Valid(mesh) or not P.Valid(root) then return end
        local authority = controller:HasAuthority() and lamp:HasAuthority()
        local simulated = mesh:IsSimulatingPhysics(none)
        local detached = simulated and not P.Same(mesh,root) and not P.Valid(P.Read(mesh,"AttachParent"))
        local anchor = lamp:K2_GetActorLocation()
        if not authority then
            -- A detached simulated child is outside Unreal's actor-movement
            -- replication. Render it at the host's replicated pickup location.
            if not detached or not P.Read(lamp,"bReplicateMovement") then return end
            local z = waterAt(lamp,anchor)
            if z and math.abs(anchor.Z-z-4)<10 then
                if apart(mesh:K2_GetComponentLocation(),anchor) then mesh:K2_SetWorldLocation(anchor,false,{},true) end
                mesh:SetPhysicsLinearVelocity({X=0,Y=0,Z=0},false,none)
            end
            return
        end
        local pos = mesh:K2_GetComponentLocation()
        local z = waterAt(lamp,pos)
        if not z or pos.Z > z+5 then return end
        local target = {X=pos.X,Y=pos.Y,Z=z+4}
        if not P.Read(lamp,"bReplicates") then lamp:SetReplicates(true) end
        if not P.Read(lamp,"bReplicateMovement") then lamp:SetReplicateMovement(true) end
        if P.Read(root,"Mobility")~=2 then root:SetMobility(2) end
        local destination = detached and target or {X=anchor.X,Y=anchor.Y,Z=anchor.Z+target.Z-pos.Z}
        if apart(anchor,destination) then
            local dormancy = P.Read(lamp,"NetDormancy")
            if type(dormancy)=="number" and dormancy>=2 then lamp:FlushNetDormancy() end
            lamp:K2_SetActorLocation(destination,false,{},true)
        end
        if detached and apart(pos,target) then mesh:K2_SetWorldLocation(target,false,{},true) end
        if simulated then
            local v = mesh:GetPhysicsLinearVelocity(none)
            if v.Z < 0 then mesh:SetPhysicsLinearVelocity({X=v.X,Y=v.Y,Z=0},false,none) end
        end
    end
    LoopInGameThreadWithDelay(75,function()
        local itemError
        local ok,err = pcall(function()
            if tick%12==0 then refresh() end
            if P.Valid(world) and P.Valid(controller) and P.Same(controller:GetWorld(),world) then
                for _,lamp in ipairs(lamps) do
                    local supported,why = pcall(support,lamp)
                    if not supported then itemError = why end
                end
            end
        end)
        tick = tick+1
        local failure = (not ok and err) or itemError
        if failure and failure~=previousError then print("[FloatingLantern] "..tostring(failure).."\n") end
        previousError = failure
        return false
    end)
end
