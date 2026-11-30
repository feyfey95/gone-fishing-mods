-- The UE4SS input callback only publishes a pending key. Native calls and
-- gameplay callbacks run on the already registered game-thread timer.
local pending, written, handled = {}, 0, 0
local running = false
local function drain()
    local limit = written
    while handled < limit do
        local nextKey = handled + 1
        local action = pending[nextKey]
        pending[nextKey] = nil
        handled = nextKey
        local ok, err = pcall(action)
        if not ok then print("[GonFishModAPI] key callback failed: "..tostring(err).."\n") end
    end
    return false
end

return function(key, action, modifiers)
    if not running then
        LoopInGameThreadWithDelay(20, drain)
        running = true
    end
    local function pressed()
        if written - handled >= 64 then return end
        local nextKey = written + 1
        pending[nextKey] = action
        written = nextKey
    end
    if modifiers then RegisterKeyBind(key, modifiers, pressed)
    else RegisterKeyBind(key, pressed) end
end
