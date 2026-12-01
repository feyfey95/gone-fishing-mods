-- Local, transient render setting. No RPC, save edits, timers or graphics config writes.
return function(config)
    local engine, original, lastApplied
    local mode = 1
    local factors = {1, 1.3, 1.6}
    local labels = {"原版", "較亮", "高亮"}
    local function valid(value)
        return type(value) == "number" and value > 0 and value < math.huge
    end
    local function read(object)
        local ok, value = pcall(function()
            if not object or not object:IsValid() then return nil end
            return object.DisplayGamma
        end)
        if ok and valid(value) then return value end
    end
    local function notify(text)
        print("[LocalBrightness] " .. text .. "\n")
        if GonFishModAPI.SendLocalChatMessage then
            pcall(GonFishModAPI.SendLocalChatMessage, "亮度", text, {R=0.4,G=0.9,B=0.7,A=1})
        end
    end
    local function cycle()
        local current = read(engine)
        if not current then
            engine, original, lastApplied, mode = nil, nil, nil, 1
            for _, candidate in ipairs(FindAllOf("GameEngine") or {}) do
                local ok, name = pcall(function() return candidate:GetFullName() end)
                local gamma = read(candidate)
                if ok and not name:find("Default__", 1, true) and gamma then
                    engine, current = candidate, gamma
                    break
                end
            end
        end
        if not current then notify("無法取得 DisplayGamma，未變更畫面設定"); return end
        -- Respect graphics settings changed by the player while this mode was active.
        if not original or (lastApplied and math.abs(current-lastApplied)>0.001) then
            original, mode = current, 1
        end
        local nextMode = mode % #factors + 1
        local target = nextMode == 1 and original or math.min(5, original*factors[nextMode])
        local ok, err = pcall(function() engine.DisplayGamma = target end)
        local actual = read(engine)
        if not ok or not actual or math.abs(actual-target)>0.001 then
            pcall(function() engine.DisplayGamma = current end)
            notify("套用失敗，未切換模式："..tostring(err or "DisplayGamma readback mismatch"))
            return
        end
        mode, lastApplied = nextMode, actual
        notify(string.format("%s (DisplayGamma %.3f → %.3f)", labels[mode], current, actual))
    end
    -- ZERO is the number row key between 9 and -. NUM_ZERO is intentionally unbound.
    RegisterKeyBind(Key.ZERO, function() ExecuteInGameThread(cycle) end)
    print("[LocalBrightness] ready: number-row 0; Normal / Bright / High; transient local gamma\n")
end
