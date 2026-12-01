local dir=assert(arg[1]); package.path=dir.."/?.lua;"..package.path
local defs, nextId = {}, 0
local function object(fields)
    local o=fields or {}
    nextId=nextId+1; o.id=nextId
    function o:IsValid() return not self.dead end
    function o:GetAddress() return self.id end
    return o
end
function StaticFindObject(path)
    if not defs[path] then defs[path]=object() end
    return defs[path]
end
function IsInGameThread() return true end
function FText(s) return s end
local timer
function LoopInGameThreadWithDelay(_,fn) timer=fn end
local settings=dofile(dir.."/../settings.lua")
local receipt
GonFishModAPI={ModConfig=settings,SendLocalChatMessage=function(_,message)
    assert(not message:find('[\128-\255]'),'chat cannot render non-ASCII: '..message)
    receipt=message
end}
local function widget(kind)
    local w=object({children={},shown=true,checked=false,kind=kind})
    function w:GetParent() return self.parent end
    function w:AddChild(child)
        child.parent=self
        table.insert(self.children,child)
        return object()
    end
    function w:RemoveFromParent()
        if not self.parent then return end
        for i,c in ipairs(self.parent.children) do
            if c==self then table.remove(self.parent.children,i); break end
        end
        self.parent=nil
    end
    function w:IsA(class) return class==self.kind end
    function w:AddChildToCanvas(child)
        local slot=self:AddChild(child)
        for _,name in ipairs({"SetAlignment","SetAutoSize","SetZOrder","SetPosition","SetAnchors"}) do
            slot[name]=function() end
        end
        return slot
    end
    function w:SetBrushColor() end
    function w:SetWidthOverride() end
    function w:SetHeightOverride() end
    function w:SetAutoWrapText() end
    function w:SetText(s) self.text=s end
    function w:SetBrushFromTexture(texture) self.texture=texture end
    function w:SetToolTipText(s) self.tooltip=s end
    function w:SetRenderOpacity(v) self.opacity=v end
    function w:AddChildToOverlay(child)
        local slot=self:AddChild(child)
        slot.SetHorizontalAlignment=function() end
        slot.SetVerticalAlignment=function() end
        return slot
    end
    function w:SetVisibility(v) self.visibility=v end
    function w:IsChecked() return self.checked end
    function w:SetIsChecked(v) self.checked=v end
    function w:IsInViewport() return self.shown end
    function w:IsVisible() return self.shown end
    function w:GetOwningPlayer() return self.owner end
    return w
end
function StaticConstructObject(kind,outer) assert(outer:IsValid()); return widget(kind) end
local shop=require("JebShop")
local Text=require("UiText")
local renderGuide=require("ModGuide")
local stock=widget(); stock:AddChild(widget())
local world=object()
local center={X=1,Y=2,Z=3}
local counter=object({K2_GetComponentLocation=function()return center end,
    K2_GetComponentRotation=function()return {Pitch=0,Yaw=10,Roll=0} end})
local traderClass=StaticFindObject("/Game/Characters/CabinCarpenter/BP_CabinMerchant.BP_CabinMerchant_C")
local trader=object({GetClass=function()return traderClass end, GetWorld=function()return world end,
    GetParentActor=function()return object({ItemDropPoint=counter}) end, Sphere=object({K2_GetComponentLocation=function()return center end,GetScaledSphereRadius=function()return 180 end})})
local pawn=object({location=center, GetWorld=function()return world end,K2_GetActorLocation=function(self)return self.location end})
local pc=object({Pawn=pawn,HasAuthority=function()return true end, IsLocalController=function()return true end})
local esc,store=widget(),widget()
pc.EscMenu,pc.CabinMerchantUI=esc,store
store.owner,store.ItemDisplaySB,store.CabinTrader=pc,stock,trader
StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary").Create=function(_,context,class,owner)
    assert(context==pc and owner==pc and class==StaticFindObject("/Game/Characters/CabinCarpenter/WB_CabinUpgrade.WB_CabinUpgrade_C"))
    local row=widget()
    row.ItemName,row.ItemCost,row.ItemDescr,row.ItemIcon,row.BuyBtn=widget(),widget(),widget(),widget(),widget()
    return row
