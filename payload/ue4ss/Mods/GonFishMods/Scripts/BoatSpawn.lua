local P = require("GonFishPlayers")
local boatPath = "/Game/LightHouse/Blueprints/Boats/WoodenBoat.WoodenBoat_C"

return function(config)
    local boats, cooldown = {}, {}
    local world, boatClass
    local serial = 0
    local limit = math.max(1, math.floor(tonumber(config.MaxBoats) or 8))

    local function spawn(ctx,ticket)
        local pawn = ctx.Pawn
        if not ctx.IsAuthority or not P.StillControls(ctx) or not pawn:HasAuthority() then
            return "請等待房主同步"
        end
        if not ctx.IsLocal and not config.AllowMembers then return "房主已關閉成員造船" end
        if not P.Valid(P.Read(pawn,"CharacterMovement")) then return "請先離開駕駛位" end
        local currentWorld = pawn:GetWorld()
        if not P.Valid(currentWorld) then return "請先進入地圖" end
        if not P.Same(currentWorld, world) then
            world, boats, cooldown = currentWorld, {}, {}
        end
        local now = os.time()
        local driver = P.Id(ctx.Controller)
        local state = cooldown[driver] or {last=-math.huge, ticket=0}
        cooldown[driver] = state
        if ticket then
            if ticket <= state.ticket then return nil end
            state.ticket = ticket
        end
        if now - state.last < 3 then return "請稍候再造船" end
        state.last = now
        local pos, yaw = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation().Yaw
        local angle = math.rad(yaw)
        local target = {X=pos.X + 800*math.cos(angle), Y=pos.Y + 800*math.sin(angle), Z=pos.Z}
        for i=#boats,1,-1 do
            if P.Valid(boats[i]) then
                local other = boats[i]:K2_GetActorLocation()
                if (other.X-target.X)^2+(other.Y-target.Y)^2+(other.Z-target.Z)^2 < 500^2 then
                    return "這個位置已有生成的船，請換個方向"
                end
            else table.remove(boats,i) end
        end
        if #boats >= limit then return "已達本地圖的生成船隻上限" end
        if not P.Valid(boatClass) then
            boatClass = StaticFindObject(boatPath)
            if not P.Valid(boatClass) and LoadAsset then
                LoadAsset(boatPath)
                boatClass = StaticFindObject(boatPath)
            end
        end
        if not P.Valid(boatClass) then return "無法載入木船藍圖" end
        local boat = world:SpawnActor(boatClass, target, {Pitch=0,Yaw=yaw,Roll=0})
        if not P.Valid(boat) then return "生成失敗，請面向空曠水面再試" end
        boats[#boats+1] = boat
        if not P.Read(boat,"bReplicates") then
            local ok = pcall(function() boat:SetReplicates(true) end)
            if not ok or not P.Read(boat,"bReplicates") then
                pcall(function() boat:K2_DestroyActor() end)
                return "木船未能啟用多人同步，已嘗試回收"
            end
        end
        pcall(function() boat:ForceNetUpdate() end)
        return "房主已在前方生成木船"
    end

    GonFishBoatSpawn = spawn
    GonFishModAPI.BindGameThreadKey(0xBD, function()
        local ctx = P.LocalContext()
        local msg
        if not ctx then msg="請先下船並進入地圖"
        elseif ctx.IsAuthority then msg=spawn(ctx)
        elseif GonFishMultiplayer and GonFishMultiplayer.RequestBoatSpawn then
            serial = math.max(serial+1, os.time()*1000)
            if GonFishMultiplayer.RequestBoatSpawn(ctx,serial) then return end
            msg="請等待房主同步"
        else msg="請等待連上已安裝此版本的房主" end
        print("[BoatSpawn] "..msg.."\n")
        if GonFishModAPI.SendLocalChatMessage then
            GonFishModAPI.SendLocalChatMessage("生成船隻", msg, {R=0.3,G=0.8,B=0.5,A=1})
        end
    end)
end
