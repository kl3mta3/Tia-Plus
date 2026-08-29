import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../security/download_request_authenticator.dart';
import '../security/embedded_content_keys.dart';
import '../security/tia_pack_decryptor.dart';
import 'certification_product.dart';
import 'content_pack_locator.dart';

class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
  });

  final String name;
  final Uri downloadUrl;
  final int size;
}

class ContentPackRelease {
  const ContentPackRelease({required this.tag, required this.assets});

  final String tag;
  final List<ReleaseAsset> assets;

  bool get hasContentAsset => assets.any((asset) {
    final name = asset.name.toLowerCase();
    return name.endsWith('.sqlite') ||
        name.endsWith('.zip') ||
        name.endsWith('.tia');
  });
}

class ContentPackInstallException implements Exception {
  const ContentPackInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ContentPackInstaller {
  ContentPackInstaller({
    Uri? baseUri,
    String? downloadAuthKey,
    String? packEncryptionKey,
    DateTime Function()? clock,
  }) : baseUri =
           baseUri ??
           Uri.parse('https://download.tia-plus.lastweeksproject.com/'),
       _authenticator = _createAuthenticator(
         downloadAuthKey ?? EmbeddedContentKeys.downloadAuthentication,
         clock,
       ),
       _packEncryptionKey =
           packEncryptionKey ?? EmbeddedContentKeys.packEncryption;

  final Uri baseUri;
  final DownloadRequestAuthenticator? _authenticator;
  final String _packEncryptionKey;

  static const _maximumAssetBytes = 200 * 1024 * 1024;

  Future<Map<CertificationProduct, ContentPackRelease>> findReleases(
    Iterable<CertificationProduct> products,
  ) async {
    final checks = await Future.wait(
      products.map(
        (product) async => MapEntry(product, await findRelease(product)),
      ),
    );
    final matches = <CertificationProduct, ContentPackRelease>{};
    for (final check in checks) {
      if (check.value != null) matches[check.key] = check.value!;
    }
    return matches;
  }

  Future<ContentPackRelease?> findRelease(CertificationProduct product) async {
    final uri = baseUri.resolve(product.id);
    final response = await _head(uri);
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw ContentPackInstallException(
        'The content service returned status ${response.statusCode} for ${product.displayName}.',
      );
    }
    final contentType = response.contentType.toLowerCase();
    if (!contentType.contains('zip') &&
        !contentType.contains('octet-stream') &&
        !contentType.contains('vnd.tia.pack')) {
      throw ContentPackInstallException(
        'The ${product.displayName} download is not a compatible Tia+ content pack.',
      );
    }
    return ContentPackRelease(
      tag: product.id,
      assets: [
        ReleaseAsset(
          name: response.fileName ?? '${product.id}.zip',
          downloadUrl: uri,
          size: response.contentLength,
        ),
      ],
    );
  }