end
local canvas=widget(StaticFindObject("/Script/UMG.CanvasPanel"))
esc.owner,esc.WidgetTree=pc,object({RootWidget=canvas})
function FindAllOf(name)
    if name=="PlayerController" then return {pc} end
    if name=="BP_CabinMerchant_C" then return {trader} end
    return {}
end
local gold=object({Gold=6866,OnRep_Gold=function(self) self.refresh=self.Gold end,ForceNetUpdate=function() end})
StaticFindObject("/Script/Engine.Default__GameplayStatics").GetGameState=function(_,w) assert(w==world); return gold end
local spawned, mode = {}, "success"
function world:SpawnActor(class,pos,rot)
    assert(pos==center and rot.Yaw==10)
    if mode=="failure" then return nil end
    local pickup=object({class=class,SetReplicates=function(self,v) self.bReplicates=v and mode~="norep" end,
        K2_DestroyActor=function(self) self.dead=true end})
    table.insert(spawned,pickup)
    return pickup
end
require("RoomMenus")()
timer(); timer()
assert(#canvas.children==1 and #stock.children==2)
local guide=canvas.children[1].children[1]; local toggle,body=guide.children[1],guide.children[2]
assert(body.visibility==1); toggle.checked=true; timer(); assert(body.visibility==0)
local text=body.children[1].children[1].text
for _,token in ipairs({"7","8","F5","F6","F7","F8","Ctrl","Shift","木船","船速","虛式","火槍","完整心臟","6666","22:00","Perks","啤酒","賭場"}) do
    assert(text:find(token,1,true),token)
end
local rows=stock.children[2].children
local offers={}
assert(#rows==2)
for i,price in ipairs({200,6666}) do
    local row=rows[i].children[1]
    offers[i]=rows[i].children[2]
    local zh=Text.Jeb[shop.Items[i].id]
    assert(row.ItemCost.text==tostring(price) and row.ItemName.text==zh.name and row.ItemDescr.text==zh.description)
    assert(offers[i].tooltip==Text.BuyTip(zh.name,price) and zh.name:find('[\128-\255]'),'shop rows show Chinese names')
    assert(row.ItemIcon.texture==StaticFindObject(shop.Items[i].icon) and row.visibility==3)
    offers[i].checked=true; timer(); timer()
    assert(#spawned==i and spawned[i].class==StaticFindObject(shop.Items[i].path) and spawned[i].bReplicates)
    assert(receipt:find(tostring(price),1,true))
end
assert(gold.Gold==0 and gold.refresh==0)
offers[1].checked=true; timer(); assert(#spawned==2 and receipt:find("Not enough"))
gold.Gold=9000
for _,m in ipairs({"failure","norep"}) do
    mode=m; offers[2].checked=true; timer()
    assert(receipt:find("could not be completed") and gold.Gold==9000)
end
assert(#spawned==3 and spawned[3].dead)
pawn.location={X=5000,Y=0,Z=0}; mode="success"; offers[1].checked=true; timer()
assert(#spawned==3 and gold.Gold==9000 and receipt:find("closer"))
stock.children[2]:RemoveFromParent(); timer(); timer(); assert(#stock.children==2)
store.shown=false; esc.shown=false; timer(); assert(#canvas.children==0 and #stock.children==1)
store.shown=true; esc.shown=true; timer(); assert(#canvas.children==1 and #stock.children==2)
store.CabinTrader=object({GetClass=function()return object()end}); timer(); assert(#stock.children==1)
settings.PlayerMovement.SpeedHotkey="F9"; settings.BoatSpawn.enabled=false
local modified=renderGuide(settings)
assert(modified:find("F9") and not modified:find("生成木船"))
print("Jeb prices, pickups, replication, rollback, proximity, ESC guide, configured keys and menu refresh PASS")
