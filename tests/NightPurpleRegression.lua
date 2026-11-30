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
local visuals,sounds,packets,keys={},{},{},{}
package.loaded.PurpleVisuals={
    orb=function(_,pos,color) local obj={pos=pos}; visuals[color]=obj;return obj end,
    move=function(obj,pos) if obj then obj.pos=pos end end,
    remove=function(obj) if obj then obj.dead=true end end,
    thunder=function(w,pos) assert(w==world); sounds[#sounds+1]=pos end,
}
local playerClass={}
local actorClass,componentClass={},{}
local monsterClass={GetFName=function()return {ToString=function()return "BP_SleepingTroll_C" end} end}
local monster={GetClass=function()return monsterClass end,GetFullName=function()return "Troll" end,
    PlayerState={},Controller={},health=1000,HasAuthority=function()return true end}
local function asActor(actor)
    actor.IsA=function(_,class)return class==actorClass end
    actor.GetWorld=function()return world end
    return actor
end
asActor(monster);asActor(ctx.Pawn)
local function mesh(owner)
    return {IsA=function(_,class)return class==componentClass end, GetOwner=function()return owner end,
        GetFullName=function()return "SkeletalMeshComponent "..owner:GetFullName()..".CharacterMesh0" end}
end
local trollMesh=mesh(monster)
ctx.Pawn.GetFullName=function()return "Player" end
local shots,damage=0,0
local blocker,component,hitDistance=trollMesh,nil,610
local statics={GetTimeSeconds=function()return t end,
    ApplyDamage=function(_,actor,amount,controller,source)
        assert(actor==monster and amount==300 and controller==peer.Controller and source==peer.Pawn)
        actor.health=actor.health-amount
        damage=damage+1
        return 300
    end}
local cameraOrigin={X=100,Y=160,Z=190}
ctx.Controller.PlayerCameraManager={GetCameraLocation=function()return cameraOrigin end,
    GetCameraRotation=function()return {Yaw=90,Pitch=0}end}
local system={LineTraceSingle=function(_,source,eye,finish,channel,complex,ignore,debug,out,ignoreSelf)
    shots=shots+1
    assert(ignore[1]==source and #ignore==1 and channel==0 and complex==false and debug==0 and ignoreSelf)
    if source==ctx.Pawn then
        assert(eye==cameraOrigin and math.abs(finish.X-eye.X)<0.01 and finish.Y-eye.Y==1166)
    else
        assert(source==peer.Pawn and eye.X==peer.Pawn.x and eye.Z==45 and finish.X-eye.X==1166)
    end
    if not blocker then return false end
    out.ImpactPoint={X=eye.X+hitDistance,Y=eye.Y,Z=eye.Z}
    out.HitObjectHandle={ReferenceObject={Get=function()return blocker end}}
    if component then out.Component={Get=function()return component end} end
    return true
end}
StaticFindObject=function(path)
    if path:find("GameplayStatics") then return statics end
    if path:find("ThirdPerson") then return playerClass end
    if path=="/Script/Engine.Actor" then return actorClass end
    if path=="/Script/Engine.ActorComponent" then return componentClass end
    return system
end
GonFishModAPI={BindGameThreadKey=function(k,fn)keys[k]=fn end}
GonFishMultiplayer={BroadcastPurple=function(packet)packets[#packets+1]=packet end}
local clock=100
local oldTime=os.time
os.time=function()return clock end
local config={AllowMembers=false,DebugHits=true}
dofile(src.."/HollowPurple.lua")(config)
assert(keys[0x43] and not keys[0x47] and not GonFishPurpleCast(peer,1))
config.AllowMembers=true
assert(GonFishPurpleCast(peer,1) and not GonFishPurpleCast(peer,1))
callbacks[33]();local x=visuals.red.pos.X;local gap=visuals.blue.pos.Y-visuals.red.pos.Y
t=0.9;peer.Pawn.x=peer.Pawn.x+100;callbacks[33]()
assert(visuals.red.pos.X==x+100 and visuals.blue.pos.Y-visuals.red.pos.Y<gap)
t=1.36;callbacks[33]();assert(shots==1 and damage==1 and monster.health==700 and #sounds==1 and #packets==2)
local fly=packets[2]
assert(fly:match(" fly ") and fly:match(" 450$"))
t=2;callbacks[33]()
assert(visuals.purple.dead and visuals.purple.pos.X==peer.Pawn.x+610)
-- Point-blank hit before the visual muzzle and a teammate blocking the next shot.
clock=106;hitDistance=40;component=trollMesh;blocker=monster;assert(GonFishPurpleCast(peer,2));t=3.4;callbacks[33]()
assert(shots==2 and damage==2 and monster.health==400 and packets[#packets]:match(" 0$"))
clock=112;blocker=mesh(ctx.Pawn);component=nil;assert(GonFishPurpleCast(peer,3));t=4.8;callbacks[33]()
assert(shots==3 and damage==2)
clock=118;blocker=nil;keys[0x43]();t=6.2;callbacks[33]()
assert(shots==4 and damage==2 and packets[#packets]:match(" 1006$"))
-- A stale component can accompany a valid direct actor handle.
clock=124;blocker=monster;component=mesh(monster);component.valid=false
assert(GonFishPurpleCast(peer,4));t=7.6;callbacks[33]()
assert(shots==5 and damage==3 and monster.health==100)
-- An orphan or an owner from another world must never be passed to ApplyDamage.
clock=130;component=nil;blocker=mesh(monster);blocker.GetOwner=function()return nil end
assert(GonFishPurpleCast(peer,5));t=9;callbacks[33]()
local foreign=asActor({});foreign.GetWorld=function()return level("Other") end
clock=136;blocker=mesh(foreign);assert(GonFishPurpleCast(peer,6));t=10.4;callbacks[33]()
assert(shots==7 and damage==3)
localCtx={Pawn=pawn(0),IsLocal=true,IsAuthority=false}
dofile(src.."/HollowPurple.lua")(config)
GonFishPurpleFX(localCtx,packets[1]);GonFishPurpleFX(localCtx,fly);GonFishPurpleFX(localCtx,fly)
t=11.2;callbacks[33]();GonFishPurpleFX(localCtx,fly)
assert(shots==7 and damage==3 and #sounds==8 and visuals.purple.dead)
os.time=oldTime
local clip={}
local plays=0
statics.SpawnSoundAtLocation=function(_,w,asset,_,_,vol,pitch,offset,_,_,autoDestroy)
    assert(w==world and asset==clip and vol>0 and pitch==1 and offset==0 and autoDestroy)
    plays=plays+1
end
StaticFindObject=function(path)
    if path=="/Script/Engine.Default__GameplayStatics" then return statics end
    if path=="/Game/UltraDynamicSky/Sound/Close_Thunder/CloseThunder_1.CloseThunder_1" then return clip end
end
dofile(src.."/PurpleVisuals.lua").thunder(world,cameraOrigin)
assert(plays==1)
print("Night timing, musket trace, mesh owner damage, orphan and foreign world rejection, protected player mesh and multiplayer effects PASS")
