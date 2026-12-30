import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_colors.dart';
import 'data/store/objectbox_service.dart';
import 'core/theme/app_theme.dart';
import 'features/chat/chat_screen.dart';
import 'features/documents/documents_screen.dart';
import 'features/shared/app_header.dart';
import 'providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  objectBox = await ObjectBoxService.init();
  runApp(const ProviderScope(child: DocMindApp()));
}

class DocMindApp extends StatelessWidget {
  const DocMindApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocMind Local',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const _steps = [
    'Loading on-device index…',
    'Warming up embedding model…',
    'Opening ObjectBox…',
    'Ready',
  ];

  bool _leaving = false;

  late final AnimationController _floatController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat(reverse: true);

  // Slow, continuous progress (4.4s) instead of fast discrete jumps,
  // so the bar glides smoothly from 0 to full without feeling stuck.
  late final AnimationController _progressController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6400),
  );

  late final Animation<double> _progress = CurvedAnimation(
    parent: _progressController,
    curve: Curves.easeInOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _progressController.forward().whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), _goHome);
    });
  }

  void _goHome() {
    if (!mounted || _leaving) return;
    _leaving = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (context, animation, secondaryAnimation) =>
        const HomeShell(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.97, end: 1.0).animate(animation),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _floatController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _goHome,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.deepForest, Color(0xFF0E5C3F), Color(0xFF8A6414)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedBuilder(
                animation: _floatController,
                builder: (context, child) => Transform.translate(
                  offset: Offset(
                    0,
                    -7 * math.sin(_floatController.value * math.pi),
                  ),
                  child: child,
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutBack,
                  builder: (context, value, child) => Transform.scale(
                    scale: 0.6 + 0.4 * value,
                    child: Opacity(opacity: value.clamp(0, 1), child: child),
                  ),
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.13),
                      border: Border.all(color: Colors.white.withOpacity(0.28)),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Icon(
                      Icons.description_outlined,
                      size: 48,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'DocMind Local',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Private answers from your own documents',
                style: TextStyle(color: Color(0xFFE8D9AE), fontSize: 13.5),
              ),
              const SizedBox(height: 30),
              AnimatedBuilder(
                animation: _progress,
                builder: (context, child) {
                  final value = _progress.value.clamp(0.0, 1.0);
                  final step = (value * _steps.length)
                      .floor()
                      .clamp(0, _steps.length - 1);
                  return Column(
                    children: [
                      SizedBox(
                        width: 170,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: value,
                            minHeight: 6,
                            backgroundColor: Colors.white.withOpacity(0.22),
                            valueColor: const AlwaysStoppedAnimation(
                                Color(0xFFF0D488)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 13),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 700),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) =>
                            FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween(
                                  begin: const Offset(0, 0.35),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            ),
                        child: Text(
                          _steps[step].toUpperCase(),
                          key: ValueKey(step),
                          style: const TextStyle(
                            color: Color(0xFFCBBD8F),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(tabProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const AppHeader(),
            Expanded(
              // IndexedStack keeps both screens alive, so switching
              // tabs does not replay the hero count-up animation or
              // lose scroll/chat state.
              child: IndexedStack(
                index: tab,
                children: const [DocumentsScreen(), ChatScreen()],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(34, 9, 34, 12),
            child: Row(
              children: [
                Expanded(
                  child: _NavItem(
                    icon: Icons.menu_book_outlined,
                    label: 'Documents',
                    active: tab == 0,
                    onTap: () => ref.read(tabProvider.notifier).state = 0,
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: _NavItem(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: 'Ask AI',
                    active: tab == 1,
                    onTap: () => ref.read(tabProvider.notifier).state = 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.emeraldTint : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 22,
                color: active ? AppColors.emerald : const Color(0xFFA29372),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: active ? AppColors.emerald : const Color(0xFFA29372),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
