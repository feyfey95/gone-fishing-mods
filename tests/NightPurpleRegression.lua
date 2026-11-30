local src=assert(arg[1])
package.path=src.."/?.lua;"..package.path
local ctx,peer,sky,callbacks,t={}, {}, {}, {}, 0
local function valid(x) return x~=nil and x.valid~=false end
local function worldOf(self) return self.world end
local world={}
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
hour(2159);assert(started==0)
hour(2200);hour(2359);hour(3);assert(started==1)
hour(500);assert(stopped==1);hour(2210);assert(started==2)
localCtx={Pawn=pawn(0),IsLocal=true,IsAuthority=false}
localCtx.Pawn.world={};sky.world=localCtx.Pawn.world
hour(2240);assert(started==3 and stopped==2)
localCtx=ctx
local visuals,impacts={},0
package.loaded.PurpleVisuals={
    orb=function(_,pos,color)local a={pos=pos,color=color};visuals[color]=a;return a end,
    move=function(a,pos)if a then a.pos=pos end end, remove=function(a)if a then a.dead=true end end,
    impact=function() impacts=impacts+1 end}
local damage,hit,wire,keys=0,false,{},{}
local function includes(list,item) for _,o in ipairs(list)do if o==item then return true end end end
local statics={GetTimeSeconds=function()return t end,
    ApplyRadialDamage=function(_,source,amount,pos,radius,_,ignore,causer,controller,full,channel)
        assert(source==peer.Pawn and causer==source and controller==peer.Controller)
        assert(amount==300 and radius==1000 and full and channel==3)
        assert(includes(ignore,ctx.Pawn) and includes(ignore,peer.Pawn) and includes(ignore,protected))
        assert(pos.X==550);damage=damage+1
    end}
local sys={SphereTraceSingleForObjects=function(_,_,a,b,radius,_,_,ignore,_,out)
    assert(b.X>a.X and radius==55 and includes(ignore,ctx.Pawn))
    if hit then out.ImpactPoint={X=550,Y=0,Z=45} end
    return hit
end}
StaticFindObject=function(name)return name:find("GameplayStatics") and statics or sys end
GonFishModAPI={BindGameThreadKey=function(k,fn)keys[k]=fn end}
GonFishMultiplayer={BroadcastPurple=function(packet)wire[#wire+1]=packet end}
local config={AllowMembers=false}
dofile(src.."/HollowPurple.lua")(config)
assert(keys[0x47] and not GonFishPurpleCast(peer,1))
config.AllowMembers=true
assert(GonFishPurpleCast(peer,1) and not GonFishPurpleCast(peer,1))
callbacks[33]();local x=visuals.red.pos.X;local gap=visuals.blue.pos.Y-visuals.red.pos.Y
peer.Pawn.x=peer.Pawn.x+100;t=0.9;callbacks[33]()
assert(visuals.red.pos.X==x+100 and visuals.blue.pos.Y-visuals.red.pos.Y<gap)
t=1.36;callbacks[33]();assert(visuals.red.dead and visuals.blue.dead and not visuals.purple.dead)
t=1.42;hit=true;callbacks[33]();callbacks[33]()
assert(visuals.purple.dead and #wire==3 and damage==1 and impacts==1)
localCtx={Pawn=pawn(0),IsLocal=true,IsAuthority=false}
dofile(src.."/HollowPurple.lua")(config)
for _,packet in ipairs(wire) do GonFishPurpleFX(localCtx,packet) end
assert(impacts==2 and damage==1)
print("Night rollover, late join, new night, follow/merge, server hit, player immunity and client-only FX PASS")
