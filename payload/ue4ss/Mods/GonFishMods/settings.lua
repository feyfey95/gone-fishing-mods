return {
    WormHearth = {enabled=true},
    LocalBrightness = {enabled=true},
    -- Optional extra raw effect factor per confirmed ID, e.g. [50]=1.4.
    TotemControls = {enabled=true, EffectOverrides={}},
    NightVisibility = {enabled=true},
    RottenFish = {enabled=true},
    FloatingLantern = {enabled=true},
    RoomMenus = {enabled=true},
    NightMusic = {enabled=true},
    HollowPurple = {enabled=true, AllowMembers=true, DebugHits=true},
    BoatSpawn = {enabled=true, AllowMembers=true, MaxBoats=8},
    BoatSpeed = {enabled=true, AllowMembers=true},
    LandmarkTravel = {
        enabled=true, AllowMembers=true, AllowMemberRecording=true,
        SaveModifier="SHIFT", TravelModifier="CONTROL",
        Keys={cabin="F5", jeb="F6", fishing="F7", casino="F8"},
    },
    ForceEnablePerks = {enabled=true},
    FasterBeerDrinking = {enabled=true},
    PlayerMovement = {
        enabled=true, SpeedSteps={0,3,5}, JumpHeightMultiplier=1,
        SpeedHotkey="SEVEN", AirJumpHotkey="EIGHT", UpdateIntervalMs=100,
    },
    MultiplayerBridge = {enabled=true, AllowRemoteMaxWin=true},
    RemoteGambling = {enabled=true},
    MultiplayerDiscovery = {enabled=false},
}
