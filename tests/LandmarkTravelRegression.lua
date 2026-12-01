local src, storage = assert(arg[1]), assert(arg[2])
package.path = src .. "/?.lua;" .. package.path
local config = dofile(src .. "/../settings.lua").LandmarkTravel
local bindings, messages = {}, {}
local name, pos, destination, blocked = "World /Game/Lake.Lake", {}, nil, false
local world = {GetFullName=function() return name end}
local pawn = {
    GetWorld=function() return world end,
    K2_GetActorLocation=function() return pos end,
    K2_GetActorRotation=function() return {Yaw=90} end,
    K2_TeleportTo=function(_, point, rotation)
        assert(rotation.Yaw==90)
        if blocked then return false end
        destination=point
        return true
    end,
}
local ctx = {Pawn=pawn, IsAuthority=true}
package.loaded.GonFishPlayers = {Valid=function(o) return o==world end, LocalContext=function() return ctx end}
os.getenv=function(key) assert(key=="LOCALAPPDATA"); return storage end
GonFishModAPI={BindGameThreadKey=function(key,fn,mods) RegisterKeyBind(key,mods,fn) end, SendLocalChatMessage=function(_, msg) messages[#messages+1]=msg end}
Key={F5=5,F6=6,F7=7,F8=8}
ModifierKey={SHIFT="S",CONTROL="C"}
ExecuteInGameThread=function(fn) fn() end
RegisterKeyBind=function(key,mods,fn)
    local id=mods[1]..key
    assert(not bindings[id])
    bindings[id]=fn
end
local function start()
    bindings={}
    dofile(src .. "/LandmarkTravel.lua")(config)
end
start()
bindings.C5(); assert(not destination and messages[#messages]:find("not saved"))
for n=5,8 do
    pos={X=-n*1.25,Y=n*10,Z=0.125}
    bindings["S"..n]()
end
start()
for n=5,8 do
    bindings["C"..n]()
    assert(destination.X==-n*1.25 and destination.Y==n*10 and destination.Z==0.125)
end
name="World /Game/Swamp.Swamp"; destination=nil; bindings.C5(); assert(not destination)
pos={X=999,Y=9,Z=8}; bindings.S5(); bindings.C5(); assert(destination.X==999)
name="World /Game/Lake.Lake"; bindings.C5(); assert(destination.X==-6.25)
pos={X=13,Y=8,Z=7}; bindings.S5()
local file=assert(io.open(storage.."/GONEfishing/Saved/GonFishLandmarks.tsv","ab"))
file:write("\n"..name.."\tcabin\t50\t"); file:close()
bindings.C5(); assert(destination.X==13)
pos.X=0/0; bindings.S5(); bindings.C5(); assert(destination.X==13)
blocked=true; destination=nil; bindings.C5(); assert(not destination and messages[#messages]:find("Destination"))
ctx.IsAuthority=false; bindings.C6(); assert(not destination and messages[#messages]:find("host"))
ctx=nil; bindings.C6(); assert(not destination and messages[#messages]:find("Enter a map"))
print("Four landmarks, map isolation, persistent updates and failure paths PASS")
