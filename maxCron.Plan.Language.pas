unit maxCron.Plan.Language;
{$I maxCron.inc}
{$J-}

// Phrase tables for TCronSchedulePlan.Describe in 16 languages.
// Generated from the reviewed translation data; keep element order equal to the enums.
// Every template uses indexed Format arguments (%0:s ...), all passed as preformatted strings.
// Times stay HH:MM[:SS] and digits stay ASCII in every language. No runtime case mapping is used.

interface

type
  /// <summary>Languages supported by TCronSchedulePlan.Describe.</summary>
  TCronLanguage = (clEnglish, clGerman, clFrench, clSpanish, clRussian, clTurkish, clItalian,
    clJapanese, clKorean, clChineseSimplified, clChineseTraditional, clPortugueseBrazil,
    clSpanishLatinAmerica, clPolish, clIndonesian, clDutch);

  TCronPluralCategory = (pcOne, pcFew, pcMany, pcOther);
  /// <summary>
  /// Integer plural rules (counts in Describe are at most 59). The CLDR "many" category for
  /// multiples of 1,000,000 in fr/es/it/pt is unreachable and therefore omitted.
  /// </summary>
  TCronPluralRule = (prOneOther, prZeroOneOther, prRussian, prPolish, prOtherOnly);

  /// One value per fixed phrase or template that Describe uses.
  TCronText = (
    ctEverySecond, ctEveryMinute, ctEveryHour, ctZeroSecondSuffix, ctEveryDayAt, ctEveryWeekOn,
    ctEveryMonthOnPhrase, ctEveryMonthOnDay, ctEveryYearOnPhrase, ctEveryYearOnDay, ctAnyOf, ctUnionSeparator,
    ctExcept, ctLastDay, ctLastWeekday, ctNearestToLastDay, ctNearestWeekdayTo, ctWeekdayNearestDay, ctDay,
    ctEveryWeekdayNumber, ctDayNumber, ctDayNumberFirst, ctMonthRelativeDay, ctConditionWeekday,
    ctConditionMonthRelativeDay, ctListComma, ctListAnd, ctListOr, ctComposedDaily, ctComposedDays,
    ctComposedAnd, ctComposedOr, ctComposedDailyFields, ctComposedDaysFields, ctComposedAndFields,
    ctComposedOrFields, ctMonthDays, ctMonthDaysInMonths, ctMonthScopeOne, ctMonthScopeList, ctScopeMonths,
    ctScopeYears, ctScopeYearList, ctScopeMonthsYears, ctScopeMonthsYearList, ctClockList2, ctClockList3,
    ctClockList4, ctClockList5, ctClockList6, ctTimeFields, ctTimeFieldsWithoutSeconds, ctAnyValue,
    ctNameSeparator, ctNumberSeparator
    );

  /// One value per template with a counted noun.
  TCronCountText = (
    ccEverySeconds, ccEverySecondsFrom, ccEveryMinutes, ccEveryMinutesFrom, ccEveryHours, ccEveryHoursFrom,
    ccLastDayMinus, ccLastWeekdayMinus, ccNearestToLastDayMinus
    );

  TCronCountForms = array[TCronPluralCategory] of string;

  TCronLanguageTable = record
    PluralRule: TCronPluralRule;
    Texts: array[TCronText] of string;
    Counts: array[TCronCountText] of TCronCountForms;
    /// Mon..Sun, form used in the weekly list and in the condition form.
    Weekdays: array[1..7] of string;
    /// Mon..Sun, full phrase for "every Mon" in a day list.
    EveryWeekdays: array[1..7] of string;
    /// Jan..Dec, form next to a day number (genitive in pl and ru).
    MonthsWithDay: array[1..12] of string;
    /// Jan..Dec, form without a day number (month scope list and month plus day phrase).
    MonthsAlone: array[1..12] of string;
    /// [nth, Mon..Sun]: "the second Mon" as a full phrase.
    NthWeekdays: array[1..5, 1..7] of string;
    /// Mon..Sun: "the last Fri" as a full phrase.
    LastWeekdays: array[1..7] of string;
  end;

/// <summary>Canonical BCP 47 tag: en de fr es ru tr it ja ko zh-Hans zh-Hant pt-BR es-419 pl id nl.</summary>
function CronLanguageTag(const aLanguage: TCronLanguage): string;
/// <summary>
/// Maps a language tag to a supported language (ASCII case-insensitive, '_' treated as '-').
/// zh maps to zh-Hant for a Hant, TW, HK or MO subtag and to zh-Hans otherwise; pt maps to pt-BR;
/// es maps to es-419 for region 419 or a Latin American region (and US), otherwise to es; other
/// supported primary subtags accept any region or script. Script and region subtags are read only
/// before the first singleton (extension or private use, for example "es-x-mx"). Returns False (and
/// clEnglish) otherwise.
/// </summary>
function TryCronLanguageFromTag(const aTag: string; out aLanguage: TCronLanguage): Boolean;
/// <summary>
/// A copy of the phrase table. Changing the copy never changes what Describe produces. A value outside
/// TCronLanguage (for example an unchecked cast) returns the English table, as do CronLanguageTag ('en')
/// and TCronSchedulePlan.Describe.
/// </summary>
function CronLanguageTable(const aLanguage: TCronLanguage): TCronLanguageTable;
function CronPluralCategory(const aRule: TCronPluralRule; const aCount: Cardinal): TCronPluralCategory;

implementation

