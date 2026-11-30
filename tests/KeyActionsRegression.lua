local src=assert(arg[1])
local bind=dofile(src.."/KeyActions.lua")
local keys,timer,thread,calls={},nil,"game",{}
function RegisterKeyBind(key,mods,fn)
    assert(thread=="game")
    if fn then assert(mods[1]==16) end
    keys[key]=fn or mods
end
function LoopInGameThreadWithDelay(_,fn) assert(not timer); timer=fn end
function ExecuteInGameThread() error("unexpected cross-thread scheduler") end
local function record(n) assert(thread=="game"); calls[#calls+1]=n end
bind(1,function() record(1) end)
bind(2,function() record(2) end,{16})
thread="input"
for i=1,30 do keys[1]();keys[2]() end
assert(#calls==0)
thread="game"; timer();timer()
assert(#calls==60)
for i,v in ipairs(calls) do assert(v==(i-1)%2+1) end
print("Input burst, modifier binding, FIFO and game-thread-only execution PASS")
