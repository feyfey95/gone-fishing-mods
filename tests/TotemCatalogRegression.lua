-- Full DT_Totems catalog: every row with GameState fields is listed, unverified rows
-- get native levels only, empty native lists on a new world can still spawn.
-- IDs 60-63 are test values, not claims about the game's real rows.
local dir=assert(arg[1]); package.path=dir.."/?.lua;"..package.path
local function obj(t)
    t=t or {}
    function t:IsValid() return not self.dead end
    function t:GetAddress() return tostring(self) end
    return t
end
local function name(s) return obj({ToString=function() return s end}) end
local world,cls=obj(),obj()
local owner=obj({authority=true,HasAuthority=function(self)return self.authority end,
    IsLocalController=function()return true end,GetWorld=function()return world end})
local state=obj({TotemAmount=0,AllTotemSpawns={},AllTotemSpawnTransforms={},tempTotems={},
    GetClass=function()return cls end,HasAuthority=function()return owner.authority end,ForceNetUpdate=function()end})
local gi=obj({totemsIDS={}})
local static=obj({GetGameState=function()return state end,GetGameInstance=function()return gi end})
local prefixes={LeviathansTotem=50,GoldenCatchTotem=51,FishFrenzyTotem=52,
    TimelessLightTotem=60,GildedFlowTotem=61,BountifulBaitTotem=62,SlowingMetabolismTotem=63}
local modifiers={"Totem_BigFishModifier","Totem_GoldenCatchValueModifer","Totem_FishFrenzyModifer",
    "Totem_BaitSpawnMultiplier","Totem_QuotaModifier","Totem_UpgradeCostModifier","Totem_DaylightLengthModifier"}
for _,m in ipairs(modifiers) do state[m]=1 end
for prefix in pairs(prefixes) do
    state[prefix.."Level"],gi[prefix.."Level"]=0,0
    state[prefix.."Bought?"],gi[prefix.."Bought?"]=false,false
    state["OnRep_"..prefix.."Level"]=function(self)
        if prefix=="BountifulBaitTotem" then self.Totem_BaitSpawnMultiplier=1+self[prefix.."Level"]*0.5 end
    end
end
-- DT_Totems: seven totems, a non-totem row without GameState fields, and a row whose
-- English name contains non-ASCII text.
local rowsData={
    {"LeviathansTotem",50,"Leviathan's Totem"},{"GoldenCatchTotem",51,"Golden Catch Totem"},
    {"FishFrenzyTotem",52,"Fish Frenzy Totem"},{"SlowingMetabolismTotem",63,"Slowing Metabolism"},
    {"TimelessLightTotem",60,"Timeless Light \226\128\148 Totem"},{"GildedFlowTotem",61,"Gilded Flow Totem"},
    {"BountifulBaitTotem",62,"Bountiful Bait Totem"},{"QuotaTotem",70,"Quota Totem"},
}
local keys={ItemName="ItemName_14_X",Description="Description_13_X",ItemID="ItemID_10_X",EngName="EngName_20_X"}
local dt=obj({GetFullName=function() return "DataTable /Game/Characters/Trader/DT_Totems.DT_Totems" end})
-- arg[2]=="row-schema": no row-struct accessor; field names come from the row itself.
local rowSchema=arg[2]=="row-schema"
local function properties(_,fn)
    for _,k in pairs(keys) do if fn(name("StructProperty /Script/X:"..k)) then return end end
end
function dt:GetRowStruct()
    if rowSchema then error("no row struct accessor") end
    return {ForEachProperty=properties}
end
function dt:ForEachRow(fn)
    for _,r in ipairs(rowsData) do
        -- Plain table like a UE4SS struct row: no IsValid.
        local row={[keys.ItemID]=r[2],[keys.EngName]=r[3],[keys.ItemName]=name("ZH-"..r[1]),[keys.Description]=name("DESC-"..r[1])}
        if rowSchema then row.ForEachProperty=properties end
        if fn(name(r[1]),row) then return end
    end
end
local points={}
for i=1,4 do points[i]=obj({GetWorld=function()return world end}) end
local spawned={}
function StaticFindObject(path)
    if path=="/Script/Engine.Default__GameplayStatics" then return static end
    if path=="/Game/GameState/BP_GameState.BP_GameState_C" then return cls end
    if path=="/Game/Characters/Trader/DT_Totems.DT_Totems" then return dt end
    error("unexpected "..path)