const
  // English (en)
  cEnglishTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Every second', // ctEverySecond
      'Every minute%0:s', // ctEveryMinute
      'Every hour%0:s', // ctEveryHour
      ' at second 00', // ctZeroSecondSuffix
      'Every day at %0:s', // ctEveryDayAt
      'Every week on %0:s at %1:s', // ctEveryWeekOn
      'Every month on %0:s at %1:s', // ctEveryMonthOnPhrase
      'Every month on day %0:s at %1:s', // ctEveryMonthOnDay
      'Every year on %0:s %1:s at %2:s', // ctEveryYearOnPhrase
      'Every year on %0:s %1:s at %2:s', // ctEveryYearOnDay
      'Any of: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Except: %1:s', // ctExcept
      'the last day', // ctLastDay
      'the last weekday', // ctLastWeekday
      'the nearest weekday to the last day', // ctNearestToLastDay
      'the nearest weekday to %0:s', // ctNearestWeekdayTo
      'the weekday nearest day %0:s', // ctWeekdayNearestDay
      'day %0:s', // ctDay
      'every %0:s', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s of each month', // ctMonthRelativeDay
      'a %0:s', // ctConditionWeekday
      '%0:s of the month', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' and ', // ctListAnd
      ' or ', // ctListOr
      'At %0:s every day%1:s', // ctComposedDaily
      'At %0:s%1:s on %2:s', // ctComposedDays
      'At %0:s%1:s on %2:s, but only when it is %3:s', // ctComposedAnd
      'At %0:s%1:s on %2:s, and also on %3:s', // ctComposedOr
      'At %0:s every day%1:s', // ctComposedDailyFields
      'At %0:s%1:s on %2:s', // ctComposedDaysFields
      'At %0:s%1:s on %2:s, but only when it is %3:s', // ctComposedAndFields
      'At %0:s%1:s on %2:s, and also on %3:s', // ctComposedOrFields
      '%0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' in %0:s', // ctScopeMonths
      ' in %0:s', // ctScopeYears
      ' in %0:s', // ctScopeYearList
      ' in %0:s in %1:s', // ctScopeMonthsYears
      ' in %0:s in %1:s', // ctScopeMonthsYearList
      '%0:s and %1:s', // ctClockList2
      '%0:s, %1:s and %2:s', // ctClockList3
      '%0:s, %1:s, %2:s and %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s and %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s and %5:s', // ctClockList6
      'hours %0:s, minutes %1:s, seconds %2:s', // ctTimeFields
      'hours %0:s, minutes %1:s', // ctTimeFieldsWithoutSeconds
      'any', // ctAnyValue
      ',', // ctNameSeparator
      ',' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Every %0:s second', // pcOne
        'Every %0:s seconds', // pcFew
        'Every %0:s seconds', // pcMany
        'Every %0:s seconds' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Every %0:s second starting at %1:s', // pcOne
        'Every %0:s seconds starting at %1:s', // pcFew
        'Every %0:s seconds starting at %1:s', // pcMany
        'Every %0:s seconds starting at %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Every %0:s minute%1:s', // pcOne
        'Every %0:s minutes%1:s', // pcFew
        'Every %0:s minutes%1:s', // pcMany
        'Every %0:s minutes%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Every %0:s minute starting at minute %1:s%2:s', // pcOne
        'Every %0:s minutes starting at minute %1:s%2:s', // pcFew
        'Every %0:s minutes starting at minute %1:s%2:s', // pcMany
        'Every %0:s minutes starting at minute %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Every %0:s hour%1:s', // pcOne
        'Every %0:s hours%1:s', // pcFew
        'Every %0:s hours%1:s', // pcMany
        'Every %0:s hours%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Every %0:s hour starting at hour %1:s%2:s', // pcOne
        'Every %0:s hours starting at hour %1:s%2:s', // pcFew
        'Every %0:s hours starting at hour %1:s%2:s', // pcMany
        'Every %0:s hours starting at hour %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        'the last day minus %0:s day', // pcOne
        'the last day minus %0:s days', // pcFew
        'the last day minus %0:s days', // pcMany
        'the last day minus %0:s days' // pcOther
      ),
      ( // ccLastWeekdayMinus
        'the last weekday minus %0:s weekday', // pcOne
        'the last weekday minus %0:s weekdays', // pcFew
        'the last weekday minus %0:s weekdays', // pcMany
        'the last weekday minus %0:s weekdays' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'the nearest weekday to the last day minus %0:s day', // pcOne
        'the nearest weekday to the last day minus %0:s days', // pcFew
        'the nearest weekday to the last day minus %0:s days', // pcMany
        'the nearest weekday to the last day minus %0:s days' // pcOther
      )
    );
    Weekdays: (
      'Mon', // Mon
      'Tue', // Tue
      'Wed', // Wed
      'Thu', // Thu
      'Fri', // Fri
      'Sat', // Sat
      'Sun' // Sun
    );
    EveryWeekdays: (
      'every Mon', // Mon
      'every Tue', // Tue
      'every Wed', // Wed
      'every Thu', // Thu
      'every Fri', // Fri
      'every Sat', // Sat
      'every Sun' // Sun
    );
    MonthsWithDay: (
      'Jan', // Jan
      'Feb', // Feb
      'Mar', // Mar
      'Apr', // Apr
      'May', // May
      'Jun', // Jun
      'Jul', // Jul
      'Aug', // Aug
      'Sep', // Sep
      'Oct', // Oct
      'Nov', // Nov
      'Dec' // Dec
    );
    MonthsAlone: (
      'Jan', // Jan
      'Feb', // Feb
      'Mar', // Mar
      'Apr', // Apr
      'May', // May
      'Jun', // Jun
      'Jul', // Jul
      'Aug', // Aug
      'Sep', // Sep
      'Oct', // Oct
      'Nov', // Nov
      'Dec' // Dec
    );
    NthWeekdays: (
      ( // first
        'the first Mon', // Mon
        'the first Tue', // Tue
        'the first Wed', // Wed
        'the first Thu', // Thu
        'the first Fri', // Fri
        'the first Sat', // Sat
        'the first Sun' // Sun
      ),
      ( // second
        'the second Mon', // Mon
        'the second Tue', // Tue
        'the second Wed', // Wed
        'the second Thu', // Thu
        'the second Fri', // Fri
        'the second Sat', // Sat
        'the second Sun' // Sun
      ),
      ( // third
        'the third Mon', // Mon
        'the third Tue', // Tue
        'the third Wed', // Wed
        'the third Thu', // Thu
        'the third Fri', // Fri
        'the third Sat', // Sat
        'the third Sun' // Sun
      ),
      ( // fourth
        'the fourth Mon', // Mon
        'the fourth Tue', // Tue
        'the fourth Wed', // Wed
        'the fourth Thu', // Thu
        'the fourth Fri', // Fri
        'the fourth Sat', // Sat
        'the fourth Sun' // Sun
      ),
      ( // fifth
        'the fifth Mon', // Mon
        'the fifth Tue', // Tue
        'the fifth Wed', // Wed
        'the fifth Thu', // Thu
        'the fifth Fri', // Fri
        'the fifth Sat', // Sat
        'the fifth Sun' // Sun
      )
    );
    LastWeekdays: (
      'the last Mon', // Mon
      'the last Tue', // Tue
      'the last Wed', // Wed
      'the last Thu', // Thu
      'the last Fri', // Fri
      'the last Sat', // Sat
      'the last Sun' // Sun
    )
  );

  // German (de)
  cGermanTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Jede Sekunde', // ctEverySecond
      'Jede Minute%0:s', // ctEveryMinute
      'Jede Stunde%0:s', // ctEveryHour
      ' zur Sekunde 00', // ctZeroSecondSuffix
      'Täglich um %0:s', // ctEveryDayAt
      'Wöchentlich am %0:s um %1:s', // ctEveryWeekOn
      'Monatlich %0:s um %1:s', // ctEveryMonthOnPhrase
      'Monatlich am %0:s. um %1:s', // ctEveryMonthOnDay
      'Jährlich im %0:s %1:s um %2:s', // ctEveryYearOnPhrase
      'Jährlich am %1:s. %0:s um %2:s', // ctEveryYearOnDay
      'Eine dieser Regeln: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Ausgenommen: %1:s', // ctExcept
      'am letzten Tag', // ctLastDay
      'am letzten Wochentag (Mo–Fr)', // ctLastWeekday
      'am nächstgelegenen Wochentag (Mo–Fr) zum letzten Tag', // ctNearestToLastDay
      'am nächstgelegenen Wochentag (Mo–Fr) zum %0:s.', // ctNearestWeekdayTo
      'am nächstgelegenen Wochentag (Mo–Fr) zum %0:s.', // ctWeekdayNearestDay
      'am %0:s.', // ctDay
      'jeden Tag Nr. %0:s der Woche', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s jedes Monats', // ctMonthRelativeDay
      'an einem %0:s', // ctConditionWeekday
      '%0:s des Monats', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' und ', // ctListAnd
      ' oder ', // ctListOr
      'Täglich um %0:s%1:s', // ctComposedDaily
      'Um %0:s%1:s %2:s', // ctComposedDays
      'Um %0:s%1:s %2:s, aber nur %3:s', // ctComposedAnd
      'Um %0:s%1:s %2:s sowie %3:s', // ctComposedOr
      'Täglich zu den Zeiten %0:s%1:s', // ctComposedDailyFields
      'Zu den Zeiten %0:s%1:s %2:s', // ctComposedDaysFields
      'Zu den Zeiten %0:s%1:s %2:s, aber nur %3:s', // ctComposedAndFields
      'Zu den Zeiten %0:s%1:s %2:s sowie %3:s', // ctComposedOrFields
      'jeden Monat %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' im %0:s', // ctScopeMonths
      ' im Jahr %0:s', // ctScopeYears
      ' in den Jahren %0:s', // ctScopeYearList
      ' im %0:s %1:s', // ctScopeMonthsYears
      ' im %0:s der Jahre %1:s', // ctScopeMonthsYearList
      '%0:s und %1:s', // ctClockList2
      '%0:s, %1:s und %2:s', // ctClockList3
      '%0:s, %1:s, %2:s und %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s und %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s und %5:s', // ctClockList6
      '(Stunde: %0:s; Minute: %1:s; Sekunde: %2:s)', // ctTimeFields
      '(Stunde: %0:s; Minute: %1:s)', // ctTimeFieldsWithoutSeconds
      'beliebig', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Alle %0:s Sekunde', // pcOne
        'Alle %0:s Sekunden', // pcFew
        'Alle %0:s Sekunden', // pcMany
        'Alle %0:s Sekunden' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Alle %0:s Sekunde ab Sekunde %1:s', // pcOne
        'Alle %0:s Sekunden ab Sekunde %1:s', // pcFew
        'Alle %0:s Sekunden ab Sekunde %1:s', // pcMany
        'Alle %0:s Sekunden ab Sekunde %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Alle %0:s Minute%1:s', // pcOne
        'Alle %0:s Minuten%1:s', // pcFew
        'Alle %0:s Minuten%1:s', // pcMany
        'Alle %0:s Minuten%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Alle %0:s Minute ab Minute %1:s%2:s', // pcOne
        'Alle %0:s Minuten ab Minute %1:s%2:s', // pcFew
        'Alle %0:s Minuten ab Minute %1:s%2:s', // pcMany
        'Alle %0:s Minuten ab Minute %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Alle %0:s Stunde%1:s', // pcOne
        'Alle %0:s Stunden%1:s', // pcFew
        'Alle %0:s Stunden%1:s', // pcMany
        'Alle %0:s Stunden%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Alle %0:s Stunde ab Stunde %1:s%2:s', // pcOne
        'Alle %0:s Stunden ab Stunde %1:s%2:s', // pcFew
        'Alle %0:s Stunden ab Stunde %1:s%2:s', // pcMany
        'Alle %0:s Stunden ab Stunde %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s Tag vor dem letzten Tag', // pcOne
        '%0:s Tage vor dem letzten Tag', // pcFew
        '%0:s Tage vor dem letzten Tag', // pcMany
        '%0:s Tage vor dem letzten Tag' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s Wochentag (Mo–Fr) vor dem letzten Wochentag (Mo–Fr)', // pcOne
        '%0:s Wochentage (Mo–Fr) vor dem letzten Wochentag (Mo–Fr)', // pcFew
        '%0:s Wochentage (Mo–Fr) vor dem letzten Wochentag (Mo–Fr)', // pcMany
        '%0:s Wochentage (Mo–Fr) vor dem letzten Wochentag (Mo–Fr)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'am nächstgelegenen Wochentag (Mo–Fr) zum Datum %0:s Tag vor dem Monatsende', // pcOne
        'am nächstgelegenen Wochentag (Mo–Fr) zum Datum %0:s Tage vor dem Monatsende', // pcFew
        'am nächstgelegenen Wochentag (Mo–Fr) zum Datum %0:s Tage vor dem Monatsende', // pcMany
        'am nächstgelegenen Wochentag (Mo–Fr) zum Datum %0:s Tage vor dem Monatsende' // pcOther
      )
    );
    Weekdays: (
      'Montag', // Mon
      'Dienstag', // Tue
      'Mittwoch', // Wed
      'Donnerstag', // Thu
      'Freitag', // Fri
      'Samstag', // Sat
      'Sonntag' // Sun
    );
    EveryWeekdays: (
      'jeden Montag', // Mon
      'jeden Dienstag', // Tue
      'jeden Mittwoch', // Wed
      'jeden Donnerstag', // Thu
      'jeden Freitag', // Fri
      'jeden Samstag', // Sat
      'jeden Sonntag' // Sun
    );
    MonthsWithDay: (
      'Januar', // Jan
      'Februar', // Feb
      'März', // Mar
      'April', // Apr
      'Mai', // May
      'Juni', // Jun
      'Juli', // Jul
      'August', // Aug
      'September', // Sep
      'Oktober', // Oct
      'November', // Nov
      'Dezember' // Dec
    );
    MonthsAlone: (
      'Januar', // Jan
      'Februar', // Feb
      'März', // Mar
      'April', // Apr
      'Mai', // May
      'Juni', // Jun
      'Juli', // Jul
      'August', // Aug
      'September', // Sep
      'Oktober', // Oct
      'November', // Nov
      'Dezember' // Dec
    );
    NthWeekdays: (
      ( // first
        'am ersten Montag', // Mon
        'am ersten Dienstag', // Tue
        'am ersten Mittwoch', // Wed
        'am ersten Donnerstag', // Thu
        'am ersten Freitag', // Fri
        'am ersten Samstag', // Sat
        'am ersten Sonntag' // Sun
      ),
      ( // second
        'am zweiten Montag', // Mon
        'am zweiten Dienstag', // Tue
        'am zweiten Mittwoch', // Wed
        'am zweiten Donnerstag', // Thu
        'am zweiten Freitag', // Fri
        'am zweiten Samstag', // Sat
        'am zweiten Sonntag' // Sun
      ),
      ( // third
        'am dritten Montag', // Mon
        'am dritten Dienstag', // Tue
        'am dritten Mittwoch', // Wed
        'am dritten Donnerstag', // Thu
        'am dritten Freitag', // Fri
        'am dritten Samstag', // Sat
        'am dritten Sonntag' // Sun
      ),
      ( // fourth
        'am vierten Montag', // Mon
        'am vierten Dienstag', // Tue
        'am vierten Mittwoch', // Wed
        'am vierten Donnerstag', // Thu
        'am vierten Freitag', // Fri
        'am vierten Samstag', // Sat
        'am vierten Sonntag' // Sun
      ),
      ( // fifth
        'am fünften Montag', // Mon
        'am fünften Dienstag', // Tue
        'am fünften Mittwoch', // Wed
        'am fünften Donnerstag', // Thu
        'am fünften Freitag', // Fri
        'am fünften Samstag', // Sat
        'am fünften Sonntag' // Sun
      )
    );
    LastWeekdays: (
      'am letzten Montag', // Mon
      'am letzten Dienstag', // Tue
      'am letzten Mittwoch', // Wed
      'am letzten Donnerstag', // Thu
      'am letzten Freitag', // Fri
      'am letzten Samstag', // Sat
      'am letzten Sonntag' // Sun
    )
  );

  // French (fr)
  cFrenchTable: TCronLanguageTable = (
    PluralRule: prZeroOneOther;
    Texts: (
      'Toutes les secondes', // ctEverySecond
      'Toutes les minutes%0:s', // ctEveryMinute
      'Toutes les heures%0:s', // ctEveryHour
      ' à la seconde 00', // ctZeroSecondSuffix
      'Tous les jours à %0:s', // ctEveryDayAt
      'Chaque semaine le %0:s à %1:s', // ctEveryWeekOn
      'Chaque mois %0:s à %1:s', // ctEveryMonthOnPhrase
      'Chaque mois le %0:s à %1:s', // ctEveryMonthOnDay
      'Chaque année en %0:s, %1:s, à %2:s', // ctEveryYearOnPhrase
      'Chaque année le %1:s %0:s à %2:s', // ctEveryYearOnDay
      'L’une des règles suivantes : %0:s', // ctAnyOf
      ' ; ', // ctUnionSeparator
      '%0:s. Sauf : %1:s', // ctExcept
      'le dernier jour', // ctLastDay
      'le dernier jour de semaine (lun.–ven.)', // ctLastWeekday
      'le jour de semaine (lun.–ven.) le plus proche du dernier jour', // ctNearestToLastDay
      'le jour de semaine (lun.–ven.) le plus proche du %0:s', // ctNearestWeekdayTo
      'le jour de semaine (lun.–ven.) le plus proche du %0:s', // ctWeekdayNearestDay
      'le %0:s', // ctDay
      'chaque jour nº %0:s de la semaine', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:ser', // ctDayNumberFirst
      '%0:s de chaque mois', // ctMonthRelativeDay
      'un %0:s', // ctConditionWeekday
      '%0:s du mois', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' et ', // ctListAnd
      ' ou ', // ctListOr
      'Tous les jours à %0:s%1:s', // ctComposedDaily
      'À %0:s%1:s %2:s', // ctComposedDays
      'À %0:s%1:s %2:s, mais seulement si c’est %3:s', // ctComposedAnd
      'À %0:s%1:s %2:s, et aussi %3:s', // ctComposedOr
      'Tous les jours aux horaires %0:s%1:s', // ctComposedDailyFields
      'Aux horaires %0:s%1:s %2:s', // ctComposedDaysFields
      'Aux horaires %0:s%1:s %2:s, mais seulement si c’est %3:s', // ctComposedAndFields
      'Aux horaires %0:s%1:s %2:s, et aussi %3:s', // ctComposedOrFields
      'chaque mois %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' en %0:s', // ctScopeMonths
      ' en %0:s', // ctScopeYears
      ' en %0:s', // ctScopeYearList
      ' en %0:s %1:s', // ctScopeMonthsYears
      ' en %0:s des années %1:s', // ctScopeMonthsYearList
      '%0:s et %1:s', // ctClockList2
      '%0:s, %1:s et %2:s', // ctClockList3
      '%0:s, %1:s, %2:s et %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s et %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s et %5:s', // ctClockList6
      '(heures : %0:s ; minutes : %1:s ; secondes : %2:s)', // ctTimeFields
      '(heures : %0:s ; minutes : %1:s)', // ctTimeFieldsWithoutSeconds
      'toutes', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Toutes les %0:s seconde', // pcOne
        'Toutes les %0:s secondes', // pcFew
        'Toutes les %0:s secondes', // pcMany
        'Toutes les %0:s secondes' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Toutes les %0:s seconde à partir de la seconde %1:s', // pcOne
        'Toutes les %0:s secondes à partir de la seconde %1:s', // pcFew
        'Toutes les %0:s secondes à partir de la seconde %1:s', // pcMany
        'Toutes les %0:s secondes à partir de la seconde %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Toutes les %0:s minute%1:s', // pcOne
        'Toutes les %0:s minutes%1:s', // pcFew
        'Toutes les %0:s minutes%1:s', // pcMany
        'Toutes les %0:s minutes%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Toutes les %0:s minute à partir de la minute %1:s%2:s', // pcOne
        'Toutes les %0:s minutes à partir de la minute %1:s%2:s', // pcFew
        'Toutes les %0:s minutes à partir de la minute %1:s%2:s', // pcMany
        'Toutes les %0:s minutes à partir de la minute %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Toutes les %0:s heure%1:s', // pcOne
        'Toutes les %0:s heures%1:s', // pcFew
        'Toutes les %0:s heures%1:s', // pcMany
        'Toutes les %0:s heures%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Toutes les %0:s heure à partir de %1:s h%2:s', // pcOne
        'Toutes les %0:s heures à partir de %1:s h%2:s', // pcFew
        'Toutes les %0:s heures à partir de %1:s h%2:s', // pcMany
        'Toutes les %0:s heures à partir de %1:s h%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s jour avant le dernier jour', // pcOne
        '%0:s jours avant le dernier jour', // pcFew
        '%0:s jours avant le dernier jour', // pcMany
        '%0:s jours avant le dernier jour' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s jour de semaine avant le dernier jour de semaine (lun.–ven.)', // pcOne
        '%0:s jours de semaine avant le dernier jour de semaine (lun.–ven.)', // pcFew
        '%0:s jours de semaine avant le dernier jour de semaine (lun.–ven.)', // pcMany
        '%0:s jours de semaine avant le dernier jour de semaine (lun.–ven.)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'le jour de semaine (lun.–ven.) le plus proche du jour situé %0:s jour avant le dernier jour', // pcOne
        'le jour de semaine (lun.–ven.) le plus proche du jour situé %0:s jours avant le dernier jour', // pcFew
        'le jour de semaine (lun.–ven.) le plus proche du jour situé %0:s jours avant le dernier jour', // pcMany
        'le jour de semaine (lun.–ven.) le plus proche du jour situé %0:s jours avant le dernier jour' // pcOther
      )
    );
    Weekdays: (
      'lundi', // Mon
      'mardi', // Tue
      'mercredi', // Wed
      'jeudi', // Thu
      'vendredi', // Fri
      'samedi', // Sat
      'dimanche' // Sun
    );
    EveryWeekdays: (
      'chaque lundi', // Mon
      'chaque mardi', // Tue
      'chaque mercredi', // Wed
      'chaque jeudi', // Thu
      'chaque vendredi', // Fri
      'chaque samedi', // Sat
      'chaque dimanche' // Sun
    );
    MonthsWithDay: (
      'janvier', // Jan
      'février', // Feb
      'mars', // Mar
      'avril', // Apr
      'mai', // May
      'juin', // Jun
      'juillet', // Jul
      'août', // Aug
      'septembre', // Sep
      'octobre', // Oct
      'novembre', // Nov
      'décembre' // Dec
    );
    MonthsAlone: (
      'janvier', // Jan
      'février', // Feb
      'mars', // Mar
      'avril', // Apr
      'mai', // May
      'juin', // Jun
      'juillet', // Jul
      'août', // Aug
      'septembre', // Sep
      'octobre', // Oct
      'novembre', // Nov
      'décembre' // Dec
    );
    NthWeekdays: (
      ( // first
        'le premier lundi', // Mon
        'le premier mardi', // Tue
        'le premier mercredi', // Wed
        'le premier jeudi', // Thu
        'le premier vendredi', // Fri
        'le premier samedi', // Sat
        'le premier dimanche' // Sun
      ),
      ( // second
        'le deuxième lundi', // Mon
        'le deuxième mardi', // Tue
        'le deuxième mercredi', // Wed
        'le deuxième jeudi', // Thu
        'le deuxième vendredi', // Fri
        'le deuxième samedi', // Sat
        'le deuxième dimanche' // Sun
      ),
      ( // third
        'le troisième lundi', // Mon
        'le troisième mardi', // Tue
        'le troisième mercredi', // Wed
        'le troisième jeudi', // Thu
        'le troisième vendredi', // Fri
        'le troisième samedi', // Sat
        'le troisième dimanche' // Sun
      ),
      ( // fourth
        'le quatrième lundi', // Mon
        'le quatrième mardi', // Tue
        'le quatrième mercredi', // Wed
        'le quatrième jeudi', // Thu
        'le quatrième vendredi', // Fri
        'le quatrième samedi', // Sat
        'le quatrième dimanche' // Sun
      ),
      ( // fifth
        'le cinquième lundi', // Mon
        'le cinquième mardi', // Tue
        'le cinquième mercredi', // Wed
        'le cinquième jeudi', // Thu
        'le cinquième vendredi', // Fri
        'le cinquième samedi', // Sat
        'le cinquième dimanche' // Sun
      )
    );
    LastWeekdays: (
      'le dernier lundi', // Mon
      'le dernier mardi', // Tue
      'le dernier mercredi', // Wed
      'le dernier jeudi', // Thu
      'le dernier vendredi', // Fri
      'le dernier samedi', // Sat
      'le dernier dimanche' // Sun
    )
  );

  // Spanish (Spain) (es)
  cSpanishTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Cada segundo', // ctEverySecond
      'Cada minuto%0:s', // ctEveryMinute
      'Cada hora%0:s', // ctEveryHour
      ' en el segundo 00', // ctZeroSecondSuffix
      'Todos los días a las %0:s', // ctEveryDayAt
      'Cada semana el %0:s a las %1:s', // ctEveryWeekOn
      'Cada mes %0:s a las %1:s', // ctEveryMonthOnPhrase
      'Cada mes el día %0:s a las %1:s', // ctEveryMonthOnDay
      'Cada año en %0:s, %1:s, a las %2:s', // ctEveryYearOnPhrase
      'Cada año el %1:s de %0:s a las %2:s', // ctEveryYearOnDay
      'Cualquiera de estas reglas: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Excepto: %1:s', // ctExcept
      'el último día', // ctLastDay
      'el último día entre semana (lun.–vie.)', // ctLastWeekday
      'el día entre semana (lun.–vie.) más cercano al último día', // ctNearestToLastDay
      'el día entre semana (lun.–vie.) más cercano al día %0:s', // ctNearestWeekdayTo
      'el día entre semana (lun.–vie.) más cercano al día %0:s', // ctWeekdayNearestDay
      'el día %0:s', // ctDay
      'cada día n.º %0:s de la semana', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s de cada mes', // ctMonthRelativeDay
      'un %0:s', // ctConditionWeekday
      '%0:s del mes', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' y ', // ctListAnd
      ' o ', // ctListOr
      'Todos los días a las %0:s%1:s', // ctComposedDaily
      'A las %0:s%1:s %2:s', // ctComposedDays
      'A las %0:s%1:s %2:s, pero solo si es %3:s', // ctComposedAnd
      'A las %0:s%1:s %2:s, y también %3:s', // ctComposedOr
      'Todos los días en los horarios %0:s%1:s', // ctComposedDailyFields
      'En los horarios %0:s%1:s %2:s', // ctComposedDaysFields
      'En los horarios %0:s%1:s %2:s, pero solo si es %3:s', // ctComposedAndFields
      'En los horarios %0:s%1:s %2:s, y también %3:s', // ctComposedOrFields
      'cada mes %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' en %0:s', // ctScopeMonths
      ' en %0:s', // ctScopeYears
      ' en %0:s', // ctScopeYearList
      ' en %0:s de %1:s', // ctScopeMonthsYears
      ' en %0:s de %1:s', // ctScopeMonthsYearList
      '%0:s y %1:s', // ctClockList2
      '%0:s, %1:s y %2:s', // ctClockList3
      '%0:s, %1:s, %2:s y %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s y %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s y %5:s', // ctClockList6
      '(horas: %0:s; minutos: %1:s; segundos: %2:s)', // ctTimeFields
      '(horas: %0:s; minutos: %1:s)', // ctTimeFieldsWithoutSeconds
      'cualquiera', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Cada %0:s segundo', // pcOne
        'Cada %0:s segundos', // pcFew
        'Cada %0:s segundos', // pcMany
        'Cada %0:s segundos' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Cada %0:s segundo a partir del segundo %1:s', // pcOne
        'Cada %0:s segundos a partir del segundo %1:s', // pcFew
        'Cada %0:s segundos a partir del segundo %1:s', // pcMany
        'Cada %0:s segundos a partir del segundo %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Cada %0:s minuto%1:s', // pcOne
        'Cada %0:s minutos%1:s', // pcFew
        'Cada %0:s minutos%1:s', // pcMany
        'Cada %0:s minutos%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Cada %0:s minuto a partir del minuto %1:s%2:s', // pcOne
        'Cada %0:s minutos a partir del minuto %1:s%2:s', // pcFew
        'Cada %0:s minutos a partir del minuto %1:s%2:s', // pcMany
        'Cada %0:s minutos a partir del minuto %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Cada %0:s hora%1:s', // pcOne
        'Cada %0:s horas%1:s', // pcFew
        'Cada %0:s horas%1:s', // pcMany
        'Cada %0:s horas%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Cada %0:s hora a partir de la hora %1:s%2:s', // pcOne
        'Cada %0:s horas a partir de la hora %1:s%2:s', // pcFew
        'Cada %0:s horas a partir de la hora %1:s%2:s', // pcMany
        'Cada %0:s horas a partir de la hora %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s día antes del último día', // pcOne
        '%0:s días antes del último día', // pcFew
        '%0:s días antes del último día', // pcMany
        '%0:s días antes del último día' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s día entre semana antes del último día entre semana (lun.–vie.)', // pcOne
        '%0:s días entre semana antes del último día entre semana (lun.–vie.)', // pcFew
        '%0:s días entre semana antes del último día entre semana (lun.–vie.)', // pcMany
        '%0:s días entre semana antes del último día entre semana (lun.–vie.)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'el día entre semana (lun.–vie.) más cercano a la fecha que cae %0:s día antes del último día', // pcOne
        'el día entre semana (lun.–vie.) más cercano a la fecha que cae %0:s días antes del último día', // pcFew
        'el día entre semana (lun.–vie.) más cercano a la fecha que cae %0:s días antes del último día', // pcMany
        'el día entre semana (lun.–vie.) más cercano a la fecha que cae %0:s días antes del último día' // pcOther
      )
    );
    Weekdays: (
      'lunes', // Mon
      'martes', // Tue
      'miércoles', // Wed
      'jueves', // Thu
      'viernes', // Fri
      'sábado', // Sat
      'domingo' // Sun
    );
    EveryWeekdays: (
      'cada lunes', // Mon
      'cada martes', // Tue
      'cada miércoles', // Wed
      'cada jueves', // Thu
      'cada viernes', // Fri
      'cada sábado', // Sat
      'cada domingo' // Sun
    );
    MonthsWithDay: (
      'enero', // Jan
      'febrero', // Feb
      'marzo', // Mar
      'abril', // Apr
      'mayo', // May
      'junio', // Jun
      'julio', // Jul
      'agosto', // Aug
      'septiembre', // Sep
      'octubre', // Oct
      'noviembre', // Nov
      'diciembre' // Dec
    );
    MonthsAlone: (
      'enero', // Jan
      'febrero', // Feb
      'marzo', // Mar
      'abril', // Apr
      'mayo', // May
      'junio', // Jun
      'julio', // Jul
      'agosto', // Aug
      'septiembre', // Sep
      'octubre', // Oct
      'noviembre', // Nov
      'diciembre' // Dec
    );
    NthWeekdays: (
      ( // first
        'el primer lunes', // Mon
        'el primer martes', // Tue
        'el primer miércoles', // Wed
        'el primer jueves', // Thu
        'el primer viernes', // Fri
        'el primer sábado', // Sat
        'el primer domingo' // Sun
      ),
      ( // second
        'el segundo lunes', // Mon
        'el segundo martes', // Tue
        'el segundo miércoles', // Wed
        'el segundo jueves', // Thu
        'el segundo viernes', // Fri
        'el segundo sábado', // Sat
        'el segundo domingo' // Sun
      ),
      ( // third
        'el tercer lunes', // Mon
        'el tercer martes', // Tue
        'el tercer miércoles', // Wed
        'el tercer jueves', // Thu
        'el tercer viernes', // Fri
        'el tercer sábado', // Sat
        'el tercer domingo' // Sun
      ),
      ( // fourth
        'el cuarto lunes', // Mon
        'el cuarto martes', // Tue
        'el cuarto miércoles', // Wed
        'el cuarto jueves', // Thu
        'el cuarto viernes', // Fri
        'el cuarto sábado', // Sat
        'el cuarto domingo' // Sun
      ),
      ( // fifth
        'el quinto lunes', // Mon
        'el quinto martes', // Tue
        'el quinto miércoles', // Wed
        'el quinto jueves', // Thu
        'el quinto viernes', // Fri
        'el quinto sábado', // Sat
        'el quinto domingo' // Sun
      )
    );
    LastWeekdays: (
      'el último lunes', // Mon
      'el último martes', // Tue
      'el último miércoles', // Wed
      'el último jueves', // Thu
      'el último viernes', // Fri
      'el último sábado', // Sat
      'el último domingo' // Sun
    )
  );

  // Russian (ru)
  cRussianTable: TCronLanguageTable = (
    PluralRule: prRussian;
    Texts: (
      'Каждую секунду', // ctEverySecond
      'Каждую минуту%0:s', // ctEveryMinute
      'Каждый час%0:s', // ctEveryHour
      ' на 00-й секунде', // ctZeroSecondSuffix
      'Каждый день в %0:s', // ctEveryDayAt
      'Каждую неделю %0:s в %1:s', // ctEveryWeekOn
      'Каждый месяц %0:s в %1:s', // ctEveryMonthOnPhrase
      'Каждый месяц %0:s-го числа в %1:s', // ctEveryMonthOnDay
      'Каждый год в %0:s, %1:s, в %2:s', // ctEveryYearOnPhrase
      'Каждый год %1:s-го %0:s в %2:s', // ctEveryYearOnDay
      'Любое из правил: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Кроме: %1:s', // ctExcept
      'в последний день', // ctLastDay
      'в последний будний день (пн–пт)', // ctLastWeekday
      'в ближайший к последнему дню будний день (пн–пт)', // ctNearestToLastDay
      'в ближайший к %0:s-му числу будний день (пн–пт)', // ctNearestWeekdayTo
      'в ближайший к %0:s-му числу будний день (пн–пт)', // ctWeekdayNearestDay
      '%0:s-го числа', // ctDay
      'каждый день недели № %0:s', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s каждого месяца', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '%0:s месяца', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' и ', // ctListAnd
      ' или ', // ctListOr
      'Каждый день в %0:s%1:s', // ctComposedDaily
      'В %0:s%1:s %2:s', // ctComposedDays
      'В %0:s%1:s %2:s, но только %3:s', // ctComposedAnd
      'В %0:s%1:s %2:s, а также %3:s', // ctComposedOr
      'Каждый день по расписанию %0:s%1:s', // ctComposedDailyFields
      'По расписанию %0:s%1:s %2:s', // ctComposedDaysFields
      'По расписанию %0:s%1:s %2:s, но только %3:s', // ctComposedAndFields
      'По расписанию %0:s%1:s %2:s, а также %3:s', // ctComposedOrFields
      'каждый месяц %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' в %0:s', // ctScopeMonths
      ' в %0:s г.', // ctScopeYears
      ' в %0:s гг.', // ctScopeYearList
      ' в %0:s %1:s г.', // ctScopeMonthsYears
      ' в %0:s %1:s гг.', // ctScopeMonthsYearList
      '%0:s и %1:s', // ctClockList2
      '%0:s, %1:s и %2:s', // ctClockList3
      '%0:s, %1:s, %2:s и %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s и %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s и %5:s', // ctClockList6
      '(часы: %0:s; минуты: %1:s; секунды: %2:s)', // ctTimeFields
      '(часы: %0:s; минуты: %1:s)', // ctTimeFieldsWithoutSeconds
      'любые', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Раз в %0:s секунду', // pcOne
        'Каждые %0:s секунды', // pcFew
        'Каждые %0:s секунд', // pcMany
        'Каждые %0:s секунд' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Раз в %0:s секунду, начиная с %1:s-й секунды', // pcOne
        'Каждые %0:s секунды, начиная с %1:s-й секунды', // pcFew
        'Каждые %0:s секунд, начиная с %1:s-й секунды', // pcMany
        'Каждые %0:s секунд, начиная с %1:s-й секунды' // pcOther
      ),
      ( // ccEveryMinutes
        'Раз в %0:s минуту%1:s', // pcOne
        'Каждые %0:s минуты%1:s', // pcFew
        'Каждые %0:s минут%1:s', // pcMany
        'Каждые %0:s минут%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Раз в %0:s минуту, начиная с %1:s-й минуты%2:s', // pcOne
        'Каждые %0:s минуты, начиная с %1:s-й минуты%2:s', // pcFew
        'Каждые %0:s минут, начиная с %1:s-й минуты%2:s', // pcMany
        'Каждые %0:s минут, начиная с %1:s-й минуты%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Раз в %0:s час%1:s', // pcOne
        'Каждые %0:s часа%1:s', // pcFew
        'Каждые %0:s часов%1:s', // pcMany
        'Каждые %0:s часов%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Раз в %0:s час, начиная с %1:s-го часа%2:s', // pcOne
        'Каждые %0:s часа, начиная с %1:s-го часа%2:s', // pcFew
        'Каждые %0:s часов, начиная с %1:s-го часа%2:s', // pcMany
        'Каждые %0:s часов, начиная с %1:s-го часа%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        'за %0:s день до последнего дня', // pcOne
        'за %0:s дня до последнего дня', // pcFew
        'за %0:s дней до последнего дня', // pcMany
        'за %0:s дней до последнего дня' // pcOther
      ),
      ( // ccLastWeekdayMinus
        'за %0:s будний день до последнего буднего дня (пн–пт)', // pcOne
        'за %0:s будних дня до последнего буднего дня (пн–пт)', // pcFew
        'за %0:s будних дней до последнего буднего дня (пн–пт)', // pcMany
        'за %0:s будних дней до последнего буднего дня (пн–пт)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'в ближайший к дате за %0:s день до последнего дня будний день (пн–пт)', // pcOne
        'в ближайший к дате за %0:s дня до последнего дня будний день (пн–пт)', // pcFew
        'в ближайший к дате за %0:s дней до последнего дня будний день (пн–пт)', // pcMany
        'в ближайший к дате за %0:s дней до последнего дня будний день (пн–пт)' // pcOther
      )
    );
    Weekdays: (
      'в понедельник', // Mon
      'во вторник', // Tue
      'в среду', // Wed
      'в четверг', // Thu
      'в пятницу', // Fri
      'в субботу', // Sat
      'в воскресенье' // Sun
    );
    EveryWeekdays: (
      'каждый понедельник', // Mon
      'каждый вторник', // Tue
      'каждую среду', // Wed
      'каждый четверг', // Thu
      'каждую пятницу', // Fri
      'каждую субботу', // Sat
      'каждое воскресенье' // Sun
    );
    MonthsWithDay: (
      'января', // Jan
      'февраля', // Feb
      'марта', // Mar
      'апреля', // Apr
      'мая', // May
      'июня', // Jun
      'июля', // Jul
      'августа', // Aug
      'сентября', // Sep
      'октября', // Oct
      'ноября', // Nov
      'декабря' // Dec
    );
    MonthsAlone: (
      'январе', // Jan
      'феврале', // Feb
      'марте', // Mar
      'апреле', // Apr
      'мае', // May
      'июне', // Jun
      'июле', // Jul
      'августе', // Aug
      'сентябре', // Sep
      'октябре', // Oct
      'ноябре', // Nov
      'декабре' // Dec
    );
    NthWeekdays: (
      ( // first
        'в первый понедельник', // Mon
        'в первый вторник', // Tue
        'в первую среду', // Wed
        'в первый четверг', // Thu
        'в первую пятницу', // Fri
        'в первую субботу', // Sat
        'в первое воскресенье' // Sun
      ),
      ( // second
        'во второй понедельник', // Mon
        'во второй вторник', // Tue
        'во вторую среду', // Wed
        'во второй четверг', // Thu
        'во вторую пятницу', // Fri
        'во вторую субботу', // Sat
        'во второе воскресенье' // Sun
      ),
      ( // third
        'в третий понедельник', // Mon
        'в третий вторник', // Tue
        'в третью среду', // Wed
        'в третий четверг', // Thu
        'в третью пятницу', // Fri
        'в третью субботу', // Sat
        'в третье воскресенье' // Sun
      ),
      ( // fourth
        'в четвёртый понедельник', // Mon
        'в четвёртый вторник', // Tue
        'в четвёртую среду', // Wed
        'в четвёртый четверг', // Thu
        'в четвёртую пятницу', // Fri
        'в четвёртую субботу', // Sat
        'в четвёртое воскресенье' // Sun
      ),
      ( // fifth
        'в пятый понедельник', // Mon
        'в пятый вторник', // Tue
        'в пятую среду', // Wed
        'в пятый четверг', // Thu
        'в пятую пятницу', // Fri
        'в пятую субботу', // Sat
        'в пятое воскресенье' // Sun
      )
    );
    LastWeekdays: (
      'в последний понедельник', // Mon
      'в последний вторник', // Tue
      'в последнюю среду', // Wed
      'в последний четверг', // Thu
      'в последнюю пятницу', // Fri
      'в последнюю субботу', // Sat
      'в последнее воскресенье' // Sun
    )
  );

  // Turkish (tr)
  cTurkishTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Her saniye', // ctEverySecond
      'Her dakika%0:s', // ctEveryMinute
      'Her saat%0:s', // ctEveryHour
      ', 00. saniyede', // ctZeroSecondSuffix
      'Her gün saat %0:s', // ctEveryDayAt
      'Her hafta %0:s günleri saat %1:s', // ctEveryWeekOn
      'Her ay, %0:s, saat %1:s', // ctEveryMonthOnPhrase
      'Her ayın %0:s. günü saat %1:s', // ctEveryMonthOnDay
      'Her yıl %0:s ayında, %1:s, saat %2:s', // ctEveryYearOnPhrase
      'Her yıl %1:s %0:s günü saat %2:s', // ctEveryYearOnDay
      'Şunlardan herhangi biri: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Hariç: %1:s', // ctExcept
      'ayın son günü', // ctLastDay
      'ayın son hafta içi günü (Pzt–Cum)', // ctLastWeekday
      'ayın son gününe en yakın hafta içi günü (Pzt–Cum)', // ctNearestToLastDay
      'ayın %0:s. gününe en yakın hafta içi günü (Pzt–Cum)', // ctNearestWeekdayTo
      'ayın %0:s. gününe en yakın hafta içi günü (Pzt–Cum)', // ctWeekdayNearestDay
      'ayın %0:s. günü', // ctDay
      'haftanın %0:s numaralı her günü', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      'her ayın %0:s', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      'ayın %0:s', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' ve ', // ctListAnd
      ' veya ', // ctListOr
      'Saat %0:s%1:s, her gün', // ctComposedDaily
      'Saat %0:s%1:s, %2:s', // ctComposedDays
      'Saat %0:s%1:s, %2:s, ancak yalnızca o gün %3:s ise', // ctComposedAnd
      'Saat %0:s%1:s, %2:s ve ayrıca %3:s', // ctComposedOr
      'Zaman alanları %0:s%1:s, her gün', // ctComposedDailyFields
      'Zaman alanları %0:s%1:s, %2:s', // ctComposedDaysFields
      'Zaman alanları %0:s%1:s, %2:s, ancak yalnızca o gün %3:s ise', // ctComposedAndFields
      'Zaman alanları %0:s%1:s, %2:s ve ayrıca %3:s', // ctComposedOrFields
      '%0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s ayında', // ctMonthScopeOne
      '%0:s aylarında', // ctMonthScopeList
      ', %0:s', // ctScopeMonths
      ', %0:s yılında', // ctScopeYears
      ', %0:s yıllarında', // ctScopeYearList
      ', %1:s yılının %0:s', // ctScopeMonthsYears
      ', %1:s yıllarının %0:s', // ctScopeMonthsYearList
      '%0:s ve %1:s', // ctClockList2
      '%0:s, %1:s ve %2:s', // ctClockList3
      '%0:s, %1:s, %2:s ve %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s ve %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s ve %5:s', // ctClockList6
      '(saat: %0:s; dakika: %1:s; saniye: %2:s)', // ctTimeFields
      '(saat: %0:s; dakika: %1:s)', // ctTimeFieldsWithoutSeconds
      'herhangi bir değer', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Her %0:s saniyede bir', // pcOne
        'Her %0:s saniyede bir', // pcFew
        'Her %0:s saniyede bir', // pcMany
        'Her %0:s saniyede bir' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Her %0:s saniyede bir, %1:s. saniyeden başlayarak', // pcOne
        'Her %0:s saniyede bir, %1:s. saniyeden başlayarak', // pcFew
        'Her %0:s saniyede bir, %1:s. saniyeden başlayarak', // pcMany
        'Her %0:s saniyede bir, %1:s. saniyeden başlayarak' // pcOther
      ),
      ( // ccEveryMinutes
        'Her %0:s dakikada bir%1:s', // pcOne
        'Her %0:s dakikada bir%1:s', // pcFew
        'Her %0:s dakikada bir%1:s', // pcMany
        'Her %0:s dakikada bir%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Her %0:s dakikada bir, %1:s. dakikadan başlayarak%2:s', // pcOne
        'Her %0:s dakikada bir, %1:s. dakikadan başlayarak%2:s', // pcFew
        'Her %0:s dakikada bir, %1:s. dakikadan başlayarak%2:s', // pcMany
        'Her %0:s dakikada bir, %1:s. dakikadan başlayarak%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Her %0:s saatte bir%1:s', // pcOne
        'Her %0:s saatte bir%1:s', // pcFew
        'Her %0:s saatte bir%1:s', // pcMany
        'Her %0:s saatte bir%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Her %0:s saatte bir, %1:s. saatten başlayarak%2:s', // pcOne
        'Her %0:s saatte bir, %1:s. saatten başlayarak%2:s', // pcFew
        'Her %0:s saatte bir, %1:s. saatten başlayarak%2:s', // pcMany
        'Her %0:s saatte bir, %1:s. saatten başlayarak%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        'ayın son gününden %0:s gün önce', // pcOne
        'ayın son gününden %0:s gün önce', // pcFew
        'ayın son gününden %0:s gün önce', // pcMany
        'ayın son gününden %0:s gün önce' // pcOther
      ),
      ( // ccLastWeekdayMinus
        'ayın son hafta içi gününden %0:s hafta içi günü önce (Pzt–Cum)', // pcOne
        'ayın son hafta içi gününden %0:s hafta içi günü önce (Pzt–Cum)', // pcFew
        'ayın son hafta içi gününden %0:s hafta içi günü önce (Pzt–Cum)', // pcMany
        'ayın son hafta içi gününden %0:s hafta içi günü önce (Pzt–Cum)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'ayın son gününden %0:s gün önceki güne en yakın hafta içi günü (Pzt–Cum)', // pcOne
        'ayın son gününden %0:s gün önceki güne en yakın hafta içi günü (Pzt–Cum)', // pcFew
        'ayın son gününden %0:s gün önceki güne en yakın hafta içi günü (Pzt–Cum)', // pcMany
        'ayın son gününden %0:s gün önceki güne en yakın hafta içi günü (Pzt–Cum)' // pcOther
      )
    );
    Weekdays: (
      'Pazartesi', // Mon
      'Salı', // Tue
      'Çarşamba', // Wed
      'Perşembe', // Thu
      'Cuma', // Fri
      'Cumartesi', // Sat
      'Pazar' // Sun
    );
    EveryWeekdays: (
      'her Pazartesi', // Mon
      'her Salı', // Tue
      'her Çarşamba', // Wed
      'her Perşembe', // Thu
      'her Cuma', // Fri
      'her Cumartesi', // Sat
      'her Pazar' // Sun
    );
    MonthsWithDay: (
      'Ocak', // Jan
      'Şubat', // Feb
      'Mart', // Mar
      'Nisan', // Apr
      'Mayıs', // May
      'Haziran', // Jun
      'Temmuz', // Jul
      'Ağustos', // Aug
      'Eylül', // Sep
      'Ekim', // Oct
      'Kasım', // Nov
      'Aralık' // Dec
    );
    MonthsAlone: (
      'ocak', // Jan
      'şubat', // Feb
      'mart', // Mar
      'nisan', // Apr
      'mayıs', // May
      'haziran', // Jun
      'temmuz', // Jul
      'ağustos', // Aug
      'eylül', // Sep
      'ekim', // Oct
      'kasım', // Nov
      'aralık' // Dec
    );
    NthWeekdays: (
      ( // first
        'ilk Pazartesi günü', // Mon
        'ilk Salı günü', // Tue
        'ilk Çarşamba günü', // Wed
        'ilk Perşembe günü', // Thu
        'ilk Cuma günü', // Fri
        'ilk Cumartesi günü', // Sat
        'ilk Pazar günü' // Sun
      ),
      ( // second
        'ikinci Pazartesi günü', // Mon
        'ikinci Salı günü', // Tue
        'ikinci Çarşamba günü', // Wed
        'ikinci Perşembe günü', // Thu
        'ikinci Cuma günü', // Fri
        'ikinci Cumartesi günü', // Sat
        'ikinci Pazar günü' // Sun
      ),
      ( // third
        'üçüncü Pazartesi günü', // Mon
        'üçüncü Salı günü', // Tue
        'üçüncü Çarşamba günü', // Wed
        'üçüncü Perşembe günü', // Thu
        'üçüncü Cuma günü', // Fri
        'üçüncü Cumartesi günü', // Sat
        'üçüncü Pazar günü' // Sun
      ),
      ( // fourth
        'dördüncü Pazartesi günü', // Mon
        'dördüncü Salı günü', // Tue
        'dördüncü Çarşamba günü', // Wed
        'dördüncü Perşembe günü', // Thu
        'dördüncü Cuma günü', // Fri
        'dördüncü Cumartesi günü', // Sat
        'dördüncü Pazar günü' // Sun
      ),
      ( // fifth
        'beşinci Pazartesi günü', // Mon
        'beşinci Salı günü', // Tue
        'beşinci Çarşamba günü', // Wed
        'beşinci Perşembe günü', // Thu
        'beşinci Cuma günü', // Fri
        'beşinci Cumartesi günü', // Sat
        'beşinci Pazar günü' // Sun
      )
    );
    LastWeekdays: (
      'son Pazartesi günü', // Mon
      'son Salı günü', // Tue
      'son Çarşamba günü', // Wed
      'son Perşembe günü', // Thu
      'son Cuma günü', // Fri
      'son Cumartesi günü', // Sat
      'son Pazar günü' // Sun
    )
  );

  // Italian (it)
  cItalianTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Ogni secondo', // ctEverySecond
      'Ogni minuto%0:s', // ctEveryMinute
      'Ogni ora%0:s', // ctEveryHour
      ' al secondo 00', // ctZeroSecondSuffix
      'Ogni giorno alle %0:s', // ctEveryDayAt
      'Ogni settimana di %0:s alle %1:s', // ctEveryWeekOn
      'Ogni mese %0:s alle %1:s', // ctEveryMonthOnPhrase
      'Ogni mese il giorno %0:s alle %1:s', // ctEveryMonthOnDay
      'Ogni anno in %0:s, %1:s, alle %2:s', // ctEveryYearOnPhrase
      'Ogni anno il giorno %1:s %0:s alle %2:s', // ctEveryYearOnDay
      'Una qualsiasi delle regole: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Eccetto: %1:s', // ctExcept
      'l’ultimo giorno', // ctLastDay
      'l’ultimo giorno infrasettimanale (lun.–ven.)', // ctLastWeekday
      'il giorno infrasettimanale (lun.–ven.) più vicino all’ultimo giorno', // ctNearestToLastDay
      'il giorno infrasettimanale (lun.–ven.) più vicino al giorno %0:s', // ctNearestWeekdayTo
      'il giorno infrasettimanale (lun.–ven.) più vicino al giorno %0:s', // ctWeekdayNearestDay
      'il giorno %0:s', // ctDay
      'ogni giorno n. %0:s della settimana', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:sº', // ctDayNumberFirst
      '%0:s di ogni mese', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '%0:s del mese', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' e ', // ctListAnd
      ' o ', // ctListOr
      'Ogni giorno alle %0:s%1:s', // ctComposedDaily
      'Alle %0:s%1:s %2:s', // ctComposedDays
      'Alle %0:s%1:s %2:s, ma solo se è %3:s', // ctComposedAnd
      'Alle %0:s%1:s %2:s, e anche %3:s', // ctComposedOr
      'Ogni giorno negli orari %0:s%1:s', // ctComposedDailyFields
      'Negli orari %0:s%1:s %2:s', // ctComposedDaysFields
      'Negli orari %0:s%1:s %2:s, ma solo se è %3:s', // ctComposedAndFields
      'Negli orari %0:s%1:s %2:s, e anche %3:s', // ctComposedOrFields
      'ogni mese %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' in %0:s', // ctScopeMonths
      ' nel %0:s', // ctScopeYears
      ' negli anni %0:s', // ctScopeYearList
      ' in %0:s %1:s', // ctScopeMonthsYears
      ' in %0:s degli anni %1:s', // ctScopeMonthsYearList
      '%0:s e %1:s', // ctClockList2
      '%0:s, %1:s e %2:s', // ctClockList3
      '%0:s, %1:s, %2:s e %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s e %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s e %5:s', // ctClockList6
      '(ore: %0:s; minuti: %1:s; secondi: %2:s)', // ctTimeFields
      '(ore: %0:s; minuti: %1:s)', // ctTimeFieldsWithoutSeconds
      'qualsiasi', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Ogni %0:s secondo', // pcOne
        'Ogni %0:s secondi', // pcFew
        'Ogni %0:s secondi', // pcMany
        'Ogni %0:s secondi' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Ogni %0:s secondo a partire dal secondo %1:s', // pcOne
        'Ogni %0:s secondi a partire dal secondo %1:s', // pcFew
        'Ogni %0:s secondi a partire dal secondo %1:s', // pcMany
        'Ogni %0:s secondi a partire dal secondo %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Ogni %0:s minuto%1:s', // pcOne
        'Ogni %0:s minuti%1:s', // pcFew
        'Ogni %0:s minuti%1:s', // pcMany
        'Ogni %0:s minuti%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Ogni %0:s minuto a partire dal minuto %1:s%2:s', // pcOne
        'Ogni %0:s minuti a partire dal minuto %1:s%2:s', // pcFew
        'Ogni %0:s minuti a partire dal minuto %1:s%2:s', // pcMany
        'Ogni %0:s minuti a partire dal minuto %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Ogni %0:s ora%1:s', // pcOne
        'Ogni %0:s ore%1:s', // pcFew
        'Ogni %0:s ore%1:s', // pcMany
        'Ogni %0:s ore%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Ogni %0:s ora a partire dall’ora %1:s%2:s', // pcOne
        'Ogni %0:s ore a partire dall’ora %1:s%2:s', // pcFew
        'Ogni %0:s ore a partire dall’ora %1:s%2:s', // pcMany
        'Ogni %0:s ore a partire dall’ora %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s giorno prima dell’ultimo giorno', // pcOne
        '%0:s giorni prima dell’ultimo giorno', // pcFew
        '%0:s giorni prima dell’ultimo giorno', // pcMany
        '%0:s giorni prima dell’ultimo giorno' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s giorno infrasettimanale prima dell’ultimo giorno infrasettimanale (lun.–ven.)', // pcOne
        '%0:s giorni infrasettimanali prima dell’ultimo giorno infrasettimanale (lun.–ven.)', // pcFew
        '%0:s giorni infrasettimanali prima dell’ultimo giorno infrasettimanale (lun.–ven.)', // pcMany
        '%0:s giorni infrasettimanali prima dell’ultimo giorno infrasettimanale (lun.–ven.)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'il giorno infrasettimanale (lun.–ven.) più vicino alla data che cade %0:s giorno prima dell’ultimo giorno', // pcOne
        'il giorno infrasettimanale (lun.–ven.) più vicino alla data che cade %0:s giorni prima dell’ultimo giorno', // pcFew
        'il giorno infrasettimanale (lun.–ven.) più vicino alla data che cade %0:s giorni prima dell’ultimo giorno', // pcMany
        'il giorno infrasettimanale (lun.–ven.) più vicino alla data che cade %0:s giorni prima dell’ultimo giorno' // pcOther
      )
    );
    Weekdays: (
      'lunedì', // Mon
      'martedì', // Tue
      'mercoledì', // Wed
      'giovedì', // Thu
      'venerdì', // Fri
      'sabato', // Sat
      'domenica' // Sun
    );
    EveryWeekdays: (
      'ogni lunedì', // Mon
      'ogni martedì', // Tue
      'ogni mercoledì', // Wed
      'ogni giovedì', // Thu
      'ogni venerdì', // Fri
      'ogni sabato', // Sat
      'ogni domenica' // Sun
    );
    MonthsWithDay: (
      'gennaio', // Jan
      'febbraio', // Feb
      'marzo', // Mar
      'aprile', // Apr
      'maggio', // May
      'giugno', // Jun
      'luglio', // Jul
      'agosto', // Aug
      'settembre', // Sep
      'ottobre', // Oct
      'novembre', // Nov
      'dicembre' // Dec
    );
    MonthsAlone: (
      'gennaio', // Jan
      'febbraio', // Feb
      'marzo', // Mar
      'aprile', // Apr
      'maggio', // May
      'giugno', // Jun
      'luglio', // Jul
      'agosto', // Aug
      'settembre', // Sep
      'ottobre', // Oct
      'novembre', // Nov
      'dicembre' // Dec
    );
    NthWeekdays: (
      ( // first
        'il primo lunedì', // Mon
        'il primo martedì', // Tue
        'il primo mercoledì', // Wed
        'il primo giovedì', // Thu
        'il primo venerdì', // Fri
        'il primo sabato', // Sat
        'la prima domenica' // Sun
      ),
      ( // second
        'il secondo lunedì', // Mon
        'il secondo martedì', // Tue
        'il secondo mercoledì', // Wed
        'il secondo giovedì', // Thu
        'il secondo venerdì', // Fri
        'il secondo sabato', // Sat
        'la seconda domenica' // Sun
      ),
      ( // third
        'il terzo lunedì', // Mon
        'il terzo martedì', // Tue
        'il terzo mercoledì', // Wed
        'il terzo giovedì', // Thu
        'il terzo venerdì', // Fri
        'il terzo sabato', // Sat
        'la terza domenica' // Sun
      ),
      ( // fourth
        'il quarto lunedì', // Mon
        'il quarto martedì', // Tue
        'il quarto mercoledì', // Wed
        'il quarto giovedì', // Thu
        'il quarto venerdì', // Fri
        'il quarto sabato', // Sat
        'la quarta domenica' // Sun
      ),
      ( // fifth
        'il quinto lunedì', // Mon
        'il quinto martedì', // Tue
        'il quinto mercoledì', // Wed
        'il quinto giovedì', // Thu
        'il quinto venerdì', // Fri
        'il quinto sabato', // Sat
        'la quinta domenica' // Sun
      )
    );
    LastWeekdays: (
      'l’ultimo lunedì', // Mon
      'l’ultimo martedì', // Tue
      'l’ultimo mercoledì', // Wed
      'l’ultimo giovedì', // Thu
      'l’ultimo venerdì', // Fri
      'l’ultimo sabato', // Sat
      'l’ultima domenica' // Sun
    )
  );

  // Japanese (ja)
  cJapaneseTable: TCronLanguageTable = (
    PluralRule: prOtherOnly;
    Texts: (
      '毎秒', // ctEverySecond
      '毎分%0:s', // ctEveryMinute
      '毎時%0:s', // ctEveryHour
      '（00秒）', // ctZeroSecondSuffix
      '毎日%0:s', // ctEveryDayAt
      '毎週%0:sの%1:s', // ctEveryWeekOn
      '毎月%0:sの%1:s', // ctEveryMonthOnPhrase
      '毎月%0:s日の%1:s', // ctEveryMonthOnDay
      '毎年%0:sの%1:sの%2:s', // ctEveryYearOnPhrase
      '毎年%0:s%1:s日の%2:s', // ctEveryYearOnDay
      '次のいずれか：%0:s', // ctAnyOf
      '；', // ctUnionSeparator
      '%0:s。ただし次を除く：%1:s', // ctExcept
      '最終日', // ctLastDay
      '最終平日（月〜金）', // ctLastWeekday
      '最終日に最も近い平日（月〜金）', // ctNearestToLastDay
      '%0:s日に最も近い平日（月〜金）', // ctNearestWeekdayTo
      '平日（月〜金）のうち%0:s日に最も近い日', // ctWeekdayNearestDay
      '%0:s日', // ctDay
      '毎週%0:s番目の曜日', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '毎月%0:s', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      'その月の%0:s', // ctConditionMonthRelativeDay
      '、', // ctListComma
      'と', // ctListAnd
      'または', // ctListOr
      '毎日%0:s%1:s', // ctComposedDaily
      '%2:sの%0:s%1:s', // ctComposedDays
      '%2:sの%0:s%1:s（ただし%3:sの場合のみ）', // ctComposedAnd
      '%2:s、および%3:sの%0:s%1:s', // ctComposedOr
      '毎日%0:s%1:s', // ctComposedDailyFields
      '%2:sの%0:s%1:s', // ctComposedDaysFields
      '%2:sの%0:s%1:s（ただし%3:sの場合のみ）', // ctComposedAndFields
      '%2:s、および%3:sの%0:s%1:s', // ctComposedOrFields
      '毎月%0:s', // ctMonthDays
      '毎月%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      '（%0:sのみ）', // ctScopeMonths
      '（%0:s年のみ）', // ctScopeYears
      '（%0:s年のみ）', // ctScopeYearList
      '（%1:s年%0:sのみ）', // ctScopeMonthsYears
      '（%1:s年の%0:sのみ）', // ctScopeMonthsYearList
      '%0:sと%1:s', // ctClockList2
      '%0:s、%1:sと%2:s', // ctClockList3
      '%0:s、%1:s、%2:sと%3:s', // ctClockList4
      '%0:s、%1:s、%2:s、%3:sと%4:s', // ctClockList5
      '%0:s、%1:s、%2:s、%3:s、%4:sと%5:s', // ctClockList6
      '%0:s時%1:s分%2:s秒', // ctTimeFields
      '%0:s時%1:s分', // ctTimeFieldsWithoutSeconds
      '毎', // ctAnyValue
      '、', // ctNameSeparator
      '、' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        '%0:s秒ごと', // pcOne
        '%0:s秒ごと', // pcFew
        '%0:s秒ごと', // pcMany
        '%0:s秒ごと' // pcOther
      ),
      ( // ccEverySecondsFrom
        '毎分%1:s秒を起点に%0:s秒間隔', // pcOne
        '毎分%1:s秒を起点に%0:s秒間隔', // pcFew
        '毎分%1:s秒を起点に%0:s秒間隔', // pcMany
        '毎分%1:s秒を起点に%0:s秒間隔' // pcOther
      ),
      ( // ccEveryMinutes
        '%0:s分ごと%1:s', // pcOne
        '%0:s分ごと%1:s', // pcFew
        '%0:s分ごと%1:s', // pcMany
        '%0:s分ごと%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        '毎時%1:s分を起点に%0:s分間隔%2:s', // pcOne
        '毎時%1:s分を起点に%0:s分間隔%2:s', // pcFew
        '毎時%1:s分を起点に%0:s分間隔%2:s', // pcMany
        '毎時%1:s分を起点に%0:s分間隔%2:s' // pcOther
      ),
      ( // ccEveryHours
        '%0:s時間ごと%1:s', // pcOne
        '%0:s時間ごと%1:s', // pcFew
        '%0:s時間ごと%1:s', // pcMany
        '%0:s時間ごと%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        '毎日%1:s時を起点に%0:s時間間隔%2:s', // pcOne
        '毎日%1:s時を起点に%0:s時間間隔%2:s', // pcFew
        '毎日%1:s時を起点に%0:s時間間隔%2:s', // pcMany
        '毎日%1:s時を起点に%0:s時間間隔%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '最終日の%0:s日前', // pcOne
        '最終日の%0:s日前', // pcFew
        '最終日の%0:s日前', // pcMany
        '最終日の%0:s日前' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '最終平日（月〜金）から平日だけを数えて%0:s日前', // pcOne
        '最終平日（月〜金）から平日だけを数えて%0:s日前', // pcFew
        '最終平日（月〜金）から平日だけを数えて%0:s日前', // pcMany
        '最終平日（月〜金）から平日だけを数えて%0:s日前' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        '最終日の%0:s日前に最も近い平日（月〜金）', // pcOne
        '最終日の%0:s日前に最も近い平日（月〜金）', // pcFew
        '最終日の%0:s日前に最も近い平日（月〜金）', // pcMany
        '最終日の%0:s日前に最も近い平日（月〜金）' // pcOther
      )
    );
    Weekdays: (
      '月曜日', // Mon
      '火曜日', // Tue
      '水曜日', // Wed
      '木曜日', // Thu
      '金曜日', // Fri
      '土曜日', // Sat
      '日曜日' // Sun
    );
    EveryWeekdays: (
      '毎週月曜日', // Mon
      '毎週火曜日', // Tue
      '毎週水曜日', // Wed
      '毎週木曜日', // Thu
      '毎週金曜日', // Fri
      '毎週土曜日', // Sat
      '毎週日曜日' // Sun
    );
    MonthsWithDay: (
      '1月', // Jan
      '2月', // Feb
      '3月', // Mar
      '4月', // Apr
      '5月', // May
      '6月', // Jun
      '7月', // Jul
      '8月', // Aug
      '9月', // Sep
      '10月', // Oct
      '11月', // Nov
      '12月' // Dec
    );
    MonthsAlone: (
      '1月', // Jan
      '2月', // Feb
      '3月', // Mar
      '4月', // Apr
      '5月', // May
      '6月', // Jun
      '7月', // Jul
      '8月', // Aug
      '9月', // Sep
      '10月', // Oct
      '11月', // Nov
      '12月' // Dec
    );
    NthWeekdays: (
      ( // first
        '第1月曜日', // Mon
        '第1火曜日', // Tue
        '第1水曜日', // Wed
        '第1木曜日', // Thu
        '第1金曜日', // Fri
        '第1土曜日', // Sat
        '第1日曜日' // Sun
      ),
      ( // second
        '第2月曜日', // Mon
        '第2火曜日', // Tue
        '第2水曜日', // Wed
        '第2木曜日', // Thu
        '第2金曜日', // Fri
        '第2土曜日', // Sat
        '第2日曜日' // Sun
      ),
      ( // third
        '第3月曜日', // Mon
        '第3火曜日', // Tue
        '第3水曜日', // Wed
        '第3木曜日', // Thu
        '第3金曜日', // Fri
        '第3土曜日', // Sat
        '第3日曜日' // Sun
      ),
      ( // fourth
        '第4月曜日', // Mon
        '第4火曜日', // Tue
        '第4水曜日', // Wed
        '第4木曜日', // Thu
        '第4金曜日', // Fri
        '第4土曜日', // Sat
        '第4日曜日' // Sun
      ),
      ( // fifth
        '第5月曜日', // Mon
        '第5火曜日', // Tue
        '第5水曜日', // Wed
        '第5木曜日', // Thu
        '第5金曜日', // Fri
        '第5土曜日', // Sat
        '第5日曜日' // Sun
      )
    );
    LastWeekdays: (
      '最終月曜日', // Mon
      '最終火曜日', // Tue
      '最終水曜日', // Wed
      '最終木曜日', // Thu
      '最終金曜日', // Fri
      '最終土曜日', // Sat
      '最終日曜日' // Sun
    )
  );

  // Korean (ko)
  cKoreanTable: TCronLanguageTable = (
    PluralRule: prOtherOnly;
    Texts: (
      '매초', // ctEverySecond
      '매분%0:s', // ctEveryMinute
      '매시간%0:s', // ctEveryHour
      ' (00초)', // ctZeroSecondSuffix
      '매일 %0:s', // ctEveryDayAt
      '매주 %0:s %1:s', // ctEveryWeekOn
      '매월 %0:s %1:s', // ctEveryMonthOnPhrase
      '매월 %0:s일 %1:s', // ctEveryMonthOnDay
      '매년 %0:s %1:s %2:s', // ctEveryYearOnPhrase
      '매년 %0:s %1:s일 %2:s', // ctEveryYearOnDay
      '다음 중 하나: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. 단, 다음은 제외: %1:s', // ctExcept
      '마지막 날', // ctLastDay
      '마지막 평일(월~금)', // ctLastWeekday
      '마지막 날에 가장 가까운 평일(월~금)', // ctNearestToLastDay
      '%0:s일에 가장 가까운 평일(월~금)', // ctNearestWeekdayTo
      '평일(월~금) 중 %0:s일에 가장 가까운 날', // ctWeekdayNearestDay
      '%0:s일', // ctDay
      '매주 %0:s번째 요일', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '매월 %0:s', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '그 달의 %0:s', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' 및 ', // ctListAnd
      ' 또는 ', // ctListOr
      '매일 %0:s%1:s', // ctComposedDaily
      '%2:s %0:s%1:s', // ctComposedDays
      '%2:s %0:s%1:s (단, %3:s인 경우에만)', // ctComposedAnd
      '%2:s, 그리고 %3:s %0:s%1:s', // ctComposedOr
      '매일 %0:s%1:s', // ctComposedDailyFields
      '%2:s %0:s%1:s', // ctComposedDaysFields
      '%2:s %0:s%1:s (단, %3:s인 경우에만)', // ctComposedAndFields
      '%2:s, 그리고 %3:s %0:s%1:s', // ctComposedOrFields
      '매월 %0:s', // ctMonthDays
      '매월 %0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' (%0:s에만)', // ctScopeMonths
      ' (%0:s년에만)', // ctScopeYears
      ' (%0:s년에만)', // ctScopeYearList
      ' (%1:s년 %0:s에만)', // ctScopeMonthsYears
      ' (%1:s년 %0:s에만)', // ctScopeMonthsYearList
      '%0:s 및 %1:s', // ctClockList2
      '%0:s, %1:s 및 %2:s', // ctClockList3
      '%0:s, %1:s, %2:s 및 %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s 및 %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s 및 %5:s', // ctClockList6
      '%0:s시 %1:s분 %2:s초', // ctTimeFields
      '%0:s시 %1:s분', // ctTimeFieldsWithoutSeconds
      '매', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        '%0:s초마다', // pcOne
        '%0:s초마다', // pcFew
        '%0:s초마다', // pcMany
        '%0:s초마다' // pcOther
      ),
      ( // ccEverySecondsFrom
        '매분 %1:s초부터 %0:s초 간격', // pcOne
        '매분 %1:s초부터 %0:s초 간격', // pcFew
        '매분 %1:s초부터 %0:s초 간격', // pcMany
        '매분 %1:s초부터 %0:s초 간격' // pcOther
      ),
      ( // ccEveryMinutes
        '%0:s분마다%1:s', // pcOne
        '%0:s분마다%1:s', // pcFew
        '%0:s분마다%1:s', // pcMany
        '%0:s분마다%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        '매시간 %1:s분부터 %0:s분 간격으로%2:s', // pcOne
        '매시간 %1:s분부터 %0:s분 간격으로%2:s', // pcFew
        '매시간 %1:s분부터 %0:s분 간격으로%2:s', // pcMany
        '매시간 %1:s분부터 %0:s분 간격으로%2:s' // pcOther
      ),
      ( // ccEveryHours
        '%0:s시간마다%1:s', // pcOne
        '%0:s시간마다%1:s', // pcFew
        '%0:s시간마다%1:s', // pcMany
        '%0:s시간마다%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        '매일 %1:s시부터 %0:s시간 간격으로%2:s', // pcOne
        '매일 %1:s시부터 %0:s시간 간격으로%2:s', // pcFew
        '매일 %1:s시부터 %0:s시간 간격으로%2:s', // pcMany
        '매일 %1:s시부터 %0:s시간 간격으로%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '마지막 날 %0:s일 전', // pcOne
        '마지막 날 %0:s일 전', // pcFew
        '마지막 날 %0:s일 전', // pcMany
        '마지막 날 %0:s일 전' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '마지막 평일(월~금)에서 평일만 세어 %0:s일 전', // pcOne
        '마지막 평일(월~금)에서 평일만 세어 %0:s일 전', // pcFew
        '마지막 평일(월~금)에서 평일만 세어 %0:s일 전', // pcMany
        '마지막 평일(월~금)에서 평일만 세어 %0:s일 전' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        '마지막 날 %0:s일 전에 가장 가까운 평일(월~금)', // pcOne
        '마지막 날 %0:s일 전에 가장 가까운 평일(월~금)', // pcFew
        '마지막 날 %0:s일 전에 가장 가까운 평일(월~금)', // pcMany
        '마지막 날 %0:s일 전에 가장 가까운 평일(월~금)' // pcOther
      )
    );
    Weekdays: (
      '월요일', // Mon
      '화요일', // Tue
      '수요일', // Wed
      '목요일', // Thu
      '금요일', // Fri
      '토요일', // Sat
      '일요일' // Sun
    );
    EveryWeekdays: (
      '매주 월요일', // Mon
      '매주 화요일', // Tue
      '매주 수요일', // Wed
      '매주 목요일', // Thu
      '매주 금요일', // Fri
      '매주 토요일', // Sat
      '매주 일요일' // Sun
    );
    MonthsWithDay: (
      '1월', // Jan
      '2월', // Feb
      '3월', // Mar
      '4월', // Apr
      '5월', // May
      '6월', // Jun
      '7월', // Jul
      '8월', // Aug
      '9월', // Sep
      '10월', // Oct
      '11월', // Nov
      '12월' // Dec
    );
    MonthsAlone: (
      '1월', // Jan
      '2월', // Feb
      '3월', // Mar
      '4월', // Apr
      '5월', // May
      '6월', // Jun
      '7월', // Jul
      '8월', // Aug
      '9월', // Sep
      '10월', // Oct
      '11월', // Nov
      '12월' // Dec
    );
    NthWeekdays: (
      ( // first
        '첫째 월요일', // Mon
        '첫째 화요일', // Tue
        '첫째 수요일', // Wed
        '첫째 목요일', // Thu
        '첫째 금요일', // Fri
        '첫째 토요일', // Sat
        '첫째 일요일' // Sun
      ),
      ( // second
        '둘째 월요일', // Mon
        '둘째 화요일', // Tue
        '둘째 수요일', // Wed
        '둘째 목요일', // Thu
        '둘째 금요일', // Fri
        '둘째 토요일', // Sat
        '둘째 일요일' // Sun
      ),
      ( // third
        '셋째 월요일', // Mon
        '셋째 화요일', // Tue
        '셋째 수요일', // Wed
        '셋째 목요일', // Thu
        '셋째 금요일', // Fri
        '셋째 토요일', // Sat
        '셋째 일요일' // Sun
      ),
      ( // fourth
        '넷째 월요일', // Mon
        '넷째 화요일', // Tue
        '넷째 수요일', // Wed
        '넷째 목요일', // Thu
        '넷째 금요일', // Fri
        '넷째 토요일', // Sat
        '넷째 일요일' // Sun
      ),
      ( // fifth
        '다섯째 월요일', // Mon
        '다섯째 화요일', // Tue
        '다섯째 수요일', // Wed
        '다섯째 목요일', // Thu
        '다섯째 금요일', // Fri
        '다섯째 토요일', // Sat
        '다섯째 일요일' // Sun
      )
    );
    LastWeekdays: (
      '마지막 월요일', // Mon
      '마지막 화요일', // Tue
      '마지막 수요일', // Wed
      '마지막 목요일', // Thu
      '마지막 금요일', // Fri
      '마지막 토요일', // Sat
      '마지막 일요일' // Sun
    )
  );

  // Chinese (Simplified) (zh-Hans)
  cChineseSimplifiedTable: TCronLanguageTable = (
    PluralRule: prOtherOnly;
    Texts: (
      '每秒', // ctEverySecond
      '每分钟%0:s', // ctEveryMinute
      '每小时%0:s', // ctEveryHour
      '（第00秒）', // ctZeroSecondSuffix
      '每天%0:s', // ctEveryDayAt
      '每周%0:s的%1:s', // ctEveryWeekOn
      '每月%0:s的%1:s', // ctEveryMonthOnPhrase
      '每月%0:s日的%1:s', // ctEveryMonthOnDay
      '每年%0:s%1:s的%2:s', // ctEveryYearOnPhrase
      '每年%0:s%1:s日的%2:s', // ctEveryYearOnDay
      '以下任一：%0:s', // ctAnyOf
      '；', // ctUnionSeparator
      '%0:s。但不包括：%1:s', // ctExcept
      '最后一天', // ctLastDay
      '最后一个平日（周一至周五）', // ctLastWeekday
      '最接近最后一天的平日（周一至周五）', // ctNearestToLastDay
      '最接近%0:s日的平日（周一至周五）', // ctNearestWeekdayTo
      '最接近%0:s日的平日（周一至周五）', // ctWeekdayNearestDay
      '%0:s日', // ctDay
      '每周第%0:s天', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '每月%0:s', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '当月%0:s', // ctConditionMonthRelativeDay
      '、', // ctListComma
      '和', // ctListAnd
      '或', // ctListOr
      '每天%0:s%1:s', // ctComposedDaily
      '%2:s的%0:s%1:s', // ctComposedDays
      '%2:s的%0:s%1:s（仅当是%3:s时）', // ctComposedAnd
      '%2:s以及%3:s的%0:s%1:s', // ctComposedOr
      '每天%0:s%1:s', // ctComposedDailyFields
      '%2:s的%0:s%1:s', // ctComposedDaysFields
      '%2:s的%0:s%1:s（仅当是%3:s时）', // ctComposedAndFields
      '%2:s以及%3:s的%0:s%1:s', // ctComposedOrFields
      '每月%0:s', // ctMonthDays
      '每月%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      '（仅限%0:s）', // ctScopeMonths
      '（仅限%0:s年）', // ctScopeYears
      '（仅限%0:s年）', // ctScopeYearList
      '（仅限%1:s年%0:s）', // ctScopeMonthsYears
      '（仅限%1:s年的%0:s）', // ctScopeMonthsYearList
      '%0:s和%1:s', // ctClockList2
      '%0:s、%1:s和%2:s', // ctClockList3
      '%0:s、%1:s、%2:s和%3:s', // ctClockList4
      '%0:s、%1:s、%2:s、%3:s和%4:s', // ctClockList5
      '%0:s、%1:s、%2:s、%3:s、%4:s和%5:s', // ctClockList6
      '%0:s时%1:s分%2:s秒', // ctTimeFields
      '%0:s时%1:s分', // ctTimeFieldsWithoutSeconds
      '每', // ctAnyValue
      '、', // ctNameSeparator
      '、' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        '每%0:s秒', // pcOne
        '每%0:s秒', // pcFew
        '每%0:s秒', // pcMany
        '每%0:s秒' // pcOther
      ),
      ( // ccEverySecondsFrom
        '从第%1:s秒起每%0:s秒', // pcOne
        '从第%1:s秒起每%0:s秒', // pcFew
        '从第%1:s秒起每%0:s秒', // pcMany
        '从第%1:s秒起每%0:s秒' // pcOther
      ),
      ( // ccEveryMinutes
        '每%0:s分钟%1:s', // pcOne
        '每%0:s分钟%1:s', // pcFew
        '每%0:s分钟%1:s', // pcMany
        '每%0:s分钟%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        '从第%1:s分钟起每%0:s分钟%2:s', // pcOne
        '从第%1:s分钟起每%0:s分钟%2:s', // pcFew
        '从第%1:s分钟起每%0:s分钟%2:s', // pcMany
        '从第%1:s分钟起每%0:s分钟%2:s' // pcOther
      ),
      ( // ccEveryHours
        '每%0:s小时%1:s', // pcOne
        '每%0:s小时%1:s', // pcFew
        '每%0:s小时%1:s', // pcMany
        '每%0:s小时%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        '从%1:s时起每%0:s小时%2:s', // pcOne
        '从%1:s时起每%0:s小时%2:s', // pcFew
        '从%1:s时起每%0:s小时%2:s', // pcMany
        '从%1:s时起每%0:s小时%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '最后一天前%0:s天', // pcOne
        '最后一天前%0:s天', // pcFew
        '最后一天前%0:s天', // pcMany
        '最后一天前%0:s天' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '最后一个平日（周一至周五）前%0:s个平日', // pcOne
        '最后一个平日（周一至周五）前%0:s个平日', // pcFew
        '最后一个平日（周一至周五）前%0:s个平日', // pcMany
        '最后一个平日（周一至周五）前%0:s个平日' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        '最接近最后一天前%0:s天的平日（周一至周五）', // pcOne
        '最接近最后一天前%0:s天的平日（周一至周五）', // pcFew
        '最接近最后一天前%0:s天的平日（周一至周五）', // pcMany
        '最接近最后一天前%0:s天的平日（周一至周五）' // pcOther
      )
    );
    Weekdays: (
      '星期一', // Mon
      '星期二', // Tue
      '星期三', // Wed
      '星期四', // Thu
      '星期五', // Fri
      '星期六', // Sat
      '星期日' // Sun
    );
    EveryWeekdays: (
      '每周一', // Mon
      '每周二', // Tue
      '每周三', // Wed
      '每周四', // Thu
      '每周五', // Fri
      '每周六', // Sat
      '每周日' // Sun
    );
    MonthsWithDay: (
      '1月', // Jan
      '2月', // Feb
      '3月', // Mar
      '4月', // Apr
      '5月', // May
      '6月', // Jun
      '7月', // Jul
      '8月', // Aug
      '9月', // Sep
      '10月', // Oct
      '11月', // Nov
      '12月' // Dec
    );
    MonthsAlone: (
      '1月', // Jan
      '2月', // Feb
      '3月', // Mar
      '4月', // Apr
      '5月', // May
      '6月', // Jun
      '7月', // Jul
      '8月', // Aug
      '9月', // Sep
      '10月', // Oct
      '11月', // Nov
      '12月' // Dec
    );
    NthWeekdays: (
      ( // first
        '第一个星期一', // Mon
        '第一个星期二', // Tue
        '第一个星期三', // Wed
        '第一个星期四', // Thu
        '第一个星期五', // Fri
        '第一个星期六', // Sat
        '第一个星期日' // Sun
      ),
      ( // second
        '第二个星期一', // Mon
        '第二个星期二', // Tue
        '第二个星期三', // Wed
        '第二个星期四', // Thu
        '第二个星期五', // Fri
        '第二个星期六', // Sat
        '第二个星期日' // Sun
      ),
      ( // third
        '第三个星期一', // Mon
        '第三个星期二', // Tue
        '第三个星期三', // Wed
        '第三个星期四', // Thu
        '第三个星期五', // Fri
        '第三个星期六', // Sat
        '第三个星期日' // Sun
      ),
      ( // fourth
        '第四个星期一', // Mon
        '第四个星期二', // Tue
        '第四个星期三', // Wed
        '第四个星期四', // Thu
        '第四个星期五', // Fri
        '第四个星期六', // Sat
        '第四个星期日' // Sun
      ),
      ( // fifth
        '第五个星期一', // Mon
        '第五个星期二', // Tue
        '第五个星期三', // Wed
        '第五个星期四', // Thu
        '第五个星期五', // Fri
        '第五个星期六', // Sat
        '第五个星期日' // Sun
      )
    );
    LastWeekdays: (
      '最后一个星期一', // Mon
      '最后一个星期二', // Tue
      '最后一个星期三', // Wed
      '最后一个星期四', // Thu
      '最后一个星期五', // Fri
      '最后一个星期六', // Sat
      '最后一个星期日' // Sun
    )
  );

  // Chinese (Traditional) (zh-Hant)
  cChineseTraditionalTable: TCronLanguageTable = (
    PluralRule: prOtherOnly;
    Texts: (
      '每秒', // ctEverySecond
      '每分鐘%0:s', // ctEveryMinute
      '每小時%0:s', // ctEveryHour
      '（第00秒）', // ctZeroSecondSuffix
      '每天%0:s', // ctEveryDayAt
      '每週%0:s的%1:s', // ctEveryWeekOn
      '每月%0:s的%1:s', // ctEveryMonthOnPhrase
      '每月%0:s日的%1:s', // ctEveryMonthOnDay
      '每年%0:s%1:s的%2:s', // ctEveryYearOnPhrase
      '每年%0:s%1:s日的%2:s', // ctEveryYearOnDay
      '以下任一：%0:s', // ctAnyOf
      '；', // ctUnionSeparator
      '%0:s。但不包括：%1:s', // ctExcept
      '最後一天', // ctLastDay
      '最後一個平日（週一至週五）', // ctLastWeekday
      '最接近最後一天的平日（週一至週五）', // ctNearestToLastDay
      '最接近%0:s日的平日（週一至週五）', // ctNearestWeekdayTo
      '最接近%0:s日的平日（週一至週五）', // ctWeekdayNearestDay
      '%0:s日', // ctDay
      '每週第%0:s天', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '每月%0:s', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '當月%0:s', // ctConditionMonthRelativeDay
      '、', // ctListComma
      '和', // ctListAnd
      '或', // ctListOr
      '每天%0:s%1:s', // ctComposedDaily
      '%2:s的%0:s%1:s', // ctComposedDays
      '%2:s的%0:s%1:s（僅當是%3:s時）', // ctComposedAnd
      '%2:s以及%3:s的%0:s%1:s', // ctComposedOr
      '每天%0:s%1:s', // ctComposedDailyFields
      '%2:s的%0:s%1:s', // ctComposedDaysFields
      '%2:s的%0:s%1:s（僅當是%3:s時）', // ctComposedAndFields
      '%2:s以及%3:s的%0:s%1:s', // ctComposedOrFields
      '每月%0:s', // ctMonthDays
      '每月%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      '（僅限%0:s）', // ctScopeMonths
      '（僅限%0:s年）', // ctScopeYears
      '（僅限%0:s年）', // ctScopeYearList
      '（僅限%1:s年%0:s）', // ctScopeMonthsYears
      '（僅限%1:s年的%0:s）', // ctScopeMonthsYearList
      '%0:s和%1:s', // ctClockList2
      '%0:s、%1:s和%2:s', // ctClockList3
      '%0:s、%1:s、%2:s和%3:s', // ctClockList4
      '%0:s、%1:s、%2:s、%3:s和%4:s', // ctClockList5
      '%0:s、%1:s、%2:s、%3:s、%4:s和%5:s', // ctClockList6
      '%0:s時%1:s分%2:s秒', // ctTimeFields
      '%0:s時%1:s分', // ctTimeFieldsWithoutSeconds
      '每', // ctAnyValue
      '、', // ctNameSeparator
      '、' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        '每%0:s秒', // pcOne
        '每%0:s秒', // pcFew
        '每%0:s秒', // pcMany
        '每%0:s秒' // pcOther
      ),
      ( // ccEverySecondsFrom
        '從第%1:s秒起每%0:s秒', // pcOne
        '從第%1:s秒起每%0:s秒', // pcFew
        '從第%1:s秒起每%0:s秒', // pcMany
        '從第%1:s秒起每%0:s秒' // pcOther
      ),
      ( // ccEveryMinutes
        '每%0:s分鐘%1:s', // pcOne
        '每%0:s分鐘%1:s', // pcFew
        '每%0:s分鐘%1:s', // pcMany
        '每%0:s分鐘%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        '從第%1:s分鐘起每%0:s分鐘%2:s', // pcOne
        '從第%1:s分鐘起每%0:s分鐘%2:s', // pcFew
        '從第%1:s分鐘起每%0:s分鐘%2:s', // pcMany
        '從第%1:s分鐘起每%0:s分鐘%2:s' // pcOther
      ),
      ( // ccEveryHours
        '每%0:s小時%1:s', // pcOne
        '每%0:s小時%1:s', // pcFew
        '每%0:s小時%1:s', // pcMany
        '每%0:s小時%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        '從%1:s時起每%0:s小時%2:s', // pcOne
        '從%1:s時起每%0:s小時%2:s', // pcFew
        '從%1:s時起每%0:s小時%2:s', // pcMany
        '從%1:s時起每%0:s小時%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '最後一天前%0:s天', // pcOne
        '最後一天前%0:s天', // pcFew
        '最後一天前%0:s天', // pcMany
        '最後一天前%0:s天' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '最後一個平日（週一至週五）前%0:s個平日', // pcOne
        '最後一個平日（週一至週五）前%0:s個平日', // pcFew
        '最後一個平日（週一至週五）前%0:s個平日', // pcMany
        '最後一個平日（週一至週五）前%0:s個平日' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        '最接近最後一天前%0:s天的平日（週一至週五）', // pcOne
        '最接近最後一天前%0:s天的平日（週一至週五）', // pcFew
        '最接近最後一天前%0:s天的平日（週一至週五）', // pcMany
        '最接近最後一天前%0:s天的平日（週一至週五）' // pcOther
      )
    );
    Weekdays: (
      '星期一', // Mon
      '星期二', // Tue
      '星期三', // Wed
      '星期四', // Thu
      '星期五', // Fri
      '星期六', // Sat
      '星期日' // Sun
    );
    EveryWeekdays: (
      '每週一', // Mon
      '每週二', // Tue
      '每週三', // Wed
      '每週四', // Thu
      '每週五', // Fri
      '每週六', // Sat
      '每週日' // Sun
    );
    MonthsWithDay: (
      '1月', // Jan
      '2月', // Feb
      '3月', // Mar
      '4月', // Apr
      '5月', // May
      '6月', // Jun
      '7月', // Jul
      '8月', // Aug
      '9月', // Sep
      '10月', // Oct
      '11月', // Nov
      '12月' // Dec
    );
    MonthsAlone: (
      '1月', // Jan
      '2月', // Feb
      '3月', // Mar
      '4月', // Apr
      '5月', // May
      '6月', // Jun
      '7月', // Jul
      '8月', // Aug
      '9月', // Sep
      '10月', // Oct
      '11月', // Nov
      '12月' // Dec
    );
    NthWeekdays: (
      ( // first
        '第一個星期一', // Mon
        '第一個星期二', // Tue
        '第一個星期三', // Wed
        '第一個星期四', // Thu
        '第一個星期五', // Fri
        '第一個星期六', // Sat
        '第一個星期日' // Sun
      ),
      ( // second
        '第二個星期一', // Mon
        '第二個星期二', // Tue
        '第二個星期三', // Wed
        '第二個星期四', // Thu
        '第二個星期五', // Fri
        '第二個星期六', // Sat
        '第二個星期日' // Sun
      ),
      ( // third
        '第三個星期一', // Mon
        '第三個星期二', // Tue
        '第三個星期三', // Wed
        '第三個星期四', // Thu
        '第三個星期五', // Fri
        '第三個星期六', // Sat
        '第三個星期日' // Sun
      ),
      ( // fourth
        '第四個星期一', // Mon
        '第四個星期二', // Tue
        '第四個星期三', // Wed
        '第四個星期四', // Thu
        '第四個星期五', // Fri
        '第四個星期六', // Sat
        '第四個星期日' // Sun
      ),
      ( // fifth
        '第五個星期一', // Mon
        '第五個星期二', // Tue
        '第五個星期三', // Wed
        '第五個星期四', // Thu
        '第五個星期五', // Fri
        '第五個星期六', // Sat
        '第五個星期日' // Sun
      )
    );
    LastWeekdays: (
      '最後一個星期一', // Mon
      '最後一個星期二', // Tue
      '最後一個星期三', // Wed
      '最後一個星期四', // Thu
      '最後一個星期五', // Fri
      '最後一個星期六', // Sat
      '最後一個星期日' // Sun
    )
  );

  // Portuguese (Brazil) (pt-BR)
  cPortugueseBrazilTable: TCronLanguageTable = (
    PluralRule: prZeroOneOther;
    Texts: (
      'A cada segundo', // ctEverySecond
      'A cada minuto%0:s', // ctEveryMinute
      'A cada hora%0:s', // ctEveryHour
      ' no segundo 00', // ctZeroSecondSuffix
      'Todos os dias às %0:s', // ctEveryDayAt
      'Semanalmente (%0:s) às %1:s', // ctEveryWeekOn
      'Todo mês %0:s às %1:s', // ctEveryMonthOnPhrase
      'Todo mês no dia %0:s às %1:s', // ctEveryMonthOnDay
      'Todo ano em %0:s, %1:s, às %2:s', // ctEveryYearOnPhrase
      'Todo ano no dia %1:s de %0:s às %2:s', // ctEveryYearOnDay
      'Qualquer uma das regras: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Exceto: %1:s', // ctExcept
      'no último dia', // ctLastDay
      'no último dia de semana (seg.–sex.)', // ctLastWeekday
      'no dia de semana (seg.–sex.) mais próximo do último dia', // ctNearestToLastDay
      'no dia de semana (seg.–sex.) mais próximo do dia %0:s', // ctNearestWeekdayTo
      'no dia de semana (seg.–sex.) mais próximo do dia %0:s', // ctWeekdayNearestDay
      'no dia %0:s', // ctDay
      'todo dia nº %0:s da semana', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:sº', // ctDayNumberFirst
      'n%0:s de cada mês', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '%0:s do mês', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' e ', // ctListAnd
      ' ou ', // ctListOr
      'Todos os dias às %0:s%1:s', // ctComposedDaily
      'Às %0:s%1:s %2:s', // ctComposedDays
      'Às %0:s%1:s %2:s, mas somente se for %3:s', // ctComposedAnd
      'Às %0:s%1:s %2:s e também %3:s', // ctComposedOr
      'Todos os dias nos horários %0:s%1:s', // ctComposedDailyFields
      'Nos horários %0:s%1:s %2:s', // ctComposedDaysFields
      'Nos horários %0:s%1:s %2:s, mas somente se for %3:s', // ctComposedAndFields
      'Nos horários %0:s%1:s %2:s e também %3:s', // ctComposedOrFields
      'todo mês %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' em %0:s', // ctScopeMonths
      ' em %0:s', // ctScopeYears
      ' em %0:s', // ctScopeYearList
      ' em %0:s de %1:s', // ctScopeMonthsYears
      ' em %0:s de %1:s', // ctScopeMonthsYearList
      '%0:s e %1:s', // ctClockList2
      '%0:s, %1:s e %2:s', // ctClockList3
      '%0:s, %1:s, %2:s e %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s e %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s e %5:s', // ctClockList6
      '(horas: %0:s; minutos: %1:s; segundos: %2:s)', // ctTimeFields
      '(horas: %0:s; minutos: %1:s)', // ctTimeFieldsWithoutSeconds
      'qualquer', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'A cada %0:s segundo', // pcOne
        'A cada %0:s segundos', // pcFew
        'A cada %0:s segundos', // pcMany
        'A cada %0:s segundos' // pcOther
      ),
      ( // ccEverySecondsFrom
        'A cada %0:s segundo a partir do segundo %1:s', // pcOne
        'A cada %0:s segundos a partir do segundo %1:s', // pcFew
        'A cada %0:s segundos a partir do segundo %1:s', // pcMany
        'A cada %0:s segundos a partir do segundo %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'A cada %0:s minuto%1:s', // pcOne
        'A cada %0:s minutos%1:s', // pcFew
        'A cada %0:s minutos%1:s', // pcMany
        'A cada %0:s minutos%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'A cada %0:s minuto a partir do minuto %1:s%2:s', // pcOne
        'A cada %0:s minutos a partir do minuto %1:s%2:s', // pcFew
        'A cada %0:s minutos a partir do minuto %1:s%2:s', // pcMany
        'A cada %0:s minutos a partir do minuto %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'A cada %0:s hora%1:s', // pcOne
        'A cada %0:s horas%1:s', // pcFew
        'A cada %0:s horas%1:s', // pcMany
        'A cada %0:s horas%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'A cada %0:s hora a partir da hora %1:s%2:s', // pcOne
        'A cada %0:s horas a partir da hora %1:s%2:s', // pcFew
        'A cada %0:s horas a partir da hora %1:s%2:s', // pcMany
        'A cada %0:s horas a partir da hora %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s dia antes do último dia', // pcOne
        '%0:s dias antes do último dia', // pcFew
        '%0:s dias antes do último dia', // pcMany
        '%0:s dias antes do último dia' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s dia de semana antes do último dia de semana (seg.–sex.)', // pcOne
        '%0:s dias de semana antes do último dia de semana (seg.–sex.)', // pcFew
        '%0:s dias de semana antes do último dia de semana (seg.–sex.)', // pcMany
        '%0:s dias de semana antes do último dia de semana (seg.–sex.)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'no dia de semana (seg.–sex.) mais próximo da data que cai %0:s dia antes do último dia', // pcOne
        'no dia de semana (seg.–sex.) mais próximo da data que cai %0:s dias antes do último dia', // pcFew
        'no dia de semana (seg.–sex.) mais próximo da data que cai %0:s dias antes do último dia', // pcMany
        'no dia de semana (seg.–sex.) mais próximo da data que cai %0:s dias antes do último dia' // pcOther
      )
    );
    Weekdays: (
      'segunda-feira', // Mon
      'terça-feira', // Tue
      'quarta-feira', // Wed
      'quinta-feira', // Thu
      'sexta-feira', // Fri
      'sábado', // Sat
      'domingo' // Sun
    );
    EveryWeekdays: (
      'toda segunda-feira', // Mon
      'toda terça-feira', // Tue
      'toda quarta-feira', // Wed
      'toda quinta-feira', // Thu
      'toda sexta-feira', // Fri
      'todo sábado', // Sat
      'todo domingo' // Sun
    );
    MonthsWithDay: (
      'janeiro', // Jan
      'fevereiro', // Feb
      'março', // Mar
      'abril', // Apr
      'maio', // May
      'junho', // Jun
      'julho', // Jul
      'agosto', // Aug
      'setembro', // Sep
      'outubro', // Oct
      'novembro', // Nov
      'dezembro' // Dec
    );
    MonthsAlone: (
      'janeiro', // Jan
      'fevereiro', // Feb
      'março', // Mar
      'abril', // Apr
      'maio', // May
      'junho', // Jun
      'julho', // Jul
      'agosto', // Aug
      'setembro', // Sep
      'outubro', // Oct
      'novembro', // Nov
      'dezembro' // Dec
    );
    NthWeekdays: (
      ( // first
        'a primeira segunda-feira', // Mon
        'a primeira terça-feira', // Tue
        'a primeira quarta-feira', // Wed
        'a primeira quinta-feira', // Thu
        'a primeira sexta-feira', // Fri
        'o primeiro sábado', // Sat
        'o primeiro domingo' // Sun
      ),
      ( // second
        'a segunda segunda-feira', // Mon
        'a segunda terça-feira', // Tue
        'a segunda quarta-feira', // Wed
        'a segunda quinta-feira', // Thu
        'a segunda sexta-feira', // Fri
        'o segundo sábado', // Sat
        'o segundo domingo' // Sun
      ),
      ( // third
        'a terceira segunda-feira', // Mon
        'a terceira terça-feira', // Tue
        'a terceira quarta-feira', // Wed
        'a terceira quinta-feira', // Thu
        'a terceira sexta-feira', // Fri
        'o terceiro sábado', // Sat
        'o terceiro domingo' // Sun
      ),
      ( // fourth
        'a quarta segunda-feira', // Mon
        'a quarta terça-feira', // Tue
        'a quarta quarta-feira', // Wed
        'a quarta quinta-feira', // Thu
        'a quarta sexta-feira', // Fri
        'o quarto sábado', // Sat
        'o quarto domingo' // Sun
      ),
      ( // fifth
        'a quinta segunda-feira', // Mon
        'a quinta terça-feira', // Tue
        'a quinta quarta-feira', // Wed
        'a quinta quinta-feira', // Thu
        'a quinta sexta-feira', // Fri
        'o quinto sábado', // Sat
        'o quinto domingo' // Sun
      )
    );
    LastWeekdays: (
      'a última segunda-feira', // Mon
      'a última terça-feira', // Tue
      'a última quarta-feira', // Wed
      'a última quinta-feira', // Thu
      'a última sexta-feira', // Fri
      'o último sábado', // Sat
      'o último domingo' // Sun
    )
  );

  // Spanish (Latin America) (es-419)
  cSpanishLatinAmericaTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Cada segundo', // ctEverySecond
      'Cada minuto%0:s', // ctEveryMinute
      'Cada hora%0:s', // ctEveryHour
      ' en el segundo 00', // ctZeroSecondSuffix
      'Todos los días a las %0:s', // ctEveryDayAt
      'Cada semana el %0:s a las %1:s', // ctEveryWeekOn
      'Cada mes %0:s a las %1:s', // ctEveryMonthOnPhrase
      'Cada mes el día %0:s a las %1:s', // ctEveryMonthOnDay
      'Cada año en %0:s, %1:s, a las %2:s', // ctEveryYearOnPhrase
      'Cada año el %1:s de %0:s a las %2:s', // ctEveryYearOnDay
      'Cualquiera de estas reglas: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Excepto: %1:s', // ctExcept
      'el último día', // ctLastDay
      'el último día de semana (lun.–vie.)', // ctLastWeekday
      'el día de semana (lun.–vie.) más cercano al último día', // ctNearestToLastDay
      'el día de semana (lun.–vie.) más cercano al día %0:s', // ctNearestWeekdayTo
      'el día de semana (lun.–vie.) más cercano al día %0:s', // ctWeekdayNearestDay
      'el día %0:s', // ctDay
      'cada día n.º %0:s de la semana', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s de cada mes', // ctMonthRelativeDay
      'un %0:s', // ctConditionWeekday
      '%0:s del mes', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' y ', // ctListAnd
      ' o ', // ctListOr
      'Todos los días a las %0:s%1:s', // ctComposedDaily
      'A las %0:s%1:s %2:s', // ctComposedDays
      'A las %0:s%1:s %2:s, pero solo si es %3:s', // ctComposedAnd
      'A las %0:s%1:s %2:s, y también %3:s', // ctComposedOr
      'Todos los días en los horarios %0:s%1:s', // ctComposedDailyFields
      'En los horarios %0:s%1:s %2:s', // ctComposedDaysFields
      'En los horarios %0:s%1:s %2:s, pero solo si es %3:s', // ctComposedAndFields
      'En los horarios %0:s%1:s %2:s, y también %3:s', // ctComposedOrFields
      'cada mes %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' en %0:s', // ctScopeMonths
      ' en %0:s', // ctScopeYears
      ' en %0:s', // ctScopeYearList
      ' en %0:s de %1:s', // ctScopeMonthsYears
      ' en %0:s de %1:s', // ctScopeMonthsYearList
      '%0:s y %1:s', // ctClockList2
      '%0:s, %1:s y %2:s', // ctClockList3
      '%0:s, %1:s, %2:s y %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s y %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s y %5:s', // ctClockList6
      '(horas: %0:s; minutos: %1:s; segundos: %2:s)', // ctTimeFields
      '(horas: %0:s; minutos: %1:s)', // ctTimeFieldsWithoutSeconds
      'cualquiera', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Cada %0:s segundo', // pcOne
        'Cada %0:s segundos', // pcFew
        'Cada %0:s segundos', // pcMany
        'Cada %0:s segundos' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Cada %0:s segundo a partir del segundo %1:s', // pcOne
        'Cada %0:s segundos a partir del segundo %1:s', // pcFew
        'Cada %0:s segundos a partir del segundo %1:s', // pcMany
        'Cada %0:s segundos a partir del segundo %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Cada %0:s minuto%1:s', // pcOne
        'Cada %0:s minutos%1:s', // pcFew
        'Cada %0:s minutos%1:s', // pcMany
        'Cada %0:s minutos%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Cada %0:s minuto a partir del minuto %1:s%2:s', // pcOne
        'Cada %0:s minutos a partir del minuto %1:s%2:s', // pcFew
        'Cada %0:s minutos a partir del minuto %1:s%2:s', // pcMany
        'Cada %0:s minutos a partir del minuto %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Cada %0:s hora%1:s', // pcOne
        'Cada %0:s horas%1:s', // pcFew
        'Cada %0:s horas%1:s', // pcMany
        'Cada %0:s horas%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Cada %0:s hora a partir de la hora %1:s%2:s', // pcOne
        'Cada %0:s horas a partir de la hora %1:s%2:s', // pcFew
        'Cada %0:s horas a partir de la hora %1:s%2:s', // pcMany
        'Cada %0:s horas a partir de la hora %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s día antes del último día', // pcOne
        '%0:s días antes del último día', // pcFew
        '%0:s días antes del último día', // pcMany
        '%0:s días antes del último día' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s día de semana antes del último día de semana (lun.–vie.)', // pcOne
        '%0:s días de semana antes del último día de semana (lun.–vie.)', // pcFew
        '%0:s días de semana antes del último día de semana (lun.–vie.)', // pcMany
        '%0:s días de semana antes del último día de semana (lun.–vie.)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'el día de semana (lun.–vie.) más cercano a la fecha que cae %0:s día antes del último día', // pcOne
        'el día de semana (lun.–vie.) más cercano a la fecha que cae %0:s días antes del último día', // pcFew
        'el día de semana (lun.–vie.) más cercano a la fecha que cae %0:s días antes del último día', // pcMany
        'el día de semana (lun.–vie.) más cercano a la fecha que cae %0:s días antes del último día' // pcOther
      )
    );
    Weekdays: (
      'lunes', // Mon
      'martes', // Tue
      'miércoles', // Wed
      'jueves', // Thu
      'viernes', // Fri
      'sábado', // Sat
      'domingo' // Sun
    );
    EveryWeekdays: (
      'cada lunes', // Mon
      'cada martes', // Tue
      'cada miércoles', // Wed
      'cada jueves', // Thu
      'cada viernes', // Fri
      'cada sábado', // Sat
      'cada domingo' // Sun
    );
    MonthsWithDay: (
      'enero', // Jan
      'febrero', // Feb
      'marzo', // Mar
      'abril', // Apr
      'mayo', // May
      'junio', // Jun
      'julio', // Jul
      'agosto', // Aug
      'septiembre', // Sep
      'octubre', // Oct
      'noviembre', // Nov
      'diciembre' // Dec
    );
    MonthsAlone: (
      'enero', // Jan
      'febrero', // Feb
      'marzo', // Mar
      'abril', // Apr
      'mayo', // May
      'junio', // Jun
      'julio', // Jul
      'agosto', // Aug
      'septiembre', // Sep
      'octubre', // Oct
      'noviembre', // Nov
      'diciembre' // Dec
    );
    NthWeekdays: (
      ( // first
        'el primer lunes', // Mon
        'el primer martes', // Tue
        'el primer miércoles', // Wed
        'el primer jueves', // Thu
        'el primer viernes', // Fri
        'el primer sábado', // Sat
        'el primer domingo' // Sun
      ),
      ( // second
        'el segundo lunes', // Mon
        'el segundo martes', // Tue
        'el segundo miércoles', // Wed
        'el segundo jueves', // Thu
        'el segundo viernes', // Fri
        'el segundo sábado', // Sat
        'el segundo domingo' // Sun
      ),
      ( // third
        'el tercer lunes', // Mon
        'el tercer martes', // Tue
        'el tercer miércoles', // Wed
        'el tercer jueves', // Thu
        'el tercer viernes', // Fri
        'el tercer sábado', // Sat
        'el tercer domingo' // Sun
      ),
      ( // fourth
        'el cuarto lunes', // Mon
        'el cuarto martes', // Tue
        'el cuarto miércoles', // Wed
        'el cuarto jueves', // Thu
        'el cuarto viernes', // Fri
        'el cuarto sábado', // Sat
        'el cuarto domingo' // Sun
      ),
      ( // fifth
        'el quinto lunes', // Mon
        'el quinto martes', // Tue
        'el quinto miércoles', // Wed
        'el quinto jueves', // Thu
        'el quinto viernes', // Fri
        'el quinto sábado', // Sat
        'el quinto domingo' // Sun
      )
    );
    LastWeekdays: (
      'el último lunes', // Mon
      'el último martes', // Tue
      'el último miércoles', // Wed
      'el último jueves', // Thu
      'el último viernes', // Fri
      'el último sábado', // Sat
      'el último domingo' // Sun
    )
  );

  // Polish (pl)
  cPolishTable: TCronLanguageTable = (
    PluralRule: prPolish;
    Texts: (
      'Co sekundę', // ctEverySecond
      'Co minutę%0:s', // ctEveryMinute
      'Co godzinę%0:s', // ctEveryHour
      ' w sekundzie 00', // ctZeroSecondSuffix
      'Codziennie o %0:s', // ctEveryDayAt
      'Co tydzień %0:s o %1:s', // ctEveryWeekOn
      'Co miesiąc %0:s o %1:s', // ctEveryMonthOnPhrase
      'Co miesiąc %0:s. dnia o %1:s', // ctEveryMonthOnDay
      'Co roku %0:s %1:s o %2:s', // ctEveryYearOnPhrase
      'Co roku %1:s %0:s o %2:s', // ctEveryYearOnDay
      'Dowolna z reguł: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Z wyjątkiem: %1:s', // ctExcept
      'w ostatni dzień', // ctLastDay
      'w ostatni dzień powszedni (pon.–pt.)', // ctLastWeekday
      'w dzień powszedni (pon.–pt.) najbliższy ostatniemu dniu', // ctNearestToLastDay
      'w dzień powszedni (pon.–pt.) najbliższy %0:s. dniu', // ctNearestWeekdayTo
      'w dzień powszedni (pon.–pt.) najbliższy %0:s. dniu', // ctWeekdayNearestDay
      '%0:s. dnia', // ctDay
      'w każdy dzień tygodnia nr %0:s', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s każdego miesiąca', // ctMonthRelativeDay
      '%0:s', // ctConditionWeekday
      '%0:s miesiąca', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' i ', // ctListAnd
      ' lub ', // ctListOr
      'Codziennie o %0:s%1:s', // ctComposedDaily
      'O %0:s%1:s %2:s', // ctComposedDays
      'O %0:s%1:s %2:s, ale tylko jeśli ten dzień przypada %3:s', // ctComposedAnd
      'O %0:s%1:s %2:s, a także %3:s', // ctComposedOr
      'Codziennie o %0:s%1:s', // ctComposedDailyFields
      'O %0:s%1:s %2:s', // ctComposedDaysFields
      'O %0:s%1:s %2:s, ale tylko jeśli ten dzień przypada %3:s', // ctComposedAndFields
      'O %0:s%1:s %2:s, a także %3:s', // ctComposedOrFields
      'co miesiąc %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' %0:s', // ctScopeMonths
      ' w %0:s r.', // ctScopeYears
      ' w latach %0:s', // ctScopeYearList
      ' %0:s %1:s r.', // ctScopeMonthsYears
      ' %0:s w latach %1:s', // ctScopeMonthsYearList
      '%0:s i %1:s', // ctClockList2
      '%0:s, %1:s i %2:s', // ctClockList3
      '%0:s, %1:s, %2:s i %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s i %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s i %5:s', // ctClockList6
      'godz. %0:s; min. %1:s; sek. %2:s', // ctTimeFields
      'godz. %0:s; min. %1:s', // ctTimeFieldsWithoutSeconds
      'dowolnej', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Co %0:s sekundę', // pcOne
        'Co %0:s sekundy', // pcFew
        'Co %0:s sekund', // pcMany
        'Co %0:s sekund' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Co %0:s sekundę od sekundy %1:s', // pcOne
        'Co %0:s sekundy od sekundy %1:s', // pcFew
        'Co %0:s sekund od sekundy %1:s', // pcMany
        'Co %0:s sekund od sekundy %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Co %0:s minutę%1:s', // pcOne
        'Co %0:s minuty%1:s', // pcFew
        'Co %0:s minut%1:s', // pcMany
        'Co %0:s minut%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Co %0:s minutę od minuty %1:s%2:s', // pcOne
        'Co %0:s minuty od minuty %1:s%2:s', // pcFew
        'Co %0:s minut od minuty %1:s%2:s', // pcMany
        'Co %0:s minut od minuty %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Co %0:s godzinę%1:s', // pcOne
        'Co %0:s godziny%1:s', // pcFew
        'Co %0:s godzin%1:s', // pcMany
        'Co %0:s godzin%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Co %0:s godzinę od godziny %1:s%2:s', // pcOne
        'Co %0:s godziny od godziny %1:s%2:s', // pcFew
        'Co %0:s godzin od godziny %1:s%2:s', // pcMany
        'Co %0:s godzin od godziny %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s dzień przed ostatnim dniem', // pcOne
        '%0:s dni przed ostatnim dniem', // pcFew
        '%0:s dni przed ostatnim dniem', // pcMany
        '%0:s dni przed ostatnim dniem' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s dzień powszedni przed ostatnim dniem powszednim (pon.–pt.)', // pcOne
        '%0:s dni powszednie przed ostatnim dniem powszednim (pon.–pt.)', // pcFew
        '%0:s dni powszednich przed ostatnim dniem powszednim (pon.–pt.)', // pcMany
        '%0:s dni powszednich przed ostatnim dniem powszednim (pon.–pt.)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'w dzień powszedni (pon.–pt.) najbliższy dniu przypadającemu %0:s dzień przed ostatnim dniem', // pcOne
        'w dzień powszedni (pon.–pt.) najbliższy dniu przypadającemu %0:s dni przed ostatnim dniem', // pcFew
        'w dzień powszedni (pon.–pt.) najbliższy dniu przypadającemu %0:s dni przed ostatnim dniem', // pcMany
        'w dzień powszedni (pon.–pt.) najbliższy dniu przypadającemu %0:s dni przed ostatnim dniem' // pcOther
      )
    );
    Weekdays: (
      'w poniedziałek', // Mon
      'we wtorek', // Tue
      'w środę', // Wed
      'w czwartek', // Thu
      'w piątek', // Fri
      'w sobotę', // Sat
      'w niedzielę' // Sun
    );
    EveryWeekdays: (
      'w każdy poniedziałek', // Mon
      'w każdy wtorek', // Tue
      'w każdą środę', // Wed
      'w każdy czwartek', // Thu
      'w każdy piątek', // Fri
      'w każdą sobotę', // Sat
      'w każdą niedzielę' // Sun
    );
    MonthsWithDay: (
      'stycznia', // Jan
      'lutego', // Feb
      'marca', // Mar
      'kwietnia', // Apr
      'maja', // May
      'czerwca', // Jun
      'lipca', // Jul
      'sierpnia', // Aug
      'września', // Sep
      'października', // Oct
      'listopada', // Nov
      'grudnia' // Dec
    );
    MonthsAlone: (
      'w styczniu', // Jan
      'w lutym', // Feb
      'w marcu', // Mar
      'w kwietniu', // Apr
      'w maju', // May
      'w czerwcu', // Jun
      'w lipcu', // Jul
      'w sierpniu', // Aug
      'we wrześniu', // Sep
      'w październiku', // Oct
      'w listopadzie', // Nov
      'w grudniu' // Dec
    );
    NthWeekdays: (
      ( // first
        'w pierwszy poniedziałek', // Mon
        'w pierwszy wtorek', // Tue
        'w pierwszą środę', // Wed
        'w pierwszy czwartek', // Thu
        'w pierwszy piątek', // Fri
        'w pierwszą sobotę', // Sat
        'w pierwszą niedzielę' // Sun
      ),
      ( // second
        'w drugi poniedziałek', // Mon
        'w drugi wtorek', // Tue
        'w drugą środę', // Wed
        'w drugi czwartek', // Thu
        'w drugi piątek', // Fri
        'w drugą sobotę', // Sat
        'w drugą niedzielę' // Sun
      ),
      ( // third
        'w trzeci poniedziałek', // Mon
        'w trzeci wtorek', // Tue
        'w trzecią środę', // Wed
        'w trzeci czwartek', // Thu
        'w trzeci piątek', // Fri
        'w trzecią sobotę', // Sat
        'w trzecią niedzielę' // Sun
      ),
      ( // fourth
        'w czwarty poniedziałek', // Mon
        'w czwarty wtorek', // Tue
        'w czwartą środę', // Wed
        'w czwarty czwartek', // Thu
        'w czwarty piątek', // Fri
        'w czwartą sobotę', // Sat
        'w czwartą niedzielę' // Sun
      ),
      ( // fifth
        'w piąty poniedziałek', // Mon
        'w piąty wtorek', // Tue
        'w piątą środę', // Wed
        'w piąty czwartek', // Thu
        'w piąty piątek', // Fri
        'w piątą sobotę', // Sat
        'w piątą niedzielę' // Sun
      )
    );
    LastWeekdays: (
      'w ostatni poniedziałek', // Mon
      'w ostatni wtorek', // Tue
      'w ostatnią środę', // Wed
      'w ostatni czwartek', // Thu
      'w ostatni piątek', // Fri
      'w ostatnią sobotę', // Sat
      'w ostatnią niedzielę' // Sun
    )
  );

  // Indonesian (id)
  cIndonesianTable: TCronLanguageTable = (
    PluralRule: prOtherOnly;
    Texts: (
      'Setiap detik', // ctEverySecond
      'Setiap menit%0:s', // ctEveryMinute
      'Setiap jam%0:s', // ctEveryHour
      ' pada detik 00', // ctZeroSecondSuffix
      'Setiap hari pukul %0:s', // ctEveryDayAt
      'Setiap minggu pada hari %0:s pukul %1:s', // ctEveryWeekOn
      'Setiap bulan pada %0:s pukul %1:s', // ctEveryMonthOnPhrase
      'Setiap bulan pada tanggal %0:s pukul %1:s', // ctEveryMonthOnDay
      'Setiap tahun pada %1:s bulan %0:s pukul %2:s', // ctEveryYearOnPhrase
      'Setiap tahun pada tanggal %1:s %0:s pukul %2:s', // ctEveryYearOnDay
      'Salah satu dari: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Kecuali: %1:s', // ctExcept
      'hari terakhir', // ctLastDay
      'hari biasa terakhir (Senin–Jumat)', // ctLastWeekday
      'hari biasa (Senin–Jumat) terdekat dengan hari terakhir', // ctNearestToLastDay
      'hari biasa (Senin–Jumat) terdekat dengan tanggal %0:s', // ctNearestWeekdayTo
      'hari biasa (Senin–Jumat) terdekat dengan tanggal %0:s', // ctWeekdayNearestDay
      'tanggal %0:s', // ctDay
      'setiap hari ke-%0:s dalam minggu', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s setiap bulan', // ctMonthRelativeDay
      'hari %0:s', // ctConditionWeekday
      '%0:s bulan itu', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' dan ', // ctListAnd
      ' atau ', // ctListOr
      'Pukul %0:s setiap hari%1:s', // ctComposedDaily
      'Pukul %0:s%1:s pada %2:s', // ctComposedDays
      'Pukul %0:s%1:s pada %2:s, tetapi hanya jika jatuh pada %3:s', // ctComposedAnd
      'Pukul %0:s%1:s pada %2:s, dan juga pada %3:s', // ctComposedOr
      'Pukul %0:s setiap hari%1:s', // ctComposedDailyFields
      'Pukul %0:s%1:s pada %2:s', // ctComposedDaysFields
      'Pukul %0:s%1:s pada %2:s, tetapi hanya jika jatuh pada %3:s', // ctComposedAndFields
      'Pukul %0:s%1:s pada %2:s, dan juga pada %3:s', // ctComposedOrFields
      '%0:s setiap bulan', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' di bulan %0:s', // ctScopeMonths
      ' di tahun %0:s', // ctScopeYears
      ' di tahun %0:s', // ctScopeYearList
      ' di bulan %0:s tahun %1:s', // ctScopeMonthsYears
      ' di bulan %0:s tahun %1:s', // ctScopeMonthsYearList
      '%0:s dan %1:s', // ctClockList2
      '%0:s, %1:s dan %2:s', // ctClockList3
      '%0:s, %1:s, %2:s dan %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s dan %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s dan %5:s', // ctClockList6
      '%0:s (menit %1:s; detik %2:s)', // ctTimeFields
      '%0:s (menit %1:s)', // ctTimeFieldsWithoutSeconds
      'berapa saja', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Setiap %0:s detik', // pcOne
        'Setiap %0:s detik', // pcFew
        'Setiap %0:s detik', // pcMany
        'Setiap %0:s detik' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Setiap %0:s detik mulai detik ke-%1:s', // pcOne
        'Setiap %0:s detik mulai detik ke-%1:s', // pcFew
        'Setiap %0:s detik mulai detik ke-%1:s', // pcMany
        'Setiap %0:s detik mulai detik ke-%1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Setiap %0:s menit%1:s', // pcOne
        'Setiap %0:s menit%1:s', // pcFew
        'Setiap %0:s menit%1:s', // pcMany
        'Setiap %0:s menit%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Setiap %0:s menit mulai menit ke-%1:s%2:s', // pcOne
        'Setiap %0:s menit mulai menit ke-%1:s%2:s', // pcFew
        'Setiap %0:s menit mulai menit ke-%1:s%2:s', // pcMany
        'Setiap %0:s menit mulai menit ke-%1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Setiap %0:s jam%1:s', // pcOne
        'Setiap %0:s jam%1:s', // pcFew
        'Setiap %0:s jam%1:s', // pcMany
        'Setiap %0:s jam%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Setiap %0:s jam mulai jam %1:s%2:s', // pcOne
        'Setiap %0:s jam mulai jam %1:s%2:s', // pcFew
        'Setiap %0:s jam mulai jam %1:s%2:s', // pcMany
        'Setiap %0:s jam mulai jam %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s hari sebelum hari terakhir', // pcOne
        '%0:s hari sebelum hari terakhir', // pcFew
        '%0:s hari sebelum hari terakhir', // pcMany
        '%0:s hari sebelum hari terakhir' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s hari Senin–Jumat sebelum hari biasa terakhir (Senin–Jumat)', // pcOne
        '%0:s hari Senin–Jumat sebelum hari biasa terakhir (Senin–Jumat)', // pcFew
        '%0:s hari Senin–Jumat sebelum hari biasa terakhir (Senin–Jumat)', // pcMany
        '%0:s hari Senin–Jumat sebelum hari biasa terakhir (Senin–Jumat)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'hari biasa (Senin–Jumat) terdekat dengan tanggal yang jatuh %0:s hari sebelum hari terakhir', // pcOne
        'hari biasa (Senin–Jumat) terdekat dengan tanggal yang jatuh %0:s hari sebelum hari terakhir', // pcFew
        'hari biasa (Senin–Jumat) terdekat dengan tanggal yang jatuh %0:s hari sebelum hari terakhir', // pcMany
        'hari biasa (Senin–Jumat) terdekat dengan tanggal yang jatuh %0:s hari sebelum hari terakhir' // pcOther
      )
    );
    Weekdays: (
      'Senin', // Mon
      'Selasa', // Tue
      'Rabu', // Wed
      'Kamis', // Thu
      'Jumat', // Fri
      'Sabtu', // Sat
      'Minggu' // Sun
    );
    EveryWeekdays: (
      'setiap hari Senin', // Mon
      'setiap hari Selasa', // Tue
      'setiap hari Rabu', // Wed
      'setiap hari Kamis', // Thu
      'setiap hari Jumat', // Fri
      'setiap hari Sabtu', // Sat
      'setiap hari Minggu' // Sun
    );
    MonthsWithDay: (
      'Januari', // Jan
      'Februari', // Feb
      'Maret', // Mar
      'April', // Apr
      'Mei', // May
      'Juni', // Jun
      'Juli', // Jul
      'Agustus', // Aug
      'September', // Sep
      'Oktober', // Oct
      'November', // Nov
      'Desember' // Dec
    );
    MonthsAlone: (
      'Januari', // Jan
      'Februari', // Feb
      'Maret', // Mar
      'April', // Apr
      'Mei', // May
      'Juni', // Jun
      'Juli', // Jul
      'Agustus', // Aug
      'September', // Sep
      'Oktober', // Oct
      'November', // Nov
      'Desember' // Dec
    );
    NthWeekdays: (
      ( // first
        'hari Senin pertama', // Mon
        'hari Selasa pertama', // Tue
        'hari Rabu pertama', // Wed
        'hari Kamis pertama', // Thu
        'hari Jumat pertama', // Fri
        'hari Sabtu pertama', // Sat
        'hari Minggu pertama' // Sun
      ),
      ( // second
        'hari Senin kedua', // Mon
        'hari Selasa kedua', // Tue
        'hari Rabu kedua', // Wed
        'hari Kamis kedua', // Thu
        'hari Jumat kedua', // Fri
        'hari Sabtu kedua', // Sat
        'hari Minggu kedua' // Sun
      ),
      ( // third
        'hari Senin ketiga', // Mon
        'hari Selasa ketiga', // Tue
        'hari Rabu ketiga', // Wed
        'hari Kamis ketiga', // Thu
        'hari Jumat ketiga', // Fri
        'hari Sabtu ketiga', // Sat
        'hari Minggu ketiga' // Sun
      ),
      ( // fourth
        'hari Senin keempat', // Mon
        'hari Selasa keempat', // Tue
        'hari Rabu keempat', // Wed
        'hari Kamis keempat', // Thu
        'hari Jumat keempat', // Fri
        'hari Sabtu keempat', // Sat
        'hari Minggu keempat' // Sun
      ),
      ( // fifth
        'hari Senin kelima', // Mon
        'hari Selasa kelima', // Tue
        'hari Rabu kelima', // Wed
        'hari Kamis kelima', // Thu
        'hari Jumat kelima', // Fri
        'hari Sabtu kelima', // Sat
        'hari Minggu kelima' // Sun
      )
    );
    LastWeekdays: (
      'hari Senin terakhir', // Mon
      'hari Selasa terakhir', // Tue
      'hari Rabu terakhir', // Wed
      'hari Kamis terakhir', // Thu
      'hari Jumat terakhir', // Fri
      'hari Sabtu terakhir', // Sat
      'hari Minggu terakhir' // Sun
    )
  );

  // Dutch (nl)
  cDutchTable: TCronLanguageTable = (
    PluralRule: prOneOther;
    Texts: (
      'Elke seconde', // ctEverySecond
      'Elke minuut%0:s', // ctEveryMinute
      'Elk uur%0:s', // ctEveryHour
      ' op seconde 00', // ctZeroSecondSuffix
      'Elke dag om %0:s', // ctEveryDayAt
      'Elke week op %0:s om %1:s', // ctEveryWeekOn
      'Elke maand %0:s om %1:s', // ctEveryMonthOnPhrase
      'Elke maand op de %0:se om %1:s', // ctEveryMonthOnDay
      'Elk jaar in %0:s %1:s om %2:s', // ctEveryYearOnPhrase
      'Elk jaar op %1:s %0:s om %2:s', // ctEveryYearOnDay
      'Een van deze regels: %0:s', // ctAnyOf
      '; ', // ctUnionSeparator
      '%0:s. Behalve: %1:s', // ctExcept
      'op de laatste dag', // ctLastDay
      'op de laatste weekdag (ma–vr)', // ctLastWeekday
      'op de weekdag (ma–vr) die het dichtst bij de laatste dag ligt', // ctNearestToLastDay
      'op de weekdag (ma–vr) die het dichtst bij de %0:se ligt', // ctNearestWeekdayTo
      'op de weekdag (ma–vr) die het dichtst bij de %0:se ligt', // ctWeekdayNearestDay
      'op de %0:se', // ctDay
      'elke dag nr. %0:s van de week', // ctEveryWeekdayNumber
      '%0:s', // ctDayNumber
      '%0:s', // ctDayNumberFirst
      '%0:s van elke maand', // ctMonthRelativeDay
      'op een %0:s', // ctConditionWeekday
      '%0:s van de maand', // ctConditionMonthRelativeDay
      ', ', // ctListComma
      ' en ', // ctListAnd
      ' of ', // ctListOr
      'Elke dag om %0:s%1:s', // ctComposedDaily
      'Om %0:s%1:s %2:s', // ctComposedDays
      'Om %0:s%1:s %2:s, maar alleen %3:s', // ctComposedAnd
      'Om %0:s%1:s %2:s, en ook %3:s', // ctComposedOr
      'Elke dag op de tijden %0:s%1:s', // ctComposedDailyFields
      'Op de tijden %0:s%1:s %2:s', // ctComposedDaysFields
      'Op de tijden %0:s%1:s %2:s, maar alleen %3:s', // ctComposedAndFields
      'Op de tijden %0:s%1:s %2:s, en ook %3:s', // ctComposedOrFields
      'elke maand %0:s', // ctMonthDays
      '%0:s', // ctMonthDaysInMonths
      '%0:s', // ctMonthScopeOne
      '%0:s', // ctMonthScopeList
      ' in %0:s', // ctScopeMonths
      ' in %0:s', // ctScopeYears
      ' in %0:s', // ctScopeYearList
      ' in %0:s %1:s', // ctScopeMonthsYears
      ' in %0:s van de jaren %1:s', // ctScopeMonthsYearList
      '%0:s en %1:s', // ctClockList2
      '%0:s, %1:s en %2:s', // ctClockList3
      '%0:s, %1:s, %2:s en %3:s', // ctClockList4
      '%0:s, %1:s, %2:s, %3:s en %4:s', // ctClockList5
      '%0:s, %1:s, %2:s, %3:s, %4:s en %5:s', // ctClockList6
      '(uur: %0:s; minuut: %1:s; seconde: %2:s)', // ctTimeFields
      '(uur: %0:s; minuut: %1:s)', // ctTimeFieldsWithoutSeconds
      'elke waarde', // ctAnyValue
      ', ', // ctNameSeparator
      ', ' // ctNumberSeparator
    );
    Counts: (
      ( // ccEverySeconds
        'Om de %0:s seconde', // pcOne
        'Om de %0:s seconden', // pcFew
        'Om de %0:s seconden', // pcMany
        'Om de %0:s seconden' // pcOther
      ),
      ( // ccEverySecondsFrom
        'Om de %0:s seconde vanaf seconde %1:s', // pcOne
        'Om de %0:s seconden vanaf seconde %1:s', // pcFew
        'Om de %0:s seconden vanaf seconde %1:s', // pcMany
        'Om de %0:s seconden vanaf seconde %1:s' // pcOther
      ),
      ( // ccEveryMinutes
        'Om de %0:s minuut%1:s', // pcOne
        'Om de %0:s minuten%1:s', // pcFew
        'Om de %0:s minuten%1:s', // pcMany
        'Om de %0:s minuten%1:s' // pcOther
      ),
      ( // ccEveryMinutesFrom
        'Om de %0:s minuut vanaf minuut %1:s%2:s', // pcOne
        'Om de %0:s minuten vanaf minuut %1:s%2:s', // pcFew
        'Om de %0:s minuten vanaf minuut %1:s%2:s', // pcMany
        'Om de %0:s minuten vanaf minuut %1:s%2:s' // pcOther
      ),
      ( // ccEveryHours
        'Om de %0:s uur%1:s', // pcOne
        'Om de %0:s uur%1:s', // pcFew
        'Om de %0:s uur%1:s', // pcMany
        'Om de %0:s uur%1:s' // pcOther
      ),
      ( // ccEveryHoursFrom
        'Om de %0:s uur vanaf uur %1:s%2:s', // pcOne
        'Om de %0:s uur vanaf uur %1:s%2:s', // pcFew
        'Om de %0:s uur vanaf uur %1:s%2:s', // pcMany
        'Om de %0:s uur vanaf uur %1:s%2:s' // pcOther
      ),
      ( // ccLastDayMinus
        '%0:s dag vóór de laatste dag', // pcOne
        '%0:s dagen vóór de laatste dag', // pcFew
        '%0:s dagen vóór de laatste dag', // pcMany
        '%0:s dagen vóór de laatste dag' // pcOther
      ),
      ( // ccLastWeekdayMinus
        '%0:s weekdag vóór de laatste weekdag (ma–vr)', // pcOne
        '%0:s weekdagen vóór de laatste weekdag (ma–vr)', // pcFew
        '%0:s weekdagen vóór de laatste weekdag (ma–vr)', // pcMany
        '%0:s weekdagen vóór de laatste weekdag (ma–vr)' // pcOther
      ),
      ( // ccNearestToLastDayMinus
        'op de weekdag (ma–vr) die het dichtst bij de datum %0:s dag vóór de laatste dag ligt', // pcOne
        'op de weekdag (ma–vr) die het dichtst bij de datum %0:s dagen vóór de laatste dag ligt', // pcFew
        'op de weekdag (ma–vr) die het dichtst bij de datum %0:s dagen vóór de laatste dag ligt', // pcMany
        'op de weekdag (ma–vr) die het dichtst bij de datum %0:s dagen vóór de laatste dag ligt' // pcOther
      )
    );
    Weekdays: (
      'maandag', // Mon
      'dinsdag', // Tue
      'woensdag', // Wed
      'donderdag', // Thu
      'vrijdag', // Fri
      'zaterdag', // Sat
      'zondag' // Sun
    );
    EveryWeekdays: (
      'elke maandag', // Mon
      'elke dinsdag', // Tue
      'elke woensdag', // Wed
      'elke donderdag', // Thu
      'elke vrijdag', // Fri
      'elke zaterdag', // Sat
      'elke zondag' // Sun
    );
    MonthsWithDay: (
      'januari', // Jan
      'februari', // Feb
      'maart', // Mar
      'april', // Apr
      'mei', // May
      'juni', // Jun
      'juli', // Jul
      'augustus', // Aug
      'september', // Sep
      'oktober', // Oct
      'november', // Nov
      'december' // Dec
    );
    MonthsAlone: (
      'januari', // Jan
      'februari', // Feb
      'maart', // Mar
      'april', // Apr
      'mei', // May
      'juni', // Jun
      'juli', // Jul
      'augustus', // Aug
      'september', // Sep
      'oktober', // Oct
      'november', // Nov
      'december' // Dec
    );
    NthWeekdays: (
      ( // first
        'op de eerste maandag', // Mon
        'op de eerste dinsdag', // Tue
        'op de eerste woensdag', // Wed
        'op de eerste donderdag', // Thu
        'op de eerste vrijdag', // Fri
        'op de eerste zaterdag', // Sat
        'op de eerste zondag' // Sun
      ),
      ( // second
        'op de tweede maandag', // Mon
        'op de tweede dinsdag', // Tue
        'op de tweede woensdag', // Wed
        'op de tweede donderdag', // Thu
        'op de tweede vrijdag', // Fri
        'op de tweede zaterdag', // Sat
        'op de tweede zondag' // Sun
      ),
      ( // third
        'op de derde maandag', // Mon
        'op de derde dinsdag', // Tue
        'op de derde woensdag', // Wed
        'op de derde donderdag', // Thu
        'op de derde vrijdag', // Fri
        'op de derde zaterdag', // Sat
        'op de derde zondag' // Sun
      ),
      ( // fourth
        'op de vierde maandag', // Mon
        'op de vierde dinsdag', // Tue
        'op de vierde woensdag', // Wed
        'op de vierde donderdag', // Thu
        'op de vierde vrijdag', // Fri
        'op de vierde zaterdag', // Sat
        'op de vierde zondag' // Sun
      ),
      ( // fifth
        'op de vijfde maandag', // Mon
        'op de vijfde dinsdag', // Tue
        'op de vijfde woensdag', // Wed
        'op de vijfde donderdag', // Thu
        'op de vijfde vrijdag', // Fri
        'op de vijfde zaterdag', // Sat
        'op de vijfde zondag' // Sun
      )
    );
    LastWeekdays: (
      'op de laatste maandag', // Mon
      'op de laatste dinsdag', // Tue
      'op de laatste woensdag', // Wed
      'op de laatste donderdag', // Thu
      'op de laatste vrijdag', // Fri
      'op de laatste zaterdag', // Sat
      'op de laatste zondag' // Sun
    )
  );

