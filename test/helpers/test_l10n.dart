import 'dart:ui';

import 'package:opennutritracker/generated/l10n.dart';

/// English strings for test assertions — the widget tests pump their trees
/// with the default `en` locale, so this mirrors what `S.of(context)`
/// resolves to inside them (replacement for the old S-dot-current).
final S l10nEn = lookupS(const Locale('en'));

/// The other locales the golden and form tests pump their trees with.
final S l10nRu = lookupS(const Locale('ru'));
final S l10nDe = lookupS(const Locale('de'));
final S l10nEs = lookupS(const Locale('es'));
final S l10nZh = lookupS(const Locale('zh'));
