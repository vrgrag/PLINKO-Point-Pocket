import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'home_screen.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  double _progress = 0.0;
  bool _appReady = false;
  Ticker? _ticker;
  Duration _elapsed = Duration.zero;
  static const Duration _minLoadDuration = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    _startInitialization();
    _ticker = createTicker(_onTick)..start();
  }

  Future<void> _startInitialization() async {
    // Simulate real app pre-load: pre-cache images and warm up caches.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (mounted) {
      final BuildContext ctx = context;
      final List<String> assets = <String>[
        'assets/bg1_asset.webp',
        'assets/bg2_asset.webp',
        'assets/bg3_asset.webp',
        'assets/Game_Name.webp',
        'assets/glass_sorting_tube_asset.webp',
        'assets/blue_glass_sphere_asset.webp',
        'assets/cyan_glass_sphere_asset.webp',
        'assets/green_glass_sphere_asset.webp',
        'assets/yellow_glass_sphere_asset.webp',
        'assets/orange_glass_sphere_asset.webp',
        'assets/purple_glass_sphere_asset.webp',
        'assets/red_glass_sphere_asset.webp',
        'assets/magenta_glass_sphere_asset.webp',
        'assets/turquoise_glass_sphere_asset.webp',
      ];
      for (final String a in assets) {
        if (!mounted) break;
        try {
          // ignore: use_build_context_synchronously
          await precacheImage(AssetImage(a), ctx);
        } catch (_) {}
      }
    }
    if (mounted) {
      setState(() {
        _appReady = true;
      });
    }
  }

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    final double timeFraction =
        (_elapsed.inMilliseconds / _minLoadDuration.inMilliseconds)
            .clamp(0.0, 1.0);
    // Progress is capped at 0.95 until _appReady is true, then it can reach 1.0.
    final double target = _appReady ? timeFraction : (timeFraction * 0.95);
    if (target != _progress) {
      setState(() {
        _progress = target;
      });
    }
    if (_progress >= 1.0 && _appReady) {
      _ticker?.stop();
      _navigateHome();
    }
  }

  Future<void> _navigateHome() async {
    // The game itself is strictly portrait; lock orientation back down
    // now that the (possibly landscape) loading screen is done.
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (BuildContext c, Animation<double> a, Animation<double> b) =>
            const HomeScreen(),
        transitionsBuilder:
            (BuildContext c, Animation<double> a, Animation<double> b, Widget child) =>
                FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: OrientationBuilder(
        builder: (BuildContext context, Orientation orientation) {
          final bool isLandscape = orientation == Orientation.landscape;
          final String bg = isLandscape
              ? 'assets/Horizontal_Loading_Screen.webp'
              : 'assets/Vertical_Loading_Screen.webp';
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Image.asset(bg, fit: BoxFit.cover),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32.0,
                    vertical: 40.0,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const _LoadingText(),
                      const SizedBox(height: 18),
                      _ProgressBar(progress: _progress),
                      const SizedBox(height: 24),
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
}

class _LoadingText extends StatefulWidget {
  const _LoadingText();

  @override
  State<_LoadingText> createState() => _LoadingTextState();
}

class _LoadingTextState extends State<_LoadingText> {
  Timer? _timer;
  int _dots = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted) return;
      setState(() {
        _dots = (_dots + 1) % 4;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String dots = '.' * _dots;
    return Text(
      'Loading$dots',
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        letterSpacing: 2.0,
        shadows: <Shadow>[
          Shadow(color: Color(0xFF6E30FF), blurRadius: 16),
          Shadow(color: Color(0xFF00E5FF), blurRadius: 30),
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const double height = 22.0;
        return Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.85),
              width: 2,
            ),
            color: Colors.black.withValues(alpha: 0.45),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF7A2BFF).withValues(alpha: 0.5),
                blurRadius: 20,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2 - 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Color(0xFF00E5FF),
                        Color(0xFF7A2BFF),
                        Color(0xFFFF2BD6),
                      ],
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Color(0xFFFF2BD6),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
