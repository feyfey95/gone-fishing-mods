-- Esc guide totem panel (RoomMenus) wired to a recording GonFishTotems double.
local dir=assert(arg[1]); package.path=dir.."/?.lua;"..package.path
local nextId=0
local function object(fields)
    local o=fields or {}
    nextId=nextId+1; o.id=nextId
    function o:IsValid() return not self.dead end
    function o:GetAddress() return self.id end
    return o
end
local defs={}
function StaticFindObject(path)
    if not defs[path] then defs[path]=object({path=path}) end
    return defs[path]
end
function IsInGameThread() return true end
function FText(s) return s end
local timer
function LoopInGameThreadWithDelay(_,fn) timer=fn end
local settings=dofile(dir.."/../settings.lua")
GonFishModAPI={ModConfig=settings,SendLocalChatMessage=function(_,m) assert(not m:find('[\128-\255]')) end}
local function widget(kind)
    local w=object({children={},checked=false,kind=kind})
    function w:GetParent() return self.parent end
    function w:AddChild(child) child.parent=self; table.insert(self.children,child); return object() end
    function w:RemoveFromParent()
        if not self.parent then return end
        for i,c in ipairs(self.parent.children) do if c==self then table.remove(self.parent.children,i); break end end
        self.parent=nil
    end
    function w:IsA(class) return class==self.kind end
    function w:AddChildToCanvas(child)
        local slot=self:AddChild(child)
        for _,n in ipairs({"SetAlignment","SetAutoSize","SetZOrder","SetPosition","SetAnchors"}) do slot[n]=function() end end
        return slot
    end
    for _,n in ipairs({"SetBrushColor","SetWidthOverride","SetHeightOverride","SetAutoWrapText"}) do w[n]=function() end end
    function w:SetMaxDesiredWidth(v) self.maxWidth=v end
    function w:SetText(s) self.text=s; self.writes=(self.writes or 0)+1 end
    function w:SetVisibility(v) self.visibility=v end
    function w:IsChecked() return self.checked end
    function w:SetIsChecked(v) self.checked=v end
    function w:IsInViewport() return true end
    function w:IsVisible() return true end
    function w:GetOwningPlayer() return self.owner end
    return w
end
function StaticConstructObject(kind,outer) assert(outer:IsValid()); return widget(kind.path) end
local world=object()
local pawn=object({GetWorld=function()return world end})
local authority=true
local pc=object({Pawn=pawn,HasAuthority=function()return authority end,IsLocalController=function()return true end})
local esc=widget(); pc.EscMenu=esc; esc.owner=pc
local canvas=widget(StaticFindObject("/Script/UMG.CanvasPanel")); esc.WidgetTree=object({RootWidget=canvas})
function FindAllOf(name) if name=="PlayerController" then return {pc} end; return {} end
StaticFindObject("/Script/Engine.Default__GameplayStatics").GetGameState=function() return object() end


-- Recording double with the real API shape. The catalog is empty until the host
-- is in a map, then lists seven rows (four with unverified effect fields).
local ready=false
local catalog={
    {id=50,label="Leviathan",verified=true},{id=51,label="Golden Catch",verified=true},
    {id=52,label="Fish Frenzy",verified=true,lower=true},
    {id=60,label="Timeless Light",zh="GAME-ZH-60",description="DESC-60",verified=false},
    {id=61,label="Gilded Flow",zh="GAME-ZH-61",verified=false},
    {id=62,label="Bountiful Bait",zh="GAME-ZH-62",verified=false},
    {id=63,label="Slowing Metabolism",zh="GAME-ZH-63",verified=false},
}
local sel={type=1,level=0,mode=1,source=1}
local calls,serial,lastMessage={},0,""
local function modeSet(i)
    if i<=2 then return {false,1.25,1.5,2} elseif i==3 then return {false,0.75,0.5,0.25,0.4} end
    return {false}
