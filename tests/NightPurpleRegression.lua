local src=assert(arg[1])
package.path=src.."/?.lua;"..package.path
local ctx,peer,sky,callbacks,t={}, {}, {}, {}, 0
local function valid(x) return x~=nil and x.valid~=false end
local function worldOf(self) return self.world end
local function level(name) return {GetFullName=function()return "World /Game/ThirdPerson/Maps/"..name end} end
local world=level("Test/Proto.Proto")
local function pawn(x)
    return {world=world,x=x,CharacterMovement={},GetWorld=worldOf,
        K2_GetActorLocation=function(self)return {X=self.x,Y=0,Z=0}end,
        GetBaseAimRotation=function()return {Yaw=0,Pitch=0}end, HasAuthority=function()return true end}
end
ctx={IsLocal=true,IsAuthority=true,Key="host",PlayerId=1,Pawn=pawn(0),Controller={}}
peer={IsLocal=false,IsAuthority=true,Key="peer",PlayerId=2,Pawn=pawn(45),Controller={}}
local localCtx=ctx
local protected=pawn(90)
sky.world=world;sky.GetWorld=worldOf
package.loaded.GonFishPlayers={Valid=valid, Same=function(a,b)return a and a==b end,
    Id=function(o)return valid(o) and tostring(o) end,
    Read=function(o,k)return o and o[k]end, Contexts=function()return {localCtx,peer}end,
    StillControls=function()return true end,LocalContext=function()return localCtx end}
FindAllOf=function(class)
    if class=="Ultra_Dynamic_Sky_C" then return {sky} end
    if class=="BP_ThirdPersonCharacter_C" then return {ctx.Pawn,peer.Pawn,protected} end
    return {}
end
LoopInGameThreadWithDelay=function(ms,fn) callbacks[ms]=fn end
local started,stopped=0,0
local loader=package.loadlib
package.loadlib=function(_,name)
    if name=="night_play" then return function(ok)assert(ok);started=started+1;return true end end
    return function()stopped=stopped+1 end
end
dofile(src.."/NightMusic.lua")()
package.loadlib=loader
local function hour(value)sky["Time Of Day"]=value;callbacks[1000]()end
for _,name in ipairs({"MainMenu/MainMenu.MainMenu","Lobby/Lobby.Lobby"}) do
    ctx.Pawn.world=level(name);sky.world=ctx.Pawn.world
    hour(2159);hour(2200);assert(started==0)
