local P = require("GonFishPlayers")
local Shop = require("JebShop")
local guideText = require("ModGuide")

local function widget(menu, name)
    local class = StaticFindObject("/Script/UMG."..name)
    assert(P.Valid(class), "missing UMG "..name)
    local outer = P.Read(menu,"WidgetTree")
    local w = StaticConstructObject(class, P.Valid(outer) and outer or menu)
    assert(P.Valid(w), "could not construct "..name)
    return w
end

local function label(menu, value)
    local w = widget(menu,"TextBlock")
    w:SetText(FText(value))
    return w
end

local function control(menu, value)
    local w = widget(menu,"CheckBox")
    w:AddChild(label(menu,value))
    return w
end

local function buy(ctx, id)
    local message
    if ctx.IsAuthority then
        message = GonFishJebPurchase(ctx,id)
    elseif GonFishMultiplayer and GonFishMultiplayer.RequestJebItem(ctx,id) then
        return
    else message = "Waiting for a host with this mod version" end
    GonFishModAPI.SendLocalChatMessage("Jeb",message,{R=1,G=0.83,B=0.45,A=1})
end

local function shopControls(menu, parent)
    local group = widget(menu,"VerticalBox")
    local buttons = {}
    local function asset(path)
        local result=StaticFindObject(path)
        if not P.Valid(result) then LoadAsset(path); result=StaticFindObject(path) end
        return result
    end
    local factory=StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local rowClass=asset("/Game/Characters/CabinCarpenter/WB_CabinUpgrade.WB_CabinUpgrade_C")
    local pc=menu:GetOwningPlayer()
    for _, item in ipairs(Shop.Items) do
        local row=factory:Create(pc,rowClass,pc)
        assert(P.Valid(row),"could not create cabin shop row")
        local data=asset("/Game/Inventory/Pickups/Data/"..item.data.."."..item.data)
        local icon=P.Read(data,"ObjectImage")
        if not P.Valid(icon) then icon=asset(item.icon) end
        assert(P.Valid(icon),"missing inventory icon for "..item.id)
        row.ItemName:SetText(FText(item.name))
        row.ItemCost:SetText(FText(tostring(item.price)))
        row.ItemDescr:SetText(FText(item.description))
        row.ItemIcon:SetBrushFromTexture(icon,false)
        -- Keep the cabin's actual row artwork. Route input above it so vanilla
        -- one-time upgrade grants never run for these repeatable purchases.
        row:SetVisibility(3)
        row.BuyBtn.IsFocusable=false
        local overlay=widget(menu,"Overlay")
        overlay:AddChild(row)
        local button=widget(menu,"CheckBox")
        button:SetToolTipText(FText("Buy "..item.name..", "..item.price.." gold"))
        button:SetRenderOpacity(0.01)
        local slot=overlay:AddChildToOverlay(button)
        slot:SetHorizontalAlignment(0)
        slot:SetVerticalAlignment(0)
        group:AddChild(overlay)
        buttons[item.id] = button
    end
    assert(P.Valid(parent:AddChild(group)), "shop list rejected offers")
    return {group=group, update=function(ctx)
        for id, button in pairs(buttons) do
            if button:IsChecked() then
                button:SetIsChecked(false)
                buy(ctx,id)
            end
        end
    end}
end

local function canvas(menu)
    local class = StaticFindObject("/Script/UMG.CanvasPanel")
    local tree = P.Read(menu,"WidgetTree")
    local root = P.Read(tree,"RootWidget")
    if P.Valid(root) and root:IsA(class) then return root end
    local current, result = P.Read(menu,"Resume"), nil
    while P.Valid(current) do
        if current:IsA(class) then result = current end
        current = current:GetParent()
    end
    return result
end

