local P=require("GonFishPlayers")
local FX=require("PurpleVisuals")
local charge=1.35
-- WoodenBoatExterior is 335.4 cm long in local mesh space.
local range=1006
local speed=1550
local muzzleOffset=160
local traceColor={R=0,G=0,B=0,A=0}
local function add(a,b,s) return {X=a.X+b.X*s,Y=a.Y+b.Y*s,Z=a.Z+b.Z*s} end
local function aim(pawn,ctx)
    local camera=ctx and ctx.IsLocal and P.Read(ctx.Controller,"PlayerCameraManager") or nil
    local r,eye
    if P.Valid(camera) then
        r=camera:GetCameraRotation()
        eye=camera:GetCameraLocation()
    else
        r=pawn:GetBaseAimRotation()
        local base=pawn:K2_GetActorLocation()
        eye={X=base.X,Y=base.Y,Z=base.Z+(P.Read(pawn,"BaseEyeHeight") or 45)}
    end
    local yaw,pitch=math.rad(r.Yaw),math.rad(r.Pitch)
    local dir={X=math.cos(yaw)*math.cos(pitch),Y=math.sin(yaw)*math.cos(pitch),Z=math.sin(pitch)}
    local right={X=-math.sin(yaw),Y=math.cos(yaw),Z=0}
    return add(eye,dir,muzzleOffset),dir,right,eye
end
local function protection(actor,shooter,playerClass)
    if P.Same(actor,shooter) then return "shooter" end
    local state=P.Read(actor,"PlayerState")
    for _,member in ipairs(P.Contexts()) do
        if P.Same(actor,member.Pawn) then return "player-controlled-pawn" end
        if P.Same(state,P.Read(member.Controller,"PlayerState")) then return "player-character" end
    end
    local class=actor:GetClass()
    if P.Same(class,playerClass) and not P.Valid(P.Read(actor,"Controller")) then return "unpossessed-player" end
    local name=class:GetFName():ToString()
    if name=="BP_ThirdPersonCharacterRagdoll_C" then return "player-ragdoll" end
    if name=="BP_TNT_C" then return "loose-TNT" end
