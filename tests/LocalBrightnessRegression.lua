local source=assert(arg[1])
local callback, gameThread, writes, logs
logs={}
Key={ZERO=0x30,NUM_ZERO=0x60}
RegisterKeyBind=function(key,fn) assert(key==Key.ZERO); callback=fn end
ExecuteInGameThread=function(fn) gameThread=true; fn(); gameThread=false end
GonFishModAPI={}
print=function(text) logs[#logs+1]=text end
local gamma, rejected, live = 2.2, false, true
local engine=setmetatable({IsValid=function()return live end,GetFullName=function()return 'GameEngine /Engine/Transient.GameEngine_0' end},{
    __index=function(_,name) if name=='DisplayGamma' then return gamma end end,
    __newindex=function(_,name,value)
        assert(gameThread and name=='DisplayGamma','unsafe write')
        writes=(writes or 0)+1
        if not rejected then gamma=value end
    end,
})
local cdo={IsValid=function()return true end,GetFullName=function()return 'GameEngine /Script/Engine.Default__GameEngine' end,DisplayGamma=2.2}
FindAllOf=function(class) assert(gameThread and class=='GameEngine'); return {cdo,engine} end
assert(loadfile(source))()({enabled=true})
local function near(expected) assert(math.abs(gamma-expected)<0.00001,tostring(gamma)) end
assert(writes==nil,'must not change startup gamma')
callback(); near(2.86)
callback(); near(3.52)
callback(); near(2.2)
assert(cdo.DisplayGamma==2.2,'CDO mutated')
rejected=true; callback(); near(2.2)
assert(logs[#logs]:find('readback mismatch',1,true),'failure not reported')
rejected=false; callback(); near(2.86)
-- An external settings change becomes the new baseline, never restored over.
gamma=2.5; callback(); near(3.25); callback(); near(4); callback(); near(2.5)
live=false; callback(); near(2.5)
assert(logs[#logs]:find('DisplayGamma',1,true))
io.write('Local brightness: row 0, game thread, cycling, restore, CDO exclusion, external settings and rejected writes PASS\n')