local function guide(menu, parent)
    local group = widget(menu,"Border")
    group:SetBrushColor({R=0.025,G=0.035,B=0.048,A=0.96})
    local box = widget(menu,"VerticalBox")
    group:AddChild(box)
    local toggle = control(menu,"MOD 操作一覽")
    box:AddChild(toggle)
    local area = widget(menu,"SizeBox")
    area:SetWidthOverride(440)
    area:SetHeightOverride(300)
    local scroll = widget(menu,"ScrollBox")
    local text = label(menu,guideText(GonFishModAPI.ModConfig))
    text:SetAutoWrapText(true)
    scroll:AddChild(text)
    area:AddChild(scroll)
    box:AddChild(area)
    area:SetVisibility(1)
    local slot = parent:AddChildToCanvas(group)
    local ok, err = pcall(function()
        slot:SetAnchors({Minimum={X=1,Y=0},Maximum={X=1,Y=0}})
        slot:SetAlignment({X=1,Y=0})
        slot:SetPosition({X=-20,Y=16})
        slot:SetAutoSize(true)
        slot:SetZOrder(50)
    end)
    if not ok then group:RemoveFromParent(); error(err) end
    local expanded = false
    return {group=group, update=function()
        local checked = toggle:IsChecked()
        if checked ~= expanded then
            area:SetVisibility(checked and 0 or 1)
            expanded = checked
        end
    end}
end

local function visible(menu, controller)
    return P.Valid(menu) and menu:IsInViewport() and menu:IsVisible()
        and P.Same(menu:GetOwningPlayer(),controller)
end

return function()
    GonFishJebPurchase = function(ctx,id)
        local ok, message = pcall(Shop.Buy,ctx,id)
        if ok then return message end
        print("[JebShop] "..tostring(message).."\n")
        return "Purchase failed; check the host UE4SS.log"
    end
    local menus = {
        {field="EscMenu", class="WB_EscMenu_C", parent=canvas, build=guide},
        {field="CabinMerchantUI", class="WB_CabinMerchant_C", parent=function(menu)
            local trader=P.Read(menu,"CabinTrader")
            if Shop.IsJeb(trader) or (P.Valid(trader) and
                P.Same(trader:GetClass(),StaticFindObject("/Game/Characters/CabinCarpenter/BP_HideOutCabinMerchant.BP_HideOutCabinMerchant_C"))) then
                return P.Read(menu,"ItemDisplaySB")
            end
        end, build=shopControls},
    }
    local controller, ticks = nil, 0
    local function refresh(entry, ctx, discover)
        local menu = entry.menu
        if not visible(menu,ctx.Controller) then
            menu = P.Read(ctx.Controller,entry.field)
            if not visible(menu,ctx.Controller) then
                menu = nil
                if discover then
                    for _, candidate in ipairs(FindAllOf(entry.class) or {}) do
                        if visible(candidate,ctx.Controller) then menu = candidate; break end
                    end
                end
            end
        end
        if not menu or not P.Same(menu,entry.menu) then
            if entry.view and P.Valid(entry.view.group) then entry.view.group:RemoveFromParent() end
            entry.view,entry.menu = nil,menu
        end
        if not menu then return end
        local parent = entry.parent(menu)
        if entry.view and (not P.Valid(entry.view.group) or not P.Valid(parent) or not P.Same(entry.view.group:GetParent(),parent)) then
            if P.Valid(entry.view.group) then entry.view.group:RemoveFromParent() end
            entry.view = nil
        end
        if not P.Valid(parent) then return end
        if not entry.view then entry.view = entry.build(menu,parent) end
        entry.view.update(ctx)
    end
    LoopInGameThreadWithDelay(150,function()
        ticks = ticks + 1
        local discover = ticks % 7 == 1
        if discover and (not P.Valid(controller) or not P.Valid(P.Read(controller,"Pawn"))) then
            for _, ctx in ipairs(P.Contexts()) do if ctx.IsLocal then controller = ctx.Controller; break end end
        end
        local ctx = P.FromController(controller)
        if ctx and ctx.IsLocal then
            for _, entry in ipairs(menus) do
                local ok, err = pcall(refresh,entry,ctx,discover)
                if not ok and err ~= entry.lastError then print("[RoomMenus] "..entry.field.." "..tostring(err).."\n") end
                entry.lastError = not ok and err or nil
            end
        end
        return false
    end)
end
