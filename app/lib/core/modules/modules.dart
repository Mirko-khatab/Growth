import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/preferences.dart';

/// Optional sections. The everyday app is Today · Planner · Habits · Me; these extra tabs are
/// off by default (people found the full app too busy) and switched on in Me.
enum AppModule { finance, gym }

class ModulesController extends Notifier<Set<AppModule>> {
  static String _key(AppModule m) => 'modules.${m.name}';

  @override
  Set<AppModule> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return {for (final m in AppModule.values) if (prefs.getBool(_key(m)) ?? false) m};
  }

  Future<void> set(AppModule module, bool enabled) async {
    await ref.read(sharedPreferencesProvider).setBool(_key(module), enabled);
    state = enabled ? {...state, module} : ({...state}..remove(module));
  }
}

final modulesProvider = NotifierProvider<ModulesController, Set<AppModule>>(ModulesController.new);
