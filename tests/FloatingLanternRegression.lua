local src=assert(arg[1]);package.path=src.."/?.lua;"..package.path
local id=0
local function obj(t)
    t=t or {}; id=id+1; t.id=id
    function t:IsValid() return not self.dead end
    function t:GetAddress() return self.id end
    return t
end
local world,other=obj(),obj()
local authority,sim,overlap=true,false,true
local waterHeight=84
local pc=obj({GetWorld=function()return world end,IsLocalController=function()return true end,
    HasAuthority=function()return authority end,Pawn=obj({GetWorld=function()return world end})})
local mesh=obj({p={X=1,Y=2,Z=74},velocity={X=7,Y=9,Z=-12}})
function mesh:K2_GetComponentLocation() return self.p end
function mesh:IsSimulatingPhysics() return sim end
function mesh:GetPhysicsLinearVelocity() return self.velocity end
function mesh:SetPhysicsLinearVelocity(v) self.velocity=v end
function mesh:K2_SetWorldLocation(v) self.p={X=v.X,Y=v.Y,Z=v.Z} end
local lampClass=obj()
local root=obj({Mobility=2})
local lamp=obj({StaticMesh=mesh,RootComponent=root,p={X=1,Y=2,Z=70},w=world})
function lamp:GetClass() return lampClass end
function lamp:GetWorld() return self.w end
function lamp:HasAuthority()return authority end
function lamp:GetAttachParentActor() return self.parent end
function lamp:K2_GetActorLocation() return self.p end
function lamp:K2_SetActorLocation(v)
    assert(authority)
    if not sim then mesh.p={X=v.X,Y=v.Y,Z=mesh.p.Z+v.Z-self.p.Z} end
    self.p=v
end
function lamp:SetReplicateMovement(v) assert(authority); self.bReplicateMovement=v end
function lamp:SetReplicates(v) assert(authority); self.bReplicates=v end
local shape=obj({distance=1000,GetClosestPointOnCollision=function(self)return self.distance end})
local water=obj({GetWaterSurfaceInfoAtLocation=function(_,pos,out)out.Z=waterHeight end})
local lake=obj({GetComponentByClass=function()return shape end,GetWorld=function()return world end,
    GetWaterBodyComponent=function()return water end})
local system=obj({SphereOverlapActors=function(_,actor,pos,r,types,cls,ignored,out)
    if overlap then out[1]=lake end
    return overlap
end})
local otherLamp=obj({GetClass=function()return obj() end})
function FindAllOf(cls)
    if cls=="PlayerController" then return {pc} elseif cls=="BP_Lantern_C" then return {otherLamp,lamp}
    elseif cls=="WaterBodyLake" then return {lake} end
end
function StaticFindObject(path)
    if path:find("BP_Lantern",1,true) then return lampClass end
    if path:find("Kismet",1,true) then return system end
    return obj()
end
function IsInGameThread()return true end
function FName(n)return n end
local tick
function LoopInGameThreadWithDelay(_,cb) tick=cb end
require("FloatingLantern")()
tick();assert(mesh.p.Z==88 and lamp.p.Z==84 and lamp.bReplicates and lamp.bReplicateMovement)
mesh.p.Z=170;tick();assert(mesh.p.Z==170)
mesh.p.Z=20;overlap=false;tick();assert(mesh.p.Z==20)
shape.distance=0;sim=true;mesh.p={X=7,Y=10,Z=72};tick()
assert(lamp.p.X==7 and lamp.p.Z==88 and mesh.p.Z==88 and mesh.velocity.X==7 and mesh.velocity.Z==0)
mesh.p.Z=40;lamp.parent=obj();tick();assert(mesh.p.Z==40)
lamp.parent=nil;lamp["isLocked?"]=true;tick();assert(mesh.p.Z==40)
lamp["isLocked?"]=false;authority=false;tick();assert(mesh.p.Z==88 and mesh.p.X==7)
world=other;mesh.p.Z=5;tick();assert(mesh.p.Z==5)
print("Floating lantern uses local water height, preserves land/air/held items, host pickup follows detached physics and client display follows host PASS")
