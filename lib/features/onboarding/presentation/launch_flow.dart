import 'dart:async';
import 'package:flutter/material.dart';

const onboardingCompletedKey = 'onboarding_completed_v1';
const _purple = Color(0xFF9C91FF);
const _background = Color(0xFF121212);

/// Keeps notification navigation queued until the launch experience is complete.
class LaunchFlow extends StatefulWidget {
  const LaunchFlow({
    super.key,
    required this.completed,
    required this.saveCompletion,
    required this.onReady,
    required this.child,
  });
  final bool completed;
  final Future<void> Function() saveCompletion;
  final VoidCallback onReady;
  final Widget child;
  @override
  State<LaunchFlow> createState() => _LaunchFlowState();
}

class _LaunchFlowState extends State<LaunchFlow> {
  Timer? _timer;
  bool _splash = true;
  bool _ready = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        setState(() {
          _splash = false;
          _ready = widget.completed;
        });
        if (_ready) _notifyReady();
      });
    });
  }

  void _notifyReady() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.onReady();
  });
  Future<void> _finish() async {
    await widget.saveCompletion();
    if (!mounted) return;
    setState(() => _ready = true);
    _notifyReady();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_splash) return const SplashScreen();
    if (!_ready) return OnboardingScreen(onComplete: _finish);
    return widget.child;
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 92});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .28),
      boxShadow: [
        BoxShadow(color: _purple.withValues(alpha: .18), blurRadius: 36),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: Image.asset(
        'assets/branding/app-icon.png',
        width: size,
        height: size,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
        excludeFromSemantics: true,
      ),
    ),
  );
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -.2),
          radius: .85,
          colors: [Color(0xFF242039), _background],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const BrandMark(),
                  const SizedBox(height: 30),
                  const Text(
                    'Subscription\nTracker',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: -.8,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'A little clarity. Every month.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFB2ADBE), fontSize: 15),
                  ),
                  const SizedBox(height: 36),
                  Container(
                    width: 32,
                    height: 3,
                    decoration: BoxDecoration(
                      color: _purple,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onComplete});
  final Future<void> Function() onComplete;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;
  bool _saving = false;
  static const _content = [
    (
      'YOUR SUBSCRIPTIONS, TOGETHER',
      'Know where your\nmoney goes.',
      'Bring your recurring expenses into one place. See what you pay, how often, and what’s coming next.',
    ),
    (
      'A HEADS-UP BEFORE RENEWAL',
      'Less surprise.\nMore control.',
      'Choose reminders before your renewal dates, giving you time to decide what to keep. Enable notifications when you’re ready.',
    ),
    (
      'A CLEARER PICTURE',
      'Make room for\nwhat matters.',
      'Explore your spending by category and over time. Spot subscriptions worth reviewing and make your next decision with confidence.',
    ),
  ];
  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onComplete();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save your welcome preference. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _next() {
    if (_index == 2) {
      _finish();
      return;
    }
    _pages.nextPage(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 16, 0),
                  child: Row(
                    children: [
                      const BrandMark(size: 32),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Subscription Tracker',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _saving ? null : _finish,
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: 3,
                    onPageChanged: (value) => setState(() => _index = value),
                    itemBuilder: (context, index) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 340),
                              child: SizedBox(
                                width: 340,
                                height:
                                    (MediaQuery.sizeOf(context).height * .25)
                                        .clamp(130.0, 240.0),
                                child: _BenefitArtwork(index: index),
                              ),
                            ),
                          ),
                          const SizedBox(height: 30),
                          Text(
                            _content[index].$1,
                            style: const TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.5,
                              color: _purple,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _content[index].$2,
                            style: const TextStyle(
                              fontSize: 34,
                              height: 1.12,
                              letterSpacing: -1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _content[index].$3,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.55,
                              color: Color(0xFFB9B6C4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: 'Page ${_index + 1} of 3',
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            3,
                            (i) => Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: i == _index ? 24 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: i == _index
                                    ? _purple
                                    : const Color(0xFF393642),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _next,
                          style: FilledButton.styleFrom(
                            backgroundColor: _purple,
                            foregroundColor: const Color(0xFF19152D),
                            padding: const EdgeInsets.symmetric(vertical: 17),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: Text(
                            _saving
                                ? 'Opening…'
                                : _index == 2
                                ? 'Get started'
                                : 'Continue',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Illustrative examples, using the same cards and accents as the main app.
class _BenefitArtwork extends StatelessWidget {
  const _BenefitArtwork({required this.index});
  final int index;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: MediaQuery.withNoTextScaling(
      child: FittedBox(
        fit: BoxFit.contain,
        child: Container(
          width: 340,
          height: 280,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF282337), Color(0xFF1A1821)],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: _purple.withValues(alpha: .15)),
          ),
          child: index == 0
              ? _subscriptions()
              : index == 1
              ? _renewals()
              : _spending(),
        ),
      ),
    ),
  );
  Widget _subscriptions() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Row(
        children: [
          Text(
            'Your monthly picture',
            style: TextStyle(fontSize: 12, color: Colors.white70),
          ),
          Spacer(),
          Icon(Icons.grid_view_rounded, color: _purple, size: 16),
        ],
      ),
      const SizedBox(height: 14),
      _row(
        Icons.play_arrow_rounded,
        'Entertainment',
        'Monthly',
        const Color(0xFFAB9DFF),
      ),
      const SizedBox(height: 8),
      _row(
        Icons.cloud_outlined,
        'Cloud storage',
        'Yearly',
        const Color(0xFF8ACDC4),
      ),
      const SizedBox(height: 8),
      _row(
        Icons.fitness_center_rounded,
        'Wellbeing',
        'Monthly',
        const Color(0xFFE3BB92),
      ),
    ],
  );
  Widget _row(IconData icon, String title, String detail, Color color) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF302C3B),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              detail,
              style: const TextStyle(fontSize: 9, color: Colors.white54),
            ),
          ],
        ),
      );
  Widget _renewals() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Upcoming renewals',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          Icon(Icons.calendar_month_rounded, color: _purple, size: 20),
        ],
      ),
      const SizedBox(height: 20),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(
          5,
          (i) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: i == 2 ? _purple : const Color(0xFF302C3B),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${12 + i}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: i == 2 ? const Color(0xFF19152D) : Colors.white70,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 22),
      _row(
        Icons.notifications_active_outlined,
        'A little advance notice',
        '3 days before',
        const Color(0xFFE3BB92),
      ),
      const SizedBox(height: 10),
      const Text(
        'Your dates. Your reminder settings.',
        style: TextStyle(fontSize: 10, color: Colors.white54),
      ),
    ],
  );
  Widget _spending() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'See the bigger picture',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 22),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(
          6,
          (i) => Container(
            width: 22,
            height: [45.0, 65.0, 52.0, 86.0, 72.0, 58.0][i],
            decoration: BoxDecoration(
              color: i == 3 ? _purple : const Color(0xFF514569),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      const Row(
        children: [
          Icon(Icons.insights_rounded, color: Color(0xFF8ACDC4), size: 20),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Notice patterns. Review your choices.',
              style: TextStyle(fontSize: 10, color: Colors.white70),
            ),
          ),
        ],
      ),
    ],
  );
}