end
local current={}
for i=1,7 do current[i]={placed=false,level=0} end
current[1]={placed=true,level=3,effect=1.25}; current[3]={placed=true,level=1,effect=0.4}; current[6]={placed=true,level=2}
GonFishTotems={
    Types=function() calls[#calls+1]="types"; return ready and catalog or {} end,
    Selection=function() return {type=sel.type,level=sel.level,mode=sel.mode,source=sel.source,modes=modeSet(sel.type)} end,
    SelectType=function(i) if i~=sel.type then sel.type,sel.mode=i,1 end end,
    SelectLevel=function(l) sel.level=l end,
    SelectMode=function(m) sel.mode=m end,
    SelectSource=function(i) sel.source=i end,
    Apply=function() calls[#calls+1]="apply"; serial=serial+1; lastMessage="Bountiful Bait | native level 2" end,
    Replace=function() calls[#calls+1]="replace"; error("boom") end,
    LastMessage=function() return lastMessage,serial end,
    Current=function() calls[#calls+1]="current"; return current end,
}
local function count(name) local n=0; for _,c in ipairs(calls) do if c==name then n=n+1 end end; return n end
local Text=require("UiText")
require("RoomMenus")()
timer()
local box=canvas.children[1].children[1]
local totemToggle,frame=box.children[3],box.children[4]
local body=frame.children[1]
assert(frame.maxWidth and frame.maxWidth<=800,"totem panel width is capped so long text wraps")
assert(totemToggle.children[1].text==Text.Totem.Title and body.visibility==1,"panel collapsed by default")
assert(#calls==0,"collapsed panel reads nothing")
local hostOnly,loading,controls=body.children[1],body.children[2],body.children[3]
-- Expanded before the host is in a map: loading note, no options built.
totemToggle.checked=true; timer()
assert(loading.visibility==0 and controls.visibility==1 and hostOnly.visibility==1 and count("current")==0)
ready=true; timer()
assert(loading.visibility==1 and controls.visibility==0)
local c=controls.children
local current_text,typeArea,info,unverified=c[1],c[2],c[3],c[4]
local levelArea,effectArea,frenzyHint,applyRow=c[5],c[6],c[7],c[8]
local sourceArea,replaceRow,result=c[10],c[11],c[13]
local function option(area,i) return area.children[math.ceil(i/4)].children[(i-1)%4+2] end
assert(#typeArea.children==2 and #typeArea.children[1].children==5 and #typeArea.children[2].children==4,"seven types in rows of four")
assert(#sourceArea.children==2,"replace source lists every type")
assert(option(typeArea,1).children[1].text:find(Text.Totem.Types[50],1,true))
assert(option(typeArea,4).children[1].text:find("GAME-ZH-60",1,true),"unverified rows use the game's own name")
for _,line in ipairs({Text.Totem.Types[50]..": "..Text.Totem.Placed.." Lv3 x1.25","GAME-ZH-62: "..Text.Totem.Placed.." Lv2",Text.Totem.Available}) do
    assert(current_text.text:find(line,1,true),line)
end
assert(current_text.text:find("Lv3 x1.25",1,true) and not current_text.text:find("Lv2 x",1,true),"no multiplier for unverified rows")
assert(option(typeArea,1).checked and option(levelArea,1).checked and unverified.visibility==1)
assert(option(effectArea,2).children[1].text:find("x1.25",1,true) and option(effectArea,5).visibility==1 and frenzyHint.visibility==1)
-- Select an unverified row on the second line: native effect only, note shown.
option(typeArea,6).checked=true; timer()
assert(sel.type==6 and option(typeArea,6).checked and not option(typeArea,1).checked)
assert(unverified.visibility==0 and option(effectArea,1).visibility==0 and option(effectArea,2).visibility==1,"one native option")
assert(info.text:find("GAME-ZH-62",1,true) and info.text:find("Bountiful Bait",1,true))
option(typeArea,4).checked=true; timer(); assert(info.text:find("DESC-60",1,true),"game description shown")
option(typeArea,3).checked=true; timer(); assert(frenzyHint.visibility==0 and option(effectArea,5).visibility==0)
option(typeArea,6).checked=true; option(levelArea,3).checked=true; timer()
assert(sel.type==6 and sel.level==2 and c[9].text:find("Lv2",1,true))
option(typeArea,6).checked=false; timer(); assert(option(typeArea,6).checked,"clicking the selected option keeps it selected")
local apply=applyRow.children[1]
apply.checked=true; timer()
assert(count("apply")==1 and calls[#calls]=="current" and not apply.checked,"apply runs once then refreshes current")
assert(result.text:find("native level 2",1,true) and result.text:find(Text.Totem.Result,1,true))
timer(); timer(); assert(count("apply")==1)
-- Replace: choose source on the second line, confirm; errors appear in the panel.
option(sourceArea,7).checked=true; timer(); assert(sel.source==7)
replaceRow.children[1].checked=true; timer()
assert(count("replace")==1 and result.text:find("boom",1,true) and not replaceRow.children[1].checked)
-- Non-host: controls hidden, nothing read or applied.
authority=false; local n=#calls; timer()
assert(hostOnly.visibility==0 and controls.visibility==1 and loading.visibility==1 and #calls==n)
apply.checked=true; timer(); assert(#calls==n,"non-host cannot apply")
authority=true
-- Steady state does not rewrite labels every tick.
local writes=current_text.writes; for i=1,6 do timer() end; assert(current_text.writes<=writes+1)
-- Panel absent when TotemControls is disabled.
settings.TotemControls.enabled=false
esc.dead=true; timer(); esc.dead=false; pc.EscMenu=widget(); pc.EscMenu.owner=pc
canvas=widget(StaticFindObject("/Script/UMG.CanvasPanel")); pc.EscMenu.WidgetTree=object({RootWidget=canvas}); esc=pc.EscMenu
timer(); timer(); assert(#canvas.children[1].children[1].children==2,"no totem panel when disabled")
print("Esc totem panel: full catalog in rows, game names and descriptions, native-only unverified rows, apply/replace once, host-only, disabled hides PASS")
