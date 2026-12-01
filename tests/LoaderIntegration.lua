local feature_dir, main_source = assert(arg[1]), assert(arg[2])
local host_print = print
package.path=feature_dir.."/?.lua;"..package.path
FindAllOf=function()return {}end
StaticFindObject=function()return {IsValid=function()return false end}end
RegisterHook=function()end
RegisterLoadMapPostHook=function()end
ExecuteInGameThreadWithDelay=function()end
local loaded, keys, loops, cancelled = {}, {}, {}, {}
print = function() end
Key = {ZERO=0x30,ONE=0x31,TWO=0x32,SEVEN=0x37,EIGHT=0x38,F1=0x70}
Key.F5, Key.F6, Key.F7, Key.F8 = 116, 117, 118, 119
ModifierKey = {SHIFT=16, CONTROL=17, ALT=18}
IsInGameThread = function() return true end
ExecuteInGameThread = function(fn) fn() end
RegisterKeyBind = function(key,mods,fn)
    local id = fn and (key .. ":" .. mods[1]) or key
    assert(not keys[id], "duplicate key")
    keys[id] = fn or mods
end
LoopInGameThreadWithDelay = function(delay,fn) loops[#loops+1]={delay=delay,fn=fn}; return #loops end
CancelDelayedAction = function(handle) cancelled[handle]=true end
GonFishModAPI = {
    initialized=true, NativeFeatureCallbacksEnabled=true,
    PinNativeCallbackThread=function() end,
    LoadConfig=function() GonFishModAPI.ModConfig=assert(loadfile(feature_dir.."/settings.lua"))() end,
    BindGameThreadKey=function(key,fn,mods) if mods then RegisterKeyBind(key,mods,fn) else RegisterKeyBind(key,fn) end end,
    AddTask=function() end, AddRandomFloatInRangePosthook=function() return true end,
    AddFunctionPrehook=function() return true end, AddFunctionObjectScope=function() return true end,
}
package.preload.GonFishModAPI = function() return GonFishModAPI end
for _,name in ipairs({"PlayerMovement","MultiplayerBridge","RemoteGambling","ForceEnablePerks","FasterBeerDrinking"}) do
    local module_name=name
    package.preload[module_name]=function()
        loaded[module_name]=true
        return assert(loadfile(feature_dir.."/"..module_name..".lua"))()
    end
end
for _,name in ipairs({"LuckierFishBite","CustomFishingCursor"}) do
    local module_name=name
    package.preload[module_name]=function() loaded[module_name]=true; return function() end end
end
assert(loadfile(main_source))()
assert(loops[1].delay==500)
assert(loops[1].fn()==true and cancelled[1])
assert(loaded.PlayerMovement and not loaded.CrazierGambles)
assert(not loaded.LuckierFishBite and loaded.ForceEnablePerks and loaded.FasterBeerDrinking and not loaded.CustomFishingCursor)
assert(keys[Key.ZERO], "brightness key missing")
assert(keys[Key.SEVEN] and keys[Key.EIGHT] and not keys[Key.ONE] and not keys[Key.TWO] and not keys[Key.F1])
assert(not GonFishModAPI.ModConfig.MultiplayerDiscovery.enabled)
assert(GonFishModAPI.ModConfig.MultiplayerBridge.enabled)
assert(GonFishModAPI.ModConfig.PlayerMovement.JumpHeightMultiplier==1)
assert(table.concat(GonFishModAPI.ModConfig.PlayerMovement.SpeedSteps,",")=="0,3,5")
assert(loaded.MultiplayerBridge and loaded.RemoteGambling)
assert(keys["116:16"] and keys["119:17"], "landmark bindings missing")
assert(keys[0xBB], "boat speed binding missing")
assert(keys[0xBD], "boat spawn binding missing")
assert(keys[0x43] and not keys[0x47], "expected C binding for Hollow Purple")
assert(GonFishModAPI.ModConfig.CustomFishingCursor==nil)
assert(GonFishModAPI.ModConfig.MultiplayerBridge.AllowRemoteMaxWin==true)
-- Totems are changed only in the Esc panel: F9-F12 stay unbound with any modifier.
assert(GonFishModAPI.ModConfig.TotemControls.enabled and GonFishTotems, "totem panel service missing")
for key=0x78,0x7B do
    for _,id in ipairs({key,key..":16",key..":17",key..":18"}) do assert(not keys[id],"totem hotkey bound: "..id) end
end
host_print("loader loads allowlisted features, binds 7/8, no totem hotkeys, no other function keys PASS")
