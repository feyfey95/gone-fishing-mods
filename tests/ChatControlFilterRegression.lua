local dir=assert(arg[1]);package.path=dir.."/?.lua;"..package.path
local Filter=require("ChatControlFilter")
local P={Valid=function(o)return type(o)=="table" and o.valid~=false end,Read=function(o,k)return o and o[k]end,Id=function(o)return tostring(o)end}
local filter=Filter.New(P,require("MultiplayerProtocol"))
local wire="GFMP1|25c800f0|4|5|0|1|5|1"
assert(filter:Wire(wire) and filter:Wire("GFM Coop: "..wire) and filter:Wire("<x>GFM Coop:</> "..wire))
for _,v in ipairs({"GFMP2|25c800f0|4|5|0|1|5|1","GFMPH2|25c800f0|12345678|0.7","GFMPA2|25c800f0|2|1500.000|420.000|750.000"})do assert(filter:Wire("GFM Coop: "..v))end
assert(not filter:Wire("hello "..wire) and not filter:Wire("GFM Coop: ordinary chat"))
for _,wire in ipairs({"GFMPV2|25c800f0|7","GFMPR2|25c800f0|7|state","GFMPR2|25c800f0|7|session","GFMPH2|25c800f0|12345678|0.8"})do
 assert(filter:Wire(wire) and filter:Wire("GFM Coop: "..wire))
end
assert(not filter:Wire("GFMPR2|25c800f0|7|arbitrary"))
assert(filter:Wire("GFM Coop: !purplefx 5 2 fly -209 3 80 -1.0000 0.0000 0.0000"))
assert(filter:Wire("GFM Coop: !purplefx 5 2 fly -209 3 80 -1.0000 0.0000 0.0000 450"))
assert(filter:Wire("!purple 12") and not filter:Wire("!purple is my favorite"))
local function widget(text,getter)
 local b={Text=text};if getter then b.Text=nil;b.GetText=function()return {ToString=function()return text end}end end
 local w={MessageText=b,collapsed=0,SetVisibility=function(self,state)assert(state==1);self.collapsed=self.collapsed+1 end}
 return w,b
end
local w,b=widget(nil);filter:Observe(w);assert(w.collapsed==0)
b.Text=wire;filter:Tick();assert(w.collapsed==1)
local w2=widget("GFM Coop: "..wire,true);filter:Observe(w2);assert(w2.collapsed==1)
local normal=widget("hello friends");filter:Observe(normal);assert(normal.collapsed==0)
for i=1,100 do filter:Observe(widget(nil))end
assert(filter.Count<=64);for i=1,8 do filter:Tick()end;assert(filter.Count==0)
print("raw/formatted/rich text, deferred Text/GetText and bounded retries PASS; ordinary chat unchanged")
