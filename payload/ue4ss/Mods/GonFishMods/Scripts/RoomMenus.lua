local P = require("GonFishPlayers")
local Shop = require("JebShop")
local guideText = require("ModGuide")
local Text = require("UiText")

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
        row.ItemName:SetText(FText(Text.Jeb[item.id].name))
        row.ItemCost:SetText(FText(tostring(item.price)))
        row.ItemDescr:SetText(FText(Text.Jeb[item.id].description))
        row.ItemIcon:SetBrushFromTexture(icon,false)
        -- Keep the cabin's actual row artwork. Route input above it so vanilla
        -- one-time upgrade grants never run for these repeatable purchases.
        row:SetVisibility(3)
        row.BuyBtn.IsFocusable=false
        local overlay=widget(menu,"Overlay")
        overlay:AddChild(row)
        local button=widget(menu,"CheckBox")
        button:SetToolTipText(FText(Text.BuyTip(Text.Jeb[item.id].name,item.price)))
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

-- Host totem editor inside the Esc guide. CheckBoxes act as radio options and
-- push buttons (polled by the 150 ms menu timer, like the shop offers). All game
-- changes go through GonFishTotems; this panel is the only totem control.
-- The totem list comes from the game's DT_Totems once the host is in a map.
local function totemPanel(menu, box)
    local api, T = GonFishTotems, Text.Totem
    local perRow = 4
    local function cell(w)
        local text, shown
        return {w=w,
            text=function(s) if s~=text then text=s; w:SetText(FText(s)) end end,
            show=function(v) if v~=shown then shown=v; w:SetVisibility(v and 0 or 1) end end}
    end
    local toggle = control(menu, T.Title)
    box:AddChild(toggle)
    -- A width cap makes long results and hints wrap instead of widening the
    -- whole Esc overlay across the screen.
    local frame = widget(menu,"SizeBox")
    frame:SetMaxDesiredWidth(760)
    box:AddChild(frame)
    local body = widget(menu,"VerticalBox")
    frame:AddChild(body)
    body:SetVisibility(1)
    local hostOnly = cell(label(menu, T.HostOnly))
    hostOnly.w:SetAutoWrapText(true)
    body:AddChild(hostOnly.w)
    local loading = cell(label(menu, T.Loading))
    loading.w:SetAutoWrapText(true)
    body:AddChild(loading.w)
    local controls = cell(widget(menu,"VerticalBox"))
    body:AddChild(controls.w)
    local function text(wrap)
        local c = cell(label(menu, ""))
        if wrap then c.w:SetAutoWrapText(true) end
        controls.w:AddChild(c.w)
        return c
    end
    local function section()
        local v = widget(menu,"VerticalBox")
        controls.w:AddChild(v)
        return v
    end
    local function row(parent, title)
        local r = widget(menu,"HorizontalBox")
        if title then r:AddChild(label(menu, title.."  ")) end
        parent:AddChild(r)
        return r
    end
    local function radio(parent, title, names)
        local group, r = {}
        for i, name in ipairs(names) do
            if (i - 1) % perRow == 0 then r = row(parent, i == 1 and title or "    ") end
            local option = cell(label(menu, name))
            local b = widget(menu,"CheckBox")
            b:AddChild(option.w)
            r:AddChild(b)
            group[i] = {button=b, label=option, cell=cell(b)}
        end
        return group
    end
    local function button(title)
        local b = control(menu, title)
        row(controls.w):AddChild(b)
        return b
    end
    local current = text(true)
    local typeArea = section()
    local info = text(true)
    local unverified = text(true)
    unverified.text(T.Unverified)
    local levels = radio(section(), T.Level, {"0  ","1  ","2  ","3  "})
    local effects = radio(section(), T.Effect, {"","","","",""})
    local frenzy = text(false)
    frenzy.text(T.LowerHint)
    local applyButton = button(T.Apply)
    local preview = text(true)
    local sourceArea = section()
    local replaceButton = button(T.Replace)
    local swap = text(true)
    local result = text(true)
    local catalog, types, sources
    local function name(kind) return T.Types[kind.id] or kind.zh or kind.label end
    -- A newly checked option selects it; then every option mirrors the selection.
    local function pick(group, selected, choose)
        for i, option in ipairs(group) do
            if i ~= selected and option.button:IsChecked() then choose(i); return end
        end
    end
    local function mirror(group, selected)
        for i, option in ipairs(group) do
            if option.button:IsChecked() ~= (i == selected) then option.button:SetIsChecked(i == selected) end
        end
    end
    local function press(b, action)
        if not b:IsChecked() then return false end
        b:SetIsChecked(false)
        local ok, err = pcall(action)
        if not ok then
            print("[RoomMenus] totem "..tostring(err).."\n")
            result.text("Error: "..tostring(err))
        end
        return true
    end
    local function number(v) return string.format("%g", v) end
    local open, ticks, serial = false, 0, nil
    return function(ctx)
        local checked = toggle:IsChecked()
        if checked ~= open then body:SetVisibility(checked and 0 or 1); open = checked end
        if not open then return end
        local host = ctx.IsAuthority == true
        hostOnly.show(not host)
        if not host then loading.show(false); controls.show(false); return end
        if not types then
            catalog = api.Types()
            if #catalog > 0 then
                local names = {}
                for i, kind in ipairs(catalog) do names[i] = name(kind).."  " end
                types = radio(typeArea, T.Type, names)
                sources = radio(sourceArea, T.Source, names)
            end
        end
        loading.show(types == nil)
        controls.show(types ~= nil)
        if not types then return end
        local s = api.Selection()
        pick(types, s.type, api.SelectType)
        pick(levels, s.level + 1, function(i) api.SelectLevel(i - 1) end)
        pick(effects, s.mode, api.SelectMode)
        pick(sources, s.source, api.SelectSource)
        local acted = press(applyButton, api.Apply)
        acted = press(replaceButton, api.Replace) or acted
        s = api.Selection()
        mirror(types, s.type); mirror(levels, s.level + 1); mirror(effects, s.mode); mirror(sources, s.source)
        for i, option in ipairs(effects) do
            local v = s.modes[i]
            option.cell.show(v ~= nil)
            if v ~= nil then option.label.text((v == false and T.NativeEffect or ("x"..number(v))).."  ") end
        end
        local kind = catalog[s.type]
        local effect=s.modes[s.mode]
        preview.text(T.Preview.."   "..name(kind).."   Lv"..s.level.."   "..(effect==false and T.NativeEffect or ("x"..number(effect))))
        swap.text(T.Swap.."   "..name(catalog[s.source]).." -> "..name(kind).."\n"..T.ReplaceHint)
        info.text(name(kind).." ("..kind.label..")"..(kind.description and kind.description ~= "" and ("\n"..kind.description) or ""))
        unverified.show(not kind.verified)
        frenzy.show(kind.lower == true)
        local message, n = api.LastMessage()
        if n ~= serial then serial = n; result.text(n > 0 and (T.Result..": "..message) or "") end
        ticks = ticks + 1
        if acted or ticks % 7 == 1 then
            local list, lines, absent = api.Current(), {}, {}
            for i, k in ipairs(catalog) do
                local c = list and list[i]
                local state = not c and "-" or not c.placed and T.NotPlaced
                    or (T.Placed.." Lv"..tostring(c.level)..(type(c.effect) == "number" and (" x"..number(c.effect)) or ""))
                if c and not c.placed then absent[#absent+1]=name(k)
                else lines[#lines+1]=name(k)..": "..state end
            end
            if #absent>0 then lines[#lines+1]=T.Available.."   "..table.concat(absent," / ") end
            current.text(T.Current.."\n"..table.concat(lines, "\n"))
        end
    end
end

local function guide(menu, parent)
    local group = widget(menu,"Border")
    group:SetBrushColor({R=0.025,G=0.035,B=0.048,A=0.96})
    local box = widget(menu,"VerticalBox")
    group:AddChild(box)
    local toggle = control(menu,Text.GuideTitle)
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
    local totemConfig = GonFishModAPI.ModConfig and GonFishModAPI.ModConfig.TotemControls
    local totem = GonFishTotems and totemConfig and totemConfig.enabled and totemPanel(menu, box)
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
    return {group=group, update=function(ctx)
        local checked = toggle:IsChecked()
        if checked ~= expanded then
            area:SetVisibility(checked and 0 or 1)
            expanded = checked
        end
        if totem then totem(ctx) end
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
            entry.view,entry.menu,entry.totems = nil,menu,nil
        end
        if not menu then return end
        if entry.field=="CabinMerchantUI" and discover then
            local gs=P.Read(menu,"GameStateRef")
            local list=P.Read(menu,"TotemUpgradeDisplaySB_")
            if P.Valid(gs) and P.Valid(list) then
                local fields={}
                for _,prefix in ipairs({"BountifulBaitTotem","FishFrenzyTotem","GildedFlowTotem","LeviathansTotem",
                    "GoldenCatchTotem","TimelessLightTotem","SlowingMetabolismTotem"}) do
                    fields[#fields+1]=tostring(P.Read(gs,prefix.."Bought?")).."/"..tostring(P.Read(gs,prefix.."Level"))
                end
                local signature=table.concat(fields,",")
                if entry.totems~=signature then
                    local populate=menu.PopulateTotemUpgrades
                    if populate then
                        list:ClearChildren()
                        populate(menu)
                    end
                    entry.totems=signature
                end
            end
        end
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
