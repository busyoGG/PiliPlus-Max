import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String descriptor(String type) {
  if (type.endsWith('[]')) {
    return '[' + descriptor(type.substring(0, type.length - 2));
  }
  return switch (type) {
    'void' => 'V',
    'boolean' => 'Z',
    'int' => 'I',
    'long' => 'J',
    'String' => 'Ljava/lang/String;',
    'Runnable' => 'Ljava/lang/Runnable;',
    _ => throw StateError('Unhandled JNI type: $type'),
  };
}

void main() {
  final java = File(
    'android/app/src/main/java/com/max/piliplus/AndroidHelper.java',
  ).readAsStringSync();
  final bindings = File('lib/utils/android/bindings.g.dart').readAsStringSync();
  test(
    'every generated static JNI method exists with the same Java signature',
    () {
      final methods = <String, String>{};
      for (final match in RegExp(
        r'public static (\S+) (\w+)\(([^)]*)\)',
        dotAll: true,
      ).allMatches(java)) {
        final parameters = match[3]!.replaceAll(RegExp(r'@\w+\s*'), '').trim();
        final types = parameters.isEmpty
            ? <String>[]
            : parameters
                  .split(',')
                  .map((p) => p.trim().split(RegExp(r'\s+')).first);
        methods[match[2]!] =
            '(' + types.map(descriptor).join() + ')' + descriptor(match[1]!);
      }
      final calls = RegExp(
        r"\.staticMethodId\(\s*r'([^']+)',\s*r'([^']+)'",
        dotAll: true,
      ).allMatches(bindings).toList();
      expect(calls.length, greaterThanOrEqualTo(16));
      expect(
        calls.length,
        RegExp(r'\.staticMethodId\(').allMatches(bindings).length,
      );
      for (final call in calls) {
        expect(
          methods[call[1]],
          call[2],
          reason: 'JNI method missing or signature drift: ' + call[1]!,
        );
      }
    },
  );
  test('every generated static JNI field exists with the same Java type', () {
    final fields = <String, String>{};
    for (final match in RegExp(
      r'public static (?:(?:final|volatile)\s+)*(\S+) (\w+)\s*[;=]',
    ).allMatches(java)) {
      fields[match[2]!] = descriptor(match[1]!);
    }
    final calls = RegExp(
      r"\.staticFieldId\(\s*r'([^']+)',\s*r'([^']+)'",
      dotAll: true,
    ).allMatches(bindings).toList();
    expect(calls.length, greaterThanOrEqualTo(5));
    for (final call in calls) {
      expect(
        fields[call[1]],
        call[2],
        reason: 'JNI field missing or signature drift: ' + call[1]!,
      );
    }
  });
  test(
    'release keep rules use the Max package instead of the upstream package',
    () {
      final rules = File('android/app/proguard-rules.pro').readAsStringSync();
      expect(rules, contains('com.max.piliplus.AndroidHelper'));
      expect(rules, isNot(contains('com.example.piliplus')));
    },
  );
}
