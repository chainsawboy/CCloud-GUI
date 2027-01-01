import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

import '../models/media_item.dart';
import '../utils/storage_utils.dart';
import '../providers/seasons_provider.dart';
import '../platform/vlc_launcher.dart';
import '../services/bulk_download_service.dart';

class SingleSeriesScreen extends StatefulWidget {
  final MediaItem series;

  const SingleSeriesScreen({super.key, required this.series});

  @override
  State<SingleSeriesScreen> createState() => _SingleSeriesScreenState();
}

class _SingleSeriesScreenState extends State<SingleSeriesScreen> {
  late MediaItem _series;
  bool _isFavorite = false;
  bool _isBulkDownloading = false;
  Episode? _selectedEpisode;

  @override
  void initState() {
    super.initState();
    _series = widget.series;
    if (_series.id <= 0) {
      print('WARNING: Series ID is invalid (${_series.id})');
    }

    _saveSeriesToStorage();
    _checkFavoriteStatus();

    // Load seasons data
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final seasonsProvider = Provider.of<SeasonsProvider>(
        context,
        listen: false,
      );
      if (_series.id > 0) {
        seasonsProvider.loadSeasons(_series.id);
      } else {
        print('ERROR: Cannot load seasons - invalid series ID (${_series.id})');
        // Show error to user
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('خطا در بارگذاری اطلاعات سریال'),
                duration: Duration(seconds: 3),
              ),
            );
          }
        });
      }
    });
  }

  Future<void> _checkFavoriteStatus() async {
    final isFav = await StorageUtils.isFavorite(_series.id, _series.type);
    setState(() {
      _isFavorite = isFav;
    });
  }

  Future<void> _saveSeriesToStorage() async {
    await StorageUtils.saveSeries(_series);
  }

  Future<void> _toggleFavorite() async {
    if (_isFavorite) {
      await StorageUtils.removeFromFavorites(_series.id, _series.type);
    } else {
      await StorageUtils.addToFavorites(_series);
    }
    setState(() {
      _isFavorite = !_isFavorite;
    });

    // Show snackbar
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isFavorite
                ? 'به علاقه‌مندی‌ها اضافه شد'
                : 'از علاقه‌مندی‌ها حذف شد',
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Consumer<SeasonsProvider>(
        builder: (context, seasonsProvider, child) {
          return CustomScrollView(
            slivers: [
              // Series header with parallax effect
              SliverAppBar(
                expandedHeight: 400,
                pinned: true,
                stretch: true,
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                leading: IconButton(
                  icon: Icon(
                    Icons.arrow_back,
                    color: Theme.of(context).iconTheme.color,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                actions: [
                  IconButton(
                    icon: Icon(
                      _isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: _isFavorite
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).iconTheme.color,
                    ),
                    onPressed: _toggleFavorite,
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Background cover image with parallax effect
                      Image.network(_series.cover, fit: BoxFit.cover),
                      // Gradient overlay for better text readability
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.3),
                              Colors.black.withOpacity(0.8),
                            ],
                            stops: const [0.0, 0.7, 1.0],
                          ),
                        ),
                      ),
                      // Series poster and details overlay
                      Positioned(
                        bottom: 20,
                        left: 20,
                        right: 20,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // Series poster with enhanced styling
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: isDarkMode
                                        ? Colors.black.withOpacity(0.5)
                                        : Colors.black.withOpacity(0.3),
                                    blurRadius: 20,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.network(
                                  _series.image,
                                  width: 150,
                                  height: 220,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            // Series details
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Series title with better styling
                                  Text(
                                    _series.title,
                                    style: GoogleFonts.vazirmatn(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      shadows: [
                                        Shadow(
                                          offset: const Offset(1, 1),
                                          blurRadius: 3,
                                          color: Colors.black.withOpacity(0.8),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  // Country and year with enhanced styling
                                  Text(
                                    _series.countries.isNotEmpty
                                        ? '${_series.countries.map((c) => c.title).join(', ')} • ${_series.year}'
                                        : '${_series.year}',
                                    style: GoogleFonts.vazirmatn(
                                      fontSize: 16,
                                      color: Colors.white70,
                                      shadows: [
                                        Shadow(
                                          offset: const Offset(1, 1),
                                          blurRadius: 2,
                                          color: Colors.black.withOpacity(0.8),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  // Rating with enhanced styling
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.amber.withOpacity(0.4),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.star,
                                          color: Colors.white,
                                          size: 24,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _series.imdb.toStringAsFixed(1),
                                          style: GoogleFonts.vazirmatn(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Content below the header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Genres with enhanced styling
                      if (_series.genres.isNotEmpty) ...[
                        Text(
                          'ژانرها',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Genres chips with better styling
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: _series.genres.map((genre) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer,
                                borderRadius: BorderRadius.circular(25),
                                boxShadow: [
                                  BoxShadow(
                                    color: isDarkMode
                                        ? Colors.black.withOpacity(0.3)
                                        : Colors.grey.withOpacity(0.2),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                genre.title,
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 14,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Description with enhanced styling
                      Text(
                        'توضیحات',
                        style: GoogleFonts.vazirmatn(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _series.description,
                        style: GoogleFonts.vazirmatn(
                          fontSize: 16,
                          height: 1.8,
                          color: Theme.of(context).textTheme.bodyLarge?.color,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Seasons section
                      if (seasonsProvider.isLoading &&
                          seasonsProvider.seasons.isEmpty) ...[
                        const Center(child: CircularProgressIndicator()),
                        const SizedBox(height: 30),
                      ] else if (seasonsProvider.errorMessage.isNotEmpty) ...[
                        Center(
                          child: Column(
                            children: [
                              Text(
                                'خطا در بارگذاری فصل‌ها',
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 18,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                seasonsProvider.errorMessage,
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 14,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color,
                                ),
                              ),
                              const SizedBox(height: 15),
                              ElevatedButton(
                                onPressed: () {
                                  seasonsProvider.loadSeasons(_series.id);
                                },
                                child: Text(
                                  'تلاش مجدد',
                                  style: GoogleFonts.vazirmatn(fontSize: 16),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 30),
                      ] else if (seasonsProvider.seasons.isNotEmpty) ...[
                        Row(
                          children: [
                            Text(
                              'فصل‌ها',
                              style: GoogleFonts.vazirmatn(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const Spacer(),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _exportDownloadLinks(seasonsProvider.seasons),
                              icon: const Icon(Icons.link),
                              label: Text(
                                'لینک‌های دانلود',
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              onPressed: _isBulkDownloading
                                  ? null
                                  : () => _startBulkDownload(
                                      seasonsProvider.seasons,
                                    ),
                              icon: const Icon(Icons.download_for_offline),
                              label: Text(
                                'دانلود همه قسمت‌ها',
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Seasons list
                        Column(
                          children: seasonsProvider.seasons.map((season) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                color: isDarkMode
                                    ? Theme.of(context)
                                          .colorScheme
                                          .surfaceVariant
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: isDarkMode
                                        ? Colors.black.withOpacity(0.3)
                                        : Colors.grey.withOpacity(0.2),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ExpansionTile(
                                title: Text(
                                  season.title,
                                  style: GoogleFonts.vazirmatn(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color,
                                  ),
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      4,
                                      20,
                                      8,
                                    ),
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          OutlinedButton.icon(
                                            onPressed: _isBulkDownloading
                                                ? null
                                                : () => _startBulkDownload([
                                                    season,
                                                  ]),
                                            icon: const Icon(Icons.download),
                                            label: Text(
                                              'دانلود همه قسمت‌های این فصل',
                                              style: GoogleFonts.vazirmatn(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _exportDownloadLinks([season]),
                                            icon: const Icon(Icons.link),
                                            label: Text(
                                              'لینک‌های این فصل',
                                              style: GoogleFonts.vazirmatn(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Episodes list
                                  ...season.episodes.map((episode) {
                                    return ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 20,
                                            vertical: 8,
                                          ),
                                      title: Text(
                                        episode.title,
                                        style: GoogleFonts.vazirmatn(
                                          fontSize: 16,
                                          color: Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.color,
                                        ),
                                      ),
                                      subtitle: Text(
                                        episode.duration ?? '',
                                        style: GoogleFonts.vazirmatn(
                                          fontSize: 14,
                                          color: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.color,
                                        ),
                                      ),
                                      trailing: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.play_arrow,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                      onTap: () {
                                        setState(() {
                                          _selectedEpisode = episode;
                                        });
                                        _showEpisodeOptionsDialog(episode);
                                      },
                                    );
                                  }).toList(),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],

                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Bulk download: pick a quality, pick one folder, then every episode of
  /// the given seasons is downloaded into that folder, one after another.
  Future<void> _startBulkDownload(List<Season> seasons) async {
    final episodes = seasons.expand((s) => s.episodes).toList();
    if (episodes.isEmpty) return;

    // Qualities offered across these episodes, best first.
    final qualityCounts = <String, int>{};
    for (final episode in episodes) {
      final seen = <String>{};
      for (final source in episode.sources) {
        final quality = source.quality.trim();
        if (quality.isNotEmpty && seen.add(quality)) {
          qualityCounts[quality] = (qualityCounts[quality] ?? 0) + 1;
        }
      }
    }
    final qualities = qualityCounts.keys.toList()
      ..sort((a, b) => _qualityValue(b).compareTo(_qualityValue(a)));

    String? chosenQuality = '';
    if (qualities.length > 1) {
      chosenQuality = await showModalBottomSheet<String>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        ),
        builder: (sheetContext) {
          return Padding(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'دانلود همه قسمت‌ها (${episodes.length} قسمت)',
                  style: GoogleFonts.vazirmatn(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'کیفیت دانلود را انتخاب کنید. اگر قسمتی این کیفیت را '
                  'نداشته باشد، کیفیت موجود همان قسمت دانلود می‌شود.',
                  style: GoogleFonts.vazirmatn(fontSize: 14),
                ),
                const SizedBox(height: 16),
                ...qualities.map(
                  (quality) => ListTile(
                    leading: const Icon(Icons.hd),
                    title: Text(
                      quality,
                      style: GoogleFonts.vazirmatn(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'موجود برای ${qualityCounts[quality]} قسمت',
                      style: GoogleFonts.vazirmatn(fontSize: 13),
                    ),
                    onTap: () => Navigator.pop(sheetContext, quality),
                  ),
                ),
              ],
            ),
          );
        },
      );
      if (chosenQuality == null || !mounted) return;
    } else if (qualities.length == 1) {
      chosenQuality = qualities.first;
    }

    final items = <BulkDownloadItem>[];
    for (final season in seasons) {
      for (var i = 0; i < season.episodes.length; i++) {
        final episode = season.episodes[i];
        final source = BulkDownloadService.pickSource(episode, chosenQuality);
        if (source != null) {
          items.add(
            BulkDownloadItem(
              seasonTitle: season.title,
              episode: episode,
              source: source,
              episodeIndex: i + 1,
            ),
          );
        }
      }
    }
    if (items.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لینک دانلودی برای قسمت‌ها پیدا نشد')),
        );
      }
      return;
    }

    final folder = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'پوشه دانلود همه قسمت‌ها را انتخاب کنید',
    );
    if (folder == null || !mounted) return;

    setState(() => _isBulkDownloading = true);
    var cancelled = false;
    final progress = ValueNotifier<BulkDownloadProgress?>(null);

    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            'در حال دانلود قسمت‌ها',
            style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold),
          ),
          content: ValueListenableBuilder<BulkDownloadProgress?>(
            valueListenable: progress,
            builder: (context, value, _) {
              if (value == null) {
                return const SizedBox(
                  height: 60,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final percent = value.fraction == null
                  ? ''
                  : ' • ${(value.fraction! * 100).toStringAsFixed(0)}٪';
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'قسمت ${value.currentIndex} از ${value.totalCount}$percent',
                    style: GoogleFonts.vazirmatn(fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    value.episodeTitle,
                    style: GoogleFonts.vazirmatn(fontSize: 14),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: value.fraction),
                  const SizedBox(height: 12),
                  Text(
                    'دانلودشده: ${value.downloadedCount} • '
                    'موجود بود: ${value.skippedCount} • '
                    'ناموفق: ${value.failedCount}',
                    style: GoogleFonts.vazirmatn(fontSize: 13),
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => cancelled = true,
              child: Text(
                'لغو دانلود',
                style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    BulkDownloadResult? result;
    Object? error;
    try {
      result = await BulkDownloadService().downloadAll(
        items: items,
        baseDirectory: folder,
        seriesTitle: _series.title,
        isCancelled: () => cancelled,
        onProgress: (value) => progress.value = value,
      );
    } catch (e) {
      error = e;
    }

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      setState(() => _isBulkDownloading = false);
    }
    await dialogFuture;
    progress.dispose();

    if (!mounted) return;
    final message = error != null
        ? 'خطا در دانلود: $error'
        : result!.cancelled
        ? 'دانلود لغو شد. ${result.downloadedCount} قسمت دانلود شد.'
        : 'تمام شد: ${result.downloadedCount} قسمت دانلود شد'
              '${result.skippedCount > 0 ? '، ${result.skippedCount} قسمت از قبل موجود بود' : ''}'
              '${result.failedCount > 0 ? '، ${result.failedCount} قسمت ناموفق بود' : ''}'
              '\n${result.outputDirectory}';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
    );
  }

  /// Export every episode link at once, for external download managers
  /// such as IDM: copy all links, or save them as a TXT/M3U file.
  Future<void> _exportDownloadLinks(List<Season> seasons) async {
    final episodes = seasons.expand((s) => s.episodes).toList();
    if (episodes.isEmpty) return;

    final qualityCounts = <String, int>{};
    for (final episode in episodes) {
      final seen = <String>{};
      for (final source in episode.sources) {
        final quality = source.quality.trim();
        if (quality.isNotEmpty && seen.add(quality)) {
          qualityCounts[quality] = (qualityCounts[quality] ?? 0) + 1;
        }
      }
    }
    final qualities = qualityCounts.keys.toList()
      ..sort((a, b) => _qualityValue(b).compareTo(_qualityValue(a)));

    String? chosenQuality = '';
    if (qualities.length > 1) {
      chosenQuality = await showModalBottomSheet<String>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        ),
        builder: (sheetContext) {
          return Padding(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'لینک‌های دانلود (${episodes.length} قسمت)',
                  style: GoogleFonts.vazirmatn(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'کیفیت لینک‌ها را انتخاب کنید. اگر قسمتی این کیفیت را '
                  'نداشته باشد، کیفیت موجود همان قسمت داده می‌شود.',
                  style: GoogleFonts.vazirmatn(fontSize: 14),
                ),
                const SizedBox(height: 16),
                ...qualities.map(
                  (quality) => ListTile(
                    leading: const Icon(Icons.hd),
                    title: Text(
                      quality,
                      style: GoogleFonts.vazirmatn(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'موجود برای ${qualityCounts[quality]} قسمت',
                      style: GoogleFonts.vazirmatn(fontSize: 13),
                    ),
                    onTap: () => Navigator.pop(sheetContext, quality),
                  ),
                ),
              ],
            ),
          );
        },
      );
      if (chosenQuality == null || !mounted) return;
    } else if (qualities.length == 1) {
      chosenQuality = qualities.first;
    }

    final items = <BulkDownloadItem>[];
    for (final season in seasons) {
      for (var i = 0; i < season.episodes.length; i++) {
        final episode = season.episodes[i];
        final source = BulkDownloadService.pickSource(episode, chosenQuality);
        if (source != null) {
          items.add(
            BulkDownloadItem(
              seasonTitle: season.title,
              episode: episode,
              source: source,
              episodeIndex: i + 1,
            ),
          );
        }
      }
    }
    if (items.isEmpty || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لینک دانلودی برای قسمت‌ها پیدا نشد')),
        );
      }
      return;
    }

    final linksText = items.map((item) => item.source.url).join('\n');
    final baseName = BulkDownloadService.sanitizeFileName(_series.title);

    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'لینک‌های دانلود (${items.length} قسمت)',
                style: GoogleFonts.vazirmatn(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'لینک‌ها را کپی کنید و در IDM از بخش '
                'Tasks ← Add batch download پیست کنید، '
                'یا فایل TXT را ذخیره و همان‌جا وارد کنید.',
                style: GoogleFonts.vazirmatn(fontSize: 14),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.copy),
                title: Text(
                  'کپی همه لینک‌ها',
                  style: GoogleFonts.vazirmatn(fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: linksText));
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'لینک ${items.length} قسمت کپی شد؛ '
                          'در IDM پیست کنید',
                        ),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.description),
                title: Text(
                  'ذخیره فایل TXT (برای IDM)',
                  style: GoogleFonts.vazirmatn(fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await _saveLinksFile(
                    fileName: '$baseName-links.txt',
                    content: '$linksText\n',
                    count: items.length,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_play),
                title: Text(
                  'ذخیره فایل M3U (پلی‌لیست)',
                  style: GoogleFonts.vazirmatn(fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final buffer = StringBuffer('#EXTM3U\n');
                  for (final item in items) {
                    buffer.writeln(
                      '#EXTINF:-1,${item.seasonTitle} - '
                      '${BulkDownloadService.fileNameFor(item)}',
                    );
                    buffer.writeln(item.source.url);
                  }
                  await _saveLinksFile(
                    fileName: '$baseName-links.m3u',
                    content: buffer.toString(),
                    count: items.length,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _saveLinksFile({
    required String fileName,
    required String content,
    required int count,
  }) async {
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'ذخیره لینک‌های دانلود',
        fileName: fileName,
        bytes: utf8.encode(content),
      );
      if (path == null || !mounted) return;
      // On desktop saveFile may only return the chosen path.
      final file = File(path);
      if (!await file.exists() || await file.length() == 0) {
        await file.writeAsString(content);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('لینک $count قسمت ذخیره شد:\n$path'),
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('خطا در ذخیره فایل: $e')));
    }
  }

  int _qualityValue(String quality) {
    final match = RegExp(r'(\d+)').firstMatch(quality);
    return match == null ? 0 : int.parse(match.group(1)!);
  }

  void _showEpisodeOptionsDialog(Episode episode) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Dialog header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'گزینه‌های تماشا',
                      style: GoogleFonts.vazirmatn(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Episode title display
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        episode.title,
                        style: GoogleFonts.vazirmatn(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (episode.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          episode.description,
                          style: GoogleFonts.vazirmatn(
                            fontSize: 16,
                            color: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.color,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 25),

                // Quality options
                if (episode.sources.isNotEmpty) ...[
                  Text(
                    'کیفیت‌های موجود',
                    style: GoogleFonts.vazirmatn(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Column(
                    children: episode.sources.map((source) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outline,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            title: Text(
                              source.quality.isEmpty
                                  ? 'کیفیت پیشفرض'
                                  : source.quality,
                              style: GoogleFonts.vazirmatn(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              source.type.isEmpty
                                  ? 'فرمت پیشفرض'
                                  : source.type.toUpperCase(),
                              style: GoogleFonts.vazirmatn(
                                fontSize: 14,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.color,
                              ),
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios),
                            onTap: () {
                              Navigator.pop(context);
                              _showSourceOptionsDialog(source);
                            },
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],

                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSourceOptionsDialog(Source source) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Dialog header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'گزینه‌های تماشا',
                      style: GoogleFonts.vazirmatn(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Source quality display
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.hd,
                        color: Theme.of(context).colorScheme.primary,
                        size: 32,
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            source.quality.isEmpty
                                ? 'کیفیت پیشفرض'
                                : source.quality,
                            style: GoogleFonts.vazirmatn(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            source.type.isEmpty
                                ? 'فرمت پیشفرض'
                                : source.type.toUpperCase(),
                            style: GoogleFonts.vazirmatn(
                              fontSize: 16,
                              color: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.color,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),

                // Action buttons in Farsi
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          Navigator.pop(context);
                          final success = await VLCLauncher.launchInVLC(
                            source.url,
                          );
                          if (!success) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'نمی‌توان لینک را در VLC باز کرد',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          'پخش با VLC',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          Clipboard.setData(ClipboardData(text: source.url));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('لینک کپی شد')),
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          'کپی لینک',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          Navigator.pop(context);
                          final Uri url = Uri.parse(source.url);
                          if (await canLaunchUrl(url)) {
                            await launchUrl(
                              url,
                              mode: LaunchMode.externalApplication,
                            );
                          } else {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('نمی‌توان لینک را دانلود کرد'),
                                ),
                              );
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          'دانلود',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          Share.share(source.url);
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          'اشتراک‌گذاری لینک',
                          style: GoogleFonts.vazirmatn(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }
}
