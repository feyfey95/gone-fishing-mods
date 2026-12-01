local dir=assert(arg[1]); package.path=dir.."/?.lua;"..package.path
local function obj(o)
    function o:IsValid() return not self.dead end
    function o:GetAddress() return tostring(self) end
    return o
end
local world=obj({GetFullName=function()return "World /Game/TheSwamp" end})
local here=world
local owner=obj({IsLocalController=function()return true end,authority=true,
    HasAuthority=function(self)return self.authority end,GetWorld=function()return here end})
local sky=obj({GetWorld=function()return world end,["Night Brightness"]=0.4})
function FindAllOf(name)
    if name=="PlayerController" then return {owner} end
    if name=="Ultra_Dynamic_Sky_C" then return {sky} end
    error(name)
end
function IsInGameThread()return true end
local timers={}
function LoopInGameThreadWithDelay(ms,fn)timers[ms]=fn end
require("NightVisibility")()
local function at(t) sky["Time Of Day"]=t;timers[1000]();return sky["Night Brightness"] end
assert(at(1200)==0.4)
local dusk=at(1950);assert(dusk>0.4 and dusk<0.50)
assert(at(2300)==0.5 and at(200)==0.5 and at(600)==dusk and at(700)==0.4)
sky["Night Brightness"]=0;assert(at(2400)==0.1)
here=obj({GetFullName=function()return "World /Game/MainMenu/" end});at(0);assert(sky["Night Brightness"]==0)
print("Swamp dusk, midnight, dawn, zero-brightness floor and original map restoration PASS")
here=world
local heart=obj({});local fishClass=obj({});local actors={}
local function fish(value,rot,fields)
    local f=obj(fields or {})
    f.PointValue,f.rotCount=value,rot
    function f:IsA(c)return c==heart and self.heart end
    function f:GetWorld()return world end
    function f:HasAuthority()return true end
    function f:GetAttachParentActor()return self.parent end
    function f:K2_DestroyActor() assert(owner.authority);self.dead=true end
    actors[#actors+1]=f;return f
end
local under,equal,over,fresh=fish(29,1),fish(30,2),fish(30.1,2),fish(0,0)
local special,held=fish(10,1,{heart=true}),fish(1,1,{["bPickedUp?"]=true})
local carried=fish(20,2,{parent=obj({})})
for i=1,14 do fish(1,1) end
local queries=0
local statics=obj({GetAllActorsOfClass=function(_,w,c,out)
    assert(w==world and c==fishClass and owner.authority); queries=queries+1
    for i,f in ipairs(actors)do out[i]=f end
end})
function StaticFindObject(path)
    if path:find("GameplayStatics",1,true) then return statics end
    if path:find("Heart",1,true) then return heart end
    return fishClass
end
require("RottenFish")()
owner.authority=false;timers[250]();assert(not under.dead and queries==0)
owner.authority=true;timers[250]()
assert(under.dead and equal.dead and not over.dead and not fresh.dead)
assert(not special.dead and not carried.dead and not held.dead and not actors[13].dead)
timers[250]();assert(actors[13].dead and queries==1)
print("Host-only rot cleanup, 30-point boundary, fresh catches, heart, carried fish and bounded batches PASS")
