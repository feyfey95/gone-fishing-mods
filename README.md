# GONE Fishing Mods — 公開版

基於 [k-Knight/gone-fishing-mods](https://github.com/k-Knight/gone-fishing-mods) 修改的非官方社群模組。

**版本：0.8 Beta。多人跑速與連跳已有實測回報；本次同步修正仍需雙人驗證。**

## 下載與安裝

1. 點選 **Code → Download ZIP**，完整解壓縮。
2. 完整關閉遊戲，執行 `Install.cmd`。
3. 貼上 `GONEfishing\Binaries\Win64` 完整路徑，確認出現 `Installed and verified`。
4. 房主與朋友使用相同公開版，在全員同意的私人房間測試。客戶端應顯示 `Multiplayer sync connected`。

詳見 [安裝、還原與測試](docs/INSTALL_zh-TW.md)。更新後必須完整重開遊戲，勿用 Ctrl+R 熱重載。

## 功能

按 **Esc**，點右上角的 **MOD 操作一覽** 可展開或收合說明。內容隨本機啟用的功能與快捷鍵設定更新，展開後可捲動閱讀。

杰布的商品清單增加兩個常駐選項。**火槍 200 金幣，完整心臟 6,666 金幣**。點選一次即購買一件，商品會出現在杰布櫃台的取貨點。原有商品繼續輪替。合作時房主與購買者都需安裝本版；房主會檢查購買者是否靠近杰布，以及房間共用金幣是否足夠。

單人或私人合作房間均可使用。房主和成員都安裝此地標版，進圖並等待 Multiplayer sync connected。各地圖第一次使用時，站到想返回的位置記錄，例如小屋門口、杰布攤位旁、最深釣點的下竿位置、賭場入口。地標名稱是自訂標記，遊戲不會自動定位或測量水深。

| 地點 | 儲存目前站位 | 返回地點 |
|---|---|---|
| 小屋 | Shift + F5 | Ctrl + F5 |
| 杰布商店 | Shift + F6 | Ctrl + F6 |
| 最深釣點 | Shift + F7 | Ctrl + F7 |
| 賭場 | Shift + F8 | Ctrl + F8 |

每張地圖分別記錄四點。再次儲存會更新該地點，下次進遊戲仍可使用。座標檔位於 `%LOCALAPPDATA%\GONEfishing\Saved\GonFishLandmarks.tsv`。在 `settings.lua` 的 `LandmarkTravel` 區塊可改快捷鍵或關閉功能。變更快捷鍵後完整重開遊戲。

合作模式以房主電腦上的四個地標為準，全房共用。成員按鍵後透過房內聊天送出請求；房主從該連線的角色取得站位或執行傳送，再由遊戲同步位置。房主設定 `AllowMemberRecording=false` 可保留成員傳送、將地標更新限於房主；`AllowMembers=false` 可關閉成員操作。

| 功能 | 操作 |
|---|---|
| 夜間／洞穴照明 | 數字列 `0`（`9` 與 `-` 中間）：關閉 → 補光 → 強補光 → 關閉。每次開遊戲預設關閉。 |
| 夜間音樂 | 在地圖內經過遊戲時間 22:00 時播放一次。主選單、大廳及夜間進場保持安靜；夜間加入的隊員從下一次 22:00 開始播放。最晚在 05:00 停止。 |
| 虛式「茈」 | 徒步時按 `C`，紅藍兩球在面前跟隨角色蓄力約 1.35 秒，匯聚後沿當下的瞄準方向射出。每人冷卻 5 秒。 |
| 生成木船（試作） | 徒步站在岸邊、面向空曠水面，按主鍵盤 `-`。房主在角色前方約 8 公尺、角色目前高度生成一艘木船。 |
| 船速 | 擔任駕駛時按主鍵盤 `=`，原速 → 3 倍 → 5 倍 → 原速。離開駕駛位後還原。 |
| 跑速 | 數字列 7：OFF → 3x → 5x → OFF |
| 空中連跳 | 數字列 8 開關；原版 1 倍跳高，放開空白鍵再按可繼續跳 |
| ForceEnablePerks | 自動套用 Perks；房主預設涵蓋有效權威玩家角色 |
| FasterBeerDrinking | 喝酒加速 |

0.8 修正延遲確認覆蓋最新操作，並在移動功能啟用時每15秒以短訊息核對房主狀態；發現遺失才補送設定。功能關閉時沒有閒置核對流量。雙方需完整更新至0.8並重開遊戲。

跑速、空中連跳每次啟動預設 OFF。0.4 版已移除自訂游標，房主與客戶端都需要更新至相同版本。設定在 `payload/ue4ss/Mods/GonFishMods/settings.lua`。

照明功能以本機 PointLight 照亮場景，取代上一版 Gamma 切換。光源不做網路複寫，按鍵不傳送同步訊息；關閉時移除光源。可在 `settings.lua` 將 `LocalBrightness.enabled=false` 停用。已在主選單及使用者所指的 Lake 旁洞窟實測：曝光適應後岩壁、地面仍可辨識，關閉後恢復。光源有距離限制，不會將整張地圖變成白天；一般夜晚與多人長時間仍待實測。一般補光現已提高至前版強補光程度，強補光再提高光源強度與範圍（12／6000 → 24／9000，引擎單位，非螢幕倍數）；新版強補光尚未在洞窟實測。狀態提示使用英文避免聊天顯示亂碼。詳見 [照明功能與驗證](docs/BRIGHTNESS_zh-TW.md)。

船速使用本版 BoatMaster 的推進參數 Force。實際航速會受船型、油門和碰撞影響。房主和成員請安裝相同版本；成員按鍵時透過房內聊天請求，房主檢查駕駛身分，再調整該艘船的推進倍率。可在 BoatSpeed 設定中以 AllowMembers=false 限於房主使用。懸浮車及潛艇不套用。已驗證離線雙成員流程，實際水上航速與 Steam 同步仍待實機測試。

生成木船由房主執行，成員的站位和方向也由房主讀取。靠近水面操作，避免從高處、面向岸上或原有船隻生成。每人每 3 秒可按一次，預設每次載入地圖最多同時追蹤 8 艘新增木船。`BoatSpawn.MaxBoats` 可改上限，房主可設定 `BoatSpawn.AllowMembers=false`。Steam 實機能否共同看見、登船駕駛及重讀後保留，目前仍待驗證。

夜間音樂和虛式「茈」均需房主與隊員安裝本版。音樂隨包附上，可在 `settings.lua` 將 `NightMusic.enabled` 設為 `false` 關閉。蓄力完成時，房主沿施術者的瞄準方向使用原版火槍的射線判定。從球體匯聚處再向前約 10 公尺，第一個擋住射線的物件決定紫球的終點，貼身目標也在射程內。射線擊中身體網格時，房主先取得該元件所屬的角色，再檢查友傷並對該角色送出一次 300 點基礎傷害。玩家與玩家駕駛的船會擋住射線並免傷。每位隊員會在發射處聽到遊戲原有的近雷聲。房主可用 `HollowPurple.AllowMembers=false` 限制成員施放。

房主的 `Win64/ue4ss/UE4SS.log` 會以 `[HollowPurple]` 記錄每發的世界座標、碰撞物件（`hit`）、實際傷害接收者（`target`）、判定原因及遊戲回傳的傷害。目標有數值型 `health` 欄位時，`hp` 會列出扣血前後的讀數；問號表示無法取得。`miss` 表示射程內沒有阻擋，`unresolved-blocker` 表示撞到物件但未取得角色，`player-controlled-pawn` 表示保護已由玩家接管的角色或船。可用 `HollowPurple.DebugHits=false` 關閉診斷。

## 解除安裝

關閉遊戲，從解壓資料夾執行 `Uninstall.cmd`，輸入安裝時使用的 Win64 路徑。程式依備份由新到舊撤回歷次安裝，還原覆蓋的檔案、刪除安裝器新增的檔案。請保留 Win64 下的 `GFM-Coop-Backups`。如檔案在安裝後被外部修改，還原會顯示衝突檔名並停止。若只想退回上一版，使用 `Restore.ps1` 指定該次備份。解除安裝只還原模組檔案；遊戲存檔、已存入地圖的物件及個人地標資料由遊戲與使用者保留。

## 相容版本與限制

- Windows x64、Steam App **3645890**、遊戲 Build **26855621**。
- 指定 UE4SS commit **682a75f103a61f4a5a8d396b9c2b43c8c1958c51**；原生 DLL 與此版本配對，不可任意替換。
- 目標為相互信任的私人 **listen server**；不支援 dedicated server。每位玩家需安裝相同套件。
- 安裝器驗證 SHA256、先備份、保留其他模組，遇到不同既有 UE4SS.dll／dwmapi.dll 停止。Steam manifest 可讀時會核對 build。
- 實際網路移動校正、空中跳、遠端 Perks／喝酒事件仍需雙人實測；不保證所有遊戲版本相容。

模組仍有帳號封鎖、崩潰與存檔損毀風險。遊戲商店聲明有排行榜伺服器端反作弊。本專案沒有反作弊繞過或停用移動校正的功能。

## 程式碼、驗證與授權

可安裝 Lua 在 `payload/`，C++ 在 `Source/`，版本與 SHA256 在 `manifest.json`。使用 Python 3.9+ 與 Lua 5.4：

```text
python tools/run_tests.py --lua <lua54執行檔路徑>
```

測試不啟動遊戲或載入 DLL，詳見 [開發說明](docs/DEVELOPMENT.md)。沿用 [MIT 授權](LICENSE)，各元件 notices 在 [Licenses/](Licenses/)。感謝原專案、[UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) 與 [Microsoft Detours](https://github.com/microsoft/Detours)。
