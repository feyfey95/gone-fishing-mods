local P = require("GonFishPlayers")
local classPath = "/Game/LightHouse/Blueprints/Boats/BoatMaster.BoatMaster_C"
local nextMode = {[1]=3, [3]=5, [5]=1}

return function(config)
    local active, requests = {}, {}
    local boatClass, serial = nil, 0
    local function isBoat(pawn)
        if not P.Valid(boatClass) then boatClass = StaticFindObject(classPath) end
        return P.Valid(boatClass) and pawn:IsA(boatClass)
            and not P.Read(pawn, "Is HoverBike") and not P.Read(pawn, "Is_Submarine")
    end
    local function driving(controller, boat)
        return P.Valid(controller) and P.Valid(boat)
            and P.Same(P.Read(controller,"Pawn"), boat)
            and P.Same(boat:GetController(), controller)
    end
    local function restore(id, entry)
        if P.Valid(entry.boat) and entry.boat.Force == entry.applied then
            entry.boat.Force = entry.base
        end
        active[id] = nil
    end
    local function cycle(ctx)
        local boat = ctx.Pawn
        if not ctx.IsAuthority or not boat:HasAuthority() or not isBoat(boat)
            or not driving(ctx.Controller, boat) then return "Take the boat driver seat first" end
        local id = P.Id(boat)
        local entry = active[id]
        if entry and not P.Same(entry.controller, ctx.Controller) then
            restore(id, entry)
            entry = nil
        end
        local force = P.Read(boat, "Force")
        if type(force) ~= "number" or not (force > 0 and force < math.huge) then
            return "Cannot read this boat's propulsion"
        end
        local base = force
        if entry and entry.applied == force then base = entry.base end
        local mode = nextMode[entry and entry.mode or 1]
        boat.Force = base * mode
        if mode == 1 then active[id] = nil
        else active[id] = {boat=boat, controller=ctx.Controller, base=base, applied=boat.Force, mode=mode} end
        return "Boat speed " .. mode .. "x"
    end

    local function notify(message)
        print("[BoatSpeed] " .. message .. "\n")
        if GonFishModAPI.SendLocalChatMessage then
            GonFishModAPI.SendLocalChatMessage("Boat Speed", message, {R=0.3,G=0.8,B=0.5,A=1})
        end
    end
    -- The game gives the driver possession of the boat pawn. Resolve the chat
    -- component on that controller even when its pawn has no CharacterMovement.
    GonFishBoatSpeed = {
        Receive=function(component, ticket, reply)
            if not P.Valid(component) then return false end
            for _,ctx in ipairs(P.Contexts()) do
                if ctx.IsAuthority and not ctx.IsLocal
                    and P.Same(P.Read(ctx.Controller,"MultiplayerChat_C"),component) then
                    local last = requests[ctx.Key]
                    if last and ticket <= last.ticket then return false end
                    requests[ctx.Key] = {controller=ctx.Controller, ticket=ticket}
                    local message = config.AllowMembers and cycle(ctx) or "Host has disabled member boat speed"
                    reply(ctx, "[Boat Speed] " .. message)
                    return true
                end
            end
            return false
        end,
    }
    -- Windows VK_OEM_PLUS is the main keyboard =/+ key.
    GonFishModAPI.BindGameThreadKey(0xBB, function()
        for _,ctx in ipairs(P.Contexts()) do
            if ctx.IsLocal then
                if not isBoat(ctx.Pawn) or not driving(ctx.Controller, ctx.Pawn) then
                    return notify("Take the boat driver seat first")
                end
                if ctx.IsAuthority then return notify(cycle(ctx)) end
                local bridge = GonFishMultiplayer
                if not bridge or not bridge.SendBoatRequest then return notify("Enable the MultiplayerBridge module") end
                serial = math.max(serial + 1, os.time() * 1000)
                bridge.SendBoatRequest(ctx, serial)
                return
            end
        end
    end)
    LoopInGameThreadWithDelay(250, function()
        for id, entry in pairs(active) do
            if not driving(entry.controller, entry.boat) then restore(id, entry) end
        end
        for key, record in pairs(requests) do
            if not P.Valid(record.controller) then requests[key] = nil end
        end
        return false
    end)
end
