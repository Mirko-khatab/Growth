import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/locale_controller.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/dates.dart';
import '../auth/presentation/auth_controller.dart';
import '../finance/presentation/finance_providers.dart';
import 'review_models.dart';

class ReviewsRepository {
  ReviewsRepository(this._api);

  final ApiClient _api;

  Future<Dashboard> dashboard(String date) async =>
      Dashboard.fromJson(await _api.get<Map<String, dynamic>>('/dashboard', query: {'date': date}));

  Future<Review> review(ReviewRange range, String currency) async => Review.fromJson(
        await _api.get<Map<String, dynamic>>('/reviews', query: {
          'from': range.from,
          'to': range.to,
          'period': range.period.name,
          'currency': currency,
        }),
      );

  /// Downloads a CSV for the last 12 months, writes it to the temp folder and opens the share sheet.
  Future<void> exportAndShare(ExportType type) async {
    final today = DateTime.now();
    final from = Dates.ymd(Dates.addDays(today, -365));
    final to = Dates.ymd(today);
    final csv = await _api.getText('/export/${type.name}', query: {'from': from, 'to': to});
    final file = File('${(await getTemporaryDirectory()).path}/growth-${type.name}-$to.csv');
    await file.writeAsString(csv, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/csv')]));
  }
}

final reviewsRepositoryProvider = Provider<ReviewsRepository>((ref) => ReviewsRepository(ref.watch(apiClientProvider)));

/// Today's snapshot; refreshed by pull-to-refresh on the Today tab.
final dashboardProvider = FutureProvider.autoDispose<Dashboard>((ref) async {
  await ref.watch(authControllerProvider.future);
  return ref.read(reviewsRepositoryProvider).dashboard(Dates.today());
});

enum ReviewPeriod { week, month }

/// [from, to] is the period so far; the server compares it with the same days of the previous period.
typedef ReviewRange = ({ReviewPeriod period, String from, String to});

final reviewProvider = FutureProvider.autoDispose.family<Review, ReviewRange>((ref, range) {
  ref.watch(effectiveLocaleProvider); // category names in insights are localized
  return ref.read(reviewsRepositoryProvider).review(range, ref.watch(displayCurrencyProvider).code);
});
