return function(config)
    local P=require("GonFishPlayers")
    FasterBeerDrinking=FasterBeerDrinking or {}
    local M=FasterBeerDrinking
    M.Pending={};M.Generation=0
    M.GetLocalPlayerFishingClient=P.LocalFishingClient
    local PATH="/Game/Items/Beer/AC_BEERAndalsoUpgradesAndAlsoEmotes.AC_BEERAndalsoUpgradesAndAlsoEmotes_C:"
    local function log(message)print("[FasterBeerDrinking] "..message.."\n")end
    function M.OnBeerComplete(self)
        local ok,component=pcall(function()return self:Get()end)
        if not ok then return end
        local function clear()
            local id=P.Id(component)
            if id then M.Pending[id]=nil end
        end
        if IsInGameThread and IsInGameThread()then clear()else ExecuteInGameThread(clear)end
    end
    function M.OnDrinkingBeerLogic(self)
        local ok,component=pcall(function()return self:Get()end)
        if not ok then return end
        ExecuteInGameThread(function()
            local success,err=pcall(function()
                local owner=P.ForComponent(component,"AC_BEER")
                -- DrinkingBeerLogic and BeerComplete are local Blueprint events, not server RPCs.
                -- A joining player's own event must complete too; never use another client's proxy.
                if not owner or not(owner.IsLocal or owner.IsAuthority)then return end
                local id=P.Id(component);if not id then return end
                M.Generation=M.Generation+1;local token=M.Generation;M.Pending[id]=token
                log("scheduling drink completion; player="..tostring(owner.PlayerId).." local="..tostring(owner.IsLocal).." authority="..tostring(owner.IsAuthority))
                GonFishModAPI.AddTask(2550,function()
                    local completed,reason=pcall(function()
                        if M.Pending[id]~=token then return end
                        M.Pending[id]=nil
                        if not P.Valid(component)or not P.StillControls(owner)then return end
                        if not P.Same(P.Read(owner.Pawn,"AC_BEER"),component)then return end
                        if P.Read(component,"CanDrink?")~=false then return end
                        component.BeerComplete(component)
                        log("accelerated completion invoked; player="..tostring(owner.PlayerId))
                    end)
                    if not completed then log("completion failed: "..tostring(reason))end
                end)
            end)
            if not success then log("owner resolution failed: "..tostring(err))end
        end)
    end
    function M.SpeedUpBeerDrinking()
        P.AssertGameThread()
        local animation=StaticFindObject("/Game/Characters/PlaceHolder/Animations/Idle_DrinkReal.Idle_DrinkReal")
        if P.Valid(animation)then animation.RateScale=3.0;log("Speeding up Idle_DrinkReal to 3x")end
        RegisterHook(PATH.."BeerComplete",M.OnBeerComplete)
        RegisterHook(PATH.."DrinkingBeerLogic",M.OnDrinkingBeerLogic)
    end
    M.SpeedUpBeerDrinking()
    return M
end
