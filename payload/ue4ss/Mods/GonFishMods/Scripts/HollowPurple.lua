local P=require("GonFishPlayers")
local FX=require("PurpleVisuals")
local charge=1.35
local speed=3400
local range=6800
local function add(a,b,s) return {X=a.X+b.X*s,Y=a.Y+b.Y*s,Z=a.Z+b.Z*s} end
local function aim(pawn)
    local r=pawn:GetBaseAimRotation()
    local yaw,pitch=math.rad(r.Yaw),math.rad(r.Pitch)
    local dir={X=math.cos(yaw)*math.cos(pitch),Y=math.sin(yaw)*math.cos(pitch),Z=math.sin(pitch)}
    local right={X=-math.sin(yaw),Y=math.cos(yaw),Z=0}
    local start=add(pawn:K2_GetActorLocation(),dir,160)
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
    local statics,system
    local shots,last,tickets={},{},{}
    local sequence,request=0,0
    local function setup()
        if not P.Valid(statics) then statics=StaticFindObject("/Script/Engine.Default__GameplayStatics") end
        if not P.Valid(system) then system=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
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
        s.stage="fly";s.pos=pos;s.dir=dir;s.travelled=0
        s.time=statics:GetTimeSeconds(s.world)
        s.purple=FX.orb(s.world,pos,"purple")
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
            if s and not s.host then FX.impact(world,pos);clear(s);shots[id]=nil end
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
        local target=add(s.pos,s.dir,distance-s.travelled)
        local hit=false
        if s.host and distance>s.travelled then
            if not s.ignore then s.ignore=ignored(s.world) end
            local out={}
            local color={R=0,G=0,B=0,A=1}
            -- Default UE object query indices for static/dynamic world, pawns, physics bodies and destructibles.
            hit=system:SphereTraceSingleForObjects(s.pawn,s.pos,target,55,{0,1,2,3,5},false,s.ignore,0,out,true,color,color,0)
            if hit and out.ImpactPoint then target=out.ImpactPoint end
        end
        FX.move(s.purple,target)
        s.pos={X=target.X,Y=target.Y,Z=target.Z};s.travelled=distance
        if hit or distance>=range then
            if s.host then
                -- BP_TNT uses 150 full damage, radius 1000, visibility channel 3.
                statics:ApplyRadialDamage(s.pawn,300,s.pos,1000,nil,ignored(s.world),s.pawn,s.ctx.Controller,true,3)
                FX.impact(s.world,s.pos)
                emit(s,"impact",s.pos,s.dir)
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
