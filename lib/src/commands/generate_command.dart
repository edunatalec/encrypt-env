import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fortis/fortis.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:yaml/yaml.dart';

import '../config/config_reader.dart';
import '../generator/case_style.dart';
import '../generator/code_builder.dart';
import '../generator/generator.dart';
import '../generator/test_builder.dart';
import '../strategy/aes_strategy.dart';
import '../strategy/obfuscation_strategy.dart';
import '../strategy/xor_strategy.dart';

const _modeXor = 'XOR obfuscation (no dependencies)';
const _modeAes = 'AES-256 encryption (requires fortis)';

const _styleOptions = {
  'camelCase': 'cc',
  'snake_case': 'sc',
  'SCREAMING_SNAKE_CASE': 'ssc',
};

/// A command that generates an obfuscated or encrypted Dart file
/// based on a YAML configuration.
class GenerateCommand extends Command<int> {
  /// Creates a new [GenerateCommand] instance.
  GenerateCommand({required this._logger}) {
    argParser
      ..addOption(
        'folder',
        defaultsTo: 'environment',
        help: 'Folder where the config file is located',
      )
      ..addOption(
        'config',
        defaultsTo: 'environment',
        help: 'Configuration file name',
      )
      ..addOption(
        'env',
        abbr: 'e',
        help: 'Environment name (e.g. dev, staging, prod)',
      )
      ..addOption(
        'out-dir',
        defaultsTo: 'lib',
        help: 'Output folder for the encrypted file',
      )
      ..addOption(
        'out-file',
        defaultsTo: 'environment',
        help: 'Output encrypted file name',
      )
      ..addOption(
        'style',
        abbr: 's',
        allowed: ['ssc', 'cc', 'sc'],
        allowedHelp: {
          'ssc': 'SCREAMING_SNAKE_CASE',
          'cc': 'camelCase',
          'sc': 'snake_case',
        },
        defaultsTo: 'cc',
        help: 'Getter name case style',
      )
      ..addFlag(
        'encrypt',
        help: 'Use AES-256-GCM encryption instead of XOR obfuscation',
      )
      ..addOption(
        'key',
        abbr: 'k',
        help: 'Base64 AES-256 key (required with --encrypt)',
      )
      ..addFlag(
        'test',
        defaultsTo: true,
        help: 'Generate a test file alongside the Dart file',
      )
      ..addFlag(
        'doc-values',
        defaultsTo: true,
        help:
            'Write each value in plain text in the doc comments and the '
            'test file (--no-doc-values writes <redacted>)',
      );
  }
  final Logger _logger;

  @override
  String get name => 'gen';

  @override
  String get description =>
      'Generates an encrypt file based on a config file (YAML/JSON)';

  bool get _isInteractive => argResults?.arguments.isEmpty == true;

