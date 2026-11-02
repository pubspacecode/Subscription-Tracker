import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/markets/supported_market.dart';
import '../../../core/presentation/widgets/ios_status_dialog.dart';
import '../../settings/data/currency_provider.dart';
import 'market_selection_screen.dart';

const onboardingCompletedKey = 'onboarding_completed_v1';
const _purple = Color(0xFF9C91FF);
const _background = Color(0xFF121212);

/// Keeps notification navigation queued until the launch experience is complete.
class LaunchFlow extends StatefulWidget {
  const LaunchFlow({
    super.key,
    bool? welcomeCompleted,
    bool? countrySelected,
    Future<void> Function()? saveWelcomeCompletion,
    Future<void> Function(SupportedMarket market, Currency currency)?
    saveMarket,
    bool? completed,
    Future<void> Function()? saveCompletion,
    required this.onReady,
    required this.child,
  }) : welcomeCompleted = welcomeCompleted ?? completed ?? false,
       countrySelected = countrySelected ?? completed ?? false,
       saveWelcomeCompletion = saveWelcomeCompletion ?? saveCompletion,
       saveMarket = saveMarket,
       legacyMode = welcomeCompleted == null && countrySelected == null;
  final bool welcomeCompleted;
  final bool countrySelected;
  final Future<void> Function()? saveWelcomeCompletion;
  final Future<void> Function(SupportedMarket market, Currency currency)?
  saveMarket;
  final bool legacyMode;
  final VoidCallback onReady;
  final Widget child;
  @override
  State<LaunchFlow> createState() => _LaunchFlowState();
}

class _LaunchFlowState extends State<LaunchFlow> {
  Timer? _timer;
  bool _splash = true;
  bool _ready = false;
  late bool _welcomeComplete;
  @override
  void initState() {
    super.initState();
    _welcomeComplete = widget.welcomeCompleted;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _timer = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        setState(() {
          _splash = false;
          _ready = _welcomeComplete && widget.countrySelected;
        });
        if (_ready) _notifyReady();
      });
    });
  }

  void _notifyReady() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.onReady();
  });
  Future<void> _finishWelcome() async {
    await widget.saveWelcomeCompletion?.call();
    if (!mounted) return;
    if (widget.legacyMode) {
      setState(() {
        _welcomeComplete = true;
        _ready = true;
      });
      _notifyReady();
    } else {
      setState(() => _welcomeComplete = true);
    }
  }

  Future<void> _finishMarket(SupportedMarket market, Currency currency) async {
    await widget.saveMarket?.call(market, currency);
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
    if (!_ready && !_welcomeComplete) {
      return OnboardingScreen(onComplete: _finishWelcome);
    }
    if (!_ready) {
      return MarketSelectionScreen(onSelected: _finishMarket);
    }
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
    body: SizedBox.expand(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.2),
            radius: .85,
            colors: [Color(0xFF242039), _background],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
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
                          style: TextStyle(
                            color: Color(0xFFB2ADBE),
                            fontSize: 15,
                          ),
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
        await showAppFeedback(
          context,
          'Could not save your welcome preference. Please try again.',
          title: 'Could not save preference',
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
                                    (MediaQuery.sizeOf(context).height * .28)
                                        .clamp(170.0, 250.0),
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

class _BenefitArtwork extends StatelessWidget {
  const _BenefitArtwork({required this.index});
  final int index;

  static const _assets = [
    'assets/illustrations/onboarding-subscriptions.png',
    'assets/illustrations/onboarding-reminders.png',
    'assets/illustrations/onboarding-insights.png',
  ];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF211A35), Color(0xFF121118)],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: _purple.withValues(alpha: .18)),
        boxShadow: [
          BoxShadow(
            color: _purple.withValues(alpha: .10),
            blurRadius: 32,
            spreadRadius: -8,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: -55,
            right: -35,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _purple.withValues(alpha: .08),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Image.asset(
              _assets[index],
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              cacheWidth: 900,
            ),
          ),
        ],
      ),
    ),
  );
}
