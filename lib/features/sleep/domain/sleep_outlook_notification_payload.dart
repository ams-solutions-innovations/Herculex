/// Carried by the evening sleep-outlook notification so a tap opens the sleep
/// page.
const String sleepOutlookNotificationPayload = 'sleep_outlook';

/// True only for the sleep-outlook payload.
bool isSleepOutlookPayload(String? payload) =>
    payload == sleepOutlookNotificationPayload;
