import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:encrypt_env/src/commands/generate_command.dart';
import 'package:fortis/fortis.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:test/fake.dart';
import 'package:test/test.dart';

class _FakeLogger extends Fake implements Logger {
  _FakeLogger({
    this._prompts = const <String, String>{},
    this._confirms = const <String, bool>{},
  });

  final Map<String, String> _prompts;
  final Map<String, bool> _confirms;

  final List<String> output = <String>[];
  final List<String> errors = <String>[];

  @override
  Level level = Level.info;

  @override
  void info(String? message, {LogStyle? style}) => output.add('$message');

  @override
  void success(String? message, {LogStyle? style}) => output.add('$message');

  @override
  void detail(String? message, {LogStyle? style}) {}

  @override
  void warn(String? message, {String tag = 'WARN', LogStyle? style}) {
    output.add('$message');
  }

  @override
  void err(String? message, {LogStyle? style}) => errors.add('$message');

  @override
  String prompt(String? message, {Object? defaultValue, bool hidden = false}) {
    for (final MapEntry<String, String> entry in _prompts.entries) {
      if (message!.contains(entry.key)) return entry.value;
    }

    throw StateError('unanswered prompt: $message');
  }

  @override
  bool confirm(String? message, {bool defaultValue = false}) {
    for (final MapEntry<String, bool> entry in _confirms.entries) {
      if (message!.contains(entry.key)) return entry.value;
    }

    throw StateError('unanswered confirm: $message');
  }

  @override
  T chooseOne<T extends Object?>(
    String? message, {
    required List<T> choices,
    T? defaultValue,
    String Function(T choice)? display,
  }) {
    return defaultValue ?? choices.first;
  }
}

