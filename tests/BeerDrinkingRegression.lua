local dir=assert(arg[1])
package.path=dir.."/?.lua;"..package.path
local host_print=print
local P=require("GonFishPlayers")
local function environment()
    local t={gt=false,controllers={},fishing={},loops={},tasks={},queue={},keys={},hooks={},logs={},calls={}}
    print=function(value) t.logs[#t.logs+1]=value end
    IsInGameThread=function() return t.gt end
    FindAllOf=function(name) assert(t.gt);return name=="PlayerController" and t.controllers or t.fishing end
    ExecuteInGameThread=function(fn) t.queue[#t.queue+1]=fn end
    ExecuteInGameThreadWithDelay=function() end
    LoopInGameThreadWithDelay=function(_,fn) t.loops[#t.loops+1]=fn;return #t.loops end
    CancelDelayedAction=function(id) t.cancelled=id end
    RegisterKeyBind=function(key,fn) t.keys[key]=fn end
    RegisterHook=function(name,fn) t.hooks[name]=fn end
    Key={F1=0x70}
    GonFishModAPI={AddTask=function(delay,fn) t.tasks[#t.tasks+1]={delay=delay,fn=fn} end}
    function t.run(fn)
        t.gt=true;local ok,value=pcall(fn);t.gt=false;assert(ok,value);return value
    end
    function t.flush() while #t.queue>0 do t.run(table.remove(t.queue,1)) end end
    local address=100
    function t.object(data,methods)
        data=data or {};methods=methods or {};address=address+1;data.address=data.address or address
        local object={}
        methods.IsValid=methods.IsValid or function() return data.valid~=false end
        methods.GetAddress=methods.GetAddress or function() return data.address end
        methods.GetClass=methods.GetClass or function() return data.class or {GetFullName=function()return "BP_ThirdPersonCharacter_C"end} end
        setmetatable(object,{
            __index=function(_,name)
                if methods[name] then return methods[name] end
                assert(t.gt,"reflection outside GameThread");assert(data.valid~=false,"invalid UObject read");return data[name]
            end,
            __newindex=function(_,name,value) assert(t.gt);assert(data.valid~=false);t.writes=(t.writes or 0)+1;data[name]=value end,
        })
        return object,data
    end
    function t.player(id,local_player,authority)
        local state=t.object({PlayerId=id})
        local pawn,pd=t.object({})
        local controller,cd=t.object({Pawn=pawn,PlayerState=state},{
            IsLocalController=function() return local_player end,
            HasAuthority=function() return authority end,
            GetPawn=setmetatable({},{__call=function()error("GetPawn is not reflected")end}),
        })
        pd.PlayerController=controller
        local perks=t.object({}, {
            SetStickyHook=function(value,who) assert(t.gt and value and who==pawn);t.calls[#t.calls+1]={id=id,kind="sticky"} end,
            SetSprintSpeed=function(value,who) assert(t.gt and value==750 and who==pawn);t.calls[#t.calls+1]={id=id,kind="sprint"} end,
            SetHasFishWhisperer=function(value,who) assert(t.gt and value and who==pawn);t.calls[#t.calls+1]={id=id,kind="whisper"} end,
        })
        local beer,bd
        beer,bd=t.object({["CanDrink?"]=false},{BeerComplete=function(self)
            assert(t.gt and self==beer);t.calls[#t.calls+1]={id=id,kind="beer"}
        end})
        pd.AC_Perks=perks;pd.AC_BEER=beer
        local fishing,fd=t.object({PlayerCharacter=pawn})
        return {controller=controller,pawn=pawn,pd=pd,cd=cd,beer=beer,bd=bd,perks=perks,fishing=fishing,fd=fd}
    end
    StaticFindObject=function() return t.object({RateScale=1}) end
    return t
end

local function load(t)
 FasterBeerDrinking=nil
 t.run(function()assert(loadfile(dir.."/FasterBeerDrinking.lua"))()({})end)
end
local function drink(t,p)FasterBeerDrinking.OnDrinkingBeerLogic({Get=function()return p.beer end});t.flush()end
local t=environment();local own=t.player(22,true,false);local other=t.player(11,false,false)
t.controllers={other.controller,own.controller};load(t);drink(t,own)
assert(#t.tasks==1 and t.tasks[1].delay==2550)
t.run(t.tasks[1].fn);assert(#t.calls==1 and t.calls[1].id==22)
drink(t,other);assert(#t.tasks==1,"client scheduled another player's proxy")
host_print("joining player's own local event completes at 2550ms; remote proxies excluded PASS")

t=environment();own=t.player(22,true,false);t.controllers={own.controller};load(t)
drink(t,own);drink(t,own)
t.run(t.tasks[1].fn);assert(#t.calls==0)
t.run(t.tasks[2].fn);t.run(t.tasks[2].fn);assert(#t.calls==1)
host_print("duplicate start and repeated task execution produce one completion PASS")

drink(t,own)
FasterBeerDrinking.OnBeerComplete({Get=function()return own.beer end});t.flush()
t.run(t.tasks[3].fn);assert(#t.calls==1)
host_print("normal completion invalidates pending accelerated task PASS")

drink(t,own);own.bd["CanDrink?"]=true;t.run(t.tasks[4].fn);assert(#t.calls==1)
own.bd["CanDrink?"]=false;drink(t,own);own.cd.Pawn=other.pawn;t.run(t.tasks[5].fn);assert(#t.calls==1)
host_print("cancelled drink and changed pawn cancel old completion PASS")

t=environment();own=t.player(22,true,true);other=t.player(11,false,true);t.controllers={other.controller,own.controller};load(t)
drink(t,own);drink(t,other);t.run(t.tasks[1].fn);t.run(t.tasks[2].fn)
assert(#t.calls==2 and t.calls[1].id==22 and t.calls[2].id==11)
host_print("host retains original triggering drinkers; simultaneous players isolated PASS")
