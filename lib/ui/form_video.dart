import 'package:arise/domain/system_copy.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// YouTube search for a form tutorial of [exerciseName].
Uri formVideoUri(String exerciseName) => Uri.https(
  'www.youtube.com',
  '/results',
  {'search_query': '$exerciseName proper form tutorial'},
);

/// Opens the form tutorial search in the YouTube app or browser.
Future<void> openFormVideo(BuildContext context, String exerciseName) async {
  final ok = await launchUrl(
    formVideoUri(exerciseName),
    mode: LaunchMode.externalApplication,
  ).catchError((Object _) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text(SystemCopy.videoFailed)));
  }
}
