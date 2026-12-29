-- DO NOT REMOVE
Config = Config or {}

-- Each source can be 'game', 'realtime' or 'disabled'.
Config.Modes = {time='game', date='game', weather='game'}
Config.Clock = {hour=8, minute=0, millisecondsPerMinute=2000}
Config.Date = {day=1, month=1, year=2026}
Config.Location = {
    latitude=-36.8485, longitude=174.7633, timezone='Pacific/Auckland',
    refreshMinutes=15, retryMinutes=2
}
Config.Weather = {
    initial='CLEAR', minMinutes=10, maxMinutes=30, transitionSeconds=30,
    -- Relative weights for the next weather. Unlisted conditions return to CLEAR.
    transitions={
        CLEAR={EXTRASUNNY=4, CLOUDS=5, SMOG=1},
        EXTRASUNNY={CLEAR=6, CLOUDS=2},
        SMOG={CLEAR=4, CLOUDS=3, FOGGY=1},
        CLOUDS={CLEAR=4, OVERCAST=4, FOGGY=1},
        FOGGY={CLOUDS=4, OVERCAST=3, CLEARING=1},
        OVERCAST={CLOUDS=4, RAIN=5, CLEARING=1},
        RAIN={CLEARING=6, THUNDER=2, OVERCAST=2},
        THUNDER={RAIN=7, CLEARING=3},
        CLEARING={CLEAR=5, CLOUDS=3}
    }
}
