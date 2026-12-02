// Creates tool/mirror.dart in the current Flutter project.
//
// Usage (from your project root):
//   dart run responsive_mirror:init [--app MyApp] [--force]
import 'dart:io';

const _usage = '''
Creates tool/mirror.dart, a dev-only entry point that runs your app inside
ResponsiveMirror. Your lib/main.dart is not changed.

Usage: dart run responsive_mirror:init [options]

Options:
  --app <ClassName>  Root widget to wrap. Default: found in lib/main.dart.
  --force            Overwrite tool/mirror.dart if it already exists.
  -h, --help         Show this help.
''';

void main(List<String> args) {
  String? app;
  var force = false;
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h' || a == '--help') {
      stdout.write(_usage);
      return;
    } else if (a == '--force') {
      force = true;
    } else if (a == '--app' && i + 1 < args.length) {
      app = args[++i];
    } else if (a.startsWith('--app=')) {
      app = a.substring(6);
    } else {
      _fail('Unknown option: $a\n\n$_usage');
    }
  }
  if (app != null && !RegExp(r'^[A-Z]\w*$').hasMatch(app)) {
    _fail('--app must be a widget class name such as MyApp, got "$app".');
  }

  final pubspec = File('pubspec.yaml');
  if (!pubspec.existsSync()) {
    _fail(
      'No pubspec.yaml in ${Directory.current.path}.\n'
      'Run this from the root of your Flutter project.',
    );
  }
  final pubText = pubspec.readAsStringSync();
  final name = RegExp(
    r'^name:\s*([A-Za-z0-9_]+)',
    multiLine: true,
  ).firstMatch(pubText)?.group(1);
  if (name == null) _fail('Could not read the package name from pubspec.yaml.');
  if (!RegExp(
    r'^\s+flutter:\s*\n\s+sdk:\s*flutter',
    multiLine: true,
  ).hasMatch(pubText)) {
    _fail(
      'This does not look like a Flutter project (no flutter SDK '
      'dependency in pubspec.yaml).',
    );
  }
  if (name == 'responsive_mirror') {
    _fail('Run this inside your own app, not inside the package itself.');
  }

  final main = File('lib/main.dart');
  if (!main.existsSync()) {
    _fail('lib/main.dart not found. Run this from the project root.');
  }
  final root = app ?? _findRootWidget(main.readAsStringSync());

  final out = File('tool/mirror.dart');
  if (out.existsSync() && !force) {
    _fail(
      'tool/mirror.dart already exists. Nothing changed.\n'
      'Use --force to overwrite it.',
    );
  }

  final todo = root == null
      ? '// TODO: replace MyApp with your root widget.\n'
      : '';
  final widget = root ?? 'MyApp';
  out.createSync(recursive: true);
  out.writeAsStringSync('''
// Dev-only entry point. Not part of your release build.
// Run: flutter run -d chrome -t tool/mirror.dart
import 'package:flutter/widgets.dart';
import 'package:responsive_mirror/responsive_mirror.dart';
import 'package:$name/main.dart' show $widget;

${todo}void main() => runApp(const ResponsiveMirror(child: $widget()));
''');

  stdout.writeln('Created tool/mirror.dart (wraps $widget).');
  if (root == null) {
    stdout.writeln(
      'Could not find your root widget in lib/main.dart. '
      'Edit the class name in the file, or re-run with '
      '--app YourApp --force.',
    );
  }
  stdout.writeln('');
  stdout.writeln('Run it:');
  stdout.writeln('  flutter run -d chrome -t tool/mirror.dart');
  stdout.writeln('  (or -d windows / linux / macos)');
  stdout.writeln('');
  if (!RegExp(r'^\s+responsive_mirror:', multiLine: true).hasMatch(pubText)) {
    stdout.writeln(
      'Note: responsive_mirror is not in pubspec.yaml yet. '
      'Run: flutter pub add --dev responsive_mirror',
    );
  }
}

/// Picks the widget passed to runApp(...), preferring a class declared in
/// the same file (so wrappers such as ProviderScope are skipped).
String? _findRootWidget(String src) {
  final declared = RegExp(
    r'^\s*(?:abstract\s+)?class\s+([A-Z]\w*)',
    multiLine: true,
  ).allMatches(src).map((m) => m.group(1)!).toSet();
  final call = RegExp(r'runApp\s*\(([\s\S]*?)\)\s*;').firstMatch(src);
  final body = call?.group(1) ?? '';
  final used = RegExp(
    r'(?:const\s+|new\s+)?([A-Z]\w*)\s*\(',
  ).allMatches('$body(').map((m) => m.group(1)!);
  for (final c in used) {
    if (declared.contains(c)) return c;
  }
  final plain = RegExp(
    r'^\s*class\s+(\w+)\s+extends\s+(?:Stateless|Stateful)Widget',
    multiLine: true,
  ).firstMatch(src)?.group(1);
  return plain;
}

Never _fail(String msg) {
  stderr.writeln(msg);
  exit(1);
}
