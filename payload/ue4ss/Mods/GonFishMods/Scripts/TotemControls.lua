local P=require("GonFishPlayers")
local types={
    {id=50,label="Leviathan",prefix="LeviathansTotem",actor="BP_TotemOfTheLeviathan_C",effect="Totem_BigFishModifier"},
    {id=51,label="Golden Catch",prefix="GoldenCatchTotem",actor="BP_GoldenCatchTotem_C",effect="Totem_GoldenCatchValueModifer"},
    {id=52,label="Fish Frenzy",prefix="FishFrenzyTotem",actor="BP_FishFrenzyTotem_C",effect="Totem_FishFrenzyModifer"},
}
local gsPath="/Game/GameState/BP_GameState.BP_GameState_C"
local lastMessage,messageSerial="",0
local function note(msg)
    lastMessage,messageSerial=tostring(msg),messageSerial+1
    print("[TotemControls] "..msg.."\n")
    GonFishModAPI.SendLocalChatMessage("Totem",msg,{R=0.65,G=0.85,B=1,A=1})
end
local function contains(array,id)
    for i=1,#array do if array[i]==id then return true end end
    return false
end
local function actors(world,kind)
    local n=0
    for _,a in ipairs(FindAllOf(kind.actor) or {}) do
        if P.Valid(a) and P.Same(a:GetWorld(),world) then n=n+1 end
    end
    return n
end
local function host()
    local world,pc=P.LocalWorld()
    if not P.Valid(world) or not P.Valid(pc) or not pc:HasAuthority() then return end
    local statics=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local state=statics:GetGameState(world)
    if not P.Valid(state) or not state:HasAuthority() or not P.Same(state:GetClass(),StaticFindObject(gsPath)) then return end
    local instance=statics:GetGameInstance(world)
    if P.Valid(instance) then return world,pc,state,instance end
