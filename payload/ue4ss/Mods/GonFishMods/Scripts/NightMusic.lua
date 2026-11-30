local P=require("GonFishPlayers")
local source=debug.getinfo(1,"S").source:gsub("^@",""):gsub("\\","/")
local dll=source:gsub("Scripts/NightMusic%.lua$","Lib/NightMusic.dll")

return function()
    local play,err=package.loadlib(dll,"night_play")
    local stop=package.loadlib(dll,"night_stop")
    if not play or not stop then print("[NightMusic] "..tostring(err or "missing audio module").."\n");return end
    local world,sky,previous,enteredNight,played
    local retryAt=0
    LoopInGameThreadWithDelay(1000,function()
        local here
        for _,ctx in ipairs(P.Contexts()) do
            if ctx.IsLocal then
                local candidate=ctx.Pawn:GetWorld()
                if P.Valid(candidate) then
                    local name=candidate:GetFullName():lower()
                    if not name:find("/mainmenu",1,true) and not name:find("/lobby",1,true) then here=candidate end
                end
                break
            end
        end
        if not P.Same(world,here) then
            if played then stop() end
            world,sky,previous,enteredNight,played,retryAt=here,nil,nil,false,false,0
        end
        if not P.Valid(here) then return false end
        if not P.Valid(sky) then
            previous=nil
            for _,item in ipairs(FindAllOf("Ultra_Dynamic_Sky_C") or {}) do
                if P.Valid(item) and P.Same(item:GetWorld(),here) then sky=item;break end
            end
        end
        local t=P.Read(sky,"Time Of Day")
        if type(t)~="number" or t<0 or t>2400 then previous=nil;return false end
        -- A loaded save or newly replicated night clock is only a baseline.
        -- Require a crossing near dusk in this same world before starting audio.
        if previous and previous>=2100 and previous<2200 and t>=2200 and t-previous<=100 then
            enteredNight=true
        end
        previous=t
        if t>=2200 or t<500 then
            if enteredNight and not played and os.time()>=retryAt then
                played=play(true)
                if not played then
                    if retryAt==0 then print("[NightMusic] Windows audio playback failed; retrying\n") end
                    retryAt=os.time()+10
                end
            end
        else
            if played then stop() end
            enteredNight,played,retryAt=false,false,0
        end
        return false
    end)
end
