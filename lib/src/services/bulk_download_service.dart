import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/media_item.dart';

/// One episode queued for bulk download.
class BulkDownloadItem {
  final String seasonTitle;
  final Episode episode;
  final Source source;

  /// 1-based position of the episode inside its season.
  final int episodeIndex;

  const BulkDownloadItem({
    required this.seasonTitle,
    required this.episode,
    required this.source,
    required this.episodeIndex,
  });
}

class BulkDownloadProgress {
  final int currentIndex;
  final int totalCount;
  final String episodeTitle;
  final int receivedBytes;
  final int totalBytes;
  final int downloadedCount;
  final int skippedCount;
  final int failedCount;

  const BulkDownloadProgress({
    required this.currentIndex,
    required this.totalCount,
    required this.episodeTitle,
    required this.receivedBytes,
    required this.totalBytes,
    required this.downloadedCount,
    required this.skippedCount,
    required this.failedCount,
  });

  double? get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;
}

class BulkDownloadResult {
  final int downloadedCount;
  final int skippedCount;
  final int failedCount;
  final bool cancelled;
  final String outputDirectory;
  final List<String> failures;

  const BulkDownloadResult({
    required this.downloadedCount,
    required this.skippedCount,
    required this.failedCount,
    required this.cancelled,
    required this.outputDirectory,
    required this.failures,
  });
}

/// Downloads every queued episode, one after another, into a single folder:
///
///   <chosen folder>/<series title>/<season title>/<episode file>
///
/// Files that already exist are skipped, so running the same bulk download
/// again only fetches the missing episodes.
class BulkDownloadService {
  static String sanitizeFileName(String name) {
    var cleaned = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'[. ]+$'), '');
    if (cleaned.length > 100) {
      cleaned = cleaned.substring(0, 100).trim();
    }
    return cleaned.isEmpty ? 'episode' : cleaned;
  }

  static String fileExtensionFor(Source source) {
    final uri = Uri.tryParse(source.url);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final last = uri.pathSegments.last;
      final dot = last.lastIndexOf('.');
      if (dot >= 0 && dot < last.length - 1) {
        final ext = last.substring(dot + 1).toLowerCase();
        if (RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext)) {
          return ext;
        }
      }
    }
    final type = source.type.toLowerCase().split('/').last.trim();
    if (RegExp(r'^(mp4|mkv|avi|mov|webm|m4v)$').hasMatch(type)) {
      return type;
    }
    return 'mp4';
  }

  static String fileNameFor(BulkDownloadItem item) {
    final number = item.episodeIndex.toString().padLeft(2, '0');
    final quality = item.source.quality.trim();
    final qualityPart = quality.isEmpty
        ? ''
        : ' - ${sanitizeFileName(quality)}';
    return '$number - ${sanitizeFileName(item.episode.title)}$qualityPart'
        '.${fileExtensionFor(item.source)}';
  }

  /// Picks the source with [preferredQuality] when available, otherwise the
  /// first source of the episode. Returns null when the episode has no source.
  static Source? pickSource(Episode episode, String preferredQuality) {
    if (episode.sources.isEmpty) return null;
    for (final source in episode.sources) {
      if (source.quality.trim() == preferredQuality.trim() &&
          source.url.isNotEmpty) {
        return source;
      }
    }
    for (final source in episode.sources) {
      if (source.url.isNotEmpty) return source;
    }
    return null;
  }

  Future<BulkDownloadResult> downloadAll({
    required List<BulkDownloadItem> items,
    required String baseDirectory,
    required String seriesTitle,
    required bool Function() isCancelled,
    required void Function(BulkDownloadProgress progress) onProgress,
  }) async {
    final seriesDir = Directory(
      '$baseDirectory${Platform.pathSeparator}${sanitizeFileName(seriesTitle)}',
    );
    await seriesDir.create(recursive: true);

    var downloaded = 0;
    var skipped = 0;
    var failed = 0;
    final failures = <String>[];
    final client = http.Client();

    try {
      for (var i = 0; i < items.length; i++) {
        if (isCancelled()) break;
        final item = items[i];
        final seasonDir = Directory(
          '${seriesDir.path}${Platform.pathSeparator}'
          '${sanitizeFileName(item.seasonTitle)}',
        );
        await seasonDir.create(recursive: true);
        final target = File(
          '${seasonDir.path}${Platform.pathSeparator}${fileNameFor(item)}',
        );

        void report(int received, int total) {
          onProgress(
            BulkDownloadProgress(
              currentIndex: i + 1,
              totalCount: items.length,
              episodeTitle: item.episode.title,
              receivedBytes: received,
              totalBytes: total,
              downloadedCount: downloaded,
              skippedCount: skipped,
              failedCount: failed,
            ),
          );
        }

        if (await target.exists() && await target.length() > 0) {
          skipped++;
          report(0, 0);
          continue;
        }

        report(0, 0);
        var success = false;
        Object? lastError;
        // One retry per episode; a single network hiccup should not lose it.
        for (var attempt = 0; attempt < 2 && !success; attempt++) {
          if (isCancelled()) break;
          try {
            await _downloadOne(
              client: client,
              item: item,
              target: target,
              isCancelled: isCancelled,
              onBytes: report,
            );
            success = true;
          } catch (e) {
            lastError = e;
          }
        }

        if (isCancelled()) break;
        if (success) {
          downloaded++;
        } else {
          failed++;
          failures.add('${item.episode.title}: $lastError');
        }
        report(0, 0);
      }
    } finally {
      client.close();
    }

    return BulkDownloadResult(
      downloadedCount: downloaded,
      skippedCount: skipped,
      failedCount: failed,
      cancelled: isCancelled(),
      outputDirectory: seriesDir.path,
      failures: failures,
    );
  }

  Future<void> _downloadOne({
    required http.Client client,
    required BulkDownloadItem item,
    required File target,
    required bool Function() isCancelled,
    required void Function(int received, int total) onBytes,
  }) async {
    final partFile = File('${target.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final request = http.Request('GET', Uri.parse(item.source.url));
    request.headers['User-Agent'] =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) CCloud-GUI';
    final response = await client.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('HTTP ${response.statusCode}', uri: request.url);
    }

    final total = response.contentLength ?? 0;
    var received = 0;
    final sink = partFile.openWrite();
    try {
      await for (final chunk in response.stream) {
        if (isCancelled()) {
          throw const _DownloadCancelled();
        }
        sink.add(chunk);
        received += chunk.length;
        onBytes(received, total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (received == 0) {
      if (await partFile.exists()) await partFile.delete();
      throw const HttpException('Empty response');
    }
    if (await target.exists()) {
      await target.delete();
    }
    await partFile.rename(target.path);
  }
}

class _DownloadCancelled implements Exception {
  const _DownloadCancelled();
}