end
ctx.Pawn.world=world;sky.world=world
hour(0);hour(960);hour(2310);hour(100);hour(2159);assert(started==0)
hour(2200);hour(2359);hour(3);assert(started==1)
hour(500);assert(stopped==1);hour(2180);hour(2210);assert(started==2)
localCtx={Pawn=pawn(0),IsLocal=true,IsAuthority=false}
localCtx.Pawn.world=level("Test/Proto.Proto");sky.world=localCtx.Pawn.world
hour(2240);hour(10);assert(started==2 and stopped==2)
hour(2145);hour(2202);assert(started==3)
localCtx=ctx
local visuals,sparks={},{}
package.loaded.PurpleVisuals={
    orb=function(_,pos,color)local a={pos=pos,color=color};visuals[color]=a;return a end,
    move=function(a,pos)if a then a.pos=pos end end, remove=function(a)if a then a.dead=true end end,
    lightning=function(_,pos) sparks[#sparks+1]=pos.X end}
local damage,wire,keys={},{},{}
local function includes(list,item) for _,o in ipairs(list)do if o==item then return true end end end
local function target(x,y)
    return {x=x,y=y,bCanBeDamaged=true,IsA=function()return false end,GetFullName=function()return "test target" end}
end
local launchX=305
local near,far,side=target(launchX+80,0),target(launchX+1006,0),target(launchX+500,95)
local behind,tooFar=target(launchX-260,0),target(launchX+1100,0)
local trollClass={}
local function troll(x,y)
    local actor=target(x,y)
    actor.health=450
    actor.IsA=function(_,class)return class==trollClass end
    actor.IsPlayerControlled=function()return false end
    actor.CapsuleComponent={
        K2_GetComponentLocation=function()return {X=actor.x,Y=actor.y,Z=140} end,
        GetScaledCapsuleRadius=function()return 48 end,
        GetScaledCapsuleHalfHeight=function()return 150 end}
    return actor
end
local closeTroll=troll(launchX-145,0)
local farTroll=troll(launchX+970,22)
local offAxis=troll(launchX+700,180)
local latePlayer=target(launchX+610,0)
latePlayer.IsA=function()return true end
local statics={GetTimeSeconds=function()return t end,
    GetAllActorsOfClass=function(_,w,_,out)
        assert(w==world)
        for i,a in ipairs({closeTroll,farTroll,offAxis,ctx.Pawn,protected}) do out[i]=a end
    end,
    ApplyDamage=function(_,actor,amount,controller,causer)
        assert(amount==300 and controller==peer.Controller and causer==peer.Pawn)
        damage[actor]=(damage[actor] or 0)+1
        if actor.health then actor.health=actor.health-amount end
        return amount
    end}
local sys={SphereOverlapActors=function(_,_,pos,radius,types,_,ignore,out)
    assert(radius==65 and includes(ignore,ctx.Pawn) and includes(ignore,peer.Pawn) and includes(ignore,protected))
    assert(includes(types,2) and pos.Y==0 and pos.Z==45)
    for _,actor in ipairs({near,far,side,latePlayer,behind,tooFar}) do
        if (actor.x-pos.X)^2+(actor.y-pos.Y)^2<=radius^2 then out[#out+1]=actor end
    end
    -- Only the off-axis troll's large TNT sensor overlaps this stock query.
    out[#out+1]=offAxis
    return #out>0
end}
StaticFindObject=function(name)
    if name:find("BP_SleepingTroll") then return trollClass end
    return name:find("GameplayStatics") and statics or sys
end
GonFishModAPI={BindGameThreadKey=function(k,fn)keys[k]=fn end}
GonFishMultiplayer={BroadcastPurple=function(packet)wire[#wire+1]=packet end}
local config={AllowMembers=false,DebugHits=true}
dofile(src.."/HollowPurple.lua")(config)
assert(keys[0x47] and not GonFishPurpleCast(peer,1))
config.AllowMembers=true
assert(GonFishPurpleCast(peer,1) and not GonFishPurpleCast(peer,1))
callbacks[33]();local x=visuals.red.pos.X;local gap=visuals.blue.pos.Y-visuals.red.pos.Y
peer.Pawn.x=peer.Pawn.x+100;t=0.9;callbacks[33]()
assert(visuals.red.pos.X==x+100 and visuals.blue.pos.Y-visuals.red.pos.Y<gap)
t=1.36;callbacks[33]();assert(visuals.red.dead and visuals.blue.dead and not visuals.purple.dead)
t=1.48;callbacks[33]()
assert(damage[near]==1 and not damage[far] and not visuals.purple.dead)
assert(closeTroll.health==150 and farTroll.health==450 and offAxis.health==450)
-- A stalled frame still sweeps the full remaining path and hits the far end.
t=2.1;callbacks[33]();callbacks[33]()
assert(visuals.purple.dead and #wire==3 and damage[near]==1 and damage[far]==1)
assert(not damage[side] and not damage[latePlayer] and not damage[behind] and not damage[tooFar])
assert(closeTroll.health==150 and farTroll.health==150 and offAxis.health==450)
assert(#sparks==4 and sparks[1]==launchX+250 and sparks[4]==launchX+1006)
localCtx={Pawn=pawn(0),IsLocal=true,IsAuthority=false}
dofile(src.."/HollowPurple.lua")(config)
GonFishPurpleFX(localCtx,wire[1]);GonFishPurpleFX(localCtx,wire[2])
t=2.8;callbacks[33]();GonFishPurpleFX(localCtx,wire[3])
assert(#sparks==8 and damage[near]==1 and damage[far]==1)
assert(farTroll.health==150 and closeTroll.health==150)
local bolt={Deactivate=function(self)self.deactivated=true end}
local purpleAsset={}
local niagara={SpawnSystemAtLocation=function(_,w,fx,pos,rot,_,destroy,activate)
    assert(w==world and fx==purpleAsset and pos.X==launchX and rot.Yaw==90 and destroy and activate)
    return bolt
end}
StaticFindObject=function(path)
    if path=="/Script/Niagara.Default__NiagaraFunctionLibrary" then return niagara end
    if path=="/Game/Vefects/Zap_VFX/VFX/Zap/Particles/NS_Zap_05_Purple.NS_Zap_05_Purple" then return purpleAsset end
    error("unexpected visual asset "..path)
end
dofile(src.."/PurpleVisuals.lua").lightning(world,{X=launchX},{X=0,Y=1,Z=0})
assert(callbacks[350] and callbacks[350]() and bolt.deactivated)
print("Menu, lobby and late-join silence; dusk crossing on host and client; piercing line, far target, immunity, deduplication and purple lightning on peers PASS")
