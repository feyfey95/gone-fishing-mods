local Players = require("GonFishPlayers")
local slots = {
    {id="cabin", label="Cabin"}, {id="jeb", label="Jeb's Shop"},
    {id="fishing", label="Deepest Spot"}, {id="casino", label="Casino"},
}

local function notify(message)
    print("[LandmarkTravel] " .. message .. "\n")
    if GonFishModAPI.SendLocalChatMessage then
        GonFishModAPI.SendLocalChatMessage("Landmarks", message, {R=0.4, G=0.9, B=0.8, A=1})
    end
end

local function finite(n)
    return type(n) == "number" and n > -math.huge and n < math.huge
end

-- Append completed records. A truncated last write cannot destroy a previous point.
local function save(path, world, slot, point)
    local x, y, z = point.X, point.Y, point.Z
    if not (finite(x) and finite(y) and finite(z)) then return false end
    local file = io.open(path, "ab")
    if not file then return false end
    local written = file:write(("\n%s\t%s\t%.17g\t%.17g\t%.17g\tOK\n"):format(world, slot, x, y, z))
    local closed = file:close()
    return written and closed
end

local function loadPoint(path, world, slot)
    local file, _, errno = io.open(path, "rb")
    if not file then return nil, errno ~= 2 and "Cannot read landmark file" or nil end
    local result
    for line in file:lines() do
        local map, id, a, b, c = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\tOK\r?$")
        if map == world and id == slot then
            local x, y, z = tonumber(a), tonumber(b), tonumber(c)
            if finite(x) and finite(y) and finite(z) then result = {X=x, Y=y, Z=z} end
        end
    end
    file:close()
    return result
end

return function(config)
    local appData = os.getenv("LOCALAPPDATA")
    if not appData then return notify("LOCALAPPDATA missing; cannot store landmarks") end
    local path = appData .. "/GONEfishing/Saved/GonFishLandmarks.tsv"
    local function apply(ctx, slot, record)
        if not ctx.IsAuthority then return "Teleport must be performed by the host" end
        local pawn = ctx.Pawn
        local world = pawn:GetWorld()
        if not Players.Valid(world) then return "Cannot identify the map" end
        local map = world:GetFullName()
        if not map or map == "" or map:find("[\t\r\n]") then return "Cannot identify the map" end
        if record then
            if save(path, map, slot.id, pawn:K2_GetActorLocation()) then
                return "Saved " .. slot.label
            end
            return "Cannot write landmark file, or position invalid"
        end
        local point, err = loadPoint(path, map, slot.id)
        if not point then return err or (slot.label .. " not saved on this map yet") end
        if pawn:K2_TeleportTo(point, pawn:K2_GetActorRotation()) then
            pcall(function() pawn:ForceNetUpdate() end)
            return "Teleported to " .. slot.label
        end
        return "Destination blocked; save again: " .. slot.label
    end

    local function act(slot, record)
        local ctx = Players.LocalContext()
        if not ctx then return notify("Enter a map first") end
        if ctx.IsAuthority then return notify(apply(ctx, slot, record)) end
        local bridge = GonFishMultiplayer
        if not bridge or not bridge.RequestLandmark or not bridge.RequestLandmark(slot.id, record) then
            return notify("Waiting for a host with the landmark mod")
        end
    end

    local saveMod = ModifierKey[config.SaveModifier]
    local travelMod = ModifierKey[config.TravelModifier]
    local used = {}
    if not saveMod or not travelMod or saveMod == travelMod then return notify("Configure two different valid modifier keys") end
    for _, slot in ipairs(slots) do
        local key = Key[config.Keys[slot.id]]
        if not key or used[key] then return notify("Landmark key invalid or duplicated") end
        used[key] = true
    end
    local function bind(slot, modifier, record)
        GonFishModAPI.BindGameThreadKey(Key[config.Keys[slot.id]], function()
            act(slot, record)
        end, {modifier})
    end
    for _, slot in ipairs(slots) do
        bind(slot, saveMod, true)
        bind(slot, travelMod, false)
    end
    GonFishLandmarkRequest = function(ctx, action, id)
        if not config.AllowMembers then return "Host has disabled member teleport" end
        if action ~= "go" and action ~= "save" then return nil end
        if action == "save" and not config.AllowMemberRecording then return "Only the host can update room landmarks" end
        for _, slot in ipairs(slots) do
            if slot.id == id then return apply(ctx, slot, action == "save") end
        end
    end
end
