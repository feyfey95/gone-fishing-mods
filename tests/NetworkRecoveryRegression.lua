local dir=assert(arg[1]);package.path=dir.."/?.lua;"..package.path
local host_print=print
local active,server,clients=nil,nil,{}
local clock,ids=1000,100
local original_time=os.time;os.time=function()return clock end
local RPC="/Game/MultiplayerChat/Main/MultiplayerChat_C.MultiplayerChat_C_C:"
local function obj(node,data,methods)
    ids=ids+1;local id=ids;methods=methods or {}
    methods.IsValid=function()return data.valid~=false end
    methods.GetAddress=function()return id end
    return setmetatable({}, {__index=function(_,key)
        if methods[key]then return methods[key]end
        assert(active==node,"cross-process object read");return data[key]
    end,__newindex=function(_,key,value)assert(active==node,"cross-process object write");if not(data.reject_writes and data.reject_writes[key])then data[key]=value end end}),data
end
local function install_globals(node)
    PlayerMovement=node and node.move;CrazeirGambles=node and node.gamble;LuckierFishBite=node and node.fish
    GonFishMultiplayer=node and node.bridge
    IsInGameThread=function()return active~=nil end
    FindAllOf=function(name)active.scan_count=(active.scan_count or 0)+1;return name=="PlayerController" and active.controllers or {}end
    RegisterHook=function(name,fn)active.hooks[name]=fn end
    LoopInGameThreadWithDelay=function(_,fn)active.loop=fn;return 1 end
    ExecuteInGameThread=function(fn)fn()end
    print=function(line)if active then active.logs[#active.logs+1]=line end end
    FText=function(s)return {ToString=function()return s end}end
    FName=function(s)return s end
end
local function within(node,fn)
    local old=active;active=node;install_globals(node)
    local result=table.pack(pcall(fn));active=old;install_globals(old)
    assert(result[1],result[2]);return table.unpack(result,2,result.n)
end
local function parameter(value)return {Get=function()return value end}end
local function deliver(node,path,component,message)
    within(node,function()node.hooks[RPC..path](parameter(component),parameter(0),parameter(FText(message)))end)
end
local function player(node,id,is_local,speed)
    local movement,md=obj(node,{MaxWalkSpeed=speed or 300,MaxWalkSpeedCrouched=150,JumpZVelocity=420})
    local world=node.world
    local pawn,pd=obj(node,{CharacterMovement=movement,JumpMaxCount=1},{GetWorld=function()return world end})
    local state=obj(node,{PlayerId=id})
    local controller,cd=obj(node,{Pawn=pawn,PlayerState=state},{
        IsLocalController=function()return is_local end,HasAuthority=function()return node.host end})
    local chat
    chat=obj(node,{}, {
        ["SR_Send Message"]=function(self,kind,body,label,color,to,channel,team)
            assert(active==node and self==chat and kind==0 and label=="GFM Coop" and to=="" and channel==0 and team=="")
            node.sent=(node.sent or 0)+1
            if node.drop_request then node.drop_request=false;return end
            deliver(server,"SR_Send Message",server.players[id].chat,body:ToString())
        end,
        ["MC_Enter Text"]=function(self,kind,body,label,color,channel)
            assert(active==server and self==chat and kind==0 and channel==0)
            local client=clients[id]
            if client then
                if client.queue_ack and body:ToString():match("^GFMPA2")then client.acks=client.acks or {};client.acks[#client.acks+1]=body:ToString();return end
                if client.drop_all then return end
                if client.drop_ack and body:ToString():match("^GFMPA2")then client.drop_ack=false;return end
                deliver(client,"MC_Enter Text",client.players[id].chat,body:ToString())
            end
        end,
    })
    cd.MultiplayerChat_C=chat
    return {pawn=pawn,pd=pd,controller=controller,cd=cd,chat=chat,movement=movement,md=md}
end
local function node(host,id)
    local n={host=host,id=id,controllers={},players={},hooks={},logs={},move={SpeedEnabled=false,SpeedMultiplier=0,AirJumpEnabled=false},
        gamble={do_max_win=false},fish={LuckFactor=5,LuckMult=1,ForceEnableHotsport=false}}
    n.world=obj(n,{})
    return n
end
local function add(n,id,local_player,speed)
    local p=player(n,id,local_player,speed);n.players[id]=p;n.controllers[#n.controllers+1]=p.controller;return p
end
server=node(true,1);add(server,1,true);add(server,2,false);add(server,3,false,350)
clients[2]=node(false,2);add(clients[2],2,true)
clients[3]=node(false,3);add(clients[3],3,true,350)
for _,n in ipairs({server,clients[2],clients[3]})do
    local client_dir=(not n.host and arg[3]) or dir
    n.bridge=within(n,function()return assert(loadfile(client_dir.."/MultiplayerBridge.lua"))()({AllowRemoteMaxWin=n.host})end)
end
local function tick(n)within(n,n.bridge.Tick)end
tick(server);tick(clients[2]);tick(clients[3])
assert(server.bridge.IsHost and clients[2].bridge.Ready and clients[3].bridge.Ready)
host_print("actual bridge hooks and verified RPC argument shape handshake for two clients PASS")

local scenario=assert(arg[2],"recovery scenario required")
if scenario=="stale"then
local c=clients[3]
c.queue_ack=true
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;tick(c)
c.move.SpeedEnabled=false;c.move.SpeedMultiplier=0;c.move.AirJumpEnabled=false;tick(c)
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;c.drop_request=true;tick(c)
assert(server.players[3].md.MaxWalkSpeed==350 and server.players[3].pd.JumpMaxCount==1)
local latest=c.bridge.Sequence
c.queue_ack=false
deliver(c,"MC_Enter Text",c.players[3].chat,c.acks[1])
assert(c.bridge.LastPacket,"stale ACK cancelled the newest undelivered ON request; host cannot speed/jump while client thinks ON")
assert(c.bridge.Pending[latest],"stale ACK consumed latest pending mode")
clock=clock+2;tick(c);tick(server)
assert(server.players[3].md.MaxWalkSpeed==1750 and server.players[3].pd.JumpMaxCount==2147483647)
within(c,function()assert(c.bridge.LocalMovementOverride().Speed==1750 and c.bridge.LocalMovementOverride().JumpZ>0)end)
host_print("reordered ACK cannot cancel latest ON; dropped ON retries and host speed+air recover PASS")
elseif scenario=="idle"then
local c=clients[3]
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;tick(c);tick(server)
server.bridge.Session.Peers={};tick(server)
assert(server.players[3].md.MaxWalkSpeed==350 and server.players[3].pd.JumpMaxCount==1)
for i=1,40 do clock=clock+1;tick(c);tick(server)end
assert(server.players[3].md.MaxWalkSpeed==1750 and server.players[3].pd.JumpMaxCount==2147483647,"idle client retained old ACK forever after host lost movement state; no recovery")
host_print("idle lost host movement state recovered within 40s PASS")
elseif scenario=="restart"then
local c=clients[3]
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;tick(c);tick(server)
local nonce=c.bridge.Nonce;clock=clock+1;server.bridge.ContextKey=nil;tick(server)
assert(server.players[3].md.MaxWalkSpeed==350)
for i=1,40 do clock=clock+1;tick(c);tick(server)end
assert(c.bridge.Nonce~=nonce and c.bridge.Nonce==server.bridge.Nonce)
assert(server.players[3].md.MaxWalkSpeed==1750 and server.players[3].pd.JumpMaxCount==2147483647)
host_print("host session restart detected while idle; fresh handshake restores remote speed and air PASS")
elseif scenario=="probe_loss"then
local c=clients[3]
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;tick(c);tick(server)
local old_challenge=c.bridge.Challenge;c.drop_all=true
for i=1,24 do clock=clock+1;tick(c);tick(server)end
assert(c.bridge.Challenge~=old_challenge)
within(c,function()assert(c.bridge.LocalMovementOverride().JumpZ>0,"temporary verification loss revoked confirmed jumps")end)
c.drop_all=false
for i=1,12 do clock=clock+1;tick(c);tick(server)end
assert(c.bridge.Ready and not c.bridge.LastPacket)
assert(server.players[3].md.MaxWalkSpeed==1750 and server.players[3].pd.JumpMaxCount==2147483647)
host_print("verification packet loss retries boundedly, retains confirmed mode, then recovers PASS")
elseif scenario=="write_rejected"then
local c=clients[3]
server.players[3].pd.reject_writes={JumpMaxCount=true}
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;tick(c)
within(c,function()assert(c.bridge.LocalMovementOverride().JumpZ==0,"ACK falsely confirmed rejected host air jump write")end)
assert(c.bridge.LastPacket)
server.players[3].pd.reject_writes=nil;clock=clock+2;tick(c);tick(server)
assert(not c.bridge.LastPacket,"property failure poisoned the accepted sequence and blocked retry")
assert(server.players[3].md.MaxWalkSpeed==1750 and server.players[3].pd.JumpMaxCount==2147483647)
host_print("host property readback rejects false ACK; same-sequence retry completes after write recovery PASS")
elseif scenario=="quiet"then
local c=clients[3];tick(c);tick(server);local before=c.sent or 0
for i=1,60 do clock=clock+1;tick(c);tick(server)end
assert((c.sent or 0)==before,"OFF state emitted idle health traffic")
c.move.SpeedEnabled=true;c.move.SpeedMultiplier=5;c.move.AirJumpEnabled=true;tick(c);tick(server)
before=c.sent or 0
for i=1,60 do clock=clock+1;tick(c);tick(server)end
assert((c.sent or 0)-before==4,"active health must be exactly four small probes per minute")
assert(not c.bridge.LastPacket and not c.bridge.Probe)
host_print("OFF sends zero idle RPC; active mode sends four short verifications/minute, no full-state heartbeat PASS")
elseif scenario=="legacy"then
local c=clients[3]
within(c,function()
 assert(not c.bridge.ReceiveClient(c.players[3].chat,"GFMPH2|12345678|"..c.bridge.Challenge.."|0.7"))
 assert(c.bridge.VersionMismatch and not c.bridge.Ready and not c.bridge.Ack)
end)
host_print("0.7 handshake rejected with explicit 0.8 update requirement PASS")
elseif scenario=="two_peers"then
for _,id in ipairs({2,3})do
 local c=clients[id];c.move.SpeedEnabled=true;c.move.SpeedMultiplier=id==2 and 3 or 5;c.move.AirJumpEnabled=true;tick(c)
end
tick(server);server.bridge.Session.Peers={};tick(server)
for i=1,40 do clock=clock+1;tick(clients[2]);tick(clients[3]);tick(server)end
assert(server.players[2].md.MaxWalkSpeed==900 and server.players[3].md.MaxWalkSpeed==1750)
assert(server.players[2].pd.JumpMaxCount==2147483647 and server.players[3].pd.JumpMaxCount==2147483647)
assert(server.players[1].md.MaxWalkSpeed==300 and server.players[1].pd.JumpMaxCount==1,"remote recovery changed the host pawn")
host_print("two remote players independently recover; host baseline and jump count unchanged PASS")
else error("unknown scenario")end
os.time=original_time
