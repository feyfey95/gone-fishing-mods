local source=assert(arg[1])
local keys,loops={},{}
local thread=false
Key={ZERO=0x30,NUM_ZERO=0x60}
ExecuteInGameThread=function(fn) thread=true;fn();thread=false end
RegisterKeyBind=function()error('brightness must use the shared KeyActions queue')end
LoopInGameThreadWithDelay=function(_,fn) loops[#loops+1]=fn;return #loops end
local messages={}
GonFishModAPI={SendLocalChatMessage=function(source,message)
 assert(source=="Lighting" and not message:find('[\128-\255]'),'chat transport requires ASCII')
 messages[#messages+1]=message
end,
-- KeyActions drains queued presses on a game-thread timer.
BindGameThreadKey=function(key,fn,mods)assert(mods==nil,'row 0 has no modifier');keys[key]=function()ExecuteInGameThread(fn)end end}
local realPrint=print;print=function()end
local function object(id)
 return {alive=true,IsValid=function(s)return s.alive end,GetAddress=function()return id end}
end
local class=object('class');StaticFindObject=function(path)assert(path=='/Script/Engine.PointLight');return class end
local root=object('root');local camera=object('camera');camera.RootComponent=root
function camera:GetCameraLocation()return {X=100,Y=200,Z=300}end
local light,lamp,created= nil,nil,0
local world=object('world');function camera:GetWorld()return world end
function world:SpawnActor(cls,location,rotation)
 assert(thread and cls==class and location.X==100 and rotation.Pitch==0)
 created=created+1; light=object('light'..created)
 light.parent=root
 function light:SetMobility(v)assert(v==2)end
 function light:SetIsReplicated(v)self.bReplicates=v end
 function light:SetCastShadows(v)self.CastShadows=v end
 function light:SetLightFalloffExponent(v)self.LightFalloffExponent=v end
 function light:SetAttenuationRadius(v)self.AttenuationRadius=v end
 function light:SetIntensity(v)self.Intensity=v end
 function light:SetVisibility(v,_)self.bVisible=v end
 function light:GetAttachParent()return self.parent end
 light.position={X=0,Y=0,Z=0}
 function light:K2_GetComponentLocation()return self.position end
 function light:K2_SetWorldLocation(p,sweep,_,teleport)assert(not sweep and teleport);self.position=p end
 function light:K2_DestroyComponent(owner)assert(owner==camera);self.alive=false end
 lamp=object('lamp'..created);lamp.LightComponent=light
 function lamp:SetReplicates(v)self.bReplicates=v end
 function lamp:SetActorHiddenInGame(v)assert(v==false)end
 function lamp:SetActorEnableCollision(v)assert(v==false)end
 function lamp:K2_DestroyActor()self.alive=false;self.LightComponent.alive=false end
 return lamp
end
local controller=object('controller');controller.PlayerCameraManager=camera
function controller:IsLocalController()return true end
local remote=object('remote');function remote:IsLocalController()return false end
local searches=0
FindAllOf=function(cls)
 assert(thread)
 if cls=='PlayerController'then searches=searches+1;return {remote,controller}end
 error('Must not read GameEngine gamma or world lighting: '..cls)
end
assert(loadfile(source))()({enabled=true})
assert(keys[Key.ZERO] and not keys[Key.NUM_ZERO])
assert(created==0,'OFF must not add lights')
keys[Key.ZERO]()
assert(created==1 and light.Intensity>0,'No local illumination: gamma alone cannot light black surfaces')
assert(light.Intensity==12 and light.AttenuationRadius==6000,'Fill must match the former cave-tested strong mode')
assert(light.bReplicates==false and light.CastShadows==false)
assert(light.position.X==100 and light.position.Z==300,'light must use final camera POV')
local nearPower=light.Intensity;keys[Key.ZERO]()
assert(created==1 and light.Intensity>nearPower,'must reuse same light for high mode')
assert(light.Intensity==24 and light.AttenuationRadius==9000,'Strong fill must increase power and surrounding radius')
keys[Key.ZERO]();assert(not light.alive,'OFF must destroy transient light')
assert(messages[1]:match('^Fill ')and messages[2]:match('^Strong fill ')and messages[3]:match('^OFF '),'status labels wrong')
local lastSearch=searches;for i=1,10 do ExecuteInGameThread(loops[1])end
assert(searches==lastSearch,'OFF must not scan')
keys[Key.ZERO]();assert(created==2)
-- Camera destroyed on world transition: stale component cleaned, one replacement.
camera.alive=false
ExecuteInGameThread(loops[1]);assert(not light.alive)
camera.alive=true
ExecuteInGameThread(loops[1]);assert(created==3 and light.alive)
realPrint('Local fill light: no gamma, row 0, OFF/near/high, one unreplicated camera-position lamp, cleanup and world transition PASS')
