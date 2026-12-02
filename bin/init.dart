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
  final mainSrc = main.readAsStringSync();
  final root = app ?? _findRootWidget(mainSrc);
  // Import from the file that declares the widget (main.dart or elsewhere).
  String? declaringFile;
  if (root != null) {
    declaringFile = _findDeclaringFile(root, main);
    if (declaringFile == null && app != null) {
      stderr.writeln('Warning: class $root was not found under lib/. '
          'Importing it from lib/main.dart; fix the import if needed.');
    }
  }
  final importPath = declaringFile ?? 'main.dart';

  final out = File('tool/mirror.dart');
  if (out.existsSync() && !force) {
    _fail('tool/mirror.dart already exists. Nothing changed.\n'
        'Use --force to overwrite it.');
  }

  final todo =
      root == null ? '// TODO: replace MyApp with your root widget.\n' : '';
  final widget = root ?? 'MyApp';
  out.createSync(recursive: true);
  out.writeAsStringSync('''
// Dev-only entry point. Not part of your release build.
// Run: flutter run -d chrome -t tool/mirror.dart
import 'package:flutter/widgets.dart';
import 'package:responsive_mirror/responsive_mirror.dart';
import 'package:$name/$importPath' show $widget;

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

final _classDecl = RegExp(
    r'^\s*(?:abstract\s+|final\s+|base\s+)*class\s+([A-Z]\w*)',
    multiLine: true);

/// Dart files under lib/, as paths relative to lib/ with forward slashes.
Iterable<File> _libFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

String _relToLib(File f) {
  final p = f.path.replaceAll('\\', '/');
  return p.startsWith('lib/') ? p.substring(4) : p;
}

/// The file under lib/ that declares [cls], preferring lib/main.dart.
String? _findDeclaringFile(String cls, File main) {
  bool declares(File f) =>
      _classDecl.allMatches(f.readAsStringSync()).any((m) => m.group(1) == cls);
  if (declares(main)) return 'main.dart';
  final hits = _libFiles().where(declares).map(_relToLib).toList()..sort();
  return hits.isEmpty ? null : hits.first;
}

/// Picks the widget passed to runApp(...). Classes declared anywhere in
/// lib/ count, so wrappers such as ProviderScope are skipped.
String? _findRootWidget(String mainSrc) {
  final declared = <String>{};
  for (final f in _libFiles()) {
    for (final m in _classDecl.allMatches(f.readAsStringSync())) {
      declared.add(m.group(1)!);
    }
  }
  final call = RegExp(r'runApp\s*\(([\s\S]*?)\)\s*;').firstMatch(mainSrc);
  final body = call?.group(1) ?? '';
  final used = RegExp(r'(?:const\s+|new\s+)?([A-Z]\w*)\s*\(')
      .allMatches('$body(')
      .map((m) => m.group(1)!);
  for (final c in used) {
    if (declared.contains(c)) return c;
  }
  return RegExp(r'^\s*class\s+(\w+)\s+extends\s+(?:Stateless|Stateful)Widget',
          multiLine: true)
      .firstMatch(mainSrc)
      ?.group(1);
}

Never _fail(String msg) {
  stderr.writeln(msg);
  exit(1);
}
