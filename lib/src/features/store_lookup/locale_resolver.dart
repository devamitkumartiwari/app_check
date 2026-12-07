import 'package:meta/meta.dart';

import '../../core/result.dart';

/// A validated store locale.
@immutable
final class StoreLocale {
  const StoreLocale({required this.tag, this.language, this.region});

  /// Normalized BCP-47-ish tag, e.g. `en-US`, `zh-Hant-TW`, or just `us` for a country.
  final String tag;

  /// Lower-case language, when the input had one.
  final String? language;

  /// Upper-case ISO 3166-1 alpha-2 region, when present.
  final String? region;

  @override
  bool operator ==(Object other) =>
      other is StoreLocale && other.tag == tag && other.language == language && other.region == region;

  @override
  int get hashCode => Object.hash(tag, language, region);

  @override
  String toString() => tag;
}

/// How a locale picks a storefront:
///
/// * `_` is accepted as a separator; case and whitespace are normalized.
/// * Google Play: the whole locale is used as `hl` (and the region as `gl`).
/// * App Store: the **region** picks the storefront. A bare two-letter value is a
///   country (`us`, `ae`; `ar` = Argentina). `ar-AE` = UAE. A bare language such as
///   `en` is invalid, as are script-only (`zh-Hant`), numeric regions (`es-419`),
///   and variants/extensions. There is no silent fallback storefront.
abstract final class LocaleResolver {
  /// Normalizes [raw] for Google Play. Never fails: unknown forms pass through.
  static StoreLocale forGooglePlay(String raw) {
    final parts = _split(raw);
    if (parts.isEmpty) return const StoreLocale(tag: 'en-US', language: 'en', region: 'US');
    final language = parts.first.toLowerCase();
    String? region;
    for (final p in parts.skip(1)) {
      if (p.length == 2 && _isAlpha(p)) region = p.toUpperCase();
    }
    final tag = [
      language,
      for (final p in parts.skip(1))
        if (p.length == 4)
          '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}'
        else if (p.length == 2)
          p.toUpperCase()
        else
          p,
    ].join('-');
    return StoreLocale(tag: tag, language: language, region: region);
  }

  /// Resolves the App Store storefront country from [raw].
  static AppCheckResult<StoreLocale> forAppStore(String raw) {
    final parts = _split(raw);
    if (parts.isEmpty) {
      return const AppCheckError(InvalidArgumentFailure('App Store locale is empty; pass e.g. "en-US" or "us"'));
    }
    // Bare value: must be a country code.
    if (parts.length == 1) {
      final cc = parts.single.toUpperCase();
      if (cc.length == 2 && kIsoCountries.contains(cc)) {
        return AppCheckSuccess(StoreLocale(tag: cc.toLowerCase(), region: cc));
      }
      return AppCheckError(
        InvalidArgumentFailure(
          '"$raw" is not an App Store country. A bare language is not enough: use "<lang>-<COUNTRY>" '
          '(e.g. "en-US") or a country code (e.g. "us").',
        ),
      );
    }
    final language = parts[0].toLowerCase();
    if (!_isAlpha(language) || language.length < 2 || language.length > 3) {
      return AppCheckError(InvalidArgumentFailure('"$raw" has an invalid language subtag'));
    }
    String? script;
    var i = 1;
    if (parts[i].length == 4 && _isAlpha(parts[i])) {
      script = '${parts[i][0].toUpperCase()}${parts[i].substring(1).toLowerCase()}';
      i++;
    }
    if (i >= parts.length) {
      return AppCheckError(InvalidArgumentFailure('"$raw" has no country; App Store needs one (e.g. "zh-Hant-TW")'));
    }
    final region = parts[i];
    if (region.length != 2 || !_isAlpha(region)) {
      return AppCheckError(
        InvalidArgumentFailure(
          '"$raw": region "$region" is not an ISO country code (numeric regions are not supported)',
        ),
      );
    }
    if (i != parts.length - 1) {
      return AppCheckError(InvalidArgumentFailure('"$raw": variants and extensions are not supported'));
    }
    final cc = region.toUpperCase();
    if (!kIsoCountries.contains(cc)) {
      return AppCheckError(InvalidArgumentFailure('"$raw": "$cc" is not an ISO 3166-1 country'));
    }
    return AppCheckSuccess(StoreLocale(tag: [language, ?script, cc].join('-'), language: language, region: cc));
  }

