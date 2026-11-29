# 0.8 開發與驗證

公開版保留 PlayerMovement、MultiplayerBridge、ForceEnablePerks、FasterBeerDrinking、RemoteGambling。loader 白名單與無功能升級佔位檔維持；公開版不綁F1/F6～F9。

## 同步與移動

GFMP2狀態、H2（0.8）版本握手、A2絕對walk/jump/crouch確認。收到匹配challenge的舊H1／0.7 H2會顯示版本不符並停止重試，下一次明確操作可重試。沒有閒置完整設定heartbeat。

同一world與pawn的操作ACK暫時遺失不撤銷上次確認狀態；換pawn/world仍清除。Context快取補入有效的已知controller，單次FindAllOf漏列不刪除有效peer。controller失效才移除狀態。

ServerMovePacked、ServerMove、ServerMoveDual、CanJumpInternal、Jump採可選RegisterHook pre-callback，在遊戲原函式前重套既有設定；失敗的函式不阻止載入，日誌記錄成功數。只寫MaxWalkSpeed、MaxWalkSpeedCrouched、JumpMaxCount、JumpZVelocity，還原各角色原值。沒有改位置、RPC參數、velocity、移動誤差門檻或關閉伺服器校正。這可覆蓋測試中的屬性重寫窗口；是否解決真實回拉仍須遊戲測試。

ChatControlFilter只隱藏固定協定的UI widget，保留普通聊天；支援GFMP1舊字串及新版GFMP2/H2/A2，格式前綴、GetText、延後文字有限重試。未取消聊天RPC。

## 房間級賭博

房主AllowRemoteMaxWin必須明確開啟。任一有效連線peer的MaxWin為true時，RoomMaxWin成立；公開版本機不提供熱鍵。全部關閉或失效才結束。公開host只接受此布林能力，重抽／hotspot仍強制中性。

Native仍只註冊ScaleFishCompeteServer的UFunction位址。0.7的AddFunctionObjectScope偏移參數新增字串none，代表函式scope不讀Object名稱或FishOwner blob；舊數字偏移模式保留。ProcessEvent與最近匹配的Blueprint caller frame都能建立scope，完成與例外後清理。其他函式RNG不受影響；沒有把所有RandomFloat全域改大。Lua未取得新DLL時none註冊會拒絕，不能只更新Lua。

FFrame四個存取器、14個Lua入口仍以精確UE4SS commit/PDB/RVA/entry guard限制。GameThread以外原函式passthrough，原函式期間不持有Lua鎖，callback coroutine強引用保留。原生測試取消NDEBUG，避免最佳化關閉assert。

## 驗證

執行 python tools/run_tests.py --lua <Lua5.4路徑>：檢查manifest、所有Lua語法、loader、兩客戶端實際Bridge/Driver、版本拒絕、ACK丟失、controller漏列、重生、移動邊界覆寫、crouch、30秒閒置零RPC、聊天及房間scope。

tests/native/ObjectScopeRegression.cpp驗證ProcessEvent、直接與祖先frame、巢狀／例外清理、off-thread passthrough，並確認none模式無FishOwner和名稱查詢也可生效。需Windows x64、Detours4.0.1相容建置環境。Source/Native保存配對來源；修改payload後更新manifest SHA256，Git保持payload原位元組。

離線測試與自建原生測試程式不啟動遊戲，也不載入待測DLL。沒有真實Steam frame-time或遊戲內結果，不能宣稱卡頓／下注已實測修復。

## 0.8：遠端玩家持續回拉與連跳失效

兩個最小測試在0.7實際失敗：ON→OFF→ON的最後要求丟失，但第一個ON的延遲ACK到達，舊碼依內容相同誤清最新LastPacket；另一個是房主session遺失peer後，客戶端無操作就永遠相信舊ACK。這些是可重現的同步漏洞，不等於已取得真實引擎校正trace。

ACK必須同時匹配最新Sequence與當前設定；舊ACK不改Ack或LastPacket。啟用跑速／連跳／房主模式時，每15秒送GFMPV2|nonce|sequence短核對，不送完整設定、不重握手正常session。房主查真實peer後重套並讀回walk/crouch/jump；正確就回A2。缺設定回GFMPR2|nonce|sequence|state，nonce變更回session。客戶端只接受匹配目前Probe的修復回覆；state才補送設定、session才新challenge握手。Probe掉回覆4秒重試一次、8秒後新challenge恢復，短暫遺失保留上次確認模式。全OFF沒有閒置Probe；正常啟用每分鐘4筆小核對，取代無限期盲信快取，並非0.5的5秒完整狀態heartbeat。

Driver成功ACK前讀回屬性；套用失敗仍保存當次request的reply cache，使同Sequence重試能完成，而不是被Session已提交的Sequence當成重播永久拒絕。重送ACK也重新套用／驗證，不能只重播舊targets。

新增NetworkRecoveryRegression的stale/idle/restart/probe_loss/write_rejected/quiet/legacy/two_peers情境。模擬兩位加入者各自修復且不改房主角色。回歸也要求全OFF零閒置流量、啟用60秒恰4次小Probe。DLL／Native源碼未修改；不能將這些測試宣稱為真實Steam回拉已實測消失。

## 0.8：加入者喝酒完成

使用者回報只有房主有效；本機log兩次印出local animation only; awaiting host completion。0.7的authority-only guard令加入者本人完全不排2550ms完成task，已用實際模組重現紅燈。既有反射證據MPDiscoveryRun2 log:1978–1979確認DrinkingBeerLogic與BeerComplete為無參數的普通Blueprint函式，flags 0x0C000000；原始模組也在本人BeerComplete路徑提前完成。沒有據此聲稱已反編譯整個Blueprint。

修正允許觸發者為本機本人或原有權威側；非本機、非權威proxy仍拒絕。每個AC_BEER元件獨立token與2550ms task，BeerComplete hook使自然完成的舊task失效；重複start、換Pawn、元件變更、CanDrink?非false均不重複完成。不新增RPC、不修改DrunkLevel、不捏造BeerComplete的server權威。原生動畫RateScale=3維持。

BeerDrinkingRegression驗證加入者本人、其他proxy拒絕、重複／自然完成／取消／換Pawn、房主及同時兩人隔離。這證明舊guard與task邏輯已修，真實客戶端飲用結果、道具消耗與效果仍須雙人測試。
