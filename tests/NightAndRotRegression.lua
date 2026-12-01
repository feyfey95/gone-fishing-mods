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
local raw39,raw40,cooked59,cooked60=fish(39,1),fish(40,1),fish(59,1),fish(60,1)
for _,f in ipairs(actors) do f["isCooked?"]=false end
cooked59["isCooked?"],cooked60["isCooked?"]=true,true
local fresh=fish(0,0,{["isCooked?"]=false})
local special=fish(1,1,{heart=true,["isCooked?"]=false})
local carried=fish(3,1,{["isCooked?"]=true,parent=obj({})})
local hooks,queue,objects={},{},{}
function RegisterHook(path,f) hooks[path:match(":([^:]+)$")]=f end
function RegisterLoadMapPostHook(f) end
function ExecuteInGameThreadWithDelay(_,f)queue[#queue+1]=f end
function StaticFindObject(path)
    if path:find("BP_Fish_Heart",1,true) then return heart end
    objects[path]=objects[path] or obj({})
    return objects[path]
end
local function param(x)return {get=function()return x end}end
local function flush()while #queue>0 do table.remove(queue,1)() end end
require("RottenFish")();flush()
assert(not timers[250],"fish cleanup must not poll")
hooks.FishRotSvr(param(raw39));flush();assert(not raw39.dead)
owner.authority=false
hooks["New Day _ Rot"](param(raw39),param(2),param(3));hooks.FishRotSvr(param(raw39));flush()
assert(not raw39.dead)
owner.authority=true
for _,f in ipairs(actors) do hooks["New Day _ Rot"](param(f),param(2),param(3)) end
assert(not raw39.dead)
raw39.PointValue=35
for _,f in ipairs(actors) do hooks.FishRotSvr(param(f)) end
flush()
assert(raw39.dead and cooked59.dead and not raw40.dead and not cooked60.dead)
assert(not fresh.dead and not special.dead and not carried.dead)
print("Wake-only post-rot cleanup, strict raw 40/cooked 60 boundaries, authority and protected items PASS")