  Future<void> install(
    CertificationProduct product,
    ContentPackRelease release, {
    bool replaceExisting = false,
    void Function(double progress)? onProgress,
  }) async {
    final targets = <ExamDefinition>[];
    if (replaceExisting) {
      targets.addAll(product.exams);
    } else {
      for (final exam in product.exams) {
        if (await ContentPackLocator.resolve(exam) == null) targets.add(exam);
      }
    }
    if (targets.isEmpty) return;

    final usableAssets = release.assets
        .where((asset) {
          final name = asset.name.toLowerCase();
          return name.endsWith('.sqlite') ||
              name.endsWith('.zip') ||
              name.endsWith('.tia');
        })
        .toList(growable: false);
    if (usableAssets.isEmpty) {
      throw const ContentPackInstallException(
        'The download has no compatible Tia+ content pack.',
      );
    }

    final staging = await Directory.systemTemp.createTemp('tia_plus_pack_');
    try {
      final staged = <String, File>{};
      for (var index = 0; index < usableAssets.length; index++) {
        final asset = usableAssets[index];
        if (asset.size > _maximumAssetBytes) {
          throw ContentPackInstallException(
            '${asset.name} is larger than the allowed content pack size.',
          );
        }
        final response = await _get(asset.downloadUrl);
        if (response.statusCode != HttpStatus.ok) {
          throw ContentPackInstallException(
            'The download of ${asset.name} returned status ${response.statusCode}.',
          );
        }
        if (response.bytes.length > _maximumAssetBytes) {
          throw ContentPackInstallException(
            '${asset.name} is larger than the allowed content pack size.',
          );
        }
        final assetName = asset.name.toLowerCase();
        if (assetName.endsWith('.tia')) {
          final decryptedZip = await TiaPackDecryptor.decrypt(
            response.bytes,
            _packEncryptionKey,
          );
          try {
            _collectZipDatabases(
              product,
              targets,
              decryptedZip,
              staging,
              staged,
            );
          } finally {
            decryptedZip.fillRange(0, decryptedZip.length, 0);
          }
        } else if (assetName.endsWith('.zip')) {
          _collectZipDatabases(
            product,
            targets,
            response.bytes,
            staging,
            staged,
          );
        } else {
          final exam = matchAssetToExam(product, asset.name);
          if (exam != null && targets.contains(exam)) {
            staged[exam.code] = await _stageDatabase(
              staging,
              exam,
              response.bytes,
            );
          }
        }
        onProgress?.call((index + 1) / usableAssets.length);
      }

      final absent = targets
          .where((exam) => !staged.containsKey(exam.code))
          .map((exam) => exam.code)
          .join(', ');
      if (absent.isNotEmpty) {
        throw ContentPackInstallException(
          'The content pack is missing a compatible database for $absent.',
        );
      }

      for (final exam in targets) {
        final source = staged[exam.code]!;
        final destination = await ContentPackLocator.installedFile(exam);
        await _replaceDatabase(source, destination);
      }
    } on TiaPackException catch (error) {
      throw ContentPackInstallException(error.message);
    } on ArchiveException {
      throw const ContentPackInstallException(
        'The content pack archive could not be opened.',
      );
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  static Future<void> _replaceDatabase(File source, File destination) async {
    await destination.parent.create(recursive: true);
    final replacement = File('${destination.path}.installing');
    final backup = File('${destination.path}.backup');
    if (await replacement.exists()) await replacement.delete();
    if (await backup.exists()) await backup.delete();
    await source.copy(replacement.path);

    final hadExisting = await destination.exists();
    try {
      if (hadExisting) await destination.rename(backup.path);
      await replacement.rename(destination.path);
      if (await backup.exists()) await backup.delete();
    } catch (_) {
      if (await replacement.exists()) await replacement.delete();
      if (!await destination.exists() && await backup.exists()) {
        await backup.rename(destination.path);
      }
      rethrow;
    }
  }

  static ExamDefinition? matchAssetToExam(
    CertificationProduct product,
    String assetName,
  ) {
    final name = assetName.replaceAll('\\', '/').toLowerCase();
    for (final exam in product.exams) {
      final code = exam.code.toLowerCase();
      if (name.endsWith('/$code/questions.sqlite') ||
          name == '$code.sqlite' ||
          name == '$code-questions.sqlite' ||
          name == 'questions-$code.sqlite' ||
          name.contains(code) && name.endsWith('.sqlite')) {
        return exam;
      }
    }
    if (product.exams.length == 1 && name.endsWith('questions.sqlite')) {
      return product.exams.single;
    }
    return null;
  }

  static void _collectZipDatabases(
    CertificationProduct product,
    List<ExamDefinition> missing,
    Uint8List bytes,
    Directory staging,
    Map<String, File> staged,
  ) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    for (final entry in archive.files) {
      if (!entry.isFile || !entry.name.toLowerCase().endsWith('.sqlite')) {
        continue;
      }
      final exam = matchAssetToExam(product, entry.name);
      if (exam == null || !missing.contains(exam)) continue;
      final databaseBytes = entry.content;
      final file = File(
        '${staging.path}${Platform.pathSeparator}${exam.code}.sqlite',
      );
      file.writeAsBytesSync(databaseBytes, flush: true);
      if (!ContentPackLocator.isCompatible(file.path)) {
        file.deleteSync();
        continue;
      }
      staged[exam.code] = file;
    }
  }

  static Future<File> _stageDatabase(
    Directory staging,
    ExamDefinition exam,
    Uint8List bytes,
  ) async {
    final file = File(
      '${staging.path}${Platform.pathSeparator}${exam.code}.sqlite',
    );
    await file.writeAsBytes(bytes, flush: true);
    if (!ContentPackLocator.isCompatible(file.path)) {
      throw ContentPackInstallException(
        '${exam.code} is not a compatible Tia+ question database.',
      );
    }
    return file;
  }

  Future<_HttpResponse> _get(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(uri);
      _authenticate(request, 'GET', uri);
      request.headers
        ..set(
          HttpHeaders.acceptHeader,
          'application/vnd.tia.pack, application/octet-stream, application/zip',
        )
        ..set(HttpHeaders.userAgentHeader, 'Tia-Plus');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        builder.add(chunk);
        if (builder.length > _maximumAssetBytes) {
          throw const ContentPackInstallException(
            'The downloaded content pack is too large.',
          );
        }
      }
      return _HttpResponse(response.statusCode, builder.takeBytes());
    } on SocketException {
      throw const ContentPackInstallException(
        'Could not connect to the Tia+ content service. Check your internet connection.',
      );
    } on TimeoutException {
      throw const ContentPackInstallException(
        'The Tia+ content request timed out. Try again.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<_HeadResponse> _head(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.headUrl(uri);
      _authenticate(request, 'HEAD', uri);
      request.headers
        ..set(
          HttpHeaders.acceptHeader,
          'application/vnd.tia.pack, application/octet-stream, application/zip',
        )
        ..set(HttpHeaders.userAgentHeader, 'Tia-Plus');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      await response.drain<void>().timeout(const Duration(seconds: 10));
      return _HeadResponse(
        statusCode: response.statusCode,
        contentType:
            response.headers.value(HttpHeaders.contentTypeHeader) ?? '',
        contentLength: response.contentLength < 0 ? 0 : response.contentLength,
        fileName: _fileNameFromDisposition(
          response.headers.value('content-disposition'),
        ),
      );
    } on SocketException {
      throw const ContentPackInstallException(
        'Could not connect to the Tia+ content service. Check your internet connection.',
      );
    } on TimeoutException {
      throw const ContentPackInstallException(
        'The Tia+ content request timed out. Try again.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static String? _fileNameFromDisposition(String? disposition) {
    if (disposition == null) return null;
    final match = RegExp(
      'filename\\s*=\\s*"?([^";]+)',
      caseSensitive: false,
    ).firstMatch(disposition);
    return match?.group(1)?.trim();
  }

  void _authenticate(HttpClientRequest request, String method, Uri uri) {
    final authenticator = _authenticator;
    if (authenticator == null) {
      throw const ContentPackInstallException(
        'This app build is missing its content download credentials.',
      );
    }
    for (final header in authenticator.headersFor(method, uri).entries) {
      request.headers.set(header.key, header.value);
    }
  }

  static DownloadRequestAuthenticator? _createAuthenticator(
    String encodedKey,
    DateTime Function()? clock,
  ) {
    if (encodedKey.trim().isEmpty) return null;
    return DownloadRequestAuthenticator(encodedKey: encodedKey, clock: clock);
  }
}

class _HttpResponse {
  const _HttpResponse(this.statusCode, this.bytes);

  final int statusCode;
  final Uint8List bytes;
}

class _HeadResponse {
  const _HeadResponse({
    required this.statusCode,
    required this.contentType,
    required this.contentLength,
    required this.fileName,
  });

  final int statusCode;
  final String contentType;
  final int contentLength;
  final String? fileName;
}
