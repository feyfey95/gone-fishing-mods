package.path=assert(arg[1]).."/?.lua;"..package.path
local world,cls,fn={},{},{}
local authority=true
local owner={HasAuthority=function()return authority end}
local function actor(t)
    t.GetWorld=function()return world end
    t.HasAuthority=function()return true end
    t.GetAttachParentActor=function()end
    return t
end
local cabin={IsA=function(_,c)return c==cls end}
local pan={K2_GetComponentLocation=function()return {X=2,Y=8,Z=12} end}
local stove=actor({GetParentActor=function()return cabin end,fishLandingLocation=pan})
local worm=actor({})
local moved
local fish=actor({K2_GetActorLocation=function()return {X=0,Y=0,Z=0} end,K2_SetActorLocation=function(_,p)moved=p end,ForceNetUpdate=function()end})
local stoves={stove}
function FindAllOf(k)if k=="BP_StoveLarge_C" then return stoves end; error("Unexpected stove class: "..k) end
function StaticFindObject(k)return k:find("SetPointValue",1,true) and fn or cls end
local hook
function RegisterHook(_,f)hook=f end
function RegisterLoadMapPostHook()end
function ExecuteInGameThreadWithDelay(_,f)f()end
function FName(s)return s end
package.loaded.GonFishPlayers={Valid=function(o)return type(o)=="table" end,Id=function(o)return o end,
    Same=function(a,b)return a==b end,LocalWorld=function()return world,owner end,Read=function(o,k)return o[k]end}
require("WormHearth")()
local function deliver()hook({get=function()return worm end},nil,nil,{get=function()return fish end})end
authority=false;deliver();assert(not moved)
authority=true;deliver();assert(moved and moved.X==2 and moved.Y==8 and moved.Z==57)
moved=nil;stoves={};deliver();assert(not moved)
print("Worm return uses the outdoor grill and preserves native delivery without a stove PASS")
