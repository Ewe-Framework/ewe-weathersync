local core=exports['ewe-core']
local modes,clock,weather=Config.Modes,Config.Clock,Config.Weather
local fields={'time','date','weather'}
local function validDate(d) return core:IsValidDate(d.day,d.month,d.year) end
for _,field in ipairs(fields) do
    local mode=modes[field]
    assert(mode=='game' or mode=='realtime' or mode=='disabled','Invalid mode for '..field)
end
assert(core:IsValidTime(clock.hour,clock.minute,0) and clock.millisecondsPerMinute>0)
assert(validDate(Config.Date) and core:IsValidWeather(weather.initial))
assert(weather.minMinutes>0 and weather.maxMinutes>=weather.minMinutes and weather.transitionSeconds>=0)
assert(Config.Location.refreshMinutes>0 and Config.Location.retryMinutes>0)
for name,choices in pairs(weather.transitions) do
    assert(core:IsValidWeather(name) and next(choices))
    for choice,weight in pairs(choices) do assert(core:IsValidWeather(choice) and weight>0) end
end

function World.cycle(name)
    local choices=weather.transitions[name] or {CLEAR=1}
    local sum=0
    for _,weight in pairs(choices) do sum=sum+weight end
    local roll=math.random()*sum
    local result={current=name,remaining=math.random(weather.minMinutes*60,weather.maxMinutes*60)}
    for choice,weight in pairs(choices) do
        roll=roll-weight
        if roll<=0 then result.next=choice break end
    end
    return result
end

local key='world-v1'
local ok,saved=pcall(json.decode,GetResourceKvpString(key) or '{}')
if not ok or type(saved)~='table' then saved={} end
local state={time={seconds=World.seconds(clock)},date=World.date(Config.Date),weather=World.cycle(weather.initial)}
for _,field in ipairs(fields) do
    local old=saved[field]
    if type(old)=='table' and old.mode==modes[field] and old.mode~='disabled' then
        state[field]=old
    end
    state[field].mode=modes[field]
end
local t,d,w=state.time,state.date,state.weather
local rate=clock.millisecondsPerMinute
local stamp=GetGameTimer()
local lastWall,localTime
local ready=false
local function live()
    if modes.weather=='realtime' then return LiveWeather() end
end

local function transition(target,duration)
    if target==w.current then return end
    w.from,w.current=w.current,target
    w.duration,w.blendRemaining=duration,duration
end

local function setCycle(name)
    local new=World.cycle(name)
    w.next,w.remaining=new.next,new.remaining
end

local function advance()
    local now,wall=GetGameTimer(),os.time()
    local elapsed=(now-stamp)&0xffffffff
    stamp=now
    local changed=false
    if (t.mode=='realtime' or d.mode=='realtime') and wall~=lastWall then
        localTime=exports['ewe-weathersync']:LocalCalendar(Config.Location.timezone,wall)
    end
    local seconds=elapsed/1000
    local step=t.mode=='realtime' and seconds or elapsed*60/rate
    local before=t.value or t.seconds
    local days=0
    if t.mode=='realtime' then
        local nextSeconds=World.seconds(localTime)
        if lastWall and nextSeconds~=(t.seconds+wall-lastWall)%86400 then changed=true end
        if nextSeconds<t.seconds and lastWall then days=1 end
        t.seconds=nextSeconds
    else
        days=math.floor((t.seconds+step)/86400)
        t.seconds=(t.seconds+step)%86400
    end
    lastWall=wall
    if t.frozen then days=0
    elseif t.value then
        days=math.floor((before+step)/86400)
        t.value=(before+step)%86400
    end
    if days>0 then TriggerEvent('ewe:weathersync:midnight',days) end
    if d.mode=='realtime' then
        if d.day~=localTime.day or d.month~=localTime.month or d.year~=localTime.year then changed=true end
        d.day,d.month,d.year=localTime.day,localTime.month,localTime.year
    elseif d.mode=='game' and days>0 then
        World.advance(d,days)
        if d.value and not d.frozen then World.advance(d.value,days) end
        changed=true
    end

    if w.blendRemaining then
        w.blendRemaining=w.blendRemaining-seconds
        if w.blendRemaining<=0 then w.from,w.duration,w.blendRemaining=nil,nil,nil end
    end
    if not w.frozen and w.mode=='game' then
        w.remaining=w.remaining-seconds
        if w.remaining<=0 then
            transition(w.next,weather.transitionSeconds)
            setCycle(w.current)
            w.override=nil
            changed=true
        end
    elseif w.mode=='realtime' and not w.override then
        local feed=live()
        local target=feed and feed.weather or weather.initial
        if target~=w.current then transition(target,weather.transitionSeconds) changed=true end
    end
    return changed
end

