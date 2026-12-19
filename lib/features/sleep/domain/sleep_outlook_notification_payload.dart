/// Carried by the evening sleep-outlook notification so a tap opens the sleep
/// page.
const String sleepOutlookNotificationPayload = 'sleep_outlook';

/// True only for the sleep-outlook payload.
bool isSleepOutlookPayload(String? payload) =>
    payload == sleepOutlookNotificationPayload;

/// Carried by the "Time to wind down" bedtime reminder so a tap opens the
/// wind-down screen rather than the sleep page.
const String sleepWindDownNotificationPayload = 'sleep_wind_down';

/// True only for the wind-down payload.
bool isSleepWindDownPayload(String? payload) =>
    payload == sleepWindDownNotificationPayload;
