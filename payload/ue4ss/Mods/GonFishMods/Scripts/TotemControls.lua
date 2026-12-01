local P=require("GonFishPlayers")
-- Rows observed in game (DT_Totems ItemID, placed actor class, effect field):
--  50-52: verified earlier on TheJungle.
--  53: Totem_DaylightLengthModifier moved 1.55->1.3 on a level 3->1 apply (Proto test map).
--  54: Totem_BaitSpawnMultiplier was the only modifier off 1.0 (0.8) at level 3; lower is stronger.
--  55: placed at level 3 with every known modifier at 1.0, so its effect field is unknown.
-- Rows not listed here, or whose ItemID differs, offer native levels only; their
-- Bought? flag tells whether they are placed. Keys are lower-case row names
-- because DT_Totems spells one row "BountifulBaitTOtem".
local known={}
for _,k in ipairs({
    {prefix="LeviathansTotem",id=50,label="Leviathan",actor="BP_TotemOfTheLeviathan_C",effect="Totem_BigFishModifier",factors={1.25,1.50,2.00}},
    {prefix="GoldenCatchTotem",id=51,label="Golden Catch",actor="BP_GoldenCatchTotem_C",effect="Totem_GoldenCatchValueModifer",factors={1.25,1.50,2.00}},
    {prefix="FishFrenzyTotem",id=52,label="Fish Frenzy",actor="BP_FishFrenzyTotem_C",effect="Totem_FishFrenzyModifer",factors={0.75,0.50,0.25},lower=true},
    {prefix="TimelessLightTotem",id=53,label="Timeless Light",actor="BP_TimelessLightTotem_C",effect="Totem_DaylightLengthModifier",factors={1.55,1.75,2.00}},
    {prefix="BountifulBaitTOtem",id=54,label="Bountiful Bait",actor="BP_BountifulBaitTotem_C",effect="Totem_BaitSpawnMultiplier",factors={0.80,0.60,0.40},lower=true},
    {prefix="GildedFlowTotem",id=55,label="Gilded Flow",actor="BP_GildedFlowTotem_C"},
}) do known[k.prefix:lower()]=k end
local modifierFields={"Totem_BigFishModifier","Totem_GoldenCatchValueModifer","Totem_FishFrenzyModifer",
    "Totem_BaitSpawnMultiplier","Totem_QuotaModifier","Totem_UpgradeCostModifier","Totem_DaylightLengthModifier"}
local tablePath="/Game/Characters/Trader/DT_Totems.DT_Totems"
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
local function text(v)
    if type(v)=="string" then return v end
    for _,method in ipairs({"ToString","GetFullName"}) do
        local ok,s=pcall(function()return v[method](v)end)
        if ok and type(s)=="string" then return s end
    end
end
local function ascii(s) return s and s:gsub("[\128-\255]",""):match("^%s*(.-)%s*$") or "" end
local function actors(world,kind)
    local n=0
    for _,a in ipairs(FindAllOf(kind.actor) or {}) do
        if P.Valid(a) and P.Same(a:GetWorld(),world) then n=n+1 end
    end
    return n
