import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../widgets/glass/gradient_background.dart';

const Color _startupSeedColor = Color.fromARGB(255, 25, 182, 221);

ThemeData _startupTheme(Brightness brightness) {
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _startupSeedColor,
      brightness: brightness,
    ),
  );
}

Color _startupInk(Brightness brightness) {
  return brightness == Brightness.dark
      ? const Color(0xFFF4FBFF)
      : const Color(0xFF142A31);
}

/// 引擎首帧后、应用初始化完成前显示的启动画面。
///
/// 与 `web/index.html` 中的首屏加载动画保持同一套品牌标识与配色；
/// 这样 Web 引擎仍在下载时由 HTML 画面反馈，Flutter 接管首帧后
/// 到数据库/服务初始化完成前则由这个 Widget 接着反馈。
class StartupLoadingApp extends StatelessWidget {
  const StartupLoadingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _startupTheme(Brightness.light),
      darkTheme: _startupTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      // 与 MyApp 一致的顺序，保证系统语言没有对应资源时回退到中文。
      supportedLocales: const [Locale('zh', ''), Locale('en', '')],
      localizationsDelegates: APPi18n.localizationsDelegates,
      home: const StartupLoadingScreen(),
    );
  }
}

class StartupLoadingScreen extends StatefulWidget {
  const StartupLoadingScreen({
    super.key,
    this.showSlowHintAfter = const Duration(seconds: 8),
  });

  /// 等待多久后提示“首次启动可能需要一点时间”。
  final Duration showSlowHintAfter;

  @override
  State<StartupLoadingScreen> createState() => _StartupLoadingScreenState();
}

class _StartupLoadingScreenState extends State<StartupLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  Timer? _slowHintTimer;
  bool _showSlowHint = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _slowHintTimer = Timer(widget.showSlowHintAfter, () {
      if (mounted) setState(() => _showSlowHint = true);
    });
  }

  @override
  void dispose() {
    _slowHintTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final brightness = Theme.of(context).brightness;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final ink = _startupInk(brightness);
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final muted = ink.withValues(alpha: 0.64);

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Semantics(
                container: true,
                liveRegion: true,
                label: '${i18n.appTitle} · ${i18n.loading}',
                child: ExcludeSemantics(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _StartupMark(pulse: _pulse, reduceMotion: reduceMotion),
                        const SizedBox(height: 28),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            i18n.appTitle,
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: ink,
                              fontSize: 28,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                              letterSpacing: isZh ? 3.36 : 0.56,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _LoadingStatus(
                          pulse: _pulse,
                          reduceMotion: reduceMotion,
                          label: i18n.loading,
                        ),
                        AnimatedOpacity(
                          opacity: _showSlowHint ? 1 : 0,
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 400),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: Text(
                              i18n.startupSlowHint,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: muted,
                                fontSize: 13,
                                height: 1.65,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TileStyle {
  const _TileStyle({
    required this.color,
    required this.glow,
    required this.order,
  });

  final Color color;
  final Color glow;
  final int order;
}

class _StartupMark extends StatelessWidget {
  const _StartupMark({required this.pulse, required this.reduceMotion});

  final Animation<double> pulse;
  final bool reduceMotion;

  // 颜色和顺序与 web/index.html 的 .startup-tile 规则一致。
  static const _tiles = <_TileStyle>[
    _TileStyle(color: Color(0xFF36D6C3), glow: Color(0x5236D6C3), order: 3),
    _TileStyle(color: Color(0xFFFFD044), glow: Color(0x4DFFD044), order: 2),
    _TileStyle(color: Color(0xFFFF8A7C), glow: Color(0x4DFF8A7C), order: 0),
    _TileStyle(color: Color(0xFFFF4D4D), glow: Color(0x4DFF4D4D), order: 1),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: pulse,
        builder: (context, child) {
          return Container(
            width: 102,
            height: 102,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0x12FFFFFF) : const Color(0x94FFFFFF),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isDark
                    ? const Color(0x24FFFFFF)
                    : const Color(0xD6FFFFFF),
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? const Color(0x8C000000)
                      : const Color(0x611B495E),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final tile in _tiles) _buildTile(tile)],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTile(_TileStyle tile) {
    final phase = (pulse.value + tile.order * 0.16) % 1.0;
    final wave = 0.5 - 0.5 * math.cos(phase * 2 * math.pi);
    final scale = reduceMotion ? 1.0 : 0.8 + 0.24 * wave;
    final opacity = reduceMotion ? 1.0 : 0.5 + 0.5 * wave;

    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: tile.color,
            borderRadius: BorderRadius.circular(11),
            boxShadow: [
              BoxShadow(
                color: tile.glow,
                blurRadius: 14,
                spreadRadius: -6,
                offset: const Offset(0, 7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingStatus extends StatelessWidget {
  const _LoadingStatus({
    required this.pulse,
    required this.reduceMotion,
    required this.label,
  });

  final Animation<double> pulse;
  final bool reduceMotion;
  final String label;

  @override
  Widget build(BuildContext context) {
    final muted = _startupInk(
      Theme.of(context).brightness,
    ).withValues(alpha: 0.64);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: muted,
            fontSize: 14,
            height: 1.5,
            letterSpacing: 0.56,
          ),
        ),
        const SizedBox(width: 7),
        AnimatedBuilder(
          animation: pulse,
          builder: (context, child) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < 3; index++)
                  Padding(
                    padding: EdgeInsets.only(left: index == 0 ? 0 : 4),
                    child: _buildDot(index, muted),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildDot(int index, Color muted) {
    final phase = (pulse.value + (2 - index) * 0.16) % 1.0;
    final wave = 0.5 - 0.5 * math.cos(phase * 2 * math.pi);
    final opacity = reduceMotion ? 0.75 : 0.25 + 0.75 * wave;
    return Container(
      width: 4,
      height: 4,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: muted.withValues(alpha: opacity),
      ),
    );
  }
}
