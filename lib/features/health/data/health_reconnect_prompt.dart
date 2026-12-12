/// Set when the phone is cleared for another account while Health was
/// connected: the permission stays with the phone, but the app has forgotten
/// it and reads nothing, so it says so instead of showing empty screens.
abstract final class HealthReconnectPrompt {
  static const key = 'health_reconnect_prompt';
}