type
  PCronLanguageTable = ^TCronLanguageTable;

const
  cLatinAmericaRegions: array[0..19] of string = ('ar', 'bo', 'cl', 'co', 'cr', 'cu', 'do', 'ec', 'gt', 'hn',
    'mx', 'ni', 'pa', 'pe', 'pr', 'py', 'sv', 'us', 'uy', 've');

// The stored byte is checked before any case dispatch: a compiler may assume that an enum variable only
// holds declared values and drop the else branch, so an unchecked cast could otherwise index past the tables.
function KnownLanguage(const aLanguage: TCronLanguage): TCronLanguage;
var
  lValue: Byte;
begin
  lValue := 0;
  Move(aLanguage, lValue, SizeOf(lValue));
  if Integer(lValue) > Ord(High(TCronLanguage)) then
    Result := clEnglish
  else
    Result := aLanguage;
end;

function LanguageTable(const aLanguage: TCronLanguage): PCronLanguageTable;
begin
  case KnownLanguage(aLanguage) of
    clGerman: Result := @cGermanTable;
    clFrench: Result := @cFrenchTable;
    clSpanish: Result := @cSpanishTable;
    clRussian: Result := @cRussianTable;
    clTurkish: Result := @cTurkishTable;
    clItalian: Result := @cItalianTable;
    clJapanese: Result := @cJapaneseTable;
    clKorean: Result := @cKoreanTable;
    clChineseSimplified: Result := @cChineseSimplifiedTable;
    clChineseTraditional: Result := @cChineseTraditionalTable;
    clPortugueseBrazil: Result := @cPortugueseBrazilTable;
    clSpanishLatinAmerica: Result := @cSpanishLatinAmericaTable;
    clPolish: Result := @cPolishTable;
    clIndonesian: Result := @cIndonesianTable;
    clDutch: Result := @cDutchTable;
  else
    Result := @cEnglishTable;
  end;
