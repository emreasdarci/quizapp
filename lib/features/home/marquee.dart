import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/cover_image.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/projection.dart';

const amber = Color(0xffFFCA62);
const charcoal = Color(0xff111226);
const posterType = TextStyle(
  fontFamily: 'Barlow',
  fontWeight: FontWeight.w700,
  height: 1,
);
String caps(String value, bool en) =>
    en ? value.toUpperCase() : value.replaceAll('i', 'İ').toUpperCase();

class FeaturedRound extends StatelessWidget {
  const FeaturedRound({
    super.key,
    required this.show,
    required this.en,
    required this.play,
    required this.shuffle,
  });
  final DemoShow show;
  final bool en;
  final VoidCallback play, shuffle;
  @override
  Widget build(BuildContext context) {
    final b = DemoBackend.instance;
    final total = b.questionCountForShow(show.id);
    final roundSize = (total - b.solvedCountForShow(show.id)).clamp(0, 10);
    final title = en ? show.titleEn : show.titleTr;
    final left = MediaQuery.sizeOf(context).width < 360 ? 16.0 : 22.0;
    final height = (MediaQuery.sizeOf(context).height * .375).clamp(
      282.0,
      375.0,
    );
    final type = show.type == 'series'
        ? (en ? 'Series' : 'Dizi')
        : (en ? 'Film' : 'Film');
    return SizedBox(
      height:
          height +
          (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, 40) * 7,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: beat(context, 440),
            child: SizedBox.expand(
              key: ValueKey(show.id),
              child: CoverImage(
                show.coverAsset,
                fit: BoxFit.cover,
                cacheWidth: 1200,
                errorBuilder: (_, _, _) => const ColoredBox(color: ink),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x220D0D20),
                  Color(0x190D0D20),
                  Color(0xB40D0D20),
                  charcoal,
                ],
                stops: [0, .18, .55, 1],
              ),
            ),
          ),
          Positioned.fill(
            top: 70,
            bottom: 86,
            child: GestureDetector(
              onTap: play,
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
            ),
          ),
          Positioned(
            left: left,
            right: left,
            bottom: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IgnorePointer(
                  child: Flourish(
                    key: ValueKey(show.id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              color: amber,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              en ? 'SPOTLIGHT' : 'ÖNE ÇIKAN',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.8,
                                color: amber,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            fontSize: title.length > 26
                                ? 26
                                : title.length > 15
                                ? 32
                                : 44,
                            color: Colors.white,
                            letterSpacing: -.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$type  ·  ${show.year}  ·  ${en ? '$total questions in total' : 'Toplam $total soru'}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 17),
                Row(
                  children: [
                    Expanded(
                      child: Press(
                        child: FilledButton.icon(
                          key: const ValueKey('quick_play_button'),
                          onPressed: play,
                          style: FilledButton.styleFrom(
                            backgroundColor: amber,
                            foregroundColor: charcoal,
                            minimumSize: const Size(0, 52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(17),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 26),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              en
                                  ? 'Start round · $roundSize ${roundSize == 1 ? 'question' : 'questions'}'
                                  : 'Turu başlat · $roundSize soru',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.outlined(
                      onPressed: shuffle,
                      tooltip: en ? 'Another title' : 'Başka yapım',
                      style: IconButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size.square(52),
                        backgroundColor: Colors.white12,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(17),
                        ),
                        side: const BorderSide(color: Colors.white24),
                      ),
                      icon: const Icon(Icons.shuffle_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FilmDock extends StatelessWidget {
  const FilmDock({
    super.key,
    required this.pages,
    required this.index,
    required this.onSelect,
    required this.en,
  });
  final PageController pages;
  final int index;
  final ValueChanged<int> onSelect;
  final bool en;
  @override
  Widget build(BuildContext context) {
    final labels = en
        ? ['Explore', 'Duel', 'Ranks', 'Profile']
        : ['Keşfet', 'Düello', 'Liderlik', 'Profil'];
    const icons = [
      Icons.explore_outlined,
      Icons.sports_esports_outlined,
      Icons.emoji_events_outlined,
      Icons.person_outline_rounded,
    ];
    const selected = [
      Icons.explore,
      Icons.sports_esports,
      Icons.emoji_events,
      Icons.person_rounded,
    ];
    final c = QuiZappColors.of(context);
    final active = Theme.of(context).brightness == Brightness.dark
        ? amber
        : c.brand;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [BoxShadow(color: Color(0x16000020), blurRadius: 25)],
      ),
      child: SafeArea(
        top: false,
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: pages,
              builder: (_, _) {
                final pos =
                    pages.hasClients && pages.position.hasContentDimensions
                    ? pages.page ?? 0
                    : index.toDouble();
                return Align(
                  heightFactor: 1,
                  alignment: Alignment(pos * 2 / 3 - 1, -1),
                  child: FractionallySizedBox(
                    widthFactor: .25,
                    child: Center(
                      heightFactor: 1,
                      child: Container(
                        width: 35,
                        height: 4,
                        decoration: BoxDecoration(
                          color: active,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Semantics(
                      selected: i == index,
                      button: true,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: () => onSelect(i),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 12, 0, 9),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: index == i ? 1.08 : 1,
                                  duration: beat(context, 165),
                                  child: Icon(
                                    index == i ? selected[i] : icons[i],
                                    size: 25,
                                    color: index == i
                                        ? active
                                        : c.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  labels[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: index == i
                                        ? active
                                        : c.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
