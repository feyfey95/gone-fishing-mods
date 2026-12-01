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

-- Recording double with the real API shape.
local sel={type=1,level=0,mode=1,source=1}
local calls,serial,lastMessage={},0,""
local modeSets={[1]={false,1.25,1.5,2},[2]={false,1.25,1.5,2},[3]={false,0.75,0.5,0.25,0.4}}
local current={{placed=true,level=3,effect=1.25},{placed=false,level=0,effect=1},{placed=true,level=1,effect=0.4}}
GonFishTotems={
    Types={{id=50,label="Leviathan"},{id=51,label="Golden Catch"},{id=52,label="Fish Frenzy"}},
    Selection=function() return {type=sel.type,level=sel.level,mode=sel.mode,source=sel.source,modes=modeSets[sel.type]} end,
    SelectType=function(i) if i~=sel.type then sel.type,sel.mode=i,1 end end,
    SelectLevel=function(l) sel.level=l end,
    SelectMode=function(m) sel.mode=m end,
    SelectSource=function(i) sel.source=i end,
    Apply=function() calls[#calls+1]="apply"; serial=serial+1; lastMessage="Fish Frenzy | native level 2 | current effect x0.5" end,
    Replace=function() calls[#calls+1]="replace"; error("boom") end,
    LastMessage=function() return lastMessage,serial end,
    Current=function() calls[#calls+1]="current"; return current end,
}
local Text=require("UiText")
require("RoomMenus")()
timer()
local box=canvas.children[1].children[1]
local guideToggle,guideArea,totemToggle,body=box.children[1],box.children[2],box.children[3],box.children[4]
assert(totemToggle.children[1].text==Text.Totem.Title and body.visibility==1,"panel collapsed by default")
assert(#calls==0,"collapsed panel reads nothing")
local hostOnly,controls=body.children[1],body.children[2]
local rows=controls.children
local current_text=rows[1]
local typeRow,levelRow,effectRow,frenzyHint,applyRow=rows[2],rows[3],rows[4],rows[5],rows[6]
local sourceRow,replaceRow,result=rows[8],rows[9],rows[11]
local function option(row,i) return row.children[i+1] end
totemToggle.checked=true; timer()
assert(body.visibility==0 and hostOnly.visibility==1 and controls.visibility==0)
assert(current_text.text:find(Text.Totem.Types[50],1,true) and current_text.text:find("Lv3 x1.25",1,true)
    and current_text.text:find(Text.Totem.NotPlaced,1,true),"current totems shown in Chinese")
assert(option(typeRow,1).checked and not option(typeRow,2).checked and option(levelRow,1).checked)
assert(option(typeRow,1).children[1].text:find(Text.Totem.Types[50],1,true))
assert(option(effectRow,1).children[1].text:find(Text.Totem.NativeEffect,1,true) and option(effectRow,2).children[1].text:find("x1.25",1,true))
assert(option(effectRow,5).visibility==1 and frenzyHint.visibility==1,"4 effects for Leviathan, no frenzy hint")
-- Pick Fish Frenzy, level 2, effect x0.5, then apply.
option(typeRow,3).checked=true; timer()
assert(sel.type==3 and sel.mode==1 and option(typeRow,3).checked and not option(typeRow,1).checked)
assert(option(effectRow,5).visibility==0 and option(effectRow,5).children[1].text:find("x0.4",1,true) and frenzyHint.visibility==0)
option(levelRow,3).checked=true; option(effectRow,3).checked=true; timer()
assert(sel.level==2 and sel.mode==3 and option(levelRow,3).checked and not option(levelRow,1).checked)
option(typeRow,3).checked=false; timer(); assert(option(typeRow,3).checked,"clicking the selected option keeps it selected")
local apply=applyRow.children[1]
apply.checked=true; timer()
assert(calls[#calls]=="current" and calls[#calls-1]=="apply" and not apply.checked,"apply runs once then refreshes current")
assert(result.text:find("native level 2",1,true) and result.text:find(Text.Totem.Result,1,true))
local applies=0; for _,c in ipairs(calls) do if c=="apply" then applies=applies+1 end end
timer(); timer(); assert(applies==1)
-- Replace: choose source, confirm; an error is reported in the panel, not thrown.
option(sourceRow,2).checked=true; timer(); assert(sel.source==2)
replaceRow.children[1].checked=true; timer()
assert(calls[#calls-1]=="replace" and result.text:find("boom",1,true) and not replaceRow.children[1].checked)
-- Non-host: controls hidden, nothing read or applied.
authority=false; local n=#calls; timer()
assert(hostOnly.visibility==0 and controls.visibility==1 and #calls==n)
apply.checked=true; timer(); assert(#calls==n,"non-host cannot apply")
authority=true
-- Steady state does not rewrite labels every tick.
local writes=current_text.writes; for i=1,6 do timer() end; assert(current_text.writes<=writes+1)
-- Panel absent when TotemControls is disabled.
settings.TotemControls.enabled=false
esc.dead=true; timer(); esc.dead=false; pc.EscMenu=widget(); pc.EscMenu.owner=pc
canvas=widget(StaticFindObject("/Script/UMG.CanvasPanel")); pc.EscMenu.WidgetTree=object({RootWidget=canvas}); esc=pc.EscMenu
timer(); timer(); assert(#canvas.children[1].children[1].children==2,"no totem panel when disabled")
print("Esc totem panel: Chinese labels, radio selection, apply/replace once, errors shown, host-only, disabled hides PASS")