end
return function(config)
    local statics,system,playerClass,actorClass,componentClass
    local lastFly,fxWorld={},nil
    local shots,last,tickets={},{},{}
    local sequence,request=0,0
    local function setup()
        if not P.Valid(statics) then statics=StaticFindObject("/Script/Engine.Default__GameplayStatics") end
        if not P.Valid(system) then system=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
        if not P.Valid(playerClass) then playerClass=StaticFindObject("/Game/ThirdPerson/Blueprints/BP_ThirdPersonCharacter.BP_ThirdPersonCharacter_C") end
        if not P.Valid(actorClass) then actorClass=StaticFindObject("/Script/Engine.Actor") end
        if not P.Valid(componentClass) then componentClass=StaticFindObject("/Script/Engine.ActorComponent") end
        return P.Valid(statics) and P.Valid(system) and P.Valid(actorClass) and P.Valid(componentClass)
    end
    local function clear(s)
        FX.remove(s.red);FX.remove(s.blue);FX.remove(s.purple)
        s.red,s.blue,s.purple=nil,nil,nil
    end
    local function emit(s,stage,pos,dir,length)
        local bridge=GonFishMultiplayer
        if bridge and bridge.BroadcastPurple then
            local packet=("!purplefx %d %d %s %.0f %.0f %.0f %.4f %.4f %.4f"):format(
                s.id,s.player,stage,pos.X,pos.Y,pos.Z,dir.X,dir.Y,dir.Z)
            if length then packet=packet..string.format(" %.0f",length) end
            bridge.BroadcastPurple(packet)
        end
    end
    local function start(world,pawn,player,id,pos,dir,host,ctx,skipChargeFX)
        local s={id=id,world=world,pawn=pawn,player=player,pos=pos,dir=dir,host=host,ctx=ctx,
            time=statics:GetTimeSeconds(world),stage="charge"}
        shots[id]=s
        if not skipChargeFX then s.red=FX.orb(world,pos,"red");s.blue=FX.orb(world,pos,"blue") end
        return s
    end
    local function launch(s,pos,dir,length)
        clear(s)
        s.stage="fly";s.pos=pos;s.dir=dir;s.length=length
        s.time=statics:GetTimeSeconds(s.world)
        s.purple=FX.orb(s.world,pos,"purple")
        FX.thunder(s.world,pos)
    end
    -- UE 5.5 can return the struck skeletal mesh as ReferenceObject.
    -- Validate the recipient before passing it to the engine's AActor parameter.
    local function actorFor(ref,world)
        local obj=ref and ref:Get()
        if not P.Valid(obj) then return end
        local actor=obj
        if obj:IsA(componentClass) then actor=obj:GetOwner() end
        if P.Valid(actor) and actor:IsA(actorClass) and P.Same(actor:GetWorld(),world) then
            return actor,obj
        end
    end

    local function fire(s,eye,dir)
        local ignore={s.pawn}
        local result={}
        local limit=muzzleOffset+range
        local blocked=system:LineTraceSingle(s.pawn,eye,add(eye,dir,limit),0,false,ignore,0,result,true,traceColor,traceColor,0)
        local distance=limit
        local part,target,reason,amount="-","-","miss",0
        local before,after
        if blocked then
            local impact=result.ImpactPoint
            distance=math.max(0,math.min(limit,(impact.X-eye.X)*dir.X+(impact.Y-eye.Y)*dir.Y+(impact.Z-eye.Z)*dir.Z))
            local handle=result.HitObjectHandle
            local actor,obj=actorFor(result.Component,s.world)
            if not actor then actor,obj=actorFor(handle and handle.ReferenceObject,s.world) end
            reason="unresolved-blocker"
            if P.Valid(actor) then
                target=actor:GetFullName()
                part=obj:GetFullName()
                reason=protection(actor,s.pawn,playerClass)
                if not reason and not actor:HasAuthority() then reason="non-authority-target" end
                if not reason and P.Read(actor,"bCanBeDamaged")==false then reason="damage-disabled" end
                if not reason then
                    if config.DebugHits then before=P.Read(actor,"health") end
                    amount=statics:ApplyDamage(actor,300,s.ctx.Controller,s.pawn,nil)
                    reason=(type(amount)=="number" and amount>0) and "damage-returned" or "zero-damage"
                    if type(before)=="number" then
                        after=P.Read(actor,"health")
                        if not P.Valid(actor) then after="removed" end
                    end
                end
            end
        end
        if config.DebugHits then
            local endpoint=add(eye,dir,distance)
            print(("[HollowPurple] cast=%d from=(%.0f,%.0f,%.0f) to=(%.0f,%.0f,%.0f) hit=%s target=%s reason=%s damage=%s hp=%s->%s\n")
                :format(s.id,eye.X,eye.Y,eye.Z,endpoint.X,endpoint.Y,endpoint.Z,part,target,reason,tostring(amount),
                    type(before)=="number" and tostring(before) or "?",after~=nil and tostring(after) or "?"))
        end
        local offset=math.min(muzzleOffset,distance)
        return add(eye,dir,offset),distance-offset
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
        local pos,dir=aim(ctx.Pawn,ctx)
        local s=start(ctx.Pawn:GetWorld(),ctx.Pawn,ctx.PlayerId,sequence,pos,dir,true,ctx)
        emit(s,"charge",pos,dir)
        return true
    end
    GonFishPurpleCast=cast
    GonFishPurpleFX=function(ctx,msg)
        if ctx.IsAuthority or not setup() then return end
        local id,player,stage,x,y,z,dx,dy,dz,length=msg:match("^!purplefx (%d+) (%d+) (%a+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+) ?(%d*)$")
        id,player=tonumber(id),tonumber(player)
        local pos={X=tonumber(x),Y=tonumber(y),Z=tonumber(z)}
        local dir={X=tonumber(dx),Y=tonumber(dy),Z=tonumber(dz)}
        if not id or not dir.X or not dir.Y or not dir.Z or math.abs(dir.X^2+dir.Y^2+dir.Z^2-1)>0.02 then return end
        local world=ctx.Pawn:GetWorld()
        local s=shots[id]
        if stage~="charge" and stage~="fly" then return end
        if not P.Same(world,fxWorld) then lastFly={};fxWorld=world end
        if id<=(lastFly[player] or 0) then return end
        length=tonumber(length)
        if stage=="fly" and (not length or length>range) then return end
        if not s then
            local count=0;for _ in pairs(shots) do count=count+1 end
            if count>=16 then return end
            local pawn
            for _,actor in ipairs(FindAllOf("BP_ThirdPersonCharacter_C") or {}) do
                if P.Valid(actor) and P.Same(actor:GetWorld(),world) and P.Read(P.Read(actor,"PlayerState"),"PlayerId")==player then pawn=actor;break end
            end
            s=start(world,pawn,player,id,pos,dir,false,nil,stage=="fly")
        end
        if stage=="fly" and not s.host then
            lastFly[player]=id
            launch(s,pos,dir,length)
        end
    end
    GonFishModAPI.BindGameThreadKey(0x43,function()
        local ctx=P.LocalContext()
        if not ctx then return end
        if ctx.IsAuthority then cast(ctx)
        elseif GonFishMultiplayer and GonFishMultiplayer.RequestPurple then
            request=math.max(request+1,os.time()*1000)
            GonFishMultiplayer.RequestPurple(ctx,request)
        end
    end)
    local function update(s)
        if not P.Valid(s.world) then return true end
        if s.host and not P.StillControls(s.ctx) then return true end
        local elapsed=statics:GetTimeSeconds(s.world)-s.time
        if elapsed<0 then return true end
        if s.stage=="charge" then
            local eye
            local pos,dir,right=s.pos,s.dir,{X=-s.dir.Y,Y=s.dir.X,Z=0}
            if P.Valid(s.pawn) then pos,dir,right,eye=aim(s.pawn,s.ctx) end
            local fraction=math.min(1,elapsed/charge)
            local gap=105*(1-fraction*fraction)
            FX.move(s.red,add(pos,right,-gap));FX.move(s.blue,add(pos,right,gap))
            if s.host and fraction>=1 then
                local origin,length=fire(s,eye,dir)
                launch(s,origin,dir,length)
                emit(s,"fly",origin,dir,length)
            elseif elapsed>charge+1.5 then return true end
            return false
        end
        local distance=math.min(s.length,elapsed*speed)
        FX.move(s.purple,add(s.pos,s.dir,distance))
        return elapsed>=s.length/speed+0.10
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
