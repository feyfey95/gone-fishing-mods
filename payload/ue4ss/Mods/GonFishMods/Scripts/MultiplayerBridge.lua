return function(config)
    config=config or {}
    local P=require("GonFishPlayers")
    local Codec=require("MultiplayerProtocol")
    local Session=require("MultiplayerSession")
    local Driver=require("MultiplayerMovement")
    local M={AllowRemoteMaxWin=config.AllowRemoteMaxWin==true,Driver=Driver.New(),Sequence=0,Pending={},Ready=false,LastState=nil,Nonce=nil,Attempts=0,Replies={},Hellos={}}
    GonFishMultiplayer=M
    local CHAT="/Game/MultiplayerChat/Main/MultiplayerChat_C.MultiplayerChat_C_C:"
    local color={R=0.3,G=0.8,B=0.5,A=1.0}
    local ChatFilter=require("ChatControlFilter").New(P,Codec)
    local generation=0
    local function log(text)print("[GFM-MP] "..text.."\n")end
    local function hash(text)
        local h=2166136261
        for i=1,#text do h=((h~text:byte(i))*16777619)&0xffffffff end
        return string.format("%08x",h)
    end
    local function value(param)
        local ok,result=pcall(function()return param:Get()end)
        return ok and result or nil
    end
    local function text(param)
        local result=value(param)
        if type(result)=="string" then return result end
        local ok,s=pcall(function()return result:ToString()end)
        return ok and s or nil
    end
    local function contexts()
        local now=os.time()
        local cached=M.ContextsCache
        local refresh=not cached or now~=(M.ContextsAt or 0)
        if not refresh then
            for _,ctx in ipairs(cached)do
                if not P.Valid(ctx.Controller)or not P.Same(ctx.Pawn,P.Read(ctx.Controller,"Pawn"))then refresh=true;break end
            end
        end
        if not refresh then return cached end
        local result,seen,byPawn={},{},{}
        local function add(ctx)
            if ctx and type(ctx.PlayerId)=="number"and ctx.PlayerId>=0 and not seen[ctx.Key]then
                seen[ctx.Key]=true;ctx.Key=ctx.Key..":"..tostring(ctx.PlayerId);result[#result+1]=ctx
                byPawn[P.Id(ctx.Pawn)]=ctx
            end
        end
        for _,ctx in ipairs(P.Contexts())do add(ctx)end
        if M.LocalController then add(P.FromController(M.LocalController))end
        if M.Session then
            for _,peer in pairs(M.Session.Peers)do add(P.FromController(peer.Controller))end
        end
        M.ContextsCache=result;M.ContextsAt=now;M.ByPawn=byPawn
        return result
    end
    local function local_context()
        for _,ctx in ipairs(contexts())do
            if ctx.IsLocal and (ctx.IsAuthority or P.Valid(P.Read(ctx.Pawn,"CharacterMovement"))) then M.LocalController=ctx.Controller;return ctx end
        end
    end
    local function for_chat(component)
        for _,ctx in ipairs(contexts())do
            if P.Valid(P.Read(ctx.Pawn,"CharacterMovement")) and P.Same(P.Read(ctx.Controller,"MultiplayerChat_C"),component)then
                local ok,world=pcall(function()return P.Id(ctx.Pawn:GetWorld())end)
                if ok and (not M.WorldId or world==M.WorldId)then return ctx end
            end
        end
    end
    local function local_state()
        local move=PlayerMovement or {}
        -- Legacy wire fields remain neutral for movement-only compatibility.
        return {Speed=move.SpeedEnabled and move.SpeedMultiplier or 0,
            AirJump=move.AirJumpEnabled==true,MaxWin=false,Rerolls=5,Hotspot=false}
    end
    local function fingerprint(state)return assert(Codec.Encode("00000000",1,state))end
    local function movement_signature(state)return tostring(state.Speed)..":"..tostring(state.AirJump)end
    local function send_server(ctx,message)
        local chat=P.Read(ctx.Controller,"MultiplayerChat_C")
        assert(P.Valid(chat),"local chat component missing")
        -- Verified 7-parameter NetServer RPC. The label is mod text, not a forged player identity.
        chat["SR_Send Message"](chat,0,FText(message),FName("GFM Coop"),color,FName(""),0,"")
    end
    local function send_client(ctx,message)
        assert(ctx.IsAuthority,"only host may issue multicast replies")
        local chat=P.Read(ctx.Controller,"MultiplayerChat_C")
        if P.Valid(chat)then chat["MC_Enter Text"](chat,0,FText(message),FName("GFM Coop"),color,0)end
    end
    function M.SendBoatRequest(ctx,ticket)
        if ctx.IsLocal and not ctx.IsAuthority and P.StillControls(ctx) then
            send_server(ctx, "!boatspeed "..tostring(ticket))
        end
    end
    function M.RequestPurple(ctx,ticket)
        if ctx.IsLocal and not ctx.IsAuthority and P.StillControls(ctx) then send_server(ctx,"!purple "..tostring(ticket)) end
    end
    function M.BroadcastPurple(packet)
        for _,ctx in ipairs(P.Contexts()) do
            if ctx.IsAuthority and not ctx.IsLocal then send_client(ctx,packet) end
        end
    end
    local function new_session(ctx,key)
        M.LandmarkNumber=0
        M.Driver:Reset();M.Sequence=0;M.Pending={};M.LastState=nil;M.Ack=nil;M.Attempts=0;M.Ready=false
        M.LastHello=nil;M.LastPacket=nil;M.Replies={};M.Hellos={};M.VersionMismatch=false;M.VersionWarning=false;M.Probe=nil;M.LastProbeAt=nil;M.ProbeReplies={}
        M.ContextKey=key;M.IsHost=ctx.IsAuthority;M.LastAckAt=nil;M.HadAck=false;generation=generation+1
        if M.IsHost then
            M.Nonce=hash(key..":"..os.time()..":"..generation)
            M.Session=Session.New(M.Nonce,os.time,function(c)
                for _,v in ipairs(contexts())do if P.Same(v.Controller,c)then return v.Key end end
            end,function(c)
                for _,v in ipairs(contexts())do if P.Same(v.Controller,c)then return v.IsAuthority end end
                return false
            end,{RemoteMaxWin=M.AllowRemoteMaxWin})
            M.Ready=true;log("host session ready; per-player controls")
        else
            M.Nonce=nil;M.Session=nil;M.Challenge=hash(key..":"..os.time()..":"..generation)
            log("client waiting for matching host mod")
        end
    end
    -- Use an explicit, visible room command. Only the server reads or applies positions.
    function M.RequestLandmark(slot, record)
        local ctx=local_context()
        if not ctx or ctx.IsAuthority or not M.Ready or not M.Ack or not M.Challenge then return false end
        M.LandmarkNumber=(M.LandmarkNumber or 0)+1
        local request=table.concat({"!landmark",M.Nonce,M.Challenge,tostring(M.LandmarkNumber),record and "save" or "go",slot}," ")
        send_server(ctx,request)
        return true
    end
    function M.RequestBoatSpawn(ctx,ticket)
        if not ctx.IsLocal or ctx.IsAuthority or not P.StillControls(ctx) then return false end
        send_server(ctx,"!spawnboat "..tostring(ticket))
        return true
    end
    function M.RequestJebItem(ctx,item)
        if not ctx.IsLocal or ctx.IsAuthority or not P.StillControls(ctx) or not M.Ready or not M.Ack or not M.Challenge then return false end
        M.JebNumber=(M.JebNumber or 0)+1
        send_server(ctx,table.concat({"!jebbuy",M.Nonce,M.Challenge,tostring(M.JebNumber),item}," "))
        return true
    end
    local function ack(ctx,sequence,targets)
        send_client(ctx,string.format("GFMPA2|%s|%d|%.3f|%.3f|%.3f",M.Nonce,sequence,targets.Speed,targets.JumpZ,targets.Crouch or 0))
    end
    function M.ReceiveServer(component,message)
        P.AssertGameThread()
        if type(message)=="string" and message:sub(1,8)=="!purple " then
            local ticket=message:match("^!purple (%d+)$")
            if not ticket or #ticket>15 or not GonFishPurpleCast then return false end
            local sender=for_chat(component)
            return sender and sender.IsAuthority and not sender.IsLocal and GonFishPurpleCast(sender,tonumber(ticket)) or false
        end
        if type(message)=="string" and message:sub(1,11)=="!spawnboat " then
            local ticket=message:match("^!spawnboat (%d+)$")
            if not ticket or #ticket>15 or not GonFishBoatSpawn then return false end
            for _,sender in ipairs(P.Contexts()) do
                if sender.IsAuthority and not sender.IsLocal and P.StillControls(sender)
                    and P.Same(P.Read(sender.Controller,"MultiplayerChat_C"),component) then
                    local result=GonFishBoatSpawn(sender,tonumber(ticket))
                    if result then send_client(sender,"[Boat Spawn] "..result) end
                    return true
                end
            end
            return false
        end
        if type(message)=="string" and message:sub(1,11)=="!boatspeed " then
            local ticket=message:match("^!boatspeed (%d+)$")
            return ticket and #ticket<=15 and GonFishBoatSpeed
                and GonFishBoatSpeed.Receive(component,tonumber(ticket),send_client) or false
        end
        local ctx=for_chat(component)
        if not ctx or not ctx.IsAuthority or not M.IsHost or not M.Session then return false end
        if type(message)~="string" or #message>160 then return false end
        if message:sub(1,8)=="!jebbuy " then
            local nonce,challenge,number,item=message:match("^!jebbuy (%x+) (%x+) (%d+) (%a+)$")
            local seq=tonumber(number)
            local hello,peer=M.Hellos[ctx.Key],M.Session.Peers[ctx.Key]
            if (item~="heart" and item~="musket") or nonce~=M.Nonce or not hello or hello.Challenge~=challenge
                or not peer or not P.Same(peer.Controller,ctx.Controller) or not P.StillControls(ctx) or ctx.IsLocal
                or not seq or seq>2147483647 or seq<=(hello.JebNumber or 0) then return false end
            hello.JebNumber=seq
            local result=GonFishJebPurchase and GonFishJebPurchase(ctx,item) or "Host has not enabled Jeb items"
            send_client(ctx,"[Jeb] "..result)
            return true
        end
        if message:sub(1,10)=="!landmark " then
            local nonce,challenge,number,action,slot=message:match("^!landmark (%x+) (%x+) (%d+) (%a+) (%a+)$")
            local hello=M.Hellos[ctx.Key]
            local peer=M.Session.Peers[ctx.Key]
            local seq=tonumber(number)
            if nonce~=M.Nonce or not hello or challenge~=hello.Challenge or not peer
                or not P.Same(peer.Controller,ctx.Controller) or not P.StillControls(ctx) or ctx.IsLocal
                or not seq or seq>2147483647 or seq<=(hello.LandmarkNumber or 0) then return false end
            hello.LandmarkNumber=seq
            local now=os.time()
            if hello.LastLandmark~=now then hello.LastLandmark=now;hello.LandmarkCount=0 end
            hello.LandmarkCount=hello.LandmarkCount+1
            if hello.LandmarkCount>4 then return false,"landmark rate" end
            local result="Host has not enabled landmarks"
            if GonFishLandmarkRequest then result=GonFishLandmarkRequest(ctx,action,slot) end
            if result then send_client(ctx,"[Landmarks] "..result);return true end
            return false
        end
        local challenge=message:match("^GFMPQ1|(%x%x%x%x%x%x%x%x)$")
        if challenge then
            local previous=M.Hellos[ctx.Key]
            local now=os.time()
            if previous and now-previous.Time<1 then return false,"hello rate"end
            if not previous or previous.Challenge~=challenge then M.Session:Disconnect(ctx.Controller);M.Replies[ctx.Key]=nil end
            if previous and previous.Challenge==challenge then previous.Time=now
            else M.Hellos[ctx.Key]={Challenge=challenge,Time=now} end
            send_client(ctx,"GFMPH2|"..M.Nonce.."|"..challenge.."|0.8");return true
        end
        local probe_nonce,probe_seq=message:match("^GFMPV2|(%x%x%x%x%x%x%x%x)|(%d+)$")
        if probe_nonce then
            probe_seq=tonumber(probe_seq)
            if not probe_seq or probe_seq<1 or probe_seq>2147483647 then return false end
            local now=os.time();local previous=M.ProbeReplies[ctx.Key]
            if previous and now-previous<2 then return false,"probe rate"end
            M.ProbeReplies[ctx.Key]=now
            local peer=M.Session.Peers[ctx.Key]
            local reason=probe_nonce~=M.Nonce and "session" or (not peer or peer.Sequence~=probe_seq)and "state" or nil
            if reason then
                send_client(ctx,"GFMPR2|"..probe_nonce.."|"..probe_seq.."|"..reason)
                log("movement verification failed player="..tostring(ctx.PlayerId).." reason="..reason)
                return true
            end
            if not ctx.IsLocal then
                local targets=M.Driver:Apply(ctx,peer.State)
                if targets then ack(ctx,probe_seq,targets);return true end
            end
            return false
        end
        local cached=M.Replies[ctx.Key]
        if cached and cached.Message==message then
            local peer=M.Session.Peers[ctx.Key]
            if not peer or peer.Sequence~=cached.Sequence then M.Replies[ctx.Key]=nil;return false,"stale reply cache"end
            if os.time()-cached.Time>=1 then
                cached.Time=os.time()
                local targets=M.Driver:Apply(ctx,peer.State)
                if targets then cached.Targets=targets;ack(ctx,cached.Sequence,targets)end
            end
            return true
        end
        local state,reason=M.Session:Receive(ctx.Controller,message)
        if not state then return false,reason end
        if not ctx.IsLocal then
            local seq=M.Session.Peers[ctx.Key].Sequence
            -- Keep the request even if property application throws; retry must be able to finish it.
            local reply={Message=message,Sequence=seq,Time=os.time()}
            M.Replies[ctx.Key]=reply
            local targets=M.Driver:Apply(ctx,state)
            if targets then reply.Targets=targets;ack(ctx,seq,targets)end
        end
        log("accepted player="..tostring(ctx.PlayerId).." speed="..state.Speed.." air="..tostring(state.AirJump))
        return true
    end
    function M.ReceiveClient(component,message)
        P.AssertGameThread()
        if type(message)=="string" and #message<=160 and message:sub(1,10)=="!purplefx " then
            if not GonFishPurpleFX then return false end
            for _,c in ipairs(P.Contexts()) do
                if c.IsLocal and not c.IsAuthority and P.Same(P.Read(c.Controller,"MultiplayerChat_C"),component) then
                    GonFishPurpleFX(c,message);return true
                end
            end
            return false
        end
        local ctx=for_chat(component)
        if not ctx or not ctx.IsLocal or ctx.IsAuthority or M.IsHost or type(message)~="string" or #message>160 then return false end
        local _,legacy=message:match("^GFMPH1|(%x%x%x%x%x%x%x%x)|(%x%x%x%x%x%x%x%x)$")
        local _,older=message:match("^GFMPH2|(%x%x%x%x%x%x%x%x)|(%x%x%x%x%x%x%x%x)|0%.7$")
        if (legacy or older) and (legacy or older)==M.Challenge then
            M.Ready=false;M.Ack=nil;M.VersionMismatch=true;M.LastPacket=nil
            if not M.VersionWarning then
                M.VersionWarning=true;log("incompatible host build: both sides require 0.8")
                if GonFishModAPI and GonFishModAPI.SendLocalChatMessage then
                    GonFishModAPI.SendLocalChatMessage("GFM Coop","Host mod update required: install 0.8 on both sides",color)
                end
            end
            return false
        end
        local nonce,challenge=message:match("^GFMPH2|(%x%x%x%x%x%x%x%x)|(%x%x%x%x%x%x%x%x)|0%.8$")
        if nonce and challenge==M.Challenge then
            if not M.Ready or M.Nonce~=nonce then M.Sequence=0;M.Pending={};M.LastState=nil;M.LastPacket=nil end
            M.Nonce=nonce;M.Ready=true;log("host handshake received");return true
        end
        local repair_nonce,repair_seq,repair_reason=message:match("^GFMPR2|(%x%x%x%x%x%x%x%x)|(%d+)|(%a+)$")
        if repair_nonce then
            local probe=M.Probe
            if not probe or repair_nonce~=probe.Nonce or tonumber(repair_seq)~=probe.Sequence then return false end
            if repair_reason~="session"and repair_reason~="state"then return false end
            M.Probe=nil;M.Ack=nil;M.LastState=nil;M.LastPacket=nil;M.Pending={}
            if repair_reason=="session"then
                M.Ready=false;M.LastHello=nil;M.Attempts=0;M.Nonce=nil;generation=generation+1
                M.Challenge=hash(M.ContextKey..":session:"..generation..":"..os.time())
            end
            log("movement state repair requested; reason="..repair_reason)
            return true
        end
        local n,seq,speed,jump,crouch=message:match("^GFMPA2|(%x%x%x%x%x%x%x%x)|(%d+)|(%d+%.%d%d%d)|(%d+%.%d%d%d)|(%d+%.%d%d%d)$")
        seq,speed,jump,crouch=tonumber(seq),tonumber(speed),tonumber(jump),tonumber(crouch)
        if n~=M.Nonce or not seq or not speed or not jump or speed>20000 or jump>5000 or not crouch or crouch>20000 then return false end
        -- A repeated mode can have multiple pending sequences. Old ACKs cannot complete the newest request.
        if seq~=M.Sequence then return false end
        local probe=M.Probe
        local pending=M.Pending[seq] or (probe and probe.Sequence==seq and probe.Signature)
        if not pending or pending~=fingerprint(local_state())then return false end
        local previous=M.Ack
        M.Ack={Speed=speed,JumpZ=jump,Crouch=crouch,Signature=movement_signature(local_state())}
        M.LastAckAt=os.time();M.LastProbeAt=M.LastAckAt;M.Probe=nil
        M.LastPacket=nil
        if not M.HadAck then
            M.HadAck=true
            if GonFishModAPI and GonFishModAPI.SendLocalChatMessage then
                GonFishModAPI.SendLocalChatMessage("GFM Coop","Multiplayer sync connected",color)
            end
        end
        for k in pairs(M.Pending)do if k<=seq then M.Pending[k]=nil end end
        if PlayerMovement and PlayerMovement.Update and
            (not previous or previous.Speed~=speed or previous.JumpZ~=jump or previous.Crouch~=crouch) then
            PlayerMovement.Update()
        end
        log("server acknowledged sequence="..seq)
        return true
    end
    function M.LocalMovementOverride()
        if M.IsHost then return nil end
        -- Keep the previous confirmed mode during a transition, rather than predicting a new speed.
        return M.Ack or {Speed=0,JumpZ=0,Pending=true}
    end
    function M.RoomMaxWin()
        if not M.IsHost or not M.Ready then return false end
        if M.AllowRemoteMaxWin and M.Session then
            for _,peer in pairs(M.Session.Peers)do
                if P.Valid(peer.Controller)and peer.State.MaxWin then return true end
            end
        end
        return false
    end
    function M.BetSettings()
        return {MaxWin=M.RoomMaxWin()}
    end
    function M.BeforeMovement(pawn)
        if not(IsInGameThread and IsInGameThread())or M.InMovementBoundary then return end
        M.InMovementBoundary=true
        local ok,err=pcall(function()
            local ctx=M.ByPawn and M.ByPawn[P.Id(pawn)]
            if not ctx or not P.StillControls(ctx) then return end
            if ctx.IsLocal and PlayerMovement and PlayerMovement.Update then
                if PlayerMovement.SpeedEnabled or PlayerMovement.AirJumpEnabled or (M.Ack and M.Ack.Speed>0) then PlayerMovement.Update() end
            elseif ctx.IsAuthority and M.Session then
                local peer=M.Session.Peers[ctx.Key]
                if peer and (peer.State.Speed>0 or peer.State.AirJump) then M.Driver:Apply(ctx,peer.State) end
            end
        end)
        M.InMovementBoundary=false
        if not ok and M.LastMovementError~=tostring(err)then M.LastMovementError=tostring(err);log("movement boundary: "..M.LastMovementError)end
    end
    local speedHooks={}
    local nextHookAttempt=0
    local hooksReady=false
    local function bindCharacterSpeedChanges()
        if hooksReady or os.time()<nextHookAttempt then return end
        nextHookAttempt=os.time()+3
        hooksReady=true
        for _,name in ipairs({"MLTI_Speed","SVR SET SPEED","SVR_SetBunnyjumpSpeed"}) do
            if not speedHooks[name] then
                local path="/Game/ThirdPerson/Blueprints/BP_ThirdPersonCharacter.BP_ThirdPersonCharacter_C:"..name
                -- Blueprint hooks run after the original speed assignment.
                speedHooks[name]=pcall(RegisterHook,path,function(self) M.BeforeMovement(value(self)) end)
                if not speedHooks[name] then hooksReady=false end
            end
        end
    end
    function M.Tick()
        P.AssertGameThread()
        ChatFilter:Tick()
        local ctx=local_context()
        local world
        if ctx then
            world=P.Id(ctx.Pawn:GetWorld())
        elseif M.IsHost then
            -- A listen server continues running even while its player has no pawn.
            local here,owner=P.LocalWorld()
            world=P.Id(here)
            if world and world==M.WorldId and owner and owner:HasAuthority() then
                M.LocalController=owner
                ctx={IsAuthority=true}
            elseif not world then
                -- During possession transitions the host controller can briefly
                -- disappear too. A live authoritative peer still owns this world.
                for _,peer in ipairs(contexts()) do
                    if peer.IsAuthority and not peer.IsLocal and P.Id(peer.Pawn:GetWorld())==M.WorldId then
                        ctx,world={IsAuthority=true},M.WorldId
                        break
                    end
                end
            end
        end
        if not ctx then
            if M.ContextKey then M.Driver:Reset()end
            M.ContextKey=nil;M.Ready=false;M.Session=nil;M.Ack=nil;return
        end
        if not world then return end
        M.WorldId=world
        local key=ctx.IsAuthority and ("host:"..world) or (ctx.Key..":"..world..":"..tostring(P.Id(ctx.Pawn)))
        if key~=M.ContextKey then new_session(ctx,key)end
        bindCharacterSpeedChanges()
        local state=local_state();local signature=fingerprint(state)
        if M.IsHost then
            local active={}
            local present={}
            for _,peer in ipairs(contexts())do
                if peer.IsAuthority and not peer.IsLocal and P.Id(peer.Pawn:GetWorld())==world then
                    present[peer.Key]=true
                    local wanted=M.Session:StateFor(peer.Controller)
                    if wanted then
                        active[peer.Key]=true
                        local ok,err=pcall(M.Driver.Apply,M.Driver,peer,wanted)
                        if not ok and M.LastPeerError~=tostring(err)then M.LastPeerError=tostring(err);log("peer apply: "..M.LastPeerError)end
                    end
                end
            end
            M.Driver:Prune(active)
            for key,peer in pairs(M.Session.Peers)do if not P.Valid(peer.Controller)then M.Session.Peers[key]=nil end end
            for key in pairs(M.Replies)do if not present[key]then M.Replies[key]=nil;M.Hellos[key]=nil end end
            return
        end
        local now=os.time()
        if M.Ready and M.LastPacket and (M.Retries or 0)>=3 and now-(M.LastSent or now)>=2 then
            M.Ready=false;M.Pending={};M.LastState=nil;M.LastPacket=nil;M.LastAckAt=nil;M.HadAck=false;M.Nonce=nil
            M.Attempts=0;M.LastHello=nil;generation=generation+1
            M.Challenge=hash(key..":recover:"..generation..":"..now)
            log("host confirmation timed out; waiting for fresh synchronization")
        end
        if M.VersionMismatch then return end
        if not M.Ready then
            local now=os.time()
            if M.Attempts>=10 and M.LastHello and now-M.LastHello>=10 then M.Attempts=0 end
            if M.Attempts<10 and (not M.LastHello or now-M.LastHello>=2)then
                M.LastHello=now;M.Attempts=M.Attempts+1;send_server(ctx,"GFMPQ1|"..M.Challenge)
            end
            return
        end
        if signature~=M.LastState then
            M.Sequence=M.Sequence+1
            local packet=assert(Codec.Encode(M.Nonce,M.Sequence,state))
            M.Pending[M.Sequence]=signature
            M.LastState=signature
            M.Probe=nil
            M.LastPacket=packet;M.LastSent=os.time();M.Retries=0
            send_server(ctx,packet)
            for seq in pairs(M.Pending)do if seq<M.Sequence-16 then M.Pending[seq]=nil end end
        elseif M.LastPacket and os.time()-M.LastSent>=2 and (M.Retries or 0)<3 then
            M.LastSent=os.time();M.Retries=(M.Retries or 0)+1
            send_server(ctx,M.LastPacket)
        end
        local active=state.Speed>0 or state.AirJump or state.MaxWin
        if not M.LastPacket and active then
            if M.Probe then
                local elapsed=now-M.Probe.At
                if elapsed>=8 then
                    M.Probe=nil;M.Ready=false;M.Pending={};M.LastState=nil;M.LastPacket=nil
                    M.LastHello=nil;M.Attempts=0;M.Nonce=nil;generation=generation+1
                    M.Challenge=hash(key..":verify:"..generation..":"..now)
                    log("movement verification timed out; re-handshake requested")
                elseif elapsed>=4 and not M.Probe.Retried then
                    M.Probe.Retried=true
                    send_server(ctx,"GFMPV2|"..M.Probe.Nonce.."|"..M.Probe.Sequence)
                end
            elseif now-(M.LastProbeAt or now)>=15 then
                M.LastProbeAt=now
                M.Probe={Nonce=M.Nonce,Sequence=M.Sequence,Signature=signature,At=now}
                send_server(ctx,"GFMPV2|"..M.Nonce.."|"..M.Sequence)
            end
        end
    end
    local function hook(receiver)
        return function(self,_,body)
            local component=value(self);local message=text(body)
            if not message or not (message:match("^GFMP") or
                (receiver==M.ReceiveServer and (message:sub(1,10)=="!landmark " or message:sub(1,11)=="!boatspeed "
                    or message:sub(1,11)=="!spawnboat " or message:sub(1,8)=="!purple " or message:sub(1,8)=="!jebbuy "))
                or (receiver==M.ReceiveClient and message:sub(1,10)=="!purplefx ")) then return end
            local function run()
                local ok,err=pcall(receiver,component,message)
                if not ok then log("message rejected: "..tostring(err))end
            end
            if IsInGameThread and IsInGameThread()then run()else ExecuteInGameThread(run)end
        end
    end
    M.MovementBoundaryHooks=0
    for _,name in ipairs({"ServerMovePacked","ServerMove","ServerMoveDual","CanJumpInternal","Jump"})do
        local ok=pcall(RegisterHook,"/Script/Engine.Character:"..name,function(self)
            M.BeforeMovement(value(self))
        end)
        if ok then M.MovementBoundaryHooks=M.MovementBoundaryHooks+1 end
    end
    log("native movement boundaries registered="..M.MovementBoundaryHooks)
    RegisterHook(CHAT.."SR_Send Message",hook(M.ReceiveServer))
    RegisterHook(CHAT.."MC_Enter Text",hook(M.ReceiveClient))
    local function observe_message(self)
        local widget=value(self)
        local function run()ChatFilter:Observe(widget)end
        if IsInGameThread and IsInGameThread()then run()else ExecuteInGameThread(run)end
    end
    for _,name in ipairs({"ExecuteUbergraph_Message","ShowMessage","Message"})do
        pcall(RegisterHook,"/Game/MultiplayerChat/ChatWidgets/Message.Message_C:"..name,observe_message)
    end
    function M.NotifyStateChanged()
        M.VersionMismatch=false;M.VersionWarning=false;M.Probe=nil
        M.LastState=nil -- an explicit user action also requests a fresh confirmation
        local ok,err=pcall(M.Tick)
        if not ok and M.LastError~=tostring(err)then M.LastError=tostring(err);log("state change: "..M.LastError)end
    end
    LoopInGameThreadWithDelay(250,function()
        local ok,err=pcall(M.Tick)
        if not ok and M.LastError~=tostring(err)then M.LastError=tostring(err);log("tick: "..M.LastError)end
        return false
    end)
    log("v0.8 transport loaded; event-driven state channel")
    return M
end
