/// User settings, stored as one JSON document.
class AppSettings {
  const AppSettings({
    this.locale,
    this.leadTimes = const [30, 7, 1],
    this.notifyMinutes = 9 * 60,
    this.checkEnabled = true,
    this.offConsent,
    this.autoShopping = false,
    this.onboarded = false,
    this.lastCheckDone,
  });

  /// Selectable lead times in days.
  static const leadTimeChoices = [1, 3, 7, 14, 30, 60, 90];

  /// `de`, `en` or null for the system language.
  final String? locale;
  final List<int> leadTimes;

  /// Minutes after midnight for all notifications.
  final int notifyMinutes;
  final bool checkEnabled;

  /// Consent for Open Food Facts lookups; null = not asked yet.
  final bool? offConsent;
  final bool autoShopping;
  final bool onboarded;

  /// Day on which the half-yearly check was last completed.
  final DateTime? lastCheckDone;

  AppSettings copyWith({
    String? Function()? locale,
    List<int>? leadTimes,
    int? notifyMinutes,
    bool? checkEnabled,
    bool? Function()? offConsent,
    bool? autoShopping,
    bool? onboarded,
    DateTime? lastCheckDone,
  }) => AppSettings(
    locale: locale == null ? this.locale : locale(),
    leadTimes: leadTimes ?? this.leadTimes,
    notifyMinutes: notifyMinutes ?? this.notifyMinutes,
    checkEnabled: checkEnabled ?? this.checkEnabled,
    offConsent: offConsent == null ? this.offConsent : offConsent(),
    autoShopping: autoShopping ?? this.autoShopping,
    onboarded: onboarded ?? this.onboarded,
    lastCheckDone: lastCheckDone ?? this.lastCheckDone,
  );

  Map<String, dynamic> toJson() => {
    'locale': locale,
    'leadTimes': leadTimes,
    'notifyMinutes': notifyMinutes,
    'checkEnabled': checkEnabled,
    'offConsent': offConsent,
    'autoShopping': autoShopping,
    'onboarded': onboarded,
    'lastCheckDone': lastCheckDone?.toIso8601String(),
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const d = AppSettings();
    final minutes = json['notifyMinutes'] as int? ?? d.notifyMinutes;
    final locale = json['locale'] as String?;
    final leads =
        ((json['leadTimes'] as List?)?.cast<int>() ?? d.leadTimes)
            .where((v) => v > 0 && v <= 365)
            .toSet()
            .toList()
          ..sort((a, b) => b - a);
    final check = json['lastCheckDone'] as String?;
    return AppSettings(
      locale: const ['de', 'en'].contains(locale) ? locale : null,
      leadTimes: leads,
      notifyMinutes: minutes >= 0 && minutes < 1440 ? minutes : d.notifyMinutes,
      checkEnabled: json['checkEnabled'] as bool? ?? d.checkEnabled,
      offConsent: json['offConsent'] as bool?,
      autoShopping: json['autoShopping'] as bool? ?? d.autoShopping,
      onboarded: json['onboarded'] as bool? ?? d.onboarded,
      lastCheckDone: check == null ? null : DateTime.parse(check),
    );
  }
}