end;

function CronLanguageTable(const aLanguage: TCronLanguage): TCronLanguageTable;
begin
  Result := LanguageTable(aLanguage)^;
end;

function CronLanguageTag(const aLanguage: TCronLanguage): string;
begin
  case KnownLanguage(aLanguage) of
    clGerman: Result := 'de';
    clFrench: Result := 'fr';
    clSpanish: Result := 'es';
    clRussian: Result := 'ru';
    clTurkish: Result := 'tr';
    clItalian: Result := 'it';
    clJapanese: Result := 'ja';
    clKorean: Result := 'ko';
    clChineseSimplified: Result := 'zh-Hans';
    clChineseTraditional: Result := 'zh-Hant';
    clPortugueseBrazil: Result := 'pt-BR';
    clSpanishLatinAmerica: Result := 'es-419';
    clPolish: Result := 'pl';
    clIndonesian: Result := 'id';
    clDutch: Result := 'nl';
  else
    Result := 'en';
  end;
end;

function CronPluralCategory(const aRule: TCronPluralRule; const aCount: Cardinal): TCronPluralCategory;
var
  lMod10, lMod100: Cardinal;
begin
  case aRule of
    prOneOther:
      if aCount = 1 then
        Exit(pcOne);
    prZeroOneOther:
      if aCount <= 1 then
        Exit(pcOne);
    prRussian, prPolish:
      begin
        lMod10 := aCount mod 10;
        lMod100 := aCount mod 100;
        if aRule = prPolish then
        begin
          if aCount = 1 then
            Exit(pcOne);
        end else if (lMod10 = 1) and (lMod100 <> 11) then
          Exit(pcOne);
        if (lMod10 >= 2) and (lMod10 <= 4) and ((lMod100 < 12) or (lMod100 > 14)) then
          Exit(pcFew);
        Exit(pcMany);
      end;
    prOtherOnly:
      Exit(pcOther);
  end;
  Result := pcOther;
