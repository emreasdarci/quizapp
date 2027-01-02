import '../../core/utils/haptics.dart';
import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';

class AvatarPickerSheet extends StatefulWidget {
  const AvatarPickerSheet({super.key, this.selectedAsset});
  final String? selectedAsset;

  @override
  State<AvatarPickerSheet> createState() => _AvatarPickerSheetState();
}

class _AvatarPickerSheetState extends State<AvatarPickerSheet> {
  String _selectedGroup = 'all';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final backend = DemoBackend.instance;
    final lang = backend.language;
    final currentAvatar =
        widget.selectedAsset ?? backend.currentUser?.avatarAsset ?? '';

    final filtered = backend.avatars.where((a) {
      if (_selectedGroup != 'all' && a.group != _selectedGroup) return false;
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        return a.name.toLowerCase().contains(q) ||
            a.show.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.80,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    lang == 'en'
                        ? 'Choose avatar (${backend.avatars.length})'
                        : 'Avatar seç (${backend.avatars.length})',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: c.textPrimary),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                hintText: lang == 'en'
                    ? 'Search character or show (e.g. Heisenberg, Prens, Pikachu)...'
                    : 'Karakter veya dizi ara (örn. Heisenberg, Prens, Şirin Baba)...',
                hintStyle: TextStyle(color: c.textSecondary),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: c.textSecondary,
                ),
                filled: true,
                fillColor: c.surfaceMuted,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: c.border),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _groupChip(
                    'all',
                    lang == 'en' ? 'All (100)' : 'Tümü (100)',
                    c,
                  ),
                  const SizedBox(width: 8),
                  _groupChip(
                    'turkish',
                    lang == 'en' ? 'Turkish (35)' : 'Türk Dizileri (35)',
                    c,
                  ),
                  const SizedBox(width: 8),
                  _groupChip(
                    'foreign',
                    lang == 'en' ? 'Foreign (35)' : 'Yabancı (35)',
                    c,
                  ),
                  const SizedBox(width: 8),
                  _groupChip(
                    'cartoon_anime',
                    lang == 'en'
                        ? 'Cartoons & Anime (30)'
                        : 'Çizgi Film & Anime (30)',
                    c,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 125,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.78,
                ),
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final av = filtered[i];
                  final isSelected = av.assetPath == currentAvatar;
                  void selectAvatar() {
                    AppHaptics.tap();
                    Navigator.of(context).pop(av);
                  }

                  return Press(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: selectAvatar,
                      onLongPress: () async {
                        final choose = await showDialog<bool>(
                          context: context,
                          builder: (dialog) => AlertDialog(
                            backgroundColor: c.surfaceMuted,
                            title: Text(av.name),
                            scrollable: true,
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Image.asset(av.assetPath, width: 300),
                                ),
                                const SizedBox(height: 10),
                                Text(av.show, textAlign: TextAlign.center),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog),
                                child: Text(lang == 'en' ? 'Close' : 'Kapat'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dialog, true),
                                child: Text(lang == 'en' ? 'Select' : 'Seç'),
                              ),
                            ],
                          ),
                        );
                        if (mounted && choose == true) selectAvatar();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isSelected ? c.brandSoft : c.surfaceMuted,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected ? c.brand : c.border,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: 1,
                                  child: ClipOval(
                                    child: Image.asset(
                                      av.assetPath,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              av.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            Text(
                              av.show,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 9.5,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupChip(String key, String label, QuiZappColors c) {
    final selected = _selectedGroup == key;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppTokens.violet,
      backgroundColor: c.surfaceMuted,
      side: BorderSide(color: selected ? c.brand : c.border),
      labelStyle: TextStyle(
        color: selected ? Colors.white : c.textPrimary,
        fontSize: 12,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => setState(() => _selectedGroup = key),
    );
  }
}
