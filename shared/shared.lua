World = {}
function World.seconds(t)
    return t.hour*3600+t.minute*60+(t.second or 0)
end

function World.clock(seconds)
    local s=math.floor(seconds)%86400
    return {hour=s//3600,minute=s//60%60,second=s%60}
end

function World.date(d)
    return {day=d.day,month=d.month,year=d.year}
end

local days={31,28,31,30,31,30,31,31,30,31,30,31}
function World.advance(d,count)
    for i=1,count do
        local y=d.year
        local leap=y%4==0 and (y%100~=0 or y%400==0)
        local limit=d.month==2 and leap and 29 or days[d.month]
        d.day=d.day+1
        if d.day>limit then
            d.day=1
            d.month=d.month+1
            if d.month>12 then
                d.month=1
                d.year=y==2499 and 1898 or y+1
            end
        end
    end
end

function World.getters(get)
    exports('GetWorld',get)
    for _,key in ipairs({'time','date','weather'}) do
        exports('Get'..key:sub(1,1):upper()..key:sub(2),function() return get()[key] end)
    end
end

-- Both clients and the server project the same clock, calendar and blend from a snapshot.
function World.project(anchor,elapsed)
    local world={}
    for k,v in pairs(anchor) do world[k]=v end
    local days=0
    if anchor.time then
        local t=anchor.time
        local seconds=t.seconds+(t.frozen and 0 or elapsed*60/t.rate)
        days=math.floor(seconds/86400)
        local value=World.clock(seconds)
        value.seconds,value.rate=seconds%86400,t.rate
        value.frozen,value.override,value.mode=t.frozen,t.override,t.mode
        world.time=value
    end
    if anchor.date and days>0 and (anchor.date.mode=='game' or anchor.date.mode=='bucket') and not anchor.date.frozen then
        local date={}
        for k,v in pairs(anchor.date) do date[k]=v end
        World.advance(date,days)
        world.date=date
    end
    if anchor.weather then
        local w={}
        for k,v in pairs(anchor.weather) do w[k]=v end
        if w.remaining and not w.frozen then w.remaining=math.max(0,w.remaining-elapsed/1000) end
        if w.blendRemaining then w.blendRemaining=math.max(0,w.blendRemaining-elapsed/1000) end
        world.weather=w
    end
    world.stamp=anchor.stamp+elapsed
    return world
end