end;

function NormalizeTag(const aTag: string): string;
var
  i: Integer;
begin
  Result := aTag;
  for i := 1 to Length(Result) do
    if (Result[i] >= 'A') and (Result[i] <= 'Z') then
      Result[i] := Char(Ord(Result[i]) + 32)
    else if Result[i] = '_' then
      Result[i] := '-';
end;

// Splits at '-'; every subtag must have 1 to 8 ASCII letters or digits.
function TrySplitTag(const aTag: string; out aSubtags: TArray<string>): Boolean;
var
  i, lStart, lCount: Integer;
  c: Char;
begin
  aSubtags := nil;
  lCount := 0;
  lStart := 1;
  for i := 1 to Length(aTag) + 1 do
  begin
    if (i <= Length(aTag)) and (aTag[i] <> '-') then
    begin
      c := aTag[i];
      if not (((c >= 'a') and (c <= 'z')) or ((c >= '0') and (c <= '9'))) then
        Exit(False);
      Continue;
    end;
    if (i = lStart) or (i - lStart > 8) then
      Exit(False);
    SetLength(aSubtags, lCount + 1);
    aSubtags[lCount] := Copy(aTag, lStart, i - lStart);
    Inc(lCount);
    lStart := i + 1;
  end;
  Result := lCount > 0;
