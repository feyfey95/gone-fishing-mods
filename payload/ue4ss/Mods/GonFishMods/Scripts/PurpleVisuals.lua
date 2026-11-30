local P=require("GonFishPlayers")
local V={}
local cache={}
local function asset(path)
    if not P.Valid(cache[path]) then
        local obj=StaticFindObject(path)
        if not P.Valid(obj) and LoadAsset and path:sub(1,7)~="/Script" then
            obj=LoadAsset(path)
            if not P.Valid(obj) then obj=StaticFindObject(path) end
        end
        cache[path]=obj
    end
    return cache[path]
end
local colors={
    red={tag="01_Red",rgb={R=5,G=0.02,B=0.04,A=1},size=0.58},
    blue={tag="02_Blue",rgb={R=0.02,G=0.28,B=6,A=1},size=0.58},
    purple={tag="05_Purple",rgb={R=2.8,G=0.04,B=5,A=1},size=1.15},
}
local zero={X=0,Y=0,Z=0}
local rot={Pitch=0,Yaw=0,Roll=0}
function V.remove(actor)
    if P.Valid(actor) then pcall(function() actor:K2_DestroyActor() end) end
end
local function createOrb(world,position,color)
    local style=colors[color]
    local sphere=asset("/Engine/BasicShapes/Sphere.Sphere")
    if not P.Valid(sphere) then return end
    local actor=world:SpawnActor(asset("/Script/Engine.StaticMeshActor"),position,rot)
    if not P.Valid(actor) then return end
    local ok,err=pcall(function()
        actor:SetActorEnableCollision(false)
        actor:SetLifeSpan(6)
        local mesh=actor.StaticMeshComponent
        mesh:SetMobility(2)
        mesh:SetCollisionEnabled(0)
        mesh:SetStaticMesh(sphere)
        actor:SetActorScale3D({X=style.size,Y=style.size,Z=style.size})
        local mat=asset("/Game/SoulCave/Environment/Materials/Props/M_Glow.M_Glow")
        local emissive=P.Valid(mat)
        if not emissive then mat=asset("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial") end
        local mid=mesh:CreateDynamicMaterialInstance(0,mat,FName("None"))
        if P.Valid(mid) then
            mid:SetVectorParameterValue(FName(emissive and "EmissiveColor" or "Color"),style.rgb)
            if emissive then mid:SetScalarParameterValue(FName("EmissivePower"),3) end
        end
    end)
    if not ok then V.remove(actor);error(err) end
    local path="/Game/Vefects/Zap_VFX/VFX/Zap/Particles/NS_Zap_"..style.tag
    local fx=asset(path..".NS_Zap_"..style.tag)
    local niagara=asset("/Script/Niagara.Default__NiagaraFunctionLibrary")
    if P.Valid(fx) and P.Valid(niagara) then
        pcall(function() niagara:SpawnSystemAttached(fx,actor.StaticMeshComponent,FName("None"),zero,rot,0,true,true,0,false) end)
    end
    return actor
end
function V.orb(world,position,color)
    local ok,actor=pcall(createOrb,world,position,color)
    if ok then return actor end
    print("[PurpleVisuals] "..tostring(actor).."\n")
end
function V.lightning(world,position,dir)
    pcall(function()
        local fx=asset("/Game/Vefects/Zap_VFX/VFX/Zap/Particles/NS_Zap_05_Purple.NS_Zap_05_Purple")
        local niagara=asset("/Script/Niagara.Default__NiagaraFunctionLibrary")
        if not P.Valid(fx) or not P.Valid(niagara) then return end
        local rotation={Pitch=math.deg(math.asin(math.max(-1,math.min(1,dir.Z)))),Yaw=math.deg(math.atan(dir.Y,dir.X)),Roll=0}
        local bolt=niagara:SpawnSystemAtLocation(world,fx,position,rotation,{X=0.55,Y=0.55,Z=0.55},true,true,0,false)
        if P.Valid(bolt) then
            LoopInGameThreadWithDelay(350,function()
                if P.Valid(bolt) then bolt:Deactivate() end
                return true
            end)
        end
    end)
end
function V.move(actor,position)
    if P.Valid(actor) then pcall(function() actor:K2_SetActorLocation(position,false,{},true) end) end
end
return V