end
local function spawnPoints(world)
    local n=0
    for _,a in ipairs(FindAllOf("TotemSpawnLocation_C") or {}) do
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
-- Read-only DT_Totems scan: row name is the GameState field prefix (verified for 50-52).
local function tableRows()
    local dt
    local found,direct=pcall(StaticFindObject,tablePath)
    if found and P.Valid(direct) then dt=direct end
    if not dt then
        pcall(function()
            for _,t in ipairs(FindAllOf("DataTable") or {}) do
                local name=text(t)
                if P.Valid(t) and name and name:find("DT_Totems.DT_Totems",1,true) then dt=t;break end
            end
        end)
    end
    if not dt then return nil,"DT_Totems not loaded" end
    local keys,rows={},{}
    -- Field names carry generated suffixes (ItemID_10_...); map them by prefix.
    local function learn(struct)
        pcall(function()
            struct:ForEachProperty(function(prop)
                local key=(text(prop) or ""):match(":([^:]+)$")
                if key then keys[key:match("^([^_]+)") or key]=key end
                return nil
            end)
        end)
    end
    pcall(function() learn(dt:GetRowStruct()) end)
    local ok,err=pcall(function()
        dt:ForEachRow(function(name,row)
            if not keys.ItemID then learn(row) end
            if not keys.ItemID then error("DT_Totems schema unavailable") end
            -- Row data is a struct, not a UObject: no IsValid, so read it directly.
            local function field(base)
                if not keys[base] then return nil end
                local ok,value=pcall(function()return row[keys[base]]end)
                if ok then return value end
            end
            rows[#rows+1]={prefix=text(name) or tostring(name),id=field("ItemID"),eng=text(field("EngName")),
                zh=text(field("ItemName")),description=text(field("Description"))}
            if #rows>=64 then return true end
            return nil
        end)
    end)
    if not ok then return nil,tostring(err) end
    return rows