void main() {
  const String canary = 'canary-9f3c1a';

  late Directory tempDir;
  late String configDir;
  late String outDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('generate_command_test_');
    configDir = '${tempDir.path}/environment';
    outDir = '${tempDir.path}/lib';

    Directory(configDir).createSync();
    File('$configDir/environment.yaml').writeAsStringSync(
      'app:\n  secret: $canary\n  port: 4817\n  base_url: http://localhost\n',
    );
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  Future<int> run(Logger logger, List<String> args) async {
    final CommandRunner<int> runner = CommandRunner<int>('encrypt_env', 'test')
      ..addCommand(GenerateCommand(logger: logger));

    final int? code = await runner.run(<String>['gen', ...args]);

    expect(code, isNotNull);

    return code!;
  }

  List<String> pathArgs() {
    return <String>['--folder', configDir, '--out-dir', outDir];
  }

  String generated() => File('$outDir/environment.dart').readAsStringSync();

  group('flags', () {
    test('writes each value in the docs by default', () async {
      final _FakeLogger logger = _FakeLogger();

      final int code = await run(logger, <String>[...pathArgs(), '--no-test']);

      expect(code, ExitCode.success.code);
      expect(generated(), contains("/// '$canary'"));
    });

    test('--no-doc-values keeps every value out of the file', () async {
      final _FakeLogger logger = _FakeLogger();

      final int code = await run(logger, <String>[
        ...pathArgs(),
        '--no-test',
        '--no-doc-values',
      ]);

      expect(code, ExitCode.success.code);
      expect(generated(), isNot(contains(canary)));
      expect(generated(), contains('/// `<redacted>`'));
    });

    test('--no-doc-values keeps every value out of the terminal', () async {
      final _FakeLogger logger = _FakeLogger();

      await run(logger, <String>[
        ...pathArgs(),
        '--no-test',
        '--no-doc-values',
      ]);

      expect(logger.output.join('\n'), isNot(contains(canary)));
      expect(logger.output.join('\n'), contains('"secret": "<redacted>"'));
    });

    test('--no-doc-values reaches the generated test', () async {
      final String outFile =
          'env_${tempDir.path.split(Platform.pathSeparator).last}';
      final File testFile = File('test/${outFile}_test.dart');
      addTearDown(() {
        if (testFile.existsSync()) testFile.deleteSync();
      });

      final int code = await run(_FakeLogger(), <String>[
        ...pathArgs(),
        '--out-file',
        outFile,
        '--no-doc-values',
      ]);

      expect(code, ExitCode.success.code);
      expect(testFile.readAsStringSync(), isNot(contains(canary)));
      expect(
        testFile.readAsStringSync(),
        contains('expect(App.secret, isA<String>());'),
      );
    });

    test('--style sc writes snake_case getters', () async {
      final int code = await run(_FakeLogger(), <String>[
        ...pathArgs(),
        '--no-test',
        '--style',
        'sc',
      ]);

      expect(code, ExitCode.success.code);
      expect(generated(), contains('static String get base_url'));
    });

    test('--encrypt with a key writes an AES file', () async {
      final FortisAesKey key = await Fortis.aes().keySize(256).generateKey();

      final int code = await run(_FakeLogger(), <String>[
        ...pathArgs(),
        '--no-test',
        '--encrypt',
        '--key',
        key.toBase64(),
      ]);

      expect(code, ExitCode.success.code);
      expect(generated(), contains('package:fortis/fortis.dart'));
    });
  });

  group('failures', () {
    test('a key that is not base64 exits with usage', () async {
      final _FakeLogger logger = _FakeLogger();

      final int code = await run(logger, <String>[
        ...pathArgs(),
        '--no-test',
        '--encrypt',
        '--key',
        'not-a-key',
      ]);

      expect(code, ExitCode.usage.code);
      expect(logger.errors.join('\n'), contains('Invalid AES-256 key'));
    });

    test('a missing config exits with io error', () async {
      final _FakeLogger logger = _FakeLogger();

      final int code = await run(logger, <String>[
        '--folder',
        '${tempDir.path}/missing',
        '--out-dir',
        outDir,
        '--no-test',
      ]);

      expect(code, ExitCode.ioError.code);
      expect(File('$outDir/environment.dart').existsSync(), isFalse);
    });

    test('a list value exits with io error naming the key', () async {
      File(
        '$configDir/environment.yaml',
      ).writeAsStringSync('app:\n  hosts:\n    - a\n    - b\n');
      final _FakeLogger logger = _FakeLogger();

      final int code = await run(logger, <String>[...pathArgs(), '--no-test']);

      expect(code, ExitCode.ioError.code);
      expect(logger.errors.join('\n'), contains('"hosts"'));
      expect(File('$outDir/environment.dart').existsSync(), isFalse);
    });
  });

  group('top-level section', () {
    test('that is not a map exits with io error naming the key', () async {
      File('$configDir/environment.yaml').writeAsStringSync('app: value\n');
      final _FakeLogger logger = _FakeLogger();

      final int code = await run(logger, <String>[...pathArgs(), '--no-test']);

      expect(code, ExitCode.ioError.code);
      expect(logger.errors.join('\n'), contains('"app"'));
      expect(File('$outDir/environment.dart').existsSync(), isFalse);
    });
  });

  group('interactive', () {
    _FakeLogger interactiveLogger({required bool docValues}) {
      return _FakeLogger(
        prompts: <String, String>{
          'Folder': configDir,
          'Config file': 'environment',
          'Environment to merge': '',
          'Output directory': outDir,
          'Output file': 'environment',
        },
        confirms: <String, bool>{
          'Write values': docValues,
          'Generate test': false,
        },
      );
    }

    test('generates from the answers', () async {
      final int code = await run(
        interactiveLogger(docValues: true),
        <String>[],
      );

      expect(code, ExitCode.success.code);
      expect(generated(), contains("/// '$canary'"));
    });

    test('answering no to values keeps them out of the file', () async {
      final int code = await run(
        interactiveLogger(docValues: false),
        <String>[],
      );

      expect(code, ExitCode.success.code);
      expect(generated(), isNot(contains(canary)));
    });
  });
}
