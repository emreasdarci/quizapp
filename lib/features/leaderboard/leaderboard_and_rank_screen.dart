import '../../core/widgets/screen_print.dart';
import '../home/marquee.dart';
import '../../core/widgets/projection.dart';
import '../../core/widgets/motion.dart';
import '../../core/services/studio.dart';
import 'package:flutter/material.dart';
import '../../core/services/demo_backend.dart';
import '../../core/theme/app_tokens.dart';

class LeaderboardAndRankScreen extends StatelessWidget {
  const LeaderboardAndRankScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final backend = DemoBackend.instance;
    final lang = backend.language;
    final user = backend.currentUser!;
    final idx = DemoBackend.leagues.indexOf(user.league).clamp(0, 5);
    final isMax = idx >= DemoBackend.leagues.length - 1;
    final floor = DemoBackend.leagueThresholds[idx];
    final ceil = isMax ? floor : DemoBackend.leagueThresholds[idx + 1];
    final progress = isMax
        ? 1.0
        : ((user.rankPoints - floor) / (ceil - floor)).clamp(0.0, 1.0);

    final c = QuiZappColors.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          backgroundColor: c.bg,
          surfaceTintColor: Colors.transparent,
          title: StudioTitle(lang == 'en' ? 'Bot league' : 'Bot ligi'),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: ScreenPrint(
                asset: 'assets/images/covers/movie_047.jpg',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 24, 18, 17),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lang == 'en' ? 'CURRENT LEAGUE' : 'MEVCUT LİG',
                        style: const TextStyle(
                          fontSize: 11,
                          color: amber,
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              user.league,
                              key: const Key('current_league'),
                              style: posterType.copyWith(
                                fontSize: 34,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            '${user.rankPoints} RP',
                            style: posterType.copyWith(
                              fontSize: 25,
                              color: amber,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          for (int n = 0; n < DemoBackend.leagues.length; n++)
                            Expanded(
                              child: Tooltip(
                                message: DemoBackend.leagues[n],
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 3),
                                  child: LinearProgressIndicator(
                                    value: n < idx
                                        ? 1
                                        : n == idx
                                        ? progress
                                        : 0,
                                    minHeight: 6,
                                    backgroundColor: Colors.white30,
                                    color: amber,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Text(
                        isMax
                            ? (lang == 'en'
                                  ? 'Top league reached!'
                                  : 'En üst lige ulaştın!')
                            : (lang == 'en'
                                  ? '${ceil - user.rankPoints} RP to ${DemoBackend.leagues[idx + 1]}'
                                  : '${DemoBackend.leagues[idx + 1]} ligine ${ceil - user.rankPoints} RP kaldı'),
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            TabBar(
              onTap: (_) => Studio.instance.play(Cue.scene),
              indicatorColor: c.brand,
              labelColor: c.brand,
              unselectedLabelColor: c.textSecondary,
              tabs: [
                Tab(text: lang == 'en' ? 'Weekly' : 'Haftalık'),
                Tab(text: lang == 'en' ? 'All-time' : 'Genel'),
              ],
            ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _BoardList(weekly: true, lang: lang),
                  _BoardList(weekly: false, lang: lang),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoardList extends StatelessWidget {
  const _BoardList({required this.weekly, required this.lang});
  final bool weekly;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final entries = DemoBackend.instance.getLeaderboard(weekly: weekly);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: entries.length,
      itemBuilder: (_, i) {
        final e = entries[i];
        final medal = (i + 1).toString().padLeft(2, '0');
        return Flourish(
          delay: (i % 5) * 30,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: e.isMe ? c.brandSoft : c.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    medal,
                    style: TextStyle(
                      fontFamily: "Barlow",
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: i < 3 ? c.gold : c.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.isMe
                            ? '${e.username} (${lang == 'en' ? 'You' : 'Sen'})'
                            : e.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      Text(
                        e.league,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${e.rankPoints} RP',
                  style: TextStyle(fontWeight: FontWeight.w800, color: c.gold),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
