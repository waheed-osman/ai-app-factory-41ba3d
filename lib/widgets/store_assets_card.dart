import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/project_file.dart';
import '../services/file_exporter.dart';
import '../services/store_assets.dart';
import '../services/store_listing.dart';

/// بطاقة تجهيز صور صفحة Google Play: أيقونة 512، صورة العرض 1024×500، وإطار للقطات الشاشة.
class StoreAssetsCard extends StatefulWidget {
  const StoreAssetsCard({super.key, required this.files, this.appName});

  final List<ProjectFile> files;
  final String? appName;

  @override
  State<StoreAssetsCard> createState() => _StoreAssetsCardState();
}

class _StoreAssetsCardState extends State<StoreAssetsCard> {
  final _caption = TextEditingController();
  Uint8List? _icon;
  Uint8List? _feature;
  final List<Uint8List> _shots = [];
  bool _busy = false;
  String? _msg;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  String get _name => StoreListingGenerator.buildOffline(widget.files, appNameOverride: widget.appName).titleAr;

  Future<void> _save(String filename, Uint8List bytes) async {
    final path = await FileExporter.saveToDownloads(filename, bytes);
    if (path == null) {
      await FileExporter.shareFile(filename, bytes);
      _msg = 'تعذّر الحفظ في التنزيلات، فتحت المشاركة لحفظ $filename.';
    } else {
      _msg = 'تم الحفظ: $path';
    }
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await job();
    } catch (e) {
      _msg = 'تعذّر التنفيذ: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _makeIcon() => _run(() async {
        final bytes = await StoreAssets.icon512(widget.files, _name);
        _icon = bytes;
        await _save('store_icon_512.png', bytes);
      });

  Future<void> _makeFeature() => _run(() async {
        final listing = StoreListingGenerator.buildOffline(widget.files, appNameOverride: widget.appName);
        final bytes = await StoreAssets.featureGraphic(widget.files, listing.titleAr, listing.shortAr);
        _feature = bytes;
        await _save('store_feature_1024x500.png', bytes);
      });

  Future<void> _makeShots() => _run(() async {
        final picked = await ImagePicker().pickMultiImage();
        if (picked.isEmpty) {
          _msg = 'لم تختر أي صورة.';
          return;
        }
        _shots.clear();
        var i = 0;
        String? lastPath;
        for (final x in picked.take(8)) {
          i++;
          final raw = await x.readAsBytes();
          final framed = await StoreAssets.framedScreenshot(
            raw,
            files: widget.files,
            name: _name,
            caption: _caption.text,
          );
          _shots.add(framed);
          lastPath = await FileExporter.saveToDownloads('store_screenshot_$i.png', framed);
        }
        _msg = lastPath == null
            ? 'جُهّزت ${_shots.length} لقطة لكن تعذّر حفظها في التنزيلات.'
            : 'جُهّزت ${_shots.length} لقطة وحُفظت في مجلد التنزيلات/AppFactory (آخر ملف: $lastPath).';
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.photo_library_outlined),
                const SizedBox(width: 8),
                Expanded(child: Text('صور صفحة المتجر (Google Play)', style: theme.textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'المصنع يجهّز الأيقونة 512×512 وصورة العرض 1024×500. لقطات الشاشة تلتقطها أنت من التطبيق وهو يعمل، '
              'والمصنع يضعها في إطار بالمقاس المطلوب (1080×1920).',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _makeIcon,
                  icon: const Icon(Icons.apps),
                  label: const Text('أيقونة المتجر 512'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _makeFeature,
                  icon: const Icon(Icons.panorama_outlined),
                  label: const Text('صورة العرض 1024×500'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _caption,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'عنوان أعلى اللقطات (اختياري)',
                hintText: 'مثال: احسب مواعيدك بسهولة',
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _makeShots,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('اختر لقطات الشاشة (حتى 8) وجهّزها'),
            ),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            if (_msg != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_msg!, style: theme.textTheme.bodySmall)),
            if (_icon != null || _feature != null || _shots.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 120,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    if (_icon != null) _thumb(_icon!, 120),
                    if (_feature != null) _thumb(_feature!, 240),
                    for (final s in _shots) _thumb(s, 68),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _thumb(Uint8List bytes, double width) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(bytes, width: width, height: 120, fit: BoxFit.cover),
        ),
      );
}