  @override
  Future<int> run() async {
    try {
      // Processing: how to generate
      final useEncrypt = _resolveEncrypt();
      final strategy = await _buildStrategy(useEncrypt);
      final style = _resolveStyle();

      final caseStyle = CaseStyle.values.firstWhere(
        (format) => format.code == style,
      );

      final bool docValues = _resolveDocValues();

      final codeBuilder = CodeBuilder(
        caseStyle: caseStyle,
        strategy: strategy,
        docValues: docValues,
      );

      // Input: where to read the config from
      final configReader = ConfigReader(
        folderName: _resolveOption(
          'folder',
          'Folder containing your config files:',
        ),
        configName: _resolveOption(
          'config',
          'Config file name (without extension):',
        ),
        env: _resolveOptional(
          'env',
          'Environment to merge (e.g. dev, prod — leave empty to skip):',
        ),
      );

      // Output: where to write the generated file
      final outDir = _resolveOption(
        'out-dir',
        'Output directory for generated Dart file:',
      );

      final outFile = _resolveOption(
        'out-file',
        'Output file name (without .dart):',
      );

      final generateTest = _resolveTest();

      TestBuilder? testBuilder;

      if (generateTest) {
        final pubspec = _readPubspec();

        String importPath;

        if (pubspec.packageName != null) {
          final subPath = outDir.startsWith('lib/')
              ? outDir.substring(4)
              : outDir.startsWith('lib')
              ? outDir.substring(3)
              : outDir;
          final prefix = subPath.isEmpty ? '' : '$subPath/';
          importPath = 'package:${pubspec.packageName}/$prefix$outFile.dart';
        } else {
          importPath = '../$outDir/$outFile.dart';
        }

        testBuilder = TestBuilder(
          caseStyle: caseStyle,
          strategy: strategy,
          importPath: importPath,
          flutter: pubspec.isFlutter,
          docValues: docValues,
        );
      }

      final response = await Generator(
        configReader: configReader,
        codeBuilder: codeBuilder,
        testBuilder: testBuilder,
        outDir: outDir,
        outFile: outFile,
      ).run();

      _logger.success('Encrypted\n');
      _logger.info(response.environment);
      _logger.success('\n\u2713 Path ${response.path}');

      if (response.testPath != null) {
        _logger.success('\u2713 Test ${response.testPath}');

        if (useEncrypt) {
          _logger.warn(
            '\nThe generated test file embeds the AES-256 key in plaintext. '
            'Do NOT commit ${response.testPath} to a public repository — '
            'add it to .gitignore or rotate the key before publishing.',
          );
        }
      }

      return ExitCode.success.code;
    } on FortisKeyException catch (error, stackTrace) {
      _logger
        ..err('Invalid AES-256 key: ${error.message}')
        ..detail('$stackTrace');

      return ExitCode.usage.code;
    } on FortisConfigException catch (error, stackTrace) {
      _logger
        ..err('Invalid AES-256 key: ${error.message}')
        ..detail('$stackTrace');

      return ExitCode.usage.code;
    } catch (error, stackTrace) {
      _logger
        ..err(error.toString())
        ..detail('$stackTrace');

      return ExitCode.ioError.code;
    }
  }

  bool _resolveEncrypt() {
    if (!_isInteractive) return argResults?['encrypt'] == true;

    final mode = _logger.chooseOne(
      'Choose a mode:',
      choices: [_modeXor, _modeAes],
      defaultValue: _modeXor,
    );

    return mode == _modeAes;
  }

  String _resolveStyle() {
    if (!_isInteractive) return argResults!['style'] as String;

    final choice = _logger.chooseOne(
      'Choose a case style:',
      choices: _styleOptions.keys.toList(),
      defaultValue: 'camelCase',
    );

    return _styleOptions[choice]!;
  }

  String _resolveOption(String name, String prompt) {
    if (!_isInteractive) return argResults![name] as String;

    return _logger.prompt(prompt, defaultValue: argResults?.option(name));
  }

  bool _resolveDocValues() {
    if (!_isInteractive) return argResults?['doc-values'] == true;

    return _logger.confirm(
      'Write values in plain text in doc comments and tests?',
      defaultValue: true,
    );
  }

  bool _resolveTest() {
    if (!_isInteractive) return argResults?['test'] == true;

    return _logger.confirm('Generate test file?', defaultValue: true);
  }

  String? _resolveOptional(String name, String prompt) {
    if (!_isInteractive) return argResults?[name] as String?;

    final value = _logger.prompt(prompt);

    return value.isEmpty ? null : value;
  }

  ({String? packageName, bool isFlutter}) _readPubspec() {
    final file = File('pubspec.yaml');

    if (!file.existsSync()) return (packageName: null, isFlutter: false);

    try {
      final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
      final name = yaml['name'] as String?;
      final deps = yaml['dependencies'];
      final isFlutter = deps is YamlMap && deps.containsKey('flutter');

      return (packageName: name, isFlutter: isFlutter);
    } catch (error, stackTrace) {
      _logger
        ..detail('Failed to read pubspec.yaml: $error')
        ..detail('$stackTrace');
      return (packageName: null, isFlutter: false);
    }
  }

  Future<ObfuscationStrategy> _buildStrategy(bool useEncrypt) async {
    if (!useEncrypt) return XorStrategy();

    String? key;

    if (!_isInteractive) {
      key = argResults?['key'] as String?;
    } else {
      final input = _logger.prompt(
        'Enter your AES-256 base64 key (leave empty to generate):',
      );

      if (input.isNotEmpty) key = input;
    }

    if (key == null || key.isEmpty) {
      final generated = await Fortis.aes().generateKey();
      key = generated.toBase64();

      _logger.info('');
      _logger.success('Generated a new AES-256 key:\n');
      _logger.info(key);
      _logger.info('');
      _logger.warn('Save this key securely. You will need it at runtime.\n');
    }

    return AesStrategy(key: key);
  }
}