end
local function buildCatalog(state)
    local list,seen={},{}
    local rows,why=tableRows()
    for _,row in ipairs(rows or {}) do
        local id,prefix=row.id,row.prefix
        if type(id)=="number" and id%1==0 and not seen[id] and type(prefix)=="string"
            and type(P.Read(state,prefix.."Level"))=="number" and type(P.Read(state,prefix.."Bought?"))=="boolean" then
            local k=known[prefix:lower()]
            if k and k.id~=id then k=nil end
            local label=k and k.label or ascii(row.eng)
            if label=="" then label=prefix end
            -- verified: the effect field is known, so custom multipliers are offered.
            list[#list+1]={id=id,prefix=prefix,label=label,zh=row.zh,description=row.description,
                verified=k~=nil and k.effect~=nil,actor=k and k.actor,effect=k and k.effect,factors=k and k.factors,lower=k and k.lower}
            seen[id]=true
        end
    end
    if #list==0 then
        -- Table unavailable: fall back to the rows observed in game.
        for _,k in pairs(known) do
            if type(P.Read(state,k.prefix.."Level"))=="number" then
                list[#list+1]={id=k.id,prefix=k.prefix,label=k.label,verified=k.effect~=nil,actor=k.actor,effect=k.effect,factors=k.factors,lower=k.lower}
            end
        end
        if rows==nil then print("[TotemControls] totem table unavailable ("..tostring(why).."); using observed types only\n") end
    end
    table.sort(list,function(a,b)return a.id<b.id end)
    for _,kind in ipairs(list) do
        print("[TotemControls] catalog id="..kind.id.." row="..kind.prefix.." label="..kind.label
            ..(kind.effect and (" effect="..kind.effect) or " effect-field=unverified")
            ..(kind.actor and (" actor="..kind.actor) or " actor=unverified").."\n")
    end
    return list
end
return function(config)
    local catalog={}
    local selectedId,sourceId
    local level,mode=0,1
    local pending,stagedWorld,requestWorld
    local sent={}
    local function ensureCatalog(state)
        if #catalog==0 and P.Valid(state) then catalog=buildCatalog(state) end
        if #catalog>0 then
            selectedId=selectedId or catalog[1].id
            sourceId=sourceId or catalog[1].id
        end
        return catalog
    end
    local function indexOf(id)
        for i,kind in ipairs(catalog) do if kind.id==id then return i end end
        return 1
    end
    local function current() return catalog[indexOf(selectedId)] end
    -- Read-only evidence: log the game's own totem server calls (vanilla placement
    -- and the RemoveAllTotems branch the game may take at four totems).
    local watched,removals=false,0
    local function watchNative()
        if watched then return end
        watched=true
        for _,fn in ipairs({"SVR_TOTEMSPAWN","SVR_UpdateTotem","RemoveAllTotems_SVR_Gamestate"}) do
            local ok,err=pcall(RegisterHook,gsPath..":"..fn,function(self,...)
                if fn=="RemoveAllTotems_SVR_Gamestate" then removals=removals+1 end
                local args={}
                for i,param in ipairs({...}) do
                    local read,value=pcall(function()return param:get()end)
                    args[i]=tostring(read and value or param)
                end
                local okState,gs=pcall(function()return self:get()end)
                print("[TotemControls] native "..fn.."("..table.concat(args,",")..") TotemAmount="
                    ..tostring(okState and P.Read(gs,"TotemAmount")).."\n")
            end)
            print("[TotemControls] watching "..fn..": "..(ok and "registered" or ("unavailable "..tostring(err))).."\n")
        end
    end
    local function prepare()
        local world,pc,state,instance=host()
        if world then ensureCatalog(state);watchNative() end
        return world,pc,state,instance
    end
    -- Raw factors provide transparent values for each native modifier. For
    -- kinds marked lower (frenzy interval, bait spawn) a smaller value is
    -- stronger; the other factors grow. Rows without a known effect field
    -- offer the native effect only.
    local function modes(kind)
        kind=kind or current()
        local values={false}
        if not kind or not kind.effect then return values end
        for _,f in ipairs(kind.factors) do values[#values+1]=f end
        local custom=(config.EffectOverrides or {})[kind.id]
        if custom~=nil then values[#values+1]=custom end
        return values
    end
    local function placed(world,state,kind)
        local bought=P.Read(state,kind.prefix.."Bought?")==true
        if kind.actor then return bought and actors(world,kind)>0 end
        return bought
    end
    local function describe()
        local kind=current()
        if not kind then return "Totem list not ready; open your own world as host" end
        local v=modes()[mode]
        return kind.label.." | native level "..level.." | "..(v==false and "native effect" or ("effect x"..tostring(v)))
    end
    local function snapshot(state)
        local values={}
        for _,f in ipairs(modifierFields) do values[f]=P.Read(state,f) end
        return values
    end
    local function edit(state,instance,kind,selected,factor)
        local field=kind.prefix.."Level"
        local bought=kind.prefix.."Bought?"
        if type(P.Read(state,field))~="number" or type(P.Read(instance,field))~="number" or type(P.Read(instance,bought))~="boolean"
            or (kind.effect and type(P.Read(state,kind.effect))~="number") then return "Game fields do not match this version; level not applied" end
        local ids=P.Read(instance,"totemsIDS")
        if ids==nil then return "Native totem list not ready" end
        local oldLevel,oldSaved,oldBought=state[field],instance[field],instance[bought]
        local oldFactor=kind.effect and state[kind.effect]
        local before,after=snapshot(state)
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
            after=snapshot(state)
            if factor~=false then state[kind.effect]=factor end
            assert(state[field]==selected and instance[field]==selected and instance[bought]==true,"level")
            if factor~=false then assert(math.abs(state[kind.effect]-factor)<=0.00001*factor,"effect") end
            state:ForceNetUpdate()
        end)
        if not ok then
            if append then instance.totemsIDS=original end
            state[field],instance[field],instance[bought]=oldLevel,oldSaved,oldBought
            pcall(function()state["OnRep_"..field](state)end)
            if kind.effect then state[kind.effect]=oldFactor end
            return "Apply failed; level and multiplier changes reverted: "..tostring(reason)
        end
        -- Evidence for unverified rows: which native modifier the level refresh
        -- (OnRep, before any custom factor) moved.
        local changes={}
        for _,f in ipairs(modifierFields) do
            if before[f]~=after[f] then changes[#changes+1]=f.." "..tostring(before[f]).."->"..tostring(after[f]) end
        end
        print("[TotemControls] OnRep_"..field.." level="..selected.." modifiers: "
            ..(#changes>0 and table.concat(changes,", ") or "no change").."\n")
        if kind.effect then
            return kind.label.." | native level "..selected.." | current effect x"..tostring(state[kind.effect])
        end
        return kind.label.." | native level "..selected
    end
    local function apply()
        local world,pc,state,instance=prepare()
        if not world then return note("Host only, inside a game map") end
        local kind=current()
        if not kind then return note("Totem list not ready") end
        if P.Same(stagedWorld,world) then return note("Totem replacement staged; save and reload before adjusting") end
        if pending and P.Same(pending.state,state) then return note("Previous totem is still spawning") end
        pending=nil
        local factor=modes(kind)[mode]
        if factor~=false and (type(factor)~="number" or not(factor>0 and factor<math.huge)) then
            return note("Custom multiplier must be a finite positive number")
        end
        local field=kind.prefix.."Level"
        local bought=P.Read(state,kind.prefix.."Bought?")
        local ids=P.Read(instance,"totemsIDS")
        local restored=P.Read(state,"tempTotems")
        if type(bought)~="boolean" or ids==nil or restored==nil or type(P.Read(instance,kind.prefix.."Bought?"))~="boolean" or type(P.Read(instance,field))~="number"
            or type(P.Read(state,field))~="number" or (kind.effect and type(P.Read(state,kind.effect))~="number") then return note("Totem data not ready") end
        local count=kind.actor and actors(world,kind) or (bought and 1 or 0)
        if not P.Same(requestWorld,world) then sent,requestWorld={},world end
        if count==1 and bought then sent[kind.id]=nil;return note(edit(state,instance,kind,level,factor)) end
        if sent[kind.id] then return note("Spawn already requested for this type; check the scene (not resent on this map)") end
        if count~=0 or bought or contains(ids,kind.id) or contains(restored,kind.id) then
            return note("Totem registered; wait for the scene to finish loading (no duplicate placement)")
        end
        local amount=P.Read(state,"TotemAmount")
        local spawns,free=P.Read(state,"AllTotemSpawns"),P.Read(state,"AllTotemSpawnTransforms")
        if type(amount)~="number" or amount<0 or amount%1~=0 or spawns==nil or free==nil then return note("Native totem slots not ready") end
        local slots=#spawns
        if slots==0 then
            -- A world with no totem yet has empty native lists; the map's spawn points still exist.
            slots=spawnPoints(world)
            if slots==0 then return note("No native totem spawn points on this map") end
        elseif #free==0 then return note("Native totem slots full") end
        if amount>=math.min(4,slots) then return note("Native totem slots full") end
        -- The fourth totem uses the same native spawn. In game the fourth
        -- SVR_TOTEMSPAWN is followed by RemoveAllTotems_SVR_Gamestate and the
        -- placed set survives (observed on the test map), so only a lost
        -- Bought? flag on another totem counts as a removal.
        local before={}
        for _,other in ipairs(catalog) do
            if other~=kind and P.Read(state,other.prefix.."Bought?")==true then before[#before+1]=other end
        end
        local removalsBefore=removals
        local requested=level
        local ticket={state=state}
        pending,sent[kind.id]=ticket,true
        print("[TotemControls] SVR_TOTEMSPAWN id="..kind.id.." amount="..amount.." listed="..#spawns.." free="..#free.." points="..slots.."\n")
        local function lostOthers(s)
            local lost={}
            for _,other in ipairs(before) do
                if P.Read(s,other.prefix.."Bought?")~=true then lost[#lost+1]=other.label end
            end
            if removals>removalsBefore then
                print("[TotemControls] RemoveAllTotems ran during this spawn; other totems lost: "..#lost.."\n")
            end
            return lost
        end
        local function removalWarning(lost)
            return "Warning: the game removed other totems ("..table.concat(lost,", ").."); level not applied. Restore the save backup if unwanted"
        end
        local ok,err=pcall(function()state:SVR_TOTEMSPAWN(kind.id,true)end)
        if not ok then pending=nil;error(err) end
        local function verify(attempt)
            if pending~=ticket then return end
            local w,_,s,gi=host()
            if not P.Same(w,world) or not P.Same(s,state) then pending=nil;return end
            local ready=P.Read(s,kind.prefix.."Bought?")==true and (not kind.actor or actors(w,kind)==1)
            -- Judge removals only once the spawn settled, not mid-respawn.
            if ready then
                pending=nil
                sent[kind.id]=nil
                local lost=lostOthers(s)
                if #lost>0 then return note(removalWarning(lost)) end
                return note(edit(s,gi,kind,requested,factor))
            end
            if attempt>=20 then
                pending=nil
                local lost=lostOthers(s)
                if #lost>0 then return note(removalWarning(lost)) end
                return note("Native totem spawn not confirmed; stopped waiting without resending")
            end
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
        local world,_,state,gi=prepare()
        if not world then return note("Host only, inside a game map") end
        if P.Same(stagedWorld,world) or (pending and P.Same(pending.state,state)) then return note("Finish the previous totem change first") end
        local old,new=catalog[indexOf(sourceId)],current()
        if not old or not new then return note("Totem list not ready") end
        if old==new then return note("Choose a different source totem and new type first") end
        local oldFlag,newFlag=old.prefix.."Bought?",new.prefix.."Bought?"
        local levelField=new.prefix.."Level"
        local ids=P.Read(gi,"totemsIDS")
        if ids==nil or not placed(world,state,old) or placed(world,state,new) or (new.actor and actors(world,new)~=0)
            or (old.actor and actors(world,old)~=1)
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
        note(old.label.." -> "..new.label..": takes effect after the game saves at day end and the map reloads. Apply custom multipliers after reloading")
    end
    local function cycleType()
        prepare()
        if #catalog==0 then return note(describe()) end
        selectedId=catalog[indexOf(selectedId)%#catalog+1].id;mode=1;note(describe())
    end
    -- Shared by the hotkeys and the Esc panel (RoomMenus): one selection state,
    -- and the same apply/replace paths with their authority and rollback checks.
    GonFishTotems={
        -- Catalog in ItemID order once the host is in a map; empty before that.
        Types=function()
            if #catalog==0 then prepare() end
            return catalog
        end,
        Selection=function()
            return {type=indexOf(selectedId),level=level,mode=mode,source=indexOf(sourceId),modes=modes()}
        end,
        SelectType=function(i)
            local kind=catalog[i]
            if kind and kind.id~=selectedId then selectedId,mode=kind.id,1 end
        end,
        SelectLevel=function(l)
            if type(l)=="number" and l>=0 and l<=3 and l%1==0 then level=l end
        end,
        SelectMode=function(m)
            if modes()[m]~=nil then mode=m end
        end,
        SelectSource=function(i)
            if catalog[i] then sourceId=catalog[i].id end
        end,
        Apply=function() return apply() end,
        Replace=function() return replace() end,
        LastMessage=function() return lastMessage,messageSerial end,
        -- Read-only host snapshot for display; nil when not host in a map.
        Current=function()
            local world,_,state=prepare()
            if not world then return nil end
            local list={}
            for i,kind in ipairs(catalog) do
                list[i]={placed=placed(world,state,kind),level=P.Read(state,kind.prefix.."Level"),
                    effect=kind.effect and P.Read(state,kind.effect) or nil}
            end
            return list
        end,
    }
    local function bind(key,fn)
        GonFishModAPI.BindGameThreadKey(key,fn,{ModifierKey.CONTROL})
    end
    bind(0x78,cycleType)
    bind(0x79,function()level=(level+1)%4;note(describe())end)
    bind(0x7A,function()prepare();mode=mode%#modes()+1;note(describe())end)
    bind(0x7B,apply)
    GonFishModAPI.BindGameThreadKey(0x78,function()
        prepare()
        if #catalog==0 then return note(describe()) end
        sourceId=catalog[indexOf(sourceId)%#catalog+1].id
        note("Replace: "..catalog[indexOf(sourceId)].label.." -> "..current().label)
    end,{ModifierKey.ALT})
    GonFishModAPI.BindGameThreadKey(0x7B,replace,{ModifierKey.ALT})
end
