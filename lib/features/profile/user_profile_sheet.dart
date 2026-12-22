import 'package:flutter/material.dart';

class RankedEntry {
  final String title;
  final String typeLabel; // "Kategori" veya "Yapım"
  final int rank;
  final int points;

  const RankedEntry({
    required this.title,
    required this.typeLabel,
    required this.rank,
    required this.points,
  });
}

class UserProfileData {
  final String uid;
  final String username;
  final String leagueName;
  final String topCategoryName;
  final int topCategoryRank;
  final List<String> favoriteShowIds;
  final List<String> favoriteShowTitles;
  final List<RankedEntry> detailedRankings;

  const UserProfileData({
    required this.uid,
    required this.username,
    required this.leagueName,
    required this.topCategoryName,
    required this.topCategoryRank,
    required this.favoriteShowIds,
    required this.favoriteShowTitles,
    required this.detailedRankings,
  });
}

class UserProfileSheet extends StatelessWidget {
  final UserProfileData profile;
  final List<String> myFavoriteShowIds;
  final VoidCallback onInviteDuel;
  final VoidCallback onSendMessage;
  final VoidCallback onReport;
  final VoidCallback onBlock;

  const UserProfileSheet({
    super.key,
    required this.profile,
    required this.myFavoriteShowIds,
    required this.onInviteDuel,
    required this.onSendMessage,
    required this.onReport,
    required this.onBlock,
  });

  int _calculateCompatibility() {
    if (profile.favoriteShowIds.isEmpty || myFavoriteShowIds.isEmpty) return 50;
    final common = profile.favoriteShowIds
        .where((id) => myFavoriteShowIds.contains(id))
        .length;
    final ratio = common / profile.favoriteShowIds.length;
    return (40 + (ratio * 60)).round().clamp(40, 100);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final compatibility = _calculateCompatibility();

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              // Tutamak
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),

              // Üst Profil Başlığı
              Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: cs.primaryContainer,
                    child: Text(
                      profile.username.substring(0, 1).toUpperCase(),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.username,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            Chip(
                              label: Text(profile.leagueName),
                              visualDensity: VisualDensity.compact,
                            ),
                            Chip(
                              avatar: const Icon(Icons.auto_awesome, size: 16),
                              label: Text('%$compatibility Sinefil Uyumu'),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'report') onReport();
                      if (v == 'block') onBlock();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'report', child: Text('Bildir')),
                      PopupMenuItem(value: 'block', child: Text('Engelle')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // En Yüksek Puanlı Kategori Vurgusu
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Zirve Kategorisi: ${profile.topCategoryName} (#${profile.topCategoryRank})',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Favori Yapımlar
              Text(
                'Favori Yapımları',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: profile.favoriteShowTitles.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) =>
                      Chip(label: Text(profile.favoriteShowTitles[i])),
                ),
              ),
              const SizedBox(height: 20),

              // Ayrıntılı Yapım & Kategori Sıralamaları
              Text(
                'Sıralama & Skor Detayları',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...profile.detailedRankings.map(
                (item) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: cs.surfaceContainerHighest,
                    child: Text(
                      '#${item.rank}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  title: Text(
                    item.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(item.typeLabel),
                  trailing: Text(
                    '${item.points} Puan',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: cs.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Alt Aksiyon Butonları
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onInviteDuel,
                      icon: const Icon(Icons.sports_esports_rounded),
                      label: const Text('Düelloya Davet Et'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onSendMessage,
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      label: const Text('Mesaj Gönder'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