end;

function IsRegionSubtag(const aSubtag: string): Boolean;
var
  c: Char;
begin
  if Length(aSubtag) = 2 then
  begin
    for c in aSubtag do
      if (c < 'a') or (c > 'z') then
        Exit(False);
    Exit(True);
  end;
  if Length(aSubtag) = 3 then
  begin
    for c in aSubtag do
      if (c < '0') or (c > '9') then
        Exit(False);
    Exit(True);
  end;
  Result := False;
end;

// Script and region subtags precede the first singleton; what follows a singleton (extension or
// private use) is never a region or script.
function SubtagsBeforeSingleton(const aSubtags: TArray<string>): Integer;
begin
  Result := 1;
  while (Result <= High(aSubtags)) and (Length(aSubtags[Result]) > 1) do
    Inc(Result);
end;

function IsLatinAmericanSpanish(const aSubtags: TArray<string>): Boolean;
var
  i, j: Integer;
  lRegion: string;
begin
  for i := 1 to SubtagsBeforeSingleton(aSubtags) - 1 do
    if IsRegionSubtag(aSubtags[i]) then
    begin
      lRegion := aSubtags[i];
      if lRegion = '419' then
        Exit(True);
      for j := Low(cLatinAmericaRegions) to High(cLatinAmericaRegions) do
        if cLatinAmericaRegions[j] = lRegion then
          Exit(True);
      Exit(False);
    end;
  Result := False;
