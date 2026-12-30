import 'package:arise/core/local_date.dart';
import 'package:arise/services/health_service.dart';
import 'package:arise/state/providers.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef DateRange = (LocalDate, LocalDate);

/// Reads each day from [from] to [to], a week at a time. Days that fail or
/// have no data are left out: Health is optional.
Future<Map<LocalDate, HealthDay>> readHealthDays(
  HealthSource source,
  Iterable<LocalDate> dates,
) async {
  final out = <LocalDate, HealthDay>{};
  final all = dates.toList();
  for (var i = 0; i < all.length; i += 7) {
    await Future.wait([
      for (final d in all.skip(i).take(7))
        () async {
          try {
            final h = await source.day(d);
            if (h != null) out[d] = h;
          } catch (e) {
            debugPrint('Health day failed: $e');
          }
        }(),
    ]);
  }
  return out;
}

/// Whether the Player has connected Apple Health.
final healthAccessProvider = FutureProvider<bool>(
  (ref) => ref.read(healthSourceProvider).hasAccess(),
);

/// How far back Apple Health weights are read.
const healthWeightDays = 90;

/// Weights of the last [healthWeightDays] days up to the given one, from
/// Apple Health; empty without access.
final healthWeightsProvider =
    FutureProvider.family<Map<LocalDate, double>, LocalDate>((
      ref,
      today,
    ) async {
      try {
        return await ref
            .read(healthSourceProvider)
            .weights(today.addDays(1 - healthWeightDays), today);
      } catch (e) {
        debugPrint('Health weights failed: $e');
        return const {};
      }
    });

/// Health summaries for each day in the range; empty without access.
final healthRangeProvider =
    FutureProvider.family<Map<LocalDate, HealthDay>, DateRange>(
      (ref, range) => readHealthDays(ref.read(healthSourceProvider), [
        for (var i = 0; i <= range.$1.daysUntil(range.$2); i++)
          range.$1.addDays(i),
      ]),
    );