local function snapshot()
    local result={stamp=stamp}
    if t.mode~='disabled' then
        local value=t.value or t.seconds
        local time=World.clock(value)
        time.seconds=value
        time.rate=t.mode=='game' and rate or 60000
        time.mode,time.override,time.frozen=t.mode,t.value~=nil,t.frozen or false
        time.revision=t.revision
        result.time=time
    end
    if d.mode~='disabled' then
        local date=World.date(d.value or d)
        date.mode,date.override,date.frozen=d.mode,d.value~=nil,d.frozen or false
        date.revision=d.revision
        result.date=date
    end
    if w.mode~='disabled' then
        local current={current=w.current,mode=w.mode,override=w.override or false,frozen=w.frozen or false,
            from=w.from,duration=w.duration,blendRemaining=w.blendRemaining}
        if w.mode=='game' then current.next,current.remaining=w.next,w.remaining end
        current.revision=w.revision
        result.weather=current
        local feed=live()
        if feed then
            result.temperature,result.precipitation=feed.temperature,feed.precipitation
            result.windSpeed,result.windDirection=feed.windSpeed,feed.windDirection
            result.observedAt,result.weatherCode=feed.at,feed.code
        end
    end
    return result
end

local lastPublish
local function publish()
    lastPublish=stamp
    local world=snapshot()
    SetResourceKvp(key,json.encode(state))
    GlobalState.EweWorldState=world
    TriggerEvent('ewe:weathersync:updated',world)
end

local function tick()
    if advance() or not lastPublish or ((stamp-lastPublish)&0xffffffff)>=30000 then publish() end
end

World.getters(function()
    if not ready then return {} end
    tick()
    return snapshot()
end)

local function control(field,action,data)
    local item=state[field]
    if not item or item.mode=='disabled' or type(data)~='table' then return false end
    if action=='set' then
        if field=='time' then
            if not core:IsValidTime(data.hour,data.minute,data.second or 0) then return false end
            t.value=World.seconds(data)
        elseif field=='date' then
            if not validDate(data) then return false end
            d.value=World.date(data)
        else
            local duration=data.seconds or weather.transitionSeconds
            if not core:IsValidWeather(data.weather) or type(duration)~='number'
                or not (duration>=0 and duration<=300) then return false end
            transition(data.weather,w.frozen and 0 or duration)
            if w.mode=='game' then setCycle(w.current) end
            w.override=true
        end
    elseif action=='freeze' then
        if item.frozen then return true end
        if field=='time' then t.value=t.value or t.seconds
        elseif field=='date' then d.value=d.value or World.date(d)
        else
            w.override=true
            w.from,w.duration,w.blendRemaining=nil,nil,nil
        end
        item.frozen=true
    elseif action=='reset' or action=='release' then
        if action=='release' and not item.frozen then return true end
        item.frozen=nil
        if action=='release' and item.mode=='game' then
            -- Commit the held value, including edits made during the freeze.
            if field=='time' then t.seconds=t.value
            elseif field=='date' then d.day,d.month,d.year=d.value.day,d.value.month,d.value.year
            else w.override=nil end
            item.value=nil
        else
            item.value=nil
            if field=='weather' then
                w.override=nil
                local feed=live()
                transition(feed and feed.weather or weather.initial,weather.transitionSeconds)
                if w.mode=='game' then setCycle(w.current) end
            end
        end
    else return false end
    item.revision=(item.revision or 0)+1
    return true
end

local function apply(field,action,data)
    if not ready then return false end
    tick()
    if not control(field,action,data) then return false end
    publish()
    return true
end
exports('Control',apply)

-- Local requests from trusted server resources. Disabled fields retain core delivery.
local function intercept(field,data)
    if apply(field,'set',data) then CancelEvent() end
end
AddEventHandler('ewe:world:setTime',function(h,m) intercept('time',{hour=h,minute=m}) end)
AddEventHandler('ewe:world:setDate',function(day,month,year) intercept('date',{day=day,month=month,year=year}) end)
AddEventHandler('ewe:world:setWeather',function(name,duration) intercept('weather',{weather=name,seconds=duration}) end)

-- A client only needs the difference between its monotonic timer and ours.
local requests={}
RegisterNetEvent('ewe:weathersync:clock',function()
    local src,now=source,GetGameTimer()
    if requests[src] and ((now-requests[src])&0xffffffff)<1000 then return end
    requests[src]=now
    TriggerEvent('ewe:weathersync:calibrating',src)
    TriggerClientEvent('ewe:weathersync:clock',src,now)
end)
AddEventHandler('playerDropped',function() requests[source]=nil end)

CreateThread(function()
    Wait(0)
    advance()
    local locks=GlobalState.EweWorldOverrides or {}
    for _,field in ipairs(fields) do
        local lock=locks[field]
        if lock and lock.frozen and not lock.managed then
            control(field,'freeze',{})
            control(field,'set',field=='weather' and {weather=lock.type} or lock)
        end
    end
    ready=true
    publish()
    if w.mode=='realtime' then StartWeatherFeed(function() advance() publish() end) end
    while true do Wait(500) tick() end
end)
AddEventHandler('onResourceStop',function(name)
    if name~=GetCurrentResourceName() then return end
    if ready then
        -- The timezone export may already be unavailable while scripts shut down.
        SetResourceKvp(key,json.encode(state))
    end
    GlobalState.EweWorldState=nil
end)
