import 'motion.dart';
import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';
import '../utils/haptics.dart';

/// Short travel with a solid lower edge.
class TactileButton extends StatefulWidget {
  const TactileButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.backgroundColor,
    this.lipColor,
    this.borderColor,
    this.borderRadius = AppTokens.rMd,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.lipHeight = 4.0,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? lipColor;
  final Color? borderColor;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double lipHeight;
  final bool enabled;

  @override
  State<TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<TactileButton> {
  bool _pressed = false;

  bool get _isInteractive => widget.enabled && widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);
    final bg =
        widget.backgroundColor == null || widget.backgroundColor == c.brand
        ? AppTokens.violet
        : widget.backgroundColor!;
    final lip = widget.lipColor ?? c.brandDark;
    final border = widget.borderColor ?? lip;
    final pressed = _pressed && _isInteractive && moves(context);
    final depth = widget.lipHeight * .52;
    final drop = pressed ? 0.0 : depth;

    return GestureDetector(
      onTapDown: _isInteractive ? (_) => setState(() => _pressed = true) : null,
      onTap: _isInteractive
          ? () {
              setState(() => _pressed = false);
              AppHaptics.tap();
              widget.onPressed?.call();
            }
          : null,
      onTapCancel: _isInteractive
          ? () => setState(() => _pressed = false)
          : null,
      child: AnimatedScale(
        duration: beat(context, 80),
        scale: pressed ? .98 : 1,
        child: AnimatedOpacity(
          duration: beat(context, 120),
          opacity: widget.enabled ? 1.0 : 0.55,
          child: Padding(
            padding: EdgeInsets.only(bottom: depth),
            child: AnimatedContainer(
              duration: beat(context, 80),
              curve: Curves.easeOut,
              width: double.infinity,
              transform: Matrix4.translationValues(0, pressed ? depth : 0, 0),
              padding: widget.padding,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(color: border, width: 1),
                boxShadow: drop > 0
                    ? [
                        BoxShadow(
                          color: lip,
                          offset: Offset(0, drop),
                          blurRadius: 0,
                          spreadRadius: 0,
                        ),
                      ]
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

enum QuizOptionState { idle, selected, correct, wrong, eliminated }

/// Quiz answer tile with letter badge,
/// press-down physics, and high-contrast state badges (icon + color).
class QuizOptionTile extends StatelessWidget {
  const QuizOptionTile({
    super.key,
    required this.letter,
    required this.label,
    required this.state,
    required this.onTap,
    this.audiencePercent,
    this.isEn = false,
  });

  final String letter;
  final String label;
  final QuizOptionState state;
  final VoidCallback? onTap;
  final int? audiencePercent;
  final bool isEn;

  @override
  Widget build(BuildContext context) {
    final c = QuiZappColors.of(context);

    final Color bg;
    final Color lip;
    final Color border;
    final Color textColor;
    final Color badgeBg;
    final Color badgeFg;
    Widget? trailing;

    switch (state) {
      case QuizOptionState.correct:
        bg = c.correct;
        lip = c.correctDark;
        border = c.correctDark;
        textColor = Colors.white;
        badgeBg = Colors.white;
        badgeFg = c.correctDark;
        trailing = _StatusChip(
          icon: Icons.check_circle_rounded,
          text: isEn ? 'CORRECT' : 'DOĞRU',
          bg: Colors.white.withValues(alpha: 0.2),
          fg: Colors.white,
        );
      case QuizOptionState.wrong:
        bg = c.wrong;
        lip = c.wrongDark;
        border = c.wrongDark;
        textColor = Colors.white;
        badgeBg = Colors.white;
        badgeFg = c.wrongDark;
        trailing = _StatusChip(
          icon: Icons.cancel_rounded,
          text: isEn ? 'WRONG' : 'YANLIŞ',
          bg: Colors.white.withValues(alpha: 0.2),
          fg: Colors.white,
        );
      case QuizOptionState.selected:
        bg = c.brandSoft;
        lip = c.brand;
        border = c.brand;
        textColor = c.textPrimary;
        badgeBg = AppTokens.violet;
        badgeFg = Colors.white;
      case QuizOptionState.eliminated:
        bg = c.surfaceMuted;
        lip = c.border;
        border = c.border;
        textColor = c.textSecondary;
        badgeBg = c.border;
        badgeFg = c.textSecondary;
      case QuizOptionState.idle:
        bg = c.surface;
        lip = c.lip;
        border = c.border;
        textColor = c.textPrimary;
        badgeBg = c.brandSoft;
        badgeFg = c.brand;
    }

    final isEliminated = state == QuizOptionState.eliminated;

    final tile = TactileButton(
      onPressed: isEliminated ? null : onTap,
      enabled: !isEliminated,
      backgroundColor: bg,
      lipColor: lip,
      borderColor: border,
      borderRadius: AppTokens.rMd,
      lipHeight: 2,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: badgeBg, shape: BoxShape.circle),
            child: Text(
              letter,
              style: TextStyle(
                color: badgeFg,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: textColor,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                decoration: isEliminated ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          if (audiencePercent != null && !isEliminated) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color:
                    state == QuizOptionState.correct ||
                        state == QuizOptionState.wrong
                    ? Colors.white.withValues(alpha: 0.22)
                    : c.brandSoft,
                borderRadius: BorderRadius.circular(AppTokens.rPill),
              ),
              child: Text(
                '%$audiencePercent',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color:
                      state == QuizOptionState.correct ||
                          state == QuizOptionState.wrong
                      ? Colors.white
                      : c.brand,
                ),
              ),
            ),
          ],
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );
    if (state != QuizOptionState.wrong && state != QuizOptionState.correct) {
      return tile;
    }
    return Flourish(
      key: ValueKey(state),
      accent: state == QuizOptionState.wrong ? Accent.shake : Accent.celebrate,
      child: tile,
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.text,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTokens.rPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
