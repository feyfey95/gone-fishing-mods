local dir=assert(arg[1])
package.path=dir.."/?.lua;"..package.path
local function obj(t)
    function t:IsValid() return true end
    function t:GetAddress() return tostring(self) end
    return t
end
local world,cls=obj({}),obj({})
local owner=obj({authority=true,HasAuthority=function(self)return self.authority end,
    IsLocalController=function()return true end,GetWorld=function()return world end})
local state=obj({TotemAmount=1,AllTotemSpawns={1,2,3,4},AllTotemSpawnTransforms={1,2,3},
    tempTotems={222},Day=14,GetClass=function()return cls end,HasAuthority=function()return owner.authority end,
    ForceNetUpdate=function()end})
local gi=obj({totemsIDS={222},Gold=777})
local static=obj({GetGameState=function()return state end,GetGameInstance=function()return gi end})
function StaticFindObject(path)
    if path=="/Script/Engine.Default__GameplayStatics" then return static end
    assert(path=="/Game/GameState/BP_GameState.BP_GameState_C")
    return cls
end
local rows={
    [50]={"LeviathansTotem","Totem_BigFishModifier","BP_TotemOfTheLeviathan_C"},
    [51]={"GoldenCatchTotem","Totem_GoldenCatchValueModifer","BP_GoldenCatchTotem_C"},
    [52]={"FishFrenzyTotem","Totem_FishFrenzyModifer","BP_FishFrenzyTotem_C"}
}
local actors={PlayerController={owner}}
for _,r in pairs(rows) do
    local bought,level=r[1].."Bought?",r[1].."Level"
    actors[r[3]]={}
    state[bought],gi[bought],state[level],gi[level],state[r[2]]=false,false,0,0,1
    state["OnRep_"..level]=function(self) self[r[2]]=1+self[level]*0.1 end
end
function FindAllOf(name) return assert(actors[name]) end
function IsInGameThread() return true end
local calls,keys,queue,last=0,{},{},nil
function state:SVR_TOTEMSPAWN(id,skip)
    assert(rows[id] and skip and owner.authority)
    self.TotemAmount=self.TotemAmount+1
    calls=calls+1
end
function ExecuteInGameThreadWithDelay(_,f)queue[#queue+1]=f end
ModifierKey={CONTROL="ctrl",ALT="alt"}
-- Totems are changed only from the Esc panel: binding any key is a failure.
GonFishModAPI={
    BindGameThreadKey=function() error("totem controls must not bind hotkeys") end,
    SendLocalChatMessage=function(_,msg)last=msg end
}
function RegisterKeyBind() error("totem controls must not bind hotkeys") end
-- The former hotkey steps, driven through the panel API (F9 type, F10 level,
-- F11 effect, F12 apply; with alt: F9 replace source, F12 replace).
local function press(key,modifier)
    local api=GonFishTotems
    if key==123 then return modifier=="alt" and api.Replace() or api.Apply() end
    local n=#api.Types()
    if n==0 then return end
    local s=api.Selection()
    if key==120 and modifier=="alt" then return api.SelectSource(s.source%n+1) end
    if key==120 then return api.SelectType(s.type%n+1) end
    if key==121 then return api.SelectLevel((s.level+1)%4) end
    if key==122 then return api.SelectMode(s.mode%#s.modes+1) end
end
local function flush() while #queue>0 do table.remove(queue,1)() end end
local function place(id)
    local row=rows[id]
    actors[row[3]]={obj({GetWorld=function()return world end})}
    state[row[1].."Bought?"]=true
end
require("TotemControls")({EffectOverrides={[52]=0.4}})
owner.authority=false
press(123);press(123,"alt");assert(calls==0 and #gi.totemsIDS==1)
owner.authority=true
press(121);press(122);assert(state.LeviathansTotemLevel==0)
press(123);press(123);assert(calls==1)
flush();press(123);assert(calls==1,"timeout must not allow a duplicate")
place(50);state["LeviathansTotemBought?"]=false;press(123)
assert(state["LeviathansTotemBought?"])
assert(gi.totemsIDS[1]==222 and gi.totemsIDS[2]==50 and gi["LeviathansTotemBought?"])
assert(gi.LeviathansTotemLevel==1 and state.Totem_BigFishModifier==1.25)
press(123);assert(#gi.totemsIDS==2 and calls==1 and state.Totem_BigFishModifier==1.25)
press(122);press(122);press(122);press(123);assert(state.Totem_BigFishModifier==1.1)
press(120);state.TotemAmount=3;state.AllTotemSpawnTransforms={};press(123);assert(calls==1,"no free native slot")
state.TotemAmount=4;press(123);assert(calls==1)
press(123,"alt")
assert(gi.totemsIDS[1]==222 and gi.totemsIDS[2]==51 and #gi.totemsIDS==2)
assert(state["GoldenCatchTotemBought?"] and gi["GoldenCatchTotemBought?"])
assert(not state["LeviathansTotemBought?"] and not gi["LeviathansTotemBought?"])
assert(gi.GoldenCatchTotemLevel==1 and gi.LeviathansTotemLevel==1)
press(120);press(123);assert(calls==1 and not gi["FishFrenzyTotemBought?"])
assert(gi.Gold==777 and state.Day==14 and state.TotemAmount==4 and #state.tempTotems==1 and state.tempTotems[1]==222)
world=obj({});state.TotemAmount=1;state.AllTotemSpawnTransforms={1,2,3}
press(122);press(122);press(122);press(122);press(123);place(52);flush()
assert(calls==2 and gi.totemsIDS[3]==52 and state.Totem_FishFrenzyModifer==0.4)
-- Esc panel API: same selection state as the hotkeys, same apply path.
local api=assert(GonFishTotems)
local s=api.Selection(); assert(s.type==3 and s.mode==5 and #s.modes==5 and s.modes[5]==0.4)
local cur=api.Current()
assert(cur[3].placed and cur[3].level==1 and cur[3].effect==0.4 and not cur[1].placed and cur[2].placed,"current snapshot")
api.SelectLevel(3); api.SelectMode(2)
api.SelectLevel(4); api.SelectLevel(1.5); api.SelectMode(9); api.SelectType(9)
s=api.Selection(); assert(s.type==3 and s.level==3 and s.mode==2,"out-of-range selections ignored")
api.SelectType(3); assert(api.Selection().mode==2,"re-selecting the same type keeps the effect")
local _,before=api.LastMessage()
api.Apply()
local message,after=api.LastMessage()
assert(after==before+1 and message:find("native level 3",1,true) and not message:find('[\128-\255]'))
assert(state.FishFrenzyTotemLevel==3 and gi.FishFrenzyTotemLevel==3 and state.Totem_FishFrenzyModifer==0.75 and calls==2)
press(120); assert(api.Selection().type==1 and api.Selection().mode==1,"hotkey and panel share selection")
api.SelectType(2); assert(api.Selection().mode==1 and #api.Selection().modes==4)
api.SelectSource(3); assert(api.Selection().source==3)
owner.authority=false
assert(api.Current()==nil); api.Apply(); assert(select(1,api.LastMessage()):find("Host only",1,true))
api.Replace(); assert(calls==2 and gi.totemsIDS[3]==52,"non-host replace refused")
owner.authority=true
print("Esc panel totem API: shared selection, bounds, snapshot, apply and host-only refusal PASS")
print("Totem authority, native levels, modifiers, delayed spawn, deduplication, capacity and one-for-one replacement PASS")
