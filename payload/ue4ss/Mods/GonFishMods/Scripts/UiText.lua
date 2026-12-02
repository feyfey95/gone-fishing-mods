-- Text shown only inside UMG widgets (Esc guide panel, Jeb's shop rows).
-- UMG renders Chinese; the in-game chat does not, so chat messages must keep
-- using the English names in JebShop.Items and TotemControls.
return {
    GuideTitle = "MOD 操作一覽",
    Jeb = {
        musket = {name = "火槍", description = "在小屋櫃台領取一把火槍"},
        heart = {name = "完整心臟", description = "在小屋櫃台領取一顆完整心臟"},
    },
    BuyTip = function(name, price) return "購買" .. name .. "，" .. price .. " 金幣" end,
    Totem = {
        Title = "圖騰調整（房主）",
        HostOnly = "僅房主可在遊戲地圖中調整圖騰",
        -- Traditional forms of the game's names; other rows use the DT_Totems name.
        Types = {[50] = "利維坦", [51] = "黃金漁獲", [52] = "狂熱魚群",
            [53] = "永晝之光", [54] = "魚餌豐收", [55] = "黃金湧流", [56] = "饑餓延緩"},
        Loading = "進入自己的世界後，會從遊戲資料表列出全部圖騰",
        Current = "地圖上的圖騰",
        Preview = "準備套用",
        Swap = "替換預覽",
        Available = "尚未放置",
        NotPlaced = "未放置",
        Placed = "已放置",
        Unverified = "此圖騰的效果欄位尚未驗證，目前只調整原生等級",
        Type = "種類",
        Level = "等級",
        Effect = "效果",
        NativeEffect = "原生",
        LowerHint = "此效果的倍率越小越強（與原生升級方向相同）",
        Apply = "套用",
        ApplyHint = "未放置時由原生流程生成後設定（最多四座）；已放置時調整等級與效果。遊戲在過完一天時才存檔，之前離開會回到上次存檔的圖騰",
        Source = "替換來源",
        Replace = "確認替換",
        ReplaceHint = "把已放置的來源圖騰換成上方選擇的種類；過完一天讓遊戲存檔，再重讀地圖後生效",
        Result = "結果",
    },
}
