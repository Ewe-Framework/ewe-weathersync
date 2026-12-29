-- DO NOT REMOVE
Config = Config or {}

-- World Settings
-- Choose a source for each setting independently.
-- 'game'     uses the clock, calendar and weather cycle below.
-- 'realtime' uses the local time zone or the weather at the configured coordinates.
-- 'disabled' lets another resource control that setting.
Config.Modes = {
    time    = 'game',
    date    = 'game',
    weather = 'game',
}

-- Game Clock
-- Starting time uses the 24-hour clock. Saved settings can resume after a restart.
Config.Clock = {
    hour   = 8, -- 0 to 23
    minute = 0, -- 0 to 59
    millisecondsPerMinute = 2000, -- 2000 makes one game minute last two real seconds
}

-- Game Calendar
Config.Date = {
    day   = 1,
    month = 1,
    year  = 2026, -- 1898 to 2499
}

-- Real-World Location
-- The time zone controls the clock and date. Coordinates control live weather.
-- Change all three when moving to a different region.
Config.Location = {
    latitude  = -36.8485, -- Auckland, New Zealand
    longitude = 174.7633,
    timezone  = 'Pacific/Auckland', -- IANA time zone, e.g. 'Australia/Sydney'
    refreshMinutes = 15, -- Time between successful weather updates
    retryMinutes   = 2,  -- Wait before retrying a failed request
}

-- Weather Cycle
-- Durations use real minutes. Keep maxMinutes at least as large as minMinutes.
Config.Weather = {
    initial = 'CLEAR',
    minMinutes = 10,
    maxMinutes = 30,
    transitionSeconds = 30, -- Set to 0 for instant changes

    -- Each row lists possible next conditions for the weather on the left.
    -- Higher numbers make a choice more likely. In the CLEAR row, EXTRASUNNY
    -- is four times as likely as SMOG. Conditions without a row return to CLEAR.
    -- Allowed weather names are listed in ewe-core/config/world.lua.
    transitions = {
        ['CLEAR']      = {EXTRASUNNY = 4, CLOUDS = 5, SMOG = 1},
        ['EXTRASUNNY'] = {CLEAR = 6, CLOUDS = 2},
        ['SMOG']       = {CLEAR = 4, CLOUDS = 3, FOGGY = 1},
        ['CLOUDS']     = {CLEAR = 4, OVERCAST = 4, FOGGY = 1},
        ['FOGGY']      = {CLOUDS = 4, OVERCAST = 3, CLEARING = 1},
        ['OVERCAST']   = {CLOUDS = 4, RAIN = 5, CLEARING = 1},
        ['RAIN']       = {CLEARING = 6, THUNDER = 2, OVERCAST = 2},
        ['THUNDER']    = {RAIN = 7, CLEARING = 3},
        ['CLEARING']   = {CLEAR = 5, CLOUDS = 3},
    },
}