end;

function IsTraditionalChinese(const aSubtags: TArray<string>): Boolean;
var
  i: Integer;
begin
  for i := 1 to SubtagsBeforeSingleton(aSubtags) - 1 do
    if (aSubtags[i] = 'hant') or (aSubtags[i] = 'tw') or (aSubtags[i] = 'hk') or (aSubtags[i] = 'mo') then
      Exit(True);
  Result := False;
end;

function TryCronLanguageFromTag(const aTag: string; out aLanguage: TCronLanguage): Boolean;
var
  lLanguage: TCronLanguage;
  lText: string;
  lSubtags: TArray<string>;
begin
  aLanguage := clEnglish;
  lText := NormalizeTag(aTag);
  for lLanguage := Low(TCronLanguage) to High(TCronLanguage) do
    if lText = NormalizeTag(CronLanguageTag(lLanguage)) then
    begin
      aLanguage := lLanguage;
      Exit(True);
    end;
  if not TrySplitTag(lText, lSubtags) then
    Exit(False);
  if lSubtags[0] = 'zh' then
  begin
    if IsTraditionalChinese(lSubtags) then
      aLanguage := clChineseTraditional
    else
      aLanguage := clChineseSimplified;
    Exit(True);
  end;
  if lSubtags[0] = 'pt' then
  begin
    aLanguage := clPortugueseBrazil;
    Exit(True);
  end;
  if lSubtags[0] = 'es' then
  begin
    if IsLatinAmericanSpanish(lSubtags) then
      aLanguage := clSpanishLatinAmerica
    else
      aLanguage := clSpanish;
    Exit(True);
  end;
  for lLanguage := Low(TCronLanguage) to High(TCronLanguage) do
    if lSubtags[0] = CronLanguageTag(lLanguage) then
    begin
      aLanguage := lLanguage;
      Exit(True);
    end;
  Result := False;
end;

end.
