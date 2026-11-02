import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import '../../../../core/presentation/widgets/bounceable.dart';

class GuideStep {
  final String title;
  final String description;
  final IconData? icon;
  final String? imagePath;
  final Color? color;

  GuideStep({
    this.title = '',
    required this.description,
    this.icon,
    this.imagePath,
    this.color,
  });
}

class GuideDetailScreen extends StatefulWidget {
  final String title;
  final List<GuideStep> steps;
  final String buttonText;
  final VoidCallback onStart;

  const GuideDetailScreen({
    super.key,
    required this.title,
    required this.steps,
    this.buttonText = 'Start Now',
    required this.onStart,
  });

  @override
  State<GuideDetailScreen> createState() => _GuideDetailScreenState();
}

class _GuideDetailScreenState extends State<GuideDetailScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: widget.steps.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                itemBuilder: (context, index) {
                  final step = widget.steps[index];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            (step.color ?? Colors.grey).withValues(alpha: 0.17),
                            const Color(0xFF14131A),
                            (step.color ?? Colors.grey).withValues(alpha: 0.07),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: (step.color ?? Colors.grey).withValues(
                            alpha: 0.3,
                          ),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: step.imagePath != null
                              ? Image.asset(
                                  step.imagePath!,
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.high,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: step.color ?? Colors.grey,
                                          size: 54,
                                        ),
                                      ),
                                )
                              : Center(
                                  child: Icon(
                                    step.icon ?? Icons.image_outlined,
                                    size: 84,
                                    color: step.color ?? Colors.grey,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SmoothPageIndicator(
                        controller: _pageController,
                        count: widget.steps.length,
                        effect: ExpandingDotsEffect(
                          activeDotColor:
                              widget.steps[_currentPage].color ?? Colors.white,
                          dotColor: const Color(0xFF36353D),
                          dotHeight: 7,
                          dotWidth: 7,
                          spacing: 7,
                          expansionFactor: 3.5,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_currentPage + 1} of ${widget.steps.length}',
                        style: const TextStyle(
                          color: Color(0xFF8E8E98),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey(_currentPage),
                      children: [
                        Text(
                          widget.steps[_currentPage].title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.steps[_currentPage].description,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFA9A8B1),
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: Bounceable(
                onTap: widget.onStart,
                scaleFactor: 0.95,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        (widget.steps[_currentPage].color ??
                                const Color(0xFF6C63FF))
                            .withValues(alpha: 0.9),
                        const Color(0xFF7B38D8),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (widget.steps[_currentPage].color ??
                                    const Color(0xFF6C63FF))
                                .withValues(alpha: 0.22),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      widget.buttonText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
