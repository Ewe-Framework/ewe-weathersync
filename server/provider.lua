local location=Config.Location
local id=('%s,%s'):format(location.latitude,location.longitude)
local key='openmeteo'
local cache
local raw=GetResourceKvpString(key)
if raw then
    local ok,data=pcall(json.decode,raw)
    if ok and type(data)=='table' and data.location==id and type(data.at)=='number'
        and type(data.weather)=='string' then cache=data end
end

local function map(code)
    if code==0 then return 'CLEAR' end
    if code==1 or code==2 then return 'CLOUDS' end
    if code==3 then return 'OVERCAST' end
    if code==45 or code==48 then return 'FOGGY' end
    if code==95 or code==96 or code==99 then return 'THUNDER' end
    if code==71 or code==77 or code==85 then return 'SNOWLIGHT' end
    if code==73 or code==75 or code==86 then return 'SNOW' end
    if (code>=51 and code<=67) or (code>=80 and code<=82) then return 'RAIN' end
end

local function parse(body)
    local current=json.decode(body).current
    for _,field in ipairs({'weather_code','temperature_2m','wind_speed_10m','wind_direction_10m','precipitation'}) do
        if type(current[field])~='number' then return end
    end
    local name=map(current.weather_code)
    if not name then return end
    return {location=id,at=os.time(),weather=name,temperature=current.temperature_2m,
        windSpeed=current.wind_speed_10m,windDirection=current.wind_direction_10m,
        precipitation=current.precipitation,code=current.weather_code}
end

function LiveWeather()
    return cache
end

function StartWeatherFeed(changed)
    local apiKey=GetConvar('ewe_openmeteo_key','')
    local host=apiKey=='' and 'api' or 'customer-api'
    local url=('https://%s.open-meteo.com/v1/forecast?latitude=%s&longitude=%s'):format(
        host,location.latitude,location.longitude)
        ..'&current=weather_code,temperature_2m,wind_speed_10m,wind_direction_10m,precipitation'
    if apiKey~='' then url=url..'&apikey='..apiKey end
    local interval=location.refreshMinutes*60
    local function poll()
        PerformHttpRequest(url,function(status,body)
            local ok,data=pcall(parse,body)
            if status==200 and ok and data then
                cache=data
                SetResourceKvp(key,json.encode(cache))
                SetTimeout(interval*1000,poll)
                changed()
            else
                print(('Open-Meteo unavailable (HTTP %s). Retaining last conditions.'):format(status))
                SetTimeout(location.retryMinutes*60000,poll)
            end
        end,'GET')
    end
    local delay=cache and math.min(interval,math.max(0,cache.at+interval-os.time())) or 0
    SetTimeout(delay*1000,poll)
end
