local Players = require("GonFishPlayers")
local slots = {
    {id="cabin", label="小屋"}, {id="jeb", label="杰布商店"},
    {id="fishing", label="最深釣點"}, {id="casino", label="賭場"},
}

local function notify(message)
    print("[LandmarkTravel] " .. message .. "\n")
    if GonFishModAPI.SendLocalChatMessage then
        GonFishModAPI.SendLocalChatMessage("地標", message, {R=0.4, G=0.9, B=0.8, A=1})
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
    if not file then return nil, errno ~= 2 and "無法讀取地標檔" or nil end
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
    if not appData then return notify("缺少 LOCALAPPDATA，無法儲存地標") end
    local path = appData .. "/GONEfishing/Saved/GonFishLandmarks.tsv"
    local function apply(ctx, slot, record)
        if not ctx.IsAuthority then return "需要房主執行傳送" end
        local pawn = ctx.Pawn
        local world = pawn:GetWorld()
        if not Players.Valid(world) then return "無法辨認地圖" end
        local map = world:GetFullName()
        if not map or map == "" or map:find("[\t\r\n]") then return "無法辨認地圖" end
        if record then
            if save(path, map, slot.id, pawn:K2_GetActorLocation()) then
                return "已記錄" .. slot.label
            end
            return "無法寫入地標檔或座標無效"
        end
        local point, err = loadPoint(path, map, slot.id)
        if not point then return err or ("本地圖尚未記錄" .. slot.label) end
        if pawn:K2_TeleportTo(point, pawn:K2_GetActorRotation()) then
            pcall(function() pawn:ForceNetUpdate() end)
            return "已傳送至" .. slot.label
        end
        return "目的地無法容納角色，請重新記錄" .. slot.label
    end

    local function act(slot, record)
        local ctx = Players.LocalContext()
        if not ctx then return notify("請先進入地圖") end
        if ctx.IsAuthority then return notify(apply(ctx, slot, record)) end
        local bridge = GonFishMultiplayer
        if not bridge or not bridge.RequestLandmark or not bridge.RequestLandmark(slot.id, record) then
            return notify("請等候連上已安裝地標版的房主")
        end
    end

    local saveMod = ModifierKey[config.SaveModifier]
    local travelMod = ModifierKey[config.TravelModifier]
    local used = {}
    if not saveMod or not travelMod or saveMod == travelMod then return notify("請設定兩個不同的有效修飾鍵") end
    for _, slot in ipairs(slots) do
        local key = Key[config.Keys[slot.id]]
        if not key or used[key] then return notify("地標按鍵無效或重複") end
        used[key] = true
    end
    local function bind(slot, modifier, record)
        RegisterKeyBind(Key[config.Keys[slot.id]], {modifier}, function()
            ExecuteInGameThread(function()
                local ok, err = pcall(act, slot, record)
                if not ok then notify("操作失敗：" .. tostring(err)) end
            end)
        end)
    end
    for _, slot in ipairs(slots) do
        bind(slot, saveMod, true)
        bind(slot, travelMod, false)
    end
    GonFishLandmarkRequest = function(ctx, action, id)
        if not config.AllowMembers then return "房主已關閉成員傳送" end
        if action ~= "go" and action ~= "save" then return nil end
        if action == "save" and not config.AllowMemberRecording then return "只有房主可更新房間地標" end
        for _, slot in ipairs(slots) do
            if slot.id == id then return apply(ctx, slot, action == "save") end
        end
    end
end
