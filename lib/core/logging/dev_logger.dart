import 'dart:collection';
import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

enum DevLogLevel { info, warn, error }

class DevLogEntry {
  DevLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.error,
  });

  final DateTime timestamp;
  final DevLogLevel level;
  final String tag;
  final String message;
  final String? error;

  @override
  String toString() {
    final ts = timestamp.toIso8601String();
    final lvl = level.name.toUpperCase();
    final errPart = error != null && error!.isNotEmpty ? ' | err=$error' : '';
    return '[$ts][$lvl][$tag] $message$errPart';
  }
}

abstract final class DevLogger {
  static const int _maxEntries = 200;
  static final ListQueue<DevLogEntry> _buffer = ListQueue<DevLogEntry>();

  static List<DevLogEntry> get recentLogs => List.unmodifiable(_buffer);

  static void clear() => _buffer.clear();

  static void info(String tag, String message) {
    _record(DevLogLevel.info, tag, message);
  }

  static void warn(String tag, String message, {Object? error}) {
    _record(DevLogLevel.warn, tag, message, error: error);
  }

  static void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    _record(
      DevLogLevel.error,
      tag,
      message,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void http(
    String method,
    String path, {
    int? statusCode,
    int? durationMs,
    String? note,
  }) {
    final parts = <String>[
      method.toUpperCase(),
      path,
      if (statusCode != null) '-> $statusCode',
      if (durationMs != null) '(${durationMs}ms)',
      if (note != null && note.isNotEmpty) note,
    ];
    _record(DevLogLevel.info, 'HTTP', parts.join(' '));
  }

  static void socket(String event, {String? detail}) {
    final msg = detail != null && detail.isNotEmpty ? '$event | $detail' : event;
    _record(DevLogLevel.info, 'WS', msg);
  }

  static void _record(
    DevLogLevel level,
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;

    final entry = DevLogEntry(
      timestamp: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      error: error?.toString(),
    );
    if (_buffer.length >= _maxEntries) {
      _buffer.removeFirst();
    }
    _buffer.addLast(entry);

    final devLevel = switch (level) {
      DevLogLevel.info => 800,
      DevLogLevel.warn => 900,
      DevLogLevel.error => 1000,
    };

    dev.log(
      message,
      name: 'QBDev/$tag',
      level: devLevel,
      error: error,
      stackTrace: stackTrace,
    );
    debugPrint(entry.toString());
  }
}