end
return function(config)
    local index,level,mode=1,0,1
    local pending,stagedWorld,requestWorld
    local sent={}
    local sourceIndex=1
    -- Raw factors provide transparent values for each native modifier. A
    -- smaller frenzy interval means faster bites; the other factors grow.
    local function modes()
        local k=types[index]
        local values=k.id==52 and {false,0.75,0.50,0.25} or {false,1.25,1.50,2.00}
        local custom=(config.EffectOverrides or {})[k.id]
        if custom~=nil then values[#values+1]=custom end
        return values
    end
    local function describe()
        local v=modes()[mode]
        return types[index].label.." | native level "..level.." | "..(v==false and "native effect" or ("effect x"..tostring(v)))
    end
    local function edit(state,instance,kind,selected,factor)
        local field=kind.prefix.."Level"
        local bought=kind.prefix.."Bought?"
        if type(P.Read(state,field))~="number" or type(P.Read(instance,field))~="number" or type(P.Read(instance,bought))~="boolean"
            or type(P.Read(state,kind.effect))~="number" then return "Game fields do not match this version; level not applied" end
        local ids=P.Read(instance,"totemsIDS")
        if ids==nil then return "Native totem list not ready" end
        local oldLevel,oldSaved,oldBought,oldFactor=state[field],instance[field],instance[bought],state[kind.effect]
        local original,updated={},{}
        for i=1,#ids do original[i],updated[i]=ids[i],ids[i] end
        local append=not contains(original,kind.id)
        local ok,reason=pcall(function()
            if append then
                updated[#updated+1]=kind.id
                instance.totemsIDS=updated
                assert(#instance.totemsIDS==#updated,"ID count")
                for i=1,#updated do assert(instance.totemsIDS[i]==updated[i],"ID mismatch") end
            end
            state[field]=selected
            instance[field]=selected
            instance[bought]=true
            state["OnRep_"..field](state)
            if factor~=false then state[kind.effect]=factor end
            assert(state[field]==selected and instance[field]==selected and instance[bought]==true,"level")
            if factor~=false then assert(math.abs(state[kind.effect]-factor)<=0.00001*factor,"effect") end
            state:ForceNetUpdate()
        end)
        if not ok then
            if append then instance.totemsIDS=original end
            state[field],instance[field],instance[bought]=oldLevel,oldSaved,oldBought
            pcall(function()state["OnRep_"..field](state)end)
            state[kind.effect]=oldFactor
            return "Apply failed; level and multiplier changes reverted: "..tostring(reason)
        end
        return kind.label.." | native level "..selected.." | current effect x"..tostring(state[kind.effect])
    end
    local function apply()
        local world,pc,state,instance=host()
        if not world then return note("Host only, inside a game map") end
        if P.Same(stagedWorld,world) then return note("Totem replacement staged; save and reload before adjusting") end
        if pending and P.Same(pending.state,state) then return note("Previous totem is still spawning") end
        pending=nil
        local kind,factor=types[index],modes()[mode]
        if factor~=false and (type(factor)~="number" or not(factor>0 and factor<math.huge)) then
            return note("Custom multiplier must be a finite positive number")
        end
        local field=kind.prefix.."Level"
        local bought=P.Read(state,kind.prefix.."Bought?")
        local ids=P.Read(instance,"totemsIDS")
        local restored=P.Read(state,"tempTotems")
        if type(bought)~="boolean" or ids==nil or restored==nil or type(P.Read(instance,kind.prefix.."Bought?"))~="boolean" or type(P.Read(instance,field))~="number"
            or type(P.Read(state,field))~="number" or type(P.Read(state,kind.effect))~="number" then return note("Totem data not ready") end
        local count=actors(world,kind)
        if not P.Same(requestWorld,world) then sent,requestWorld={},world end
        if count==1 and bought then sent[kind.id]=nil;return note(edit(state,instance,kind,level,factor)) end
        if sent[kind.id] then return note("Spawn already requested for this type; check the scene (not resent on this map)") end
        if count~=0 or bought or contains(ids,kind.id) or contains(restored,kind.id) then
            return note("Totem registered; wait for the scene to finish loading (no duplicate placement)")
        end
        local amount=P.Read(state,"TotemAmount")
        local spawns,free=P.Read(state,"AllTotemSpawns"),P.Read(state,"AllTotemSpawnTransforms")
        if type(amount)~="number" or amount<0 or amount%1~=0 or spawns==nil or free==nil
            or amount>=math.min(4,#spawns) or #free==0 then return note("Native totem slots not ready or full") end
        if amount>=3 then return note("Place a 4th totem the normal way, then adjust its level and effect here") end
        local requested=level
        local ticket={state=state}
        pending,sent[kind.id]=ticket,true
        local ok,err=pcall(function()state:SVR_TOTEMSPAWN(kind.id,true)end)
        if not ok then pending=nil;error(err) end
        local function verify(attempt)
            if pending~=ticket then return end
            local w,_,s,gi=host()
            if not P.Same(w,world) or not P.Same(s,state) then pending=nil;return end
            if actors(w,kind)==1 and P.Read(s,kind.prefix.."Bought?")==true then
                pending=nil
                sent[kind.id]=nil
                return note(edit(s,gi,kind,requested,factor))
            end
            if attempt>=20 then pending=nil;return note("Native totem spawn not confirmed; stopped waiting without resending") end
            ExecuteInGameThreadWithDelay(250,function()
                local success,reason=pcall(verify,attempt+1)
                if not success then pending=nil;note("Error while confirming native spawn: "..tostring(reason)) end
            end)
        end
        local verified,reason=pcall(verify,0)
        if not verified then pending=nil;error(reason) end
    end
    -- The game rebuilds placed totems from GameInstance.totemsIDS on load.
    -- Replace exactly one owned ID. Leave the current actors, transforms, count,
    -- original type's upgrade level and every unrelated entry intact.
    local function replace()
        local world,_,state,gi=host()
        if not world then return note("Host only, inside a game map") end
        if P.Same(stagedWorld,world) or (pending and P.Same(pending.state,state)) then return note("Finish the previous totem change first") end
        local old,new=types[sourceIndex],types[index]
        if old==new then return note("Choose a different source totem and new type first") end
        local oldFlag,newFlag=old.prefix.."Bought?",new.prefix.."Bought?"
        local levelField=new.prefix.."Level"
        local ids=P.Read(gi,"totemsIDS")
        if ids==nil or actors(world,old)~=1 or actors(world,new)~=0
            or P.Read(state,oldFlag)~=true or P.Read(state,newFlag)~=false then return note("Source type must be placed and new type must not be placed") end
        local slot
        for i=1,#ids do
            if ids[i]==new.id then return note("New type is already in the native list") end
            if ids[i]==old.id then
                if slot then return note("Saved totem list has no unique match for this totem") end
                slot=i
            end
        end
        if not slot then return note("Totem not found in the saved totem list") end
        local changes={}
        for _,o in ipairs({gi,state}) do
            for _,pair in ipairs({{oldFlag,false},{newFlag,true},{levelField,level}}) do
                local original=P.Read(o,pair[1])
                if type(original)~=type(pair[2]) then return note("Native totem fields do not match; unchanged") end
                changes[#changes+1]={o=o,key=pair[1],new=pair[2],old=original}
            end
        end
        local ok,err=pcall(function()
            ids[slot]=new.id
            assert(gi.totemsIDS[slot]==new.id,"ID mismatch")
            for _,c in ipairs(changes) do c.o[c.key]=c.new; assert(c.o[c.key]==c.new,c.key) end
        end)
        if not ok then
            ids[slot]=old.id
            for _,c in ipairs(changes) do c.o[c.key]=c.old end
            return note("Replacement incomplete; changes reverted: "..tostring(err))
        end
        stagedWorld=world
        state:ForceNetUpdate()
        note(old.label.." -> "..new.label..": save and reload the map. Apply custom multipliers after reloading")
    end
    -- Shared by the hotkeys and the Esc panel (RoomMenus): one selection state,
    -- and the same apply/replace paths with their authority and rollback checks.
    GonFishTotems={
        Types=types,
        Selection=function()
            return {type=index,level=level,mode=mode,source=sourceIndex,modes=modes()}
        end,
        SelectType=function(i)
            if types[i] and i~=index then index,mode=i,1 end
        end,
        SelectLevel=function(l)
            if type(l)=="number" and l>=0 and l<=3 and l%1==0 then level=l end
        end,
        SelectMode=function(m)
            if modes()[m]~=nil then mode=m end
        end,
        SelectSource=function(i)
            if types[i] then sourceIndex=i end
        end,
        Apply=function() return apply() end,
        Replace=function() return replace() end,
        LastMessage=function() return lastMessage,messageSerial end,
        -- Read-only host snapshot for display; nil when not host in a map.
        Current=function()
            local world,_,state=host()
            if not world then return nil end
            local list={}
            for i,kind in ipairs(types) do
                list[i]={placed=P.Read(state,kind.prefix.."Bought?")==true and actors(world,kind)>0,
                    level=P.Read(state,kind.prefix.."Level"),effect=P.Read(state,kind.effect)}
            end
            return list
        end,
    }
    local function bind(key,fn)
        GonFishModAPI.BindGameThreadKey(key,fn,{ModifierKey.CONTROL})
    end
    bind(0x78,function()index=index%#types+1;mode=1;note(describe())end)
    bind(0x79,function()level=(level+1)%4;note(describe())end)
    bind(0x7A,function()mode=mode%#modes()+1;note(describe())end)
    bind(0x7B,apply)
    GonFishModAPI.BindGameThreadKey(0x78,function()
        sourceIndex=sourceIndex%#types+1;note("Replace: "..types[sourceIndex].label.." -> "..types[index].label)
    end,{ModifierKey.ALT})
    GonFishModAPI.BindGameThreadKey(0x7B,replace,{ModifierKey.ALT})
end
