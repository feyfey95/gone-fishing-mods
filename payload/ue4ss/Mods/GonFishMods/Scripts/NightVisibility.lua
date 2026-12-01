local P=require("GonFishPlayers")
return function()
    local sky,world,base,applied
    LoopInGameThreadWithDelay(1000,function()
        local here=P.LocalWorld()
        if not P.Same(here,world) then
            if applied and P.Read(sky,"Night Brightness")==applied then sky["Night Brightness"]=base end
            world,sky,base,applied=here,nil,nil,nil
        end
        if not P.Valid(here) then return false end
        if not P.Valid(sky) then
            local name=here:GetFullName():lower()
            if name:find("/mainmenu",1,true) or name:find("/lobby",1,true) then return false end
            for _,s in ipairs(FindAllOf("Ultra_Dynamic_Sky_C") or {}) do
                if P.Valid(s) and P.Same(s:GetWorld(),here) then sky=s;break end
            end
            base,applied=nil,nil
        end
        local t,value=P.Read(sky,"Time Of Day"),P.Read(sky,"Night Brightness")
        if type(t)~="number" or type(value)~="number" then return false end
        local weight=0
        if t>=1800 then weight=math.min(1,(t-1800)/300)
        elseif t<700 then weight=math.min(1,(700-t)/200) end
        if not applied or math.abs(value-applied)>0.0001 then base=value end
        local target=base+weight*math.min(0.35,math.max(0.10,base*0.25))
        if math.abs(target-value)>0.0001 then sky["Night Brightness"]=target end
        applied=weight>0 and target or nil
        return false
    end)
end
