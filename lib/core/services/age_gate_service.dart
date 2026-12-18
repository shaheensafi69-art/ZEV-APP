/// Shared minimum age (13+) verification helper used across all ZEV
/// registration, social OAuth onboarding, and session checks.
class AgeGateService {
  AgeGateService._();

  static const int minimumAgeYears = 13;
  static const String minimumAgeErrorMessage =
      'You must be at least 13 years old to use ZEV.';

  /// Latest birth date eligible to satisfy [minimumAgeYears].
  static DateTime maxAllowedBirthDate({DateTime? now}) {
    final ref = now ?? DateTime.now();
    return DateTime(ref.year - minimumAgeYears, ref.month, ref.day);
  }

  /// Exact age in completed calendar years.
  static int calculateAge(DateTime birthDate, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    int age = ref.year - birthDate.year;
    if (ref.month < birthDate.month ||
        (ref.month == birthDate.month && ref.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  /// Returns true when [birthDate] is at least [minimumAgeYears] old.
  static bool isAtLeastMinimumAge(DateTime birthDate, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final birthDayOnly = DateTime(birthDate.year, birthDate.month, birthDate.day);
    final todayOnly = DateTime(ref.year, ref.month, ref.day);
    if (birthDayOnly.isAfter(todayOnly)) return false;
    return calculateAge(birthDayOnly, now: todayOnly) >= minimumAgeYears;
  }

  /// Parses an ISO-8601 date string and validates [minimumAgeYears].
  static bool isDobStringEligible(String? dobIso, {DateTime? now}) {
    final raw = dobIso?.trim() ?? '';
    if (raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return false;
    return isAtLeastMinimumAge(parsed, now: now);
  }
}
