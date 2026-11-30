local P=require("GonFishPlayers")
local FX=require("PurpleVisuals")
local charge=1.35
-- WoodenBoatExterior is 335.4 cm long in local mesh space.
local range=1006
local speed=1550
local radius=65
local muzzleOffset=160
local sampleStep=32
local sparkStep=250
local objectTypes={0,1,2,3,4,5}
local function add(a,b,s) return {X=a.X+b.X*s,Y=a.Y+b.Y*s,Z=a.Z+b.Z*s} end
local function aim(pawn)
    local r=pawn:GetBaseAimRotation()
    local yaw,pitch=math.rad(r.Yaw),math.rad(r.Pitch)
    local dir={X=math.cos(yaw)*math.cos(pitch),Y=math.sin(yaw)*math.cos(pitch),Z=math.sin(pitch)}
    local right={X=-math.sin(yaw),Y=math.cos(yaw),Z=0}
    local start=add(pawn:K2_GetActorLocation(),dir,muzzleOffset)
    start.Z=start.Z+45
    return start,dir,right
end
local function ignored(world)
    local result={}
    for _,ctx in ipairs(P.Contexts()) do result[#result+1]=ctx.Pawn end
    -- Includes unpossessed characters (e.g. a player driving a boat) and loose TNT.
    for _,class in ipairs({"BP_ThirdPersonCharacter_C","BP_ThirdPersonCharacterRagdoll_C","BP_TNT_C"}) do
        for _,actor in ipairs(FindAllOf(class) or {}) do
            if P.Valid(actor) and P.Same(actor:GetWorld(),world) then result[#result+1]=actor end
        end
    end
    return result
end
return function(config)
    local statics,system,playerClass,characterClass,trollClass
    local shots,last,tickets={},{},{}
    local sequence,request=0,0
    local function setup()
        if not P.Valid(statics) then statics=StaticFindObject("/Script/Engine.Default__GameplayStatics") end
        if not P.Valid(system) then system=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
        if not P.Valid(playerClass) then playerClass=StaticFindObject("/Game/ThirdPerson/Blueprints/BP_ThirdPersonCharacter.BP_ThirdPersonCharacter_C") end
        if not P.Valid(characterClass) then characterClass=StaticFindObject("/Script/Engine.Character") end
        if not P.Valid(trollClass) then trollClass=StaticFindObject("/Game/Troll/BP_SleepingTroll.BP_SleepingTroll_C") end
        return P.Valid(statics) and P.Valid(system)
    end
    local function clear(s)
        FX.remove(s.red);FX.remove(s.blue);FX.remove(s.purple)
        s.red,s.blue,s.purple=nil,nil,nil
    end
    local function emit(s,stage,pos,dir)
        local bridge=GonFishMultiplayer
        if bridge and bridge.BroadcastPurple then
            local packet=("!purplefx %d %d %s %.0f %.0f %.0f %.4f %.4f %.4f"):format(
                s.id,s.player,stage,pos.X,pos.Y,pos.Z,dir.X,dir.Y,dir.Z)
            bridge.BroadcastPurple(packet)
        end
    end
    local function start(world,pawn,player,id,pos,dir,host,ctx)
        local s={id=id,world=world,pawn=pawn,player=player,pos=pos,dir=dir,host=host,ctx=ctx,
            time=statics:GetTimeSeconds(world),stage="charge"}
        shots[id]=s
        s.red=FX.orb(world,pos,"red");s.blue=FX.orb(world,pos,"blue")
        return s
    end
    local function launch(s,pos,dir)
        clear(s)
        s.stage="fly";s.pos=pos;s.dir=dir
        s.nextSpark=sparkStep
        if s.host then
            s.ignore=ignored(s.world)
            s.hit={}
            s.nextSample=-muzzleOffset
            s.bodies={}
            s.trollBodies={}
            s.applied=0
            s.detailCount=0
            local excluded={}
            for _,actor in ipairs(s.ignore) do
                local id=P.Id(actor)
                if id then excluded[id]=true end
            end
            local characters={}
            if P.Valid(characterClass) then statics:GetAllActorsOfClass(s.world,characterClass,characters) end
            for _,actor in ipairs(characters) do
                local id=P.Id(actor)
                local capsule=P.Read(actor,"CapsuleComponent")
                if id and not excluded[id] and P.Valid(capsule) and not actor:IsPlayerControlled()
                    and not (P.Valid(playerClass) and actor:IsA(playerClass)) then
                    local troll=P.Valid(trollClass) and actor:IsA(trollClass)
                    s.bodies[#s.bodies+1]={actor=actor,capsule=capsule,id=id,troll=troll}
                    if troll then s.trollBodies[id]=true end
                end
            end
        end
        s.time=statics:GetTimeSeconds(s.world)
        s.purple=FX.orb(s.world,pos,"purple")
    end
    local function drawTrail(s,distance)
        while s.nextSpark<=distance and s.nextSpark<range-sparkStep/2 do
            FX.lightning(s.world,add(s.pos,s.dir,s.nextSpark),s.dir)
            s.nextSpark=s.nextSpark+sparkStep
        end
    end
    local function cast(ctx,ticket)
        if not ctx.IsAuthority or type(ctx.PlayerId)~="number" or not P.StillControls(ctx) or not ctx.Pawn:HasAuthority()
            or not P.Valid(P.Read(ctx.Pawn,"CharacterMovement")) or not setup() then return false end
        if not ctx.IsLocal and config.AllowMembers==false then return false end
        local clock=os.time()
        if ticket then
            if ticket<=(tickets[ctx.Key] or 0) then return false end
            tickets[ctx.Key]=ticket
        end
        if clock-(last[ctx.Key] or -100)<5 then return false end
        last[ctx.Key]=clock
        sequence=sequence+1
        local pos,dir=aim(ctx.Pawn)
        local s=start(ctx.Pawn:GetWorld(),ctx.Pawn,ctx.PlayerId,sequence,pos,dir,true,ctx)
        emit(s,"charge",pos,dir)
        return true
    end
    GonFishPurpleCast=cast
    GonFishPurpleFX=function(ctx,msg)
        if ctx.IsAuthority or not setup() then return end
        local id,player,stage,x,y,z,dx,dy,dz=msg:match("^!purplefx (%d+) (%d+) (%a+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
        id,player=tonumber(id),tonumber(player)
        local pos={X=tonumber(x),Y=tonumber(y),Z=tonumber(z)}
        local dir={X=tonumber(dx),Y=tonumber(dy),Z=tonumber(dz)}
        if not id or not dir.X or not dir.Y or not dir.Z or math.abs(dir.X^2+dir.Y^2+dir.Z^2-1)>0.02 then return end
        local world=ctx.Pawn:GetWorld()
        local s=shots[id]
        if stage=="impact" then
            if s and not s.host then
                if s.stage=="fly" then drawTrail(s,range) end
                FX.lightning(world,pos,dir)
                clear(s)
                shots[id]=nil
            end
            return
        end
        if stage~="charge" and stage~="fly" then return end
        if not s then
            local count=0;for _ in pairs(shots) do count=count+1 end
            if count>=16 then return end
            local pawn
            for _,actor in ipairs(FindAllOf("BP_ThirdPersonCharacter_C") or {}) do
                if P.Valid(actor) and P.Same(actor:GetWorld(),world) and P.Read(P.Read(actor,"PlayerState"),"PlayerId")==player then pawn=actor;break end
            end
            s=start(world,pawn,player,id,pos,dir,false)
        end
        if stage=="fly" and not s.host and s.stage~="fly" then launch(s,pos,dir) end
    end
    GonFishModAPI.BindGameThreadKey(0x47,function()
        local ctx=P.LocalContext()
        if not ctx then return end
        if ctx.IsAuthority then cast(ctx)
        elseif GonFishMultiplayer and GonFishMultiplayer.RequestPurple then
            request=math.max(request+1,os.time()*1000)
            GonFishMultiplayer.RequestPurple(ctx,request)
        end
    end)
    local function damage(s,actor,id,source,troll)
        if s.hit[id] or (P.Valid(playerClass) and actor:IsA(playerClass)) then return end
        s.hit[id]=true
        local before=troll and P.Read(actor,"health")
        local allowed=P.Read(actor,"bCanBeDamaged")
        local report=config.DebugHits and (troll or s.detailCount<4)
        local name=report and actor:GetFullName()
        local amount=statics:ApplyDamage(actor,300,s.ctx.Controller,s.pawn,nil)
        if type(amount)=="number" and amount>0 then s.applied=s.applied+1 end
        if report then
            local after=troll and P.Read(actor,"health")
            print(("[HollowPurple] cast=%d target=%s via=%s canDamage=%s returned=%s hp=%s->%s\n")
                :format(s.id,name,source,tostring(allowed),
                    tostring(amount),tostring(before or "?"),tostring(after or "?")))
            s.detailCount=s.detailCount+1
        end
    end
    local function damageAt(s,distance)
        local actors={}
        local position=add(s.pos,s.dir,distance)
        if not system:SphereOverlapActors(s.pawn,position,radius,objectTypes,nil,s.ignore,actors) then return end
        for _,actor in ipairs(actors) do
            local id=P.Id(actor)
            if id and not s.trollBodies[id] and P.Read(actor,"bCanBeDamaged")~=false then
                damage(s,actor,id,"overlap",false)
            end
        end
    end
    -- Test the actual upright character capsule, independent of query channels
    -- and auxiliary trigger spheres. Minimize distance between both segments.
    local function sweepBodies(s,from,to)
        local start=add(s.pos,s.dir,from)
        local length=to-from
        for _,body in ipairs(s.bodies) do
            if not s.hit[body.id] and P.Valid(body.actor) and P.Valid(body.capsule) and not body.actor:IsPlayerControlled() then
                local center=body.capsule:K2_GetComponentLocation()
                local bodyRadius=body.capsule:GetScaledCapsuleRadius()
                local axis=math.max(0,body.capsule:GetScaledCapsuleHalfHeight()-bodyRadius)
                local x,y,z=start.X-center.X,start.Y-center.Y,start.Z-center.Z
                local dir=s.dir
                local function separation(t)
                    t=math.max(0,math.min(length,t))
                    local dz=math.max(0,math.abs(z+dir.Z*t)-axis)
                    return (x+dir.X*t)^2+(y+dir.Y*t)^2+dz^2
                end
                local horizontal=dir.X^2+dir.Y^2
                local xy=x*dir.X+y*dir.Y
                local best=math.min(separation(-xy-(z-axis)*dir.Z),separation(-xy-(z+axis)*dir.Z))
                if horizontal>1e-10 then best=math.min(best,separation(-xy/horizontal)) end
                local gap=math.sqrt(best)-bodyRadius-radius
                if body.troll then s.trollGap=math.min(s.trollGap or math.huge,gap) end
                if gap<=0 then damage(s,body.actor,body.id,"capsule",body.troll) end
            end
        end
    end
    local function update(s)
        if not P.Valid(s.world) then return true end
        if s.host and not P.StillControls(s.ctx) then return true end
        local elapsed=statics:GetTimeSeconds(s.world)-s.time
        if elapsed<0 then return true end
        if s.stage=="charge" then
            local pos,dir,right=s.pos,s.dir,{X=-s.dir.Y,Y=s.dir.X,Z=0}
            if P.Valid(s.pawn) then pos,dir,right=aim(s.pawn) end
            local fraction=math.min(1,elapsed/charge)
            local gap=105*(1-fraction*fraction)
            FX.move(s.red,add(pos,right,-gap));FX.move(s.blue,add(pos,right,gap))
            if s.host and fraction>=1 then launch(s,pos,dir);emit(s,"fly",pos,dir)
            elseif elapsed>charge+1.5 then return true end
            return false
        end
        local distance=math.min(range,elapsed*speed)
        local target=add(s.pos,s.dir,distance)
        if s.host then
            sweepBodies(s,s.previousDistance or -muzzleOffset,distance)
            s.previousDistance=distance
            while s.nextSample<=distance do
                damageAt(s,s.nextSample)
                s.nextSample=s.nextSample+sampleStep
            end
        end
        drawTrail(s,distance)
        FX.move(s.purple,target)
        if distance>=range then
            if s.host then
                damageAt(s,range)
                if config.DebugHits then
                    print(("[HollowPurple] cast=%d applied=%d nearestTrollGapCm=%s\n"):format(s.id,s.applied,
                        s.trollGap and string.format("%.0f",s.trollGap) or "none"))
                end
                FX.lightning(s.world,target,s.dir)
                emit(s,"impact",target,s.dir)
            end
            return s.host or elapsed>=range/speed+0.75
        end
        return false
    end
    LoopInGameThreadWithDelay(33,function()
        for id,s in pairs(shots) do
            local ok,done=pcall(update,s)
            if not ok then print("[HollowPurple] "..tostring(done).."\n") end
            if not ok or done then clear(s);shots[id]=nil end
        end
        return false
    end)
end
