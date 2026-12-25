import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/project_file.dart';
import '../providers/settings_controller.dart';
import '../services/ai_router.dart';
import '../services/http_transport.dart';
import '../services/store_listing.dart';

/// بطاقة توليد ونسخ نصوص صفحة Google Play (عربي + إنجليزي) داخل شاشات الجاهزية وتفاصيل المشروع.
class StoreListingCard extends StatefulWidget {
  const StoreListingCard({super.key, required this.files, this.appName});

  final List<ProjectFile> files;
  final String? appName;

  @override
  State<StoreListingCard> createState() => _StoreListingCardState();
}

class _StoreListingCardState extends State<StoreListingCard> {
  StoreListing? _listing;
  bool _busy = false;
  bool _english = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _listing = StoreListingGenerator.buildOffline(widget.files, appNameOverride: widget.appName);
  }

  Future<void> _generateAi() async {
    final settings = context.read<SettingsController>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final router = AiRouter.create(
        settings: settings.settings,
        transport: HttpTransport(),
        stats: settings.stats,
      );
      if (router == null) {
        if (!mounted) return;
        setState(() => _error = 'لا توجد أداة ذكاء اصطناعي جاهزة في الإعدادات — يمكنك استخدام المسودة الجاهزة أدناه.');
        return;
      }
      final res = await StoreListingGenerator.generateWithAi(
        router: router,
        files: widget.files,
        appNameOverride: widget.appName,
      );
      if (!mounted) return;
      setState(() => _listing = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'تعذّر التوليد بالذكاء الاصطناعي: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم نسخ $label')));
  }

  Widget _field(String label, String value, int maxLen, {bool ltr = false, int maxLines = 4}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('$label (${value.length}/$maxLen)', style: theme.textTheme.labelMedium)),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_outlined, size: 18),
                tooltip: 'نسخ',
                onPressed: () => _copy(value, label),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              value,
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              maxLines: maxLines,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = _listing;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.storefront_outlined),
                const SizedBox(width: 8),
                Expanded(child: Text('نصوص صفحة المتجر (Google Play)', style: theme.textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'مسودة جاهزة من ملفات المشروع (الاسم + الوصف القصير + الطويل) بالعربية والإنجليزية.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('العربية'),
                  selected: !_english,
                  onSelected: (_) => setState(() => _english = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('English'),
                  selected: _english,
                  onSelected: (_) => setState(() => _english = true),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _generateAi,
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: Text(_busy ? 'جارٍ التوليد...' : 'تحسين بالـ AI'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error, fontSize: 12)),
            ],
            if (l != null)
              if (!_english) ...[
                _field('الاسم', l.titleAr, StoreListing.maxTitle, maxLines: 2),
                _field('الوصف القصير', l.shortAr, StoreListing.maxShort, maxLines: 3),
                _field('الوصف الطويل', l.fullAr, StoreListing.maxFull, maxLines: 8),
              ] else ...[
                _field('Title', l.titleEn, StoreListing.maxTitle, ltr: true, maxLines: 2),
                _field('Short description', l.shortEn, StoreListing.maxShort, ltr: true, maxLines: 3),
                _field('Full description', l.fullEn, StoreListing.maxFull, ltr: true, maxLines: 8),
              ],
          ],
        ),
      ),
    );
  }
}
