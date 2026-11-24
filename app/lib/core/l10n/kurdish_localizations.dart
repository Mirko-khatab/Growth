import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;

/// Flutter ships no Material/Cupertino/Widgets localizations for Central Kurdish (ckb).
/// These delegates borrow the Arabic ones so system widgets (date pickers, text selection
/// menus, back-button tooltips) work and — crucially — the layout is right-to-left.
/// Our own strings still come from app_ckb.arb.
const kurdishLocalizationDelegates = <LocalizationsDelegate<dynamic>>[
  _CkbMaterialDelegate(),
  _CkbCupertinoDelegate(),
  _CkbWidgetsDelegate(),
];

const _fallback = Locale('ar');

bool _isCkb(Locale l) => l.languageCode == 'ckb';

class _CkbMaterialDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _CkbMaterialDelegate();
  @override
  bool isSupported(Locale locale) => _isCkb(locale);
  @override
  Future<MaterialLocalizations> load(Locale locale) => GlobalMaterialLocalizations.delegate.load(_fallback);
  @override
  bool shouldReload(_CkbMaterialDelegate old) => false;
}

class _CkbCupertinoDelegate extends LocalizationsDelegate<CupertinoLocalizations> {
  const _CkbCupertinoDelegate();
  @override
  bool isSupported(Locale locale) => _isCkb(locale);
  @override
  Future<CupertinoLocalizations> load(Locale locale) => GlobalCupertinoLocalizations.delegate.load(_fallback);
  @override
  bool shouldReload(_CkbCupertinoDelegate old) => false;
}

class _CkbWidgetsDelegate extends LocalizationsDelegate<WidgetsLocalizations> {
  const _CkbWidgetsDelegate();
  @override
  bool isSupported(Locale locale) => _isCkb(locale);
  @override
  Future<WidgetsLocalizations> load(Locale locale) => GlobalWidgetsLocalizations.delegate.load(_fallback);
  @override
  bool shouldReload(_CkbWidgetsDelegate old) => false;
}
