local core=exports['ewe-core']
local anchor,received,offset,sent
local held,applied,clockActive

local function project(anchor,received)
    if not anchor then return {} end
    local now=GetGameTimer()
    local elapsed=offset and now+offset-anchor.stamp or now-received
    elapsed=math.max(0,((elapsed+0x80000000)&0xffffffff)-0x80000000)
    return World.project(anchor,elapsed)
end

local function globalWorld()
    return project(anchor,received)
end

local bucket,bucketReceived
exports('GetGlobalWorld',globalWorld)
local function effective()
    local world=globalWorld()
    if bucket then
        local localWorld=project(bucket,bucketReceived)
        for _,field in ipairs({'time','date','weather'}) do
            if localWorld[field] then world[field]=localWorld[field] end
        end
    end
    return world
end
World.getters(effective)

local function update(force)
    local world=effective()
    local t,d,w=world.time,world.date,world.weather
    if held and not (t and t.frozen) then core:UnfreezeTime() held=nil end
    if clockActive and not t then core:ClearTimeOverride() end
    clockActive=t~=nil
    if t then
        if t.frozen then
            if force or not held then core:FreezeTime(t.hour,t.minute,t.second) held=true end
        else core:SetTime(t.hour,t.minute,t.second) end
    end
    if d then
        local day,month,year=core:GetDate()
        if d.day~=day or d.month~=month or d.year~=year then core:SetDate(d.day,d.month,d.year) end
    end
    if w then
        if w.blendRemaining and w.blendRemaining>0 then
            core:SetWeatherBlend(w.from,w.current,1-w.blendRemaining/w.duration)
            applied='blending'
        elseif force or applied~=w.current then
            if w.frozen then core:FreezeWeather(w.current) else core:SetWeather(w.current,0) end
            applied=w.current
        end
    elseif applied then core:UnfreezeWeather() applied=nil end
end

local function setAnchor(value)
    -- A state bag sent before spawn can arrive after the fresher session packet.
    if value and anchor and ((value.stamp-anchor.stamp)&0xffffffff)>0x7fffffff then return end
    anchor,received=value,GetGameTimer()
end

local function receive(value)
    setAnchor(value)
    update(true)
    TriggerEvent('ewe:weathersync:updated',effective())
end

-- Disabled sources have no server anchor to return to after leaving a bucket.
local previous={}
local function setBucket(value,force)
    if not bucket and not value and not force then return end
    local native=core:GetWorld()
    for _,field in ipairs({'time','date','weather'}) do
        if value and value[field] and not (anchor and anchor[field]) and not previous[field] then
            previous[field]=native
        end
    end
    bucket,bucketReceived=value or nil,GetGameTimer()
    update(true)
    for field,saved in pairs(previous) do
        if not (bucket and bucket[field]) then
            previous[field]=nil
            if not (anchor and anchor[field]) then
                if field=='date' then core:SetDate(saved.day,saved.month,saved.year)
                elseif field=='time' then core:SetTime(saved.hour,saved.minute,saved.second)
                elseif saved.weather then core:SetWeather(saved.weather,0) end
            end
        end
    end
    TriggerEvent('ewe:weathersync:updated',effective())
end
AddEventHandler('ewe:world:applied',function(field)
    if bucket and bucket[field] and previous[field] then
        previous[field]=core:GetWorld()
        update(true)
    end
end)
local lastSequence=0
RegisterNetEvent('ewe:weathersync:bucket',function(value,sequence)
    if source~=65535 or sequence<=lastSequence then return end
    lastSequence=sequence
    setBucket(value)
end)

AddEventHandler('ewe:world:spawn',function(world)
    -- Replace both anchors before applying anything or releasing the loading screen.
    setAnchor(world.shared or GlobalState.EweWorldState)
    if world.sequence>lastSequence then
        lastSequence=world.sequence
        setBucket(world.preset,true)
    else
        update(true)
    end
end)

AddStateBagChangeHandler('EweWorldState','global',function(_,_,value) receive(value) end)

local function calibrate()
    if sent and ((GetGameTimer()-sent)&0xffffffff)<1000 then return end
    sent=GetGameTimer()
    TriggerServerEvent('ewe:weathersync:clock')
end
RegisterNetEvent('ewe:weathersync:clock',function(server)
    if source~=65535 or not sent then return end
    local now=GetGameTimer()
    offset=server-now+(((now-sent)&0xffffffff)//2)
    sent=nil
    update(false)
    TriggerEvent('ewe:weathersync:updated',effective())
end)
AddEventHandler('ewe:player:ready',calibrate)
CreateThread(function()
    receive(GlobalState.EweWorldState)
    while true do
        calibrate()
        Wait(3000)
        if not sent then Wait(57000) end
    end
end)
CreateThread(function()
    while true do
        Wait(100)
        if anchor or bucket then update(false) end
    end
end)
AddEventHandler('onClientResourceStop',function(name)
    if name==GetCurrentResourceName() and GetResourceState('ewe-core')=='started' then
        setBucket(nil)
        receive(nil)
    end
end)
