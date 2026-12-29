# ewe-weathersync

Start ewe-core first, then ewe-weathersync. Only one resource should drive a given setting. No UI, database or player API requests are required.

## Sources

Edit config.lua and restart ewe-weathersync. For example, to follow Auckland weather and local time while running a fictional calendar, use

```lua
Config.Modes = {time='realtime', date='game', weather='realtime'}
```

| Setting | game | realtime | disabled |
| --- | --- | --- | --- |
| Time | Starts at 08:00. Two real seconds advance one game minute. | Server UTC converted to the configured IANA time zone, including daylight saving. | Leaves the clock to other resources. |
| Date | Starts on 1 January 2026. Advances at clock midnight. With time disabled, uses an internal game clock. | Follows the configured location's calendar independently of the time setting. | Leaves the calendar alone. |
| Weather | Starts clear. Weighted transitions every 10 to 30 real minutes with 30-second blends. | Server polls Open-Meteo every 15 minutes. | No automatic weather changes or HTTP requests. |

These defaults are initial values. Resource KVP stores the simulation, remaining weather time, transitions and admin overrides on changes, every 30 seconds and on clean shutdown. Downtime pauses game progression. Changing the mode for a field discards its saved simulation on the next start. The simulated calendar wraps after 31 December 2499. Snow and holiday effects are excluded from the default random cycle.

### Real-world data

Set latitude, longitude and timezone together in Config.Location. The default is Auckland, New Zealand. Only realtime weather uses the network. A failed response retains the last successful sample for those coordinates, including after a restart, or uses the initial weather until the first successful request. Retry defaults to two minutes. The clock and calendar work offline.

Weather data by [Open-Meteo](https://open-meteo.com/) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The resource converts WMO codes to GTA weather types and groups rain, snow and thunderstorm intensities. Retain attribution wherever you present this data. The [free service](https://open-meteo.com/en/pricing) is for non-commercial use within its limits. For a commercial subscription set the server-only convar before starting the resource

```cfg
set ewe_openmeteo_key "YOUR_CUSTOMER_KEY"
```

This selects customer-api.open-meteo.com. Keep credentials out of replicated convars and source control.

## Administration

Use ewe-adminmenu under **Server options**. Each field has independent change and freeze actions under its existing permission. A freeze holds the authoritative value until released. Changing a frozen field updates the held value. Freezing during a blend settles on its target.

- Game time and date resume from their held values. The game date follows midnight and stays fixed while game time is frozen.
- Changing game weather starts a fresh cycle. Freezing pauses its countdown. A natural transition ends the override. On release the remaining duration resumes.
- Realtime changes override the source until unfreeze. A manually set clock runs at normal speed, a manual date stays selected, and live weather data continues refreshing behind a manual weather selection.
- Disabled fields use the standalone menu behaviour.

## Resource integration

On server and client use `exports['ewe-weathersync']:GetWorld()`, `GetTime()`, `GetDate()` or `GetWeather()`. Disabled fields are absent. Each managed field includes mode, frozen and override.

- time contains hour, minute and second. rate is real milliseconds per simulated minute.
- date contains day, month and year.
- weather contains current, plus next and remaining seconds for the game cycle. During a blend, from, duration and blendRemaining describe its progress.
- With live data, the world also includes temperature in degrees Celsius, windSpeed in km/h, windDirection in degrees, precipitation in mm, weatherCode and observedAt (Unix fetch time). These describe the source, even during an override.

Listen locally to `ewe:weathersync:updated` on either side for published snapshots. Read getters between updates. GlobalState.EweWorldState is the server snapshot. Clients estimate timer offset using a round trip on join and periodically thereafter. GlobalState.EweWorldOverrides is the admin menu's mirror of active overrides and standalone commands.

Trusted server resources can call ewe-core's SetTime, SetDate and SetWeather. The sync resource intercepts managed fields. Its server-only `Control(field, action, data)` export also accepts freeze, release and reset with an empty table. For set, pass hour/minute, day/month/year or weather/seconds. Check permissions before forwarding any player request.

## Routing buckets

A server resource can set and independently freeze time, date and weather in a routing bucket. Other settings continue following the shared world. For example, ewe-characters applies these settings to each private selection bucket.

```lua
local sync = exports['ewe-weathersync']
local applied = sync:SetBucketWorld(bucket, {
    time = {hour=10, minute=0},
    date = {day=1, month=1, year=2026},
    weather = 'EXTRASUNNY',
    freeze = {time=true, date=true, weather=true}
})
```

Each supplied field defaults to frozen. Set its flag to `false` to let it progress from the supplied value. Omit the value itself to inherit the shared world.

- A running clock uses the configured game speed or normal speed in realtime mode.
- A running date advances at midnight on the bucket clock, or the shared clock if no time was supplied. A frozen clock never crosses midnight.
- Running weather follows its own weighted game cycle and transitions, even when shared weather is realtime. Omit weather to follow live conditions.

For example, `freeze = {time=false, date=true, weather=false}` keeps the date fixed while the clock and weather progress. Players joining later see the same progression as current occupants.

Use a non-negative integer bucket ID. Dates use months 1 through 12. Time accepts optional seconds in the field `second`. SetBucketWorld replaces the caller's entire preset. It returns false for invalid input or a bucket owned by another resource. Use `sync:GetBucketWorld(bucket)` to read the effective server snapshot and `sync:ClearBucketWorld(bucket)` to release the preset before reusing the bucket.

When a character spawns, core requests a fresh shared snapshot and the destination bucket preset in the same ready packet. The client applies both before releasing the player and fading in. Delayed selection updates cannot replace the newer destination settings.

The server tracks routing changes every half second and sends presets only to occupants. Changes to a preset and character arrival also trigger immediate checks. Client GetWorld and individual getters include the preset. Client GetGlobalWorld and server GetWorld report the shared simulation, which keeps progressing outside the bucket. Admin changes target that shared world.

Presets are temporary and clear when the owner stops. Reapply them after ewe-weathersync starts. ewe-characters does this automatically for open selectors and clears its preset on spawn or disconnect. In ewe-characters, set any of `Config.Time`, `Config.Date` or `Config.Weather` to `false` to inherit that field. Configured values stay frozen during selection and creation.

## In-game verification

Join with two players. Set 23:59 on 28 February 2028, check leap-day rollover, then repeat with the date frozen. Freeze weather and edit it, join with another client, restart the menu and verify the lock persists. Release each field independently. Repeat with realtime sources and verify unfreezing follows local time and the latest weather sample. Stop sync and check that standalone changes and freezes work again.
