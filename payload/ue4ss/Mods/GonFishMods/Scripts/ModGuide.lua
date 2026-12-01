local shop = require("JebShop")
local Text = require("UiText")
local keyNames = {CONTROL="Ctrl", SHIFT="Shift", ALT="Alt", SEVEN="7", EIGHT="8"}
local function key(name) return keyNames[name] or tostring(name) end

return function(config)
    local lines = {}
    local function enabled(name) return config[name] and config[name].enabled end
    local function line(text) lines[#lines+1] = text end
    if enabled("LocalBrightness") then line("0　夜間／洞穴照明：關閉 → 補光 → 強補光，只影響自己的畫面") end
    if enabled("PlayerMovement") then
        local m = config.PlayerMovement
        local speeds = {}
        for _, speed in ipairs(m.SpeedSteps or {0,3,5}) do
            speeds[#speeds+1] = speed == 0 and "原速" or (speed.." 倍")
        end
        line(key(m.SpeedHotkey or "SEVEN").."　跑速依序切換 "..table.concat(speeds," → "))
        line(key(m.AirJumpHotkey or m.DoubleJumpHotkey or "EIGHT").."　開關空中連跳，放開空白鍵再按即可續跳")
    end
    if enabled("BoatSpeed") then line("=　駕駛時切換船速，原速 → 3 倍 → 5 倍") end
    if enabled("BoatSpawn") then line("-　徒步站在岸邊，面向水面生成木船") end
    if enabled("HollowPurple") then line("C　徒步施放虛式「茈」，蓄力後向瞄準方向發射") end
    if enabled("LandmarkTravel") then
        local l = config.LandmarkTravel
        line("")
        line("地標　"..key(l.SaveModifier).." + 地點鍵儲存，"..key(l.TravelModifier).." + 地點鍵傳送")
        line(key(l.Keys.cabin).." 小屋　"..key(l.Keys.jeb).." 杰布商店　"..key(l.Keys.fishing).." 最深釣點　"..key(l.Keys.casino).." 賭場")
    end
    line("")
    local offers = {}
    for _, item in ipairs(shop.Items) do offers[#offers+1] = Text.Jeb[item.id].name.." "..item.price end
    line("杰布小屋　搖鈴呼叫杰布，點選商品後到小屋取貨。"..table.concat(offers,"／").." 金幣")
    if enabled("NightVisibility") then line("夜晚照明　夜間自動稍微提亮，天亮後恢復") end
    if enabled("RottenFish") then line("醒來腐爛後清理　生魚低於 40 分、熟魚低於 60 分會消失") end
    if enabled("TotemControls") then line("房主圖騰　Ctrl + F9 選種類、F10 選等級、F11 選效果、F12 套用（四鍵皆按住 Ctrl）；也可展開下方「圖騰調整（房主）」直接點選") end
    if enabled("TotemControls") then line("替換已放置的圖騰　Alt + F9 選來源，Alt + F12 確認；正常儲存並重讀後更換") end
    if enabled("NightMusic") then line("夜間音樂　遊戲內經過 22:00 自動播放，最晚 05:00 停止") end
    if enabled("ForceEnablePerks") then line("角色 Perks　自動啟用") end
    if enabled("FasterBeerDrinking") then line("喝啤酒　使用原本喝酒操作即可加速") end
    if enabled("FloatingLantern") then line("提燈　將提燈丟入水中會自動漂浮，靠近後照常拾取") end
    if enabled("RemoteGambling") and enabled("MultiplayerBridge") and config.MultiplayerBridge.AllowRemoteMaxWin then
        line("賭場　房主自動支援相容隊員的最大獎金設定，本版無快捷鍵")
    end
    return table.concat(lines,"\n")
end
