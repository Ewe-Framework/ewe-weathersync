// Use the server's IANA database even when the weather service is offline.
const zones = new Map()
globalThis.exports('LocalCalendar', (zone, timestamp) => {
    if (!zones.has(zone)) {
        zones.set(zone, new Intl.DateTimeFormat('en-GB', {
            timeZone: zone, hourCycle: 'h23', year: 'numeric', month: 'numeric',
            day: 'numeric', hour: 'numeric', minute: 'numeric', second: 'numeric'
        }))
    }
    const parts = zones.get(zone).formatToParts(new Date(timestamp * 1000))
    return Object.fromEntries(parts.filter(p => p.type !== 'literal').map(p => [p.type, Number(p.value)]))
})
