import 'package:material_ui/material_ui.dart';

/// Icons are stored by key on the server so they survive icon-font changes.
abstract final class HabitIcons {
  static const Map<String, IconData> all = {
    'spark': Icons.auto_awesome_rounded,
    'book': Icons.menu_book_rounded,
    'run': Icons.directions_run_rounded,
    'walk': Icons.directions_walk_rounded,
    'gym': Icons.fitness_center_rounded,
    'water': Icons.water_drop_rounded,
    'meditate': Icons.self_improvement_rounded,
    'pray': Icons.mosque_rounded,
    'sleep': Icons.bedtime_rounded,
    'study': Icons.school_rounded,
    'journal': Icons.edit_note_rounded,
    'code': Icons.code_rounded,
    'music': Icons.music_note_rounded,
    'money': Icons.savings_rounded,
    'phone_off': Icons.phonelink_erase_rounded,
    'no_smoking': Icons.smoke_free_rounded,
    'no_sugar': Icons.no_food_rounded,
    'no_drinks': Icons.no_drinks_rounded,
    'fast_food': Icons.fastfood_rounded,
    'games': Icons.sports_esports_rounded,
  };

  static IconData of(String key) => all[key] ?? Icons.auto_awesome_rounded;
}

abstract final class ReasonIcons {
  static const Map<String, IconData> all = {
    'boredom': Icons.sentiment_neutral_rounded,
    'stress': Icons.bolt_rounded,
    'anxiety': Icons.psychology_alt_rounded,
    'loneliness': Icons.person_outline_rounded,
    'sadness': Icons.sentiment_dissatisfied_rounded,
    'tired': Icons.battery_1_bar_rounded,
    'cant_sleep': Icons.nights_stay_rounded,
    'notification': Icons.notifications_active_rounded,
    'social': Icons.groups_rounded,
    'autopilot': Icons.autorenew_rounded,
    'reward': Icons.card_giftcard_rounded,
    'other': Icons.more_horiz_rounded,
  };

  static IconData of(String? key) => all[key] ?? Icons.more_horiz_rounded;
}

/// Per-habit accent colors — tuned to sit nicely on the dark teal background.
abstract final class HabitColors {
  static const all = [
    Color(0xFF46BEBC), // teal
    Color(0xFF5BD69A), // mint
    Color(0xFF4FA3F7), // sky
    Color(0xFF8B7CF6), // violet
    Color(0xFFF472B6), // pink
    Color(0xFFFFB547), // amber
    Color(0xFFFF6B6B), // coral
    Color(0xFFC8B591), // sand
  ];

  static Color parse(String hex) {
    final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return value == null ? all.first : Color(0xFF000000 | value);
  }

  static String toHex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Goals reuse the habit icons plus a few goal-specific ones.
abstract final class GoalIcons {
  static const Map<String, IconData> all = {
    'flag': Icons.flag_rounded,
    'trophy': Icons.emoji_events_rounded,
    'weight': Icons.monitor_weight_rounded,
    'travel': Icons.flight_takeoff_rounded,
    'career': Icons.work_rounded,
    'home': Icons.home_rounded,
    ...HabitIcons.all,
  };

  static IconData of(String key) => all[key] ?? Icons.flag_rounded;
}

/// Keys match the server's TASK_CATEGORIES.
abstract final class CategoryStyle {
  static const Map<String, (IconData, Color)> all = {
    'personal': (Icons.person_rounded, Color(0xFF46BEBC)),
    'work': (Icons.work_rounded, Color(0xFF4FA3F7)),
    'health': (Icons.favorite_rounded, Color(0xFFFF6B6B)),
    'learning': (Icons.school_rounded, Color(0xFF8B7CF6)),
    'home': (Icons.home_rounded, Color(0xFFFFB547)),
    'family': (Icons.diversity_3_rounded, Color(0xFFF472B6)),
    'finance': (Icons.account_balance_wallet_rounded, Color(0xFF5BD69A)),
    'other': (Icons.label_rounded, Color(0xFFC8B591)),
  };

  static IconData icon(String key) => (all[key] ?? all['other']!).$1;
  static Color color(String key) => (all[key] ?? all['other']!).$2;
}

/// Finance category icons; keys match the server's finance presets.
abstract final class FinanceIcons {
  static const Map<String, IconData> categories = {
    'food': Icons.restaurant_rounded,
    'groceries': Icons.local_grocery_store_rounded,
    'transport': Icons.directions_bus_rounded,
    'fuel': Icons.local_gas_station_rounded,
    'bills': Icons.receipt_long_rounded,
    'rent': Icons.home_rounded,
    'phone': Icons.wifi_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'health': Icons.medical_services_rounded,
    'gym': Icons.fitness_center_rounded,
    'education': Icons.school_rounded,
    'entertainment': Icons.movie_rounded,
    'family': Icons.diversity_3_rounded,
    'gifts': Icons.card_giftcard_rounded,
    'personal': Icons.spa_rounded,
    'travel': Icons.flight_rounded,
    'salary': Icons.payments_rounded,
    'freelance': Icons.laptop_mac_rounded,
    'business': Icons.storefront_rounded,
    'bonus': Icons.stars_rounded,
    'refund': Icons.undo_rounded,
    'other': Icons.more_horiz_rounded,
  };

  static IconData category(String? key) => categories[key] ?? Icons.more_horiz_rounded;

  static const Map<String, IconData> wallets = {
    'cash': Icons.payments_rounded,
    'bank': Icons.account_balance_rounded,
    'card': Icons.credit_card_rounded,
    'savings': Icons.savings_rounded,
    'other': Icons.account_balance_wallet_rounded,
  };

  static IconData wallet(String type) => wallets[type] ?? Icons.account_balance_wallet_rounded;
}

/// Mood scale 1..5 used when logging a slip.
const moodEmojis = ['😞', '😕', '😐', '🙂', '😄'];
