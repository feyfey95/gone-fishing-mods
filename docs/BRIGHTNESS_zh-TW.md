# 夜間／洞穴照明

數字列 **0**（9 與 - 中間）：**關閉 → 補光 → 強補光 → 關閉**。小鍵盤 0 不綁定，每次啟動預設關閉。Esc 的 MOD 操作一覽包含此功能。

上一版 DisplayGamma 能提亮原有畫面，但沒有增加場景照明；主選單 Gamma 測試不能證明 Lake 旁黑洞窟可見。此版改用獨立的本機 PointLight，讓光實際打到附近的地面、岩壁與物件上。不修改 Gamma、地圖既有光源或曝光設定。洞窟是否另外涉及曝光 Volume 或後處理材質，尚無法確認。

## 實作

- 只對本機 PlayerController 的最終 PlayerCameraManager 視點工作。
- 在該世界建立一盞 Engine.PointLight，Actor 與 Component 都關閉網路複寫。攝影機本身是隱藏 Actor，故光源獨立建立，避免跟著被隱藏。
- 補光／強補光使用 Unitless 強度 12／24、AttenuationRadius 6000／9000 引擎單位；inverse squared falloff 關閉，FalloffExponent=2。這些不是螢幕亮度倍數。
- 不投射動態陰影，以降低成本；光可能照到遮擋另一面的材質，但不會令不透明物件透明。
- 每 100ms 核對快取的本機攝影機與光源位置，位置差大於 1 單位才移動。OFF 時不搜尋物件；正常 ON 不反覆列舉世界 Actor。攝影機失效時才重新尋找本機控制器，超過 10 秒未恢復則關閉。
- 關閉時將強度歸零、隱藏並銷毀這盞光。不讀寫存檔或設定檔，不呼叫遊戲存檔函式，不增加 DLL。設定為 `LocalBrightness={enabled=true}`，改 false 後完整重開遊戲可停用。

## 驗證狀態（2026-12-01，Asia/Taipei）

| 檢查 | 狀態 |
|---|---|
| Lua 行為測試 | 通過：不讀寫 Gamma、數字列 0、單盞光源複用、清理、失效攝影機恢復、非複寫與視點座標 |
| 主選單真實渲染 | 通過：暗處樹木、木牆與地面出現受光材質，強補光範圍更廣，OFF 後恢復 |
| 使用者指定的 Lake 旁黑洞窟 | 已驗證強度 12、範圍 6000，現在作為一般補光；新版強補光 24／9000 尚未在洞窟實測 |
| 一般夜晚、移動與多人視點 | 尚待實機確認 |

本機 Build 1.3.2 的這一處洞窟已驗證改善可見性，並驗證關閉還原。沒有修改洞窟曝光參數，因此不能推論洞窟變暗的唯一原因，也不能保證所有洞穴、顯示模式或版本一致。

狀態提示為 `Lighting: OFF / Fill / Strong fill`，使用 ASCII 避免遊戲聊天出現中文亂碼。這項提示修正於下次完整啟動時載入，不要使用熱重載。

API 參考：[Epic PointLightComponent 5.5](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/Components/UPointLightComponent?application_version=5.5)、[SetWorldLocation 5.5](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/Components/USceneComponent/K2_SetWorldLocation?application_version=5.5)。接口存在與本機渲染效果另由實機檢查確認。

## 擴大照明（brightness.3）

一般補光改為前版已驗證的強補光（12／6000）；強補光提高至 24／9000，讓周圍更大一圈受到較強照明。光線依距離衰減，9000 是影響半徑上限，不是整圈均勻照亮。仍使用一盞跟隨攝影機的本機 PointLight，人物模型本身不發光。

brightness.3 已在本機主選單實測 12／6000、24／9000 與 OFF 的循環、穩定渲染及關閉恢復，完整離線回歸通過；未重測新版強補光的洞窟與多人表現。

## 0.9 Beta 整合（brightness.4）

照明數值與光源邏輯和 brightness.3 相同。唯一差異是數字列 0 改用共用的 `GonFishModAPI.BindGameThreadKey`（KeyActions）：按鍵回呼只把動作排入佇列，再由遊戲執行緒計時器執行。這與其他 MOD 快捷鍵一致，避免 v6 崩潰傾印中出現的跨執行緒按鍵排程。

同版另有 `NightVisibility`，會在黃昏到清晨稍微調高天空的 Night Brightness。兩者各自獨立，可分別在 `settings.lua` 停用；同時開啟時夜間會更亮，這個組合尚未實機確認。brightness.4 目前只通過離線回歸，按鍵佇列下的切換、洞窟與多人表現仍待實測。