end
local actors={PlayerController={owner},TotemSpawnLocation_C=points,
    BP_TotemOfTheLeviathan_C={},BP_GoldenCatchTotem_C={},BP_FishFrenzyTotem_C={}}
function FindAllOf(n) return assert(actors[n],n) end
function IsInGameThread() return true end
local calls,queue,last={},{},nil
-- Read-only watchers: the module hooks the game's totem server functions.
local hooks={}
function RegisterHook(path,fn) hooks[path:match(":(.+)$")]=fn end
-- "respawn": what the game did on the test map for the fourth totem (it calls
-- RemoveAllTotems and every placed totem survives). "clear": others are lost.
local fourthBranch=nil
function state:SVR_TOTEMSPAWN(id,skip)
    assert(skip and owner.authority)
    calls[#calls+1]=id
    -- The native spawn fills the per-map lists on first use.
    if #self.AllTotemSpawns==0 then self.AllTotemSpawns={1,2,3,4};self.AllTotemSpawnTransforms={1,2,3,4} end
    table.remove(self.AllTotemSpawnTransforms)
    self.TotemAmount=self.TotemAmount+1
    if fourthBranch and hooks.RemoveAllTotems_SVR_Gamestate then
        hooks.RemoveAllTotems_SVR_Gamestate({get=function()return state end})
    end
    if fourthBranch=="clear" then
        for prefix in pairs(prefixes) do self[prefix.."Bought?"]=false end
    end
    for prefix,pid in pairs(prefixes) do if pid==id then self[prefix.."Bought?"]=true end end
end
function ExecuteInGameThreadWithDelay(_,f) queue[#queue+1]=f end
local function flush() while #queue>0 do table.remove(queue,1)() end end
ModifierKey={CONTROL="ctrl",ALT="alt"}
GonFishModAPI={BindGameThreadKey=function()end,SendLocalChatMessage=function(_,m)
    assert(not m:find("[\128-\255]"),"chat must stay ASCII: "..m); last=m end}
local realPrint=print; print=function()end
require("TotemControls")({EffectOverrides={[62]=3,[52]=0.4}})
local api=GonFishTotems
local types=api.Types()
assert(#types==7,"all seven totems listed, non-totem row excluded: "..#types)
for i=2,#types do assert(types[i-1].id<types[i].id,"sorted by ItemID") end
local byId={}; for i,k in ipairs(types) do byId[k.id]=i end
assert(types[byId[50]].verified and types[byId[50]].effect=="Totem_BigFishModifier")
local light=types[byId[60]]
assert(not light.verified and not light.effect and light.zh=="ZH-TimelessLightTotem" and light.description=="DESC-TimelessLightTotem")
assert(light.label=="Timeless Light  Totem" or light.label:find("^Timeless Light"),"non-ASCII stripped from chat label")
-- Unverified rows: native effect only, even with a configured override.
api.SelectType(byId[62]); local s=api.Selection()
assert(#s.modes==1 and s.modes[1]==false,"unverified type offers native effect only")
api.SelectType(byId[52]); assert(#api.Selection().modes==5)
-- Empty native lists on a new world: spawn uses the map's spawn points.
api.SelectType(byId[62]); api.SelectLevel(2); api.Apply(); flush()
assert(#calls==1 and calls[1]==62,"spawned on a world whose native lists were empty")
assert(state.BountifulBaitTotemLevel==2 and gi.BountifulBaitTotemLevel==2 and gi["BountifulBaitTotemBought?"])
assert(gi.totemsIDS[1]==62 and state.Totem_BaitSpawnMultiplier==2,"native refresh applied the level")
assert(last:find("native level 2",1,true) and not last:find("effect x",1,true))
local cur=api.Current()
assert(#cur==7 and cur[byId[62]].placed and cur[byId[62]].level==2 and cur[byId[62]].effect==nil and not cur[byId[60]].placed)
-- Placed unverified type: later applies edit in place without another spawn.
api.SelectLevel(3); api.Apply(); assert(#calls==1 and state.BountifulBaitTotemLevel==3)
-- Replace between unverified types uses Bought? flags.
api.SelectSource(byId[62]); api.SelectType(byId[61]); api.SelectLevel(1); api.Replace()
assert(gi.totemsIDS[1]==61 and gi["GildedFlowTotemBought?"] and not gi["BountifulBaitTotemBought?"] and gi.GildedFlowTotemLevel==1)
-- A map without spawn points is refused without calling the native spawn.
world=obj(); state.TotemAmount=0; state.AllTotemSpawns={}; state.AllTotemSpawnTransforms={}
actors.TotemSpawnLocation_C={}
api.SelectType(byId[60]); api.Apply()
assert(#calls==1 and last:find("No native totem spawn points",1,true))
assert(hooks.SVR_TOTEMSPAWN and hooks.RemoveAllTotems_SVR_Gamestate and hooks.SVR_UpdateTotem,"native totem calls are watched")
-- Fourth totem: allowed through the native spawn while a native slot is free.
local function fourthWorld()
    world=obj(); actors.TotemSpawnLocation_C=points
    for prefix in pairs(prefixes) do state[prefix.."Bought?"],gi[prefix.."Bought?"]=false,false end
    for _,prefix in ipairs({"TimelessLightTotem","GildedFlowTotem","BountifulBaitTotem"}) do
        state[prefix.."Bought?"],gi[prefix.."Bought?"]=true,true
    end
    state.TotemAmount=3; state.AllTotemSpawns={1,2,3,4}; state.AllTotemSpawnTransforms={1}
    gi.totemsIDS={61,60,62}; state.tempTotems={61,60,62}
end
-- As on the test map: the game calls RemoveAllTotems after the fourth spawn and
-- every placed totem survives; that is not a removal, the level is applied.
fourthWorld(); fourthBranch="respawn"
api.SelectType(byId[63]); api.SelectLevel(1); api.Apply(); flush()
assert(#calls==2 and calls[2]==63 and state.TotemAmount==4 and gi["SlowingMetabolismTotemBought?"] and gi.totemsIDS[4]==63)
assert(last:find("native level 1",1,true) and not last:find("Warning",1,true),"fourth totem placed and set")
api.SelectType(byId[50]); api.Apply(); assert(#calls==2 and last:find("slots full",1,true),"no fifth totem")
-- If the game really clears the other totems, no level is written and the host is told.
fourthWorld(); fourthBranch="clear"
api.SelectType(byId[63]); api.SelectLevel(2); api.Apply(); flush()
assert(#calls==3 and last:find("Warning: the game removed other totems",1,true) and last:find("Timeless Light",1,true))
assert(gi.SlowingMetabolismTotemLevel==1,"no level written after a removal")
fourthBranch=nil
-- Without the table, only rows observed in game remain (this double spells
-- BountifulBaitTotem, so the table-less fallback finds five of them).
package.loaded.TotemControls=nil
StaticFindObject=function(path)
    if path=="/Game/Characters/Trader/DT_Totems.DT_Totems" then return nil end
    if path=="/Script/Engine.Default__GameplayStatics" then return static end
    return cls
end
actors.DataTable={}
require("TotemControls")({})
assert(#GonFishTotems.Types()==5 and GonFishTotems.Types()[1].id==50 and GonFishTotems.Types()[4].id==53)
-- Real DT_Totems IDs seen in game. UE4SS property names are case-insensitive
-- (FName), which is how the misspelled row BountifulBaitTOtem reaches its fields.
local function caseless(t)
    return setmetatable(t,{__index=function(self,k)
        if type(k)~="string" then return nil end
        for key,v in pairs(self) do if type(key)=="string" and key:lower()==k:lower() then return v end end
    end})
end
caseless(state); caseless(gi)
rowsData={{"LeviathansTotem",50,"L"},{"TimelessLightTotem",53,"T"},{"BountifulBaitTOtem",54,"B"},
    {"GildedFlowTotem",55,"G"},{"SlowingMetabolismTotem",56,"S"}}
StaticFindObject=function(path)
    if path=="/Game/Characters/Trader/DT_Totems.DT_Totems" then return dt end
    if path=="/Script/Engine.Default__GameplayStatics" then return static end
    return cls
end
package.loaded.TotemControls=nil
require("TotemControls")({})
local real={}; for _,k in ipairs(GonFishTotems.Types()) do real[k.id]=k end
assert(real[53].effect=="Totem_DaylightLengthModifier" and real[53].verified and not real[53].lower and real[53].label=="Timeless Light")
assert(real[54].effect=="Totem_BaitSpawnMultiplier" and real[54].lower and real[54].actor=="BP_BountifulBaitTotem_C")
assert(real[55].actor=="BP_GildedFlowTotem_C" and not real[55].effect and not real[55].verified,"Gilded Flow effect field still unknown")
assert(not real[56].effect and not real[56].actor and real[56].label=="S","Slowing Metabolism not observed yet")
realPrint("DT_Totems catalog: all rows in ID order, observed effects for 53/54, native-only unknown rows, empty-world and fourth spawn, removal warning, fallback PASS")
