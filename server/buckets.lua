local core=exports['ewe-core']
local buckets,delivered={},{}

-- Session confirmations and preset events share an ordering sequence.
local sequence=0
local function nextSequence()
    sequence=sequence+1
    return sequence
end

local fields={'time','date','weather'}
local function validate(data)
    if type(data)~='table' then return end
    for key in pairs(data) do
        if key~='time' and key~='date' and key~='weather' and key~='freeze' then return end
    end
    local freeze=data.freeze
    if freeze==nil then freeze={} end
    if type(freeze)~='table' then return end
    for key,flag in pairs(freeze) do
        if key~='time' and key~='date' and key~='weather' then return end
        if type(flag)~='boolean' then return end
    end

    local result={}
    if data.time~=nil then
        local t=data.time
        if type(t)~='table' or not core:IsValidTime(t.hour,t.minute,t.second or 0) then return end
        result.time=World.clock(World.seconds(t))
        result.time.seconds=World.seconds(t)
        result.time.rate=Config.Modes.time=='realtime' and 60000 or Config.Clock.millisecondsPerMinute
    end
    if data.date~=nil then
        local d=data.date
        if type(d)~='table' or not core:IsValidDate(d.day,d.month,d.year) then return end
        result.date=World.date(d)
    end
    if data.weather~=nil then
        if not core:IsValidWeather(data.weather) then return end
        result.weather=freeze.weather==false and World.cycle(data.weather) or {current=data.weather}
    end
    if not next(result) then return end
    for key,value in pairs(result) do
        value.mode,value.frozen,value.override='bucket',freeze[key]~=false,true
    end
    result.stamp=GetGameTimer()
    return result
end

local function snapshot(entry)
    local elapsed=(GetGameTimer()-entry.world.stamp)&0xffffffff
    local world=World.project(entry.world,elapsed)
    local w=world.weather
    if w and w.remaining==0 then
        local nextWeather=World.cycle(w.next)
        nextWeather.mode,nextWeather.frozen,nextWeather.override='bucket',false,true
        nextWeather.from=w.current
        nextWeather.duration=Config.Weather.transitionSeconds
        nextWeather.blendRemaining=nextWeather.duration
        world.weather=nextWeather
        entry.world=world
        entry.changed=true
    elseif elapsed>=30000 then
        entry.world=world
    end
    return world
end

local function refresh(src,force)
    local entry=buckets[GetPlayerRoutingBucket(src)]
    if force or delivered[src]~=entry or (entry and entry.changed) then
        delivered[src]=entry
        TriggerClientEvent('ewe:weathersync:bucket',src,entry and snapshot(entry) or false,nextSequence())
    end
end

local function scan()
    if not next(buckets) and not next(delivered) then return end
    for _,entry in pairs(buckets) do
        local world=entry.world
        local elapsed=(GetGameTimer()-world.stamp)&0xffffffff
        local remaining=world.weather and world.weather.remaining
        if elapsed>=30000 or (remaining and elapsed>=remaining*1000) then snapshot(entry) end
    end
    for _,id in ipairs(GetPlayers()) do refresh(tonumber(id)) end
    for _,entry in pairs(buckets) do entry.changed=nil end
end

exports('SetBucketWorld',function(bucket,data)
    if type(bucket)~='number' or not math.tointeger(bucket) or bucket<0 or bucket>2147483647 then return false end
    local owner=GetInvokingResource()
    if not owner or (buckets[bucket] and buckets[bucket].owner~=owner) then return false end
    local world=validate(data)
    if not world then return false end
    buckets[bucket]={owner=owner,world=world}
    scan()
    return true
end)

exports('ClearBucketWorld',function(bucket)
    local entry=buckets[bucket]
    if not entry or entry.owner~=GetInvokingResource() then return false end
    buckets[bucket]=nil
    scan()
    return true
end)

exports('GetBucketWorld',function(bucket)
    local world=exports['ewe-weathersync']:GetWorld()
    local entry=buckets[bucket]
    if entry then
        local preset=snapshot(entry)
        for _,field in ipairs(fields) do
            if preset[field] then world[field]=preset[field] end
        end
    end
    return world
end)

-- Date-only presets follow the shared clock, including its freezes and speed.
AddEventHandler('ewe:weathersync:midnight',function(days)
    for _,entry in pairs(buckets) do
        local world=entry.world
        if not world.time and world.date and not world.date.frozen then
            World.advance(world.date,days)
            entry.changed=true
        end
    end
end)

AddEventHandler('onResourceStop',function(name)
    for bucket,entry in pairs(buckets) do
        if entry.owner==name then buckets[bucket]=nil end
    end
    scan()
end)
AddEventHandler('playerDropped',function() delivered[source]=nil end)
-- Use the destination chosen by core, even if routing natives still report the selector.
AddEventHandler('ewe:world:prepareSpawn',function(src,destination,attach)
    local shared=exports['ewe-weathersync']:GetWorld()
    local entry=buckets[destination]
    delivered[src]=entry
    attach({shared=shared.stamp and shared or GlobalState.EweWorldState,
        preset=entry and snapshot(entry) or false,sequence=nextSequence()})
end)
AddEventHandler('ewe:weathersync:calibrating',function(src) refresh(src,true) end)

-- Native bucket changes made by other resources can happen without an EWE event.
CreateThread(function()
    while true do Wait(500) scan() end
end)