  static List<String> _split(String raw) =>
      raw.trim().replaceAll('_', '-').split('-').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  static bool _isAlpha(String s) => RegExp(r'^[A-Za-z]+$').hasMatch(s);
}

/// ISO 3166-1 alpha-2 country codes.
const Set<String> kIsoCountries = {
  'AD', 'AE', 'AF', 'AG', 'AI', 'AL', 'AM', 'AO', 'AQ', 'AR', 'AS', 'AT', 'AU', 'AW', 'AX', 'AZ', //
  'BA', 'BB', 'BD', 'BE', 'BF', 'BG', 'BH', 'BI', 'BJ', 'BL', 'BM', 'BN', 'BO', 'BQ', 'BR', 'BS',
  'BT', 'BV', 'BW', 'BY', 'BZ', 'CA', 'CC', 'CD', 'CF', 'CG', 'CH', 'CI', 'CK', 'CL', 'CM', 'CN',
  'CO', 'CR', 'CU', 'CV', 'CW', 'CX', 'CY', 'CZ', 'DE', 'DJ', 'DK', 'DM', 'DO', 'DZ', 'EC', 'EE',
  'EG', 'EH', 'ER', 'ES', 'ET', 'FI', 'FJ', 'FK', 'FM', 'FO', 'FR', 'GA', 'GB', 'GD', 'GE', 'GF',
  'GG', 'GH', 'GI', 'GL', 'GM', 'GN', 'GP', 'GQ', 'GR', 'GS', 'GT', 'GU', 'GW', 'GY', 'HK', 'HM',
  'HN', 'HR', 'HT', 'HU', 'ID', 'IE', 'IL', 'IM', 'IN', 'IO', 'IQ', 'IR', 'IS', 'IT', 'JE', 'JM',
  'JO', 'JP', 'KE', 'KG', 'KH', 'KI', 'KM', 'KN', 'KP', 'KR', 'KW', 'KY', 'KZ', 'LA', 'LB', 'LC',
  'LI', 'LK', 'LR', 'LS', 'LT', 'LU', 'LV', 'LY', 'MA', 'MC', 'MD', 'ME', 'MF', 'MG', 'MH', 'MK',
  'ML', 'MM', 'MN', 'MO', 'MP', 'MQ', 'MR', 'MS', 'MT', 'MU', 'MV', 'MW', 'MX', 'MY', 'MZ', 'NA',
  'NC', 'NE', 'NF', 'NG', 'NI', 'NL', 'NO', 'NP', 'NR', 'NU', 'NZ', 'OM', 'PA', 'PE', 'PF', 'PG',
  'PH', 'PK', 'PL', 'PM', 'PN', 'PR', 'PS', 'PT', 'PW', 'PY', 'QA', 'RE', 'RO', 'RS', 'RU', 'RW',
  'SA', 'SB', 'SC', 'SD', 'SE', 'SG', 'SH', 'SI', 'SJ', 'SK', 'SL', 'SM', 'SN', 'SO', 'SR', 'SS',
  'ST', 'SV', 'SX', 'SY', 'SZ', 'TC', 'TD', 'TF', 'TG', 'TH', 'TJ', 'TK', 'TL', 'TM', 'TN', 'TO',
  'TR', 'TT', 'TV', 'TW', 'TZ', 'UA', 'UG', 'UM', 'US', 'UY', 'UZ', 'VA', 'VC', 'VE', 'VG', 'VI',
  'VN', 'VU', 'WF', 'WS', 'YE', 'YT', 'ZA', 'ZM', 'ZW',
};
