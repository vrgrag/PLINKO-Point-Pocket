import 'package:flutter/material.dart';

/// Point Pocket signature "coin" button: a two-tone amber-cream pill
/// with a pressed inner-shadow ring. Distinct from the game's neon
/// pill buttons AND from the template's frosted sky-blue pill —
/// this shape is the fingerprint of the Point Pocket gray shell.
class CoinButton extends StatefulWidget {
  const CoinButton({
    super.key,
    required this.label,
    required this.onTap,
    this.width,
    this.compact = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback onTap;
  final double? width;
  final bool compact;
  final bool busy;

  @override
  State<CoinButton> createState() => _CoinButtonState();
}

class _CoinButtonState extends State<CoinButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathe;
  double _pressScale = 1.0;

  @override
  void initState() {
    super.initState();
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      lowerBound: 0.0,
      upperBound: 1.0,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double verticalPad = widget.compact ? 12.0 : 16.0;
    final double fontSize = widget.compact ? 15.5 : 18.0;

    return GestureDetector(
      onTapDown: widget.busy ? null : (_) => setState(() => _pressScale = 0.94),
      onTapCancel:
          widget.busy ? null : () => setState(() => _pressScale = 1.0),
      onTapUp: widget.busy
          ? null
          : (_) {
              setState(() => _pressScale = 1.0);
              widget.onTap();
            },
      child: AnimatedScale(
        scale: _pressScale,
        duration: const Duration(milliseconds: 85),
        curve: Curves.easeOut,
        child: AnimatedBuilder(
          animation: _breathe,
          builder: (BuildContext context, Widget? child) {
            final double glow = 0.35 + _breathe.value * 0.35;
            return Container(
              width: widget.width,
              padding: EdgeInsets.symmetric(
                horizontal: 28,
                vertical: verticalPad,
              ),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: <Color>[
                    Color(0xFFFFDC72),
                    Color(0xFFFFAA1D),
                    Color(0xFFE07B00),
                  ],
                  stops: <double>[0.0, 0.55, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFFFFF3C8).withValues(alpha: 0.9),
                  width: 2.2,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFFFF8A00).withValues(alpha: glow),
                    blurRadius: 22,
                    spreadRadius: 1,
                  ),
                  const BoxShadow(
                    color: Color(0x55000000),
                    offset: Offset(0, 4),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: child,
            );
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (widget.busy) ...<Widget>[
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(Color(0xFF3B1E00)),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF3B1E00),
                    letterSpacing: 0.6,
                    height: 1.0,
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color(0x66FFF3C8),
                        offset: Offset(0, 1),
                        blurRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Secondary "ghost" button used for Skip on the notification prompt.
/// Rendered as a real gradient pill (per pitfalls §12) — never as a
/// low-opacity text link. Size + palette signal secondary intent, not
/// invisibility.
class CoinGhostButton extends StatefulWidget {
  const CoinGhostButton({
    super.key,
    required this.label,
    required this.onTap,
    this.width,
    this.compact = false,
  });

  final String label;
  final VoidCallback onTap;
  final double? width;
  final bool compact;

  @override
  State<CoinGhostButton> createState() => _CoinGhostButtonState();
}

class _CoinGhostButtonState extends State<CoinGhostButton> {
  double _pressScale = 1.0;

  @override
  Widget build(BuildContext context) {
    final double verticalPad = widget.compact ? 11.0 : 14.0;
    final double fontSize = widget.compact ? 15.0 : 17.0;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressScale = 0.94),
      onTapCancel: () => setState(() => _pressScale = 1.0),
      onTapUp: (_) {
        setState(() => _pressScale = 1.0);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressScale,
        duration: const Duration(milliseconds: 80),
        child: Container(
          width: widget.width,
          padding: EdgeInsets.symmetric(
            horizontal: 26,
            vertical: verticalPad,
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[
                Color(0xFF3A2A18),
                Color(0xFF1E140A),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: const Color(0xFFFFDC72).withValues(alpha: 0.7),
              width: 1.6,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x55000000),
                offset: Offset(0, 3),
                blurRadius: 8,
              ),
            ],
          ),
          child: Center(
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFFFECBC),
                letterSpacing: 0.5,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
