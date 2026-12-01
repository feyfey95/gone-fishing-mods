-- Transient local scene illumination. Does not alter display gamma, world lights or saves.
return function(config)
    local mode, light, camera, controller, lamp = 1
    local labels={"OFF","Fill","Strong fill"}
    local powers={0,12,24}
    local radii={0,6000,9000}
    local function valid(o)
        local ok,v=pcall(function()return o and o:IsValid()end)
        return ok and v==true
    end
    local function read(o,k)
        local ok,v=pcall(function()return o[k]end);if ok then return v end
    end
    local function same(a,b)
        if not valid(a)or not valid(b)then return false end
        local ok,equal=pcall(function()return a:GetAddress()==b:GetAddress()end)
        return ok and equal
    end
    local function log(s)print("[LocalBrightness] "..s.."\n")end
    local function notify(s)
        log(s)
        if GonFishModAPI.SendLocalChatMessage then
            pcall(GonFishModAPI.SendLocalChatMessage,"Lighting",s,{R=.4,G=.9,B=.7,A=1})
        end
    end
    local function remove()
        if valid(light)then
            pcall(function()light:SetIntensity(0)end)
            pcall(function()light:SetVisibility(false,false)end)
        end
        if valid(lamp)then pcall(function()lamp:K2_DestroyActor()end)end
        light,camera,controller,lamp=nil,nil,nil,nil
    end
    local function resolve()
        if valid(controller)and same(read(controller,"PlayerCameraManager"),camera)then return camera end
        for _,pc in ipairs(FindAllOf("PlayerController")or{})do
            local ok,isLocal=pcall(function()return pc:IsLocalController()end)
            local cam=read(pc,"PlayerCameraManager")
            if ok and isLocal and valid(cam)and valid(read(cam,"RootComponent"))then
                controller,camera=pc,cam;return cam
            end
        end
    end
    local function position()
        local target=camera:GetCameraLocation()
        local actual=light:K2_GetComponentLocation()
        local dx,dy,dz=target.X-actual.X,target.Y-actual.Y,target.Z-actual.Z
        if dx*dx+dy*dy+dz*dz>1 then light:K2_SetWorldLocation(target,false,{},true)end
    end
    local function apply(nextMode)
        if nextMode==1 then remove();return true end
        if valid(light)and (not valid(camera)or not valid(controller)
            or not same(read(controller,"PlayerCameraManager"),camera))then remove()end
        if not valid(light)then
            if not resolve()then return false,"Waiting for local camera"end
            local class=StaticFindObject("/Script/Engine.PointLight")
            if not valid(class)then return false,"PointLight unavailable"end
            lamp=camera:GetWorld():SpawnActor(class,camera:GetCameraLocation(),{Pitch=0,Yaw=0,Roll=0})
            if not valid(lamp)then return false,"SpawnActor returned invalid local lamp"end
            lamp:SetReplicates(false)
            lamp:SetActorHiddenInGame(false)
            lamp:SetActorEnableCollision(false)
            light=read(lamp,"LightComponent")or read(lamp,"PointLightComponent")
            if not valid(light)then remove();return false,"Local lamp has no light component"end
            light:SetMobility(2)
            light:SetIsReplicated(false)
            light:SetCastShadows(false)
            light.bUseInverseSquaredFalloff=false
            light.IntensityUnits=0
            light:SetLightFalloffExponent(2)
            log("created local PointLight; camera hidden="..tostring(read(camera,"bHidden")).."; lamp hidden="..tostring(read(lamp,"bHidden")))
        end
        light:SetAttenuationRadius(radii[nextMode])
        light:SetIntensity(powers[nextMode])
        light:SetVisibility(true,false)
        position()
        if read(lamp,"bReplicates")~=false or read(light,"bReplicates")~=false or read(light,"bUseInverseSquaredFalloff")~=false
            or math.abs((read(light,"Intensity")or -1)-powers[nextMode])>.001
            or math.abs((read(light,"AttenuationRadius")or -1)-radii[nextMode])>.1 then
            remove();return false,"Light property readback mismatch"
        end
        return true
    end
    local function safeApply(nextMode)
        local ok,result,err=pcall(apply,nextMode)
        if not ok then remove();return false,tostring(result)end
        return result,err
    end
    -- Shared KeyActions queue: the input callback only enqueues; this runs on the game-thread timer.
    GonFishModAPI.BindGameThreadKey(Key.ZERO,function()
        local nextMode=mode%3+1
        local ok,err=safeApply(nextMode)
        if not ok then mode=1;remove();notify("Not enabled: "..tostring(err));return end
        mode=nextMode
        notify(labels[mode]..string.format(" (local light %.1f / %.0f cm)",powers[mode],radii[mode]))
    end)
    -- Match the final camera POV, including menu/third-person view targets.
    -- Cached objects only; no enumeration when OFF or on each movement update.
    local failures=0
    LoopInGameThreadWithDelay(100,function()
        if mode==1 then return end
        if valid(light)and valid(controller)and same(read(controller,"PlayerCameraManager"),camera)then
            local ok,err=pcall(position)
            if not ok then mode=1;remove();notify("Lighting disabled: "..tostring(err))end
            return
        end
        local ok,err=safeApply(mode)
        if ok then failures=0;return end
        failures=failures+1
        if failures>=100 then mode=1;remove();notify("Camera unavailable, lighting OFF: "..tostring(err))end
    end)
    log("ready: number-row 0; OFF / local fill / strong fill; gamma unchanged")
end
