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
    end,__newindex=function(_,key,value)assert(active==node,"cross-process object write");data[key]=value end}),data
end
local function install_globals(node)
    PlayerMovement=node and node.move;CrazeirGambles=node and node.gamble;LuckierFishBite=node and node.fish
    GonFishMultiplayer=node and node.bridge
    GonFishBoatSpeed=node and node.boatService
    GonFishBoatSpawn=node and node.spawnService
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
            deliver(server,"SR_Send Message",server.players[id].chat,body:ToString())
        end,
        ["MC_Enter Text"]=function(self,kind,body,label,color,channel)
            assert(active==server and self==chat and kind==0 and channel==0)
            local client=clients[id]
            if client then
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
    n.world=obj(n,{}, {GetFullName=function() return "World /Game/Lake.Lake" end})
    return n
end
local function add(n,id,local_player,speed)
    local p=player(n,id,local_player,speed);n.players[id]=p;n.controllers[#n.controllers+1]=p.controller;return p
end
server=node(true,1);add(server,1,true);add(server,2,false);add(server,3,false,350)
clients[2]=node(false,2);add(clients[2],2,true)
clients[3]=node(false,3);add(clients[3],3,true,350)
for _,n in ipairs({server,clients[2],clients[3]})do
    local client_dir=(not n.host and arg[2]) or dir
    n.bridge=within(n,function()return assert(loadfile(client_dir.."/MultiplayerBridge.lua"))()({AllowRemoteMaxWin=n.host})end)
end
local function tick(n)within(n,n.bridge.Tick)end
tick(server);tick(clients[2]);tick(clients[3])
assert(server.bridge.IsHost and clients[2].bridge.Ready and clients[3].bridge.Ready)
host_print("actual bridge hooks and verified RPC argument shape handshake for two clients PASS")
if arg[3] then
    local store=arg[3]
    local getenv=os.getenv
    os.getenv=function(key) if key=="LOCALAPPDATA" then return store end; return getenv(key) end
    Key={F5=5,F6=6,F7=7,F8=8}; ModifierKey={SHIFT=16,CONTROL=17}
    GonFishModAPI={BindGameThreadKey=function() end}
    local config=dofile(dir.."/../settings.lua").LandmarkTravel
    within(server,function()
        dofile(dir.."/LandmarkTravel.lua")(config)
        for i=1,3 do
            local state=server.players[i].pd
            state.pos={X=i*10,Y=2,Z=3}
            state.K2_GetActorLocation=function() return state.pos end
            state.K2_GetActorRotation=function() return {Yaw=45} end
            state.K2_TeleportTo=function(_,dest)
                state.pos=dest; state.moves=(state.moves or 0)+1; return true
            end
            state.ForceNetUpdate=function() state.net=true end
        end
    end)
    local function request(id,slot,record)
        within(clients[id],function() assert(clients[id].bridge.RequestLandmark(slot,record)) end)
    end
    assert(not clients[2].bridge.Ack)
    local casts,receipts=0,{}
    local chargePacket="!purplefx 1 2 charge 0 0 0 1.0000 0.0000 0.0000"
    GonFishPurpleCast=function(ctx,ticket)
        assert(active==server and ctx.PlayerId==2 and ticket==91)
        casts=casts+1
        server.bridge.BroadcastPurple(chargePacket)
        return true
    end
    GonFishPurpleFX=function(ctx,packet)
        assert(active~=server and ctx.IsLocal and packet==chargePacket)
        receipts[ctx.PlayerId]=(receipts[ctx.PlayerId] or 0)+1
    end
    within(clients[2],function()
        clients[2].bridge.RequestPurple(require("GonFishPlayers").LocalContext(),91)
    end)
    assert(casts==1 and receipts[2]==1 and receipts[3]==1)
    within(server,function()
        assert(not server.bridge.ReceiveServer(server.players[2].chat,"!purple 91 player=3"))
    end)
    GonFishPurpleCast=nil
    GonFishPurpleFX=nil
    host_print("Member cast reaches host and both peers receive the authoritative visual cue PASS")
    tick(clients[2]);tick(clients[3])
    -- Listen-server controller survives death while its character is removed.
    local host=server.players[1]
    local room=server.bridge.Session
    host.cd.GetWorld=function() return server.world end
    host.cd.Pawn=nil
    tick(server)
    assert(server.bridge.Ready and server.bridge.Session==room)
    local purchases={}
    GonFishJebPurchase=function(ctx,item)
        assert(active==server and not ctx.IsLocal)
        purchases[#purchases+1]=ctx.PlayerId..":"..item
        return "OK"
    end
    for id,item in ipairs({"musket","heart"}) do
        local client=clients[id+1]
        within(client,function() assert(client.bridge.RequestJebItem(require("GonFishPlayers").LocalContext(),item)) end)
    end
    within(server,function()
        local prefix="!jebbuy "..server.bridge.Nonce.." "..clients[2].bridge.Challenge
        assert(not server.bridge.ReceiveServer(server.players[2].chat,prefix.." 1 musket"))
        assert(not server.bridge.ReceiveServer(server.players[3].chat,prefix.." 2 heart"))
        assert(not server.bridge.ReceiveServer(server.players[2].chat,prefix.." 2 heart 1"))
    end)
    assert(table.concat(purchases,",")=="2:musket,3:heart")
    host.cd.Pawn=obj(server,{}, {GetWorld=function()return server.world end})
    tick(server)
    assert(server.bridge.Session==room)
    GonFishJebPurchase=nil
    host_print("Two members buy separately, duplicated requests, wrong sender and injected prices rejected PASS")
    request(2,"cabin",true)
    request(3,"cabin",false)
    host.cd.Pawn=host.pawn;tick(server)
    assert(server.bridge.Session==room)
    host_print("Members can still buy and teleport while the host is unpossessed or spectating; respawn retains the session PASS")
    local member=server.players[3].pd
    assert(member.pos.X==20 and member.moves==1 and member.net)
    assert(not server.players[1].pd.moves and not server.players[2].pd.moves)
    local packet="!landmark "..server.bridge.Nonce.." "..clients[3].bridge.Challenge.." 1 go cabin"
    within(server,function() assert(not server.bridge.ReceiveServer(server.players[3].chat,packet)) end)
    assert(member.moves==1)
    config.AllowMembers=false; request(3,"cabin",false); assert(member.moves==1)
    config.AllowMembers=true; config.AllowMemberRecording=false
    request(3,"casino",true);request(2,"casino",false);assert(not server.players[2].pd.moves)
    GonFishLandmarkRequest=nil;os.getenv=getenv
    host_print("Server records sender position, teleports only the requesting pawn, queues replication and enforces host permissions PASS")
    local boatConfig={AllowMembers=true}
    local function installBoat(n)
        within(n,function()
            local master=obj(n,{})
            StaticFindObject=function()return master end
            GonFishModAPI={BindGameThreadKey=function(key,fn) assert(key==0xBB);n.boatKey=fn end}
            dofile(dir.."/BoatSpeed.lua")(boatConfig)
            n.boatService=GonFishBoatSpeed
            n.boatTimer=n.loop
        end)
    end
    for _,n in ipairs({server,clients[2],clients[3]}) do installBoat(n) end
    local function board(n,id,force)
        return within(n,function()
            local owner=n.players[id]
            local boat,state=obj(n,{Force=force},{
                IsA=function()return true end, GetController=function()return owner.controller end,
                HasAuthority=function()return n.host end, GetWorld=function()return n.world end,
            })
            owner.cd.Pawn=boat
            return state,boat
        end)
    end
    local hostBoat=board(server,1,10)
    local secondBoat,secondPawn=board(server,2,20)
    local thirdBoat=board(server,3,30)
    local secondMirror=board(clients[2],2,20)
    board(clients[3],3,30)
    within(server,server.boatKey);assert(hostBoat.Force==30)
    within(clients[2],clients[2].boatKey);assert(secondBoat.Force==60 and secondMirror.Force==20)
    within(clients[3],clients[3].boatKey);assert(thirdBoat.Force==90)
    within(server,function()
        local component=server.players[2].chat
        assert(not server.bridge.ReceiveServer(component,"!boatspeed "..tostring(clock*1000)))
        assert(not server.bridge.ReceiveServer(component,"!boatspeed 1000001 player=3"))
    end)
    within(clients[2],clients[2].boatKey);assert(secondBoat.Force==100 and thirdBoat.Force==90)
    within(clients[2],clients[2].boatKey);assert(secondBoat.Force==20)
    boatConfig.AllowMembers=false
    within(clients[2],clients[2].boatKey);assert(secondBoat.Force==20)
    boatConfig.AllowMembers=true
    within(clients[2],clients[2].boatKey);assert(secondBoat.Force==60)
    within(server,function()
        server.players[2].cd.Pawn=server.players[2].pawn
        server.boatTimer()
        assert(secondBoat.Force==20 and thirdBoat.Force==90)
        server.players[2].cd.Pawn=secondPawn
        for _,player in pairs(server.players)do player.cd.Pawn=player.pawn end
        server.boatTimer()
    end)
    assert(hostBoat.Force==10 and thirdBoat.Force==30)
    for id,n in pairs(clients)do n.players[id].cd.Pawn=n.players[id].pawn end
    local spawnConfig={AllowMembers=true,MaxBoats=3}
    local spawned={}
    for _,n in ipairs({server,clients[2],clients[3]}) do
        within(n,function()
            GonFishModAPI={BindGameThreadKey=function(k,fn) assert(k==0xBD);n.spawnKey=fn end}
            dofile(dir.."/BoatSpawn.lua")(spawnConfig)
            n.spawnService=GonFishBoatSpawn
        end)
    end
    within(server,function()
        local class=obj(server,{})
        StaticFindObject=function(path) assert(path:match("/WoodenBoat%.WoodenBoat_C$"));return class end
        for id,p in pairs(server.players) do
            p.pd.HasAuthority=function() return true end
            p.pd.pos={X=id*2000,Y=0,Z=75}
            p.pd.K2_GetActorRotation=function() return {Yaw=0} end
        end
        server.world.SpawnActor=function(_,cls,point,rot)
            assert(active==server and cls==class and rot.Pitch==0)
            local boat=obj(server,{bReplicates=false},{
                K2_GetActorLocation=function()return point end,
                SetReplicates=function(self,v)self.bReplicates=v end,
            })
            spawned[#spawned+1]={boat=boat,x=point.X}
            return boat
        end
        server.spawnKey()
    end)
    assert(#spawned==1 and spawned[1].x==2800)
    within(clients[2],clients[2].spawnKey)
    assert(#spawned==2 and spawned[2].x==4800)
    within(server,function()
        assert(spawned[2].boat.bReplicates)
        server.bridge.ReceiveServer(server.players[2].chat,"!spawnboat "..tostring(clock*1000))
        assert(not server.bridge.ReceiveServer(server.players[2].chat,"!spawnboat 111 player=3"))
    end)
    within(clients[2],clients[2].spawnKey);assert(#spawned==2)
    spawnConfig.AllowMembers=false;within(clients[3],clients[3].spawnKey);assert(#spawned==2)
    spawnConfig.AllowMembers=true;within(clients[3],clients[3].spawnKey);assert(#spawned==3)
    clock=clock+4
    server.players[2].pd.pos.X=15000
    within(clients[2],clients[2].spawnKey);assert(#spawned==3)
    host_print("Boat spawn: host and two members, host position, replication, cooldown, replay and room limit PASS")
    GonFishModAPI=nil
    host_print("Boat-speed = key, two independent member boats without CharacterMovement, host-only force writes, duplicates, permission and exit restoration PASS")
end
clients[2].move.SpeedEnabled=true;clients[2].move.SpeedMultiplier=5;clients[2].move.AirJumpEnabled=true;clients[2].gamble.do_max_win=true
clients[3].move.SpeedEnabled=true;clients[3].move.SpeedMultiplier=3
tick(clients[2]);tick(clients[3]);tick(server)
assert(server.players[2].md.MaxWalkSpeed==1500 and server.players[2].pd.JumpMaxCount==2147483647)
assert(server.players[3].md.MaxWalkSpeed==1050 and server.players[3].pd.JumpMaxCount==1)
assert(server.players[1].md.MaxWalkSpeed==300 and server.players[1].pd.JumpMaxCount==1)
within(clients[2],function()assert(clients[2].bridge.LocalMovementOverride().Speed==1500)end)
if not arg[2] then
    within(server,function()assert(not server.bridge.Session:StateFor(server.players[2].controller).MaxWin)end)
end
host_print("independent 5x+air / 3x player states mirror only correct server pawns PASS")
local Codec=require("MultiplayerProtocol")
within(server,function()
    assert(not server.bridge.ReceiveServer(server.players[2].chat,"GFMP2|"..server.bridge.Nonce.."|2|999|1|1|5000|0"))
    for _,old_speed in ipairs({2,10})do
        assert(not server.bridge.ReceiveServer(server.players[2].chat,"GFMP2|"..server.bridge.Nonce.."|2|"..old_speed.."|1|1|5000|0"))
    end
    assert(not server.bridge.ReceiveServer(server.players[2].chat,"GFMP2|"..server.bridge.Nonce.."|2|5|1|1|5000|0|player=3"))
end)
assert(server.players[3].md.MaxWalkSpeed==1050)
host_print("spoofed target fields and out-of-range speed rejected PASS")
clients[3].move.SpeedMultiplier=5;clients[3].drop_ack=true;tick(clients[3])
assert(server.players[3].md.MaxWalkSpeed==1750 and clients[3].bridge.LastPacket)
clock=clock+2;tick(clients[3])
assert(not clients[3].bridge.LastPacket and server.players[3].md.MaxWalkSpeed==1750)
host_print("lost unreliable multicast ACK recovers without compounding speed PASS")
clients[2].move.SpeedEnabled=false;clients[2].move.SpeedMultiplier=0;clients[2].move.AirJumpEnabled=false;tick(clients[2])
assert(server.players[2].md.MaxWalkSpeed==300 and server.players[2].pd.JumpMaxCount==1 and server.players[2].md.JumpZVelocity==420)
assert(server.players[3].md.MaxWalkSpeed==1750)
within(server,function()
    local pool2=obj(server,{Owner=server.players[2].controller})
    local pool3=obj(server,{Owner=server.players[3].controller})
    local host_pool=obj(server,{Owner=server.players[1].controller})
    local unknown=obj(server,{})
    -- Reproduce the unchanged full client's actual GFMP1 packet.
    local packet=assert(Codec.Encode(server.bridge.Nonce,100,{Speed=0,AirJump=false,MaxWin=true,Rerolls=5000,Hotspot=true}))
    assert(server.bridge.ReceiveServer(server.players[2].chat,packet))
    local state=server.bridge.Session:StateFor(server.players[2].controller)
    assert(state.MaxWin and state.Rerolls==5 and not state.Hotspot)
    for _,pool in ipairs({pool2,pool3,host_pool,unknown})do assert(server.bridge.BetSettings(pool).MaxWin)end
    assert(server.bridge.BetSettings(pool2,unknown).MaxWin)
    server.bridge.AllowRemoteMaxWin=false
    assert(not server.bridge.BetSettings(pool2).MaxWin)
    server.bridge.AllowRemoteMaxWin=true
end)
host_print("room max-win covers all bets only while an allowed peer toggle is ON PASS")
local old_server=server.players[3]
local new_server=player(server,3,false,400);server.players[3]=new_server;server.controllers[3]=new_server.controller
-- In-game respawn may retain the controller; reproduce that path exactly.
new_server.controller=old_server.controller;new_server.cd=old_server.cd;new_server.chat=old_server.chat;new_server.cd.Pawn=new_server.pawn
server.controllers[3]=old_server.controller
local old_client=clients[3].players[3]
local fresh_client=player(clients[3],3,true,400)
old_client.cd.Pawn=fresh_client.pawn
tick(clients[3]);tick(clients[3]);tick(server)
assert(old_server.md.MaxWalkSpeed==350 and new_server.md.MaxWalkSpeed==2000)
within(clients[3],function()assert(clients[3].bridge.LocalMovementOverride().Speed==2000)end)
host_print("respawn resets peer sequence safely and records fresh per-pawn baseline PASS")
clients[3].move.AirJumpEnabled=true;tick(clients[3]);tick(server)
within(server,function()
    local guard=server.hooks["/Script/Engine.Character:ServerMovePacked"]
    assert(guard,"no movement-RPC boundary guard is installed")
    server.players[3].md.MaxWalkSpeed=100;server.players[3].md.MaxWalkSpeedCrouched=50;server.players[3].pd.JumpMaxCount=1
    guard(parameter(server.players[3].pawn))
    assert(server.players[3].md.MaxWalkSpeed==2000 and server.players[3].md.MaxWalkSpeedCrouched==750 and server.players[3].pd.JumpMaxCount>1000000,"game reset wins at movement boundary")
    local speedHook=assert(server.hooks["/Game/ThirdPerson/Blueprints/BP_ThirdPersonCharacter.BP_ThirdPersonCharacter_C:MLTI_Speed"])
    server.players[3].md.MaxWalkSpeed=450
    speedHook(parameter(server.players[3].pawn))
    assert(server.players[3].md.MaxWalkSpeed==2000,"native sprint update left a mismatched prediction speed")
end)
host_print("native movement boundary re-applies walk/crouch/jump before engine validation PASS")
local key
for k,peer in pairs(server.bridge.Session.Peers)do if peer.Controller==server.players[3].controller then key=k end end
assert(key)
local saved=server.controllers;server.controllers={server.players[1].controller,server.players[2].controller};clock=clock+1;tick(server)
assert(server.bridge.Session.Peers[key],"connected player's settings deleted on one enumeration miss")
assert(server.players[3].pd.JumpMaxCount>1000000);server.controllers=saved
host_print("one enumeration miss preserves a valid peer and its air jumps PASS")
clients[3].drop_all=true
within(clients[3],clients[3].bridge.NotifyStateChanged)
for i=1,6 do clock=clock+2;tick(clients[3])end
within(clients[3],function()assert(clients[3].bridge.LocalMovementOverride().JumpZ>0,"confirmed air jumps revoked by transient ACK loss")end)
clients[3].drop_all=false
for i=1,4 do clock=clock+2;tick(clients[3])end
tick(clients[3]);assert(clients[3].bridge.Ready)
host_print("ACK timeout keeps last confirmed same-pawn mode and then reconnects PASS")
local old_nonce=clients[3].bridge.Nonce
server.bridge.ContextKey=nil;clock=clock+5;tick(server)
within(clients[3],clients[3].bridge.NotifyStateChanged)
for i=1,8 do clock=clock+2;tick(clients[3]);tick(server)end
tick(clients[3])
assert(clients[3].bridge.Ready and clients[3].bridge.Nonce==server.bridge.Nonce)
assert(clients[3].bridge.Nonce~=old_nonce)
within(clients[3],function()assert(clients[3].bridge.LocalMovementOverride().Speed==2000)end)
host_print("server restart/stale session re-handshakes and restores confirmed settings PASS")
server.players[2].cd.valid=false;table.remove(server.controllers,2);tick(server)
within(server,function()assert(not server.bridge.ReceiveServer(server.players[2].chat,"GFMPQ1|12345678"))end)
host_print("disconnected controller/component no longer authorized PASS")
within(clients[3],function()
    local collapsed=0
    local block,bd=obj(clients[3],{Text=FText("GFMPQ1|12345678")})
    local widget=obj(clients[3],{MessageText=block},{SetVisibility=function(_,state)assert(state==1);collapsed=collapsed+1 end})
    local filter=clients[3].hooks["/Game/MultiplayerChat/ChatWidgets/Message.Message_C:ExecuteUbergraph_Message"]
    filter(parameter(widget));assert(collapsed==1)
    bd.Text=FText("hello friends");filter(parameter(widget));assert(collapsed==1)
end)
host_print("control-frame UI filtering leaves normal chat untouched PASS")
local scans=0;for _,n in ipairs({server,clients[3]})do scans=scans+(n.scan_count or 0)end
for i=1,100 do tick(server);tick(clients[3])end
local after=0;for _,n in ipairs({server,clients[3]})do after=after+(n.scan_count or 0)end
assert(after-scans<=2,"idle bridge ticks repeatedly scan the controller array")
host_print("200 idle ticks use cached valid controllers PASS")
local before_packets=clients[3].sent or 0
for i=1,30 do clock=clock+1;tick(clients[3]);tick(server)end
assert((clients[3].sent or 0)-before_packets<=2,"active verification exceeded two short RPCs in 30 seconds")
host_print("30 seconds with active state use bounded short verification and retain synchronization PASS")
within(clients[3],function()
    assert(not clients[3].bridge.ReceiveClient(clients[3].players[3].chat,"GFMPH1|12345678|"..clients[3].bridge.Challenge))
    assert(clients[3].bridge.VersionMismatch and not clients[3].bridge.Ready and not clients[3].bridge.Ack)
end)
host_print("legacy host handshake explicitly rejects incompatible build PASS")
os.time=original_time
host_print("NOTE: simulated bus exercises real bridge/driver code, not Steam networking or game physics")
