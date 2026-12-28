import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Refreshed at local midnight and when the app resumes.
final localDayProvider = Provider<DateTime>(
  (ref) => DateUtils.dateOnly(DateTime.now()),
);
