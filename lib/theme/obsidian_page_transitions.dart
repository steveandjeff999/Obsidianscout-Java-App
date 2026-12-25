import 'package:flutter/material.dart';

/// Custom PageTransitionsBuilder implementing Samsung One UI style horizontal slide-over.
class SamsungSlideTransitionsBuilder extends PageTransitionsBuilder {
  const SamsungSlideTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Samsung One UI cubic bezier deceleration curve
    final primaryCurve = CurvedAnimation(
      parent: animation,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      reverseCurve: Curves.easeInCubic,
    );

    final secondaryCurve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      reverseCurve: Curves.easeInCubic,
    );

    // Primary: slide in from right with subtle fade
    final slideIn = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(primaryCurve);

    final fadeIn = Tween<double>(
      begin: 0.4,
      end: 1.0,
    ).animate(primaryCurve);

    // Secondary (when another page is pushed on top): slide slightly left with subtle dim
    final slideOut = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.25, 0.0),
    ).animate(secondaryCurve);

    final fadeOut = Tween<double>(
      begin: 1.0,
      end: 0.85,
    ).animate(secondaryCurve);

    return SlideTransition(
      position: slideOut,
      child: FadeTransition(
        opacity: fadeOut,
        child: SlideTransition(
          position: slideIn,
          child: FadeTransition(
            opacity: fadeIn,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Custom PageTransitionsBuilder implementing Windows 11 / Fluent UI style vertical slide-up.
class WindowsSlideUpTransitionsBuilder extends PageTransitionsBuilder {
  const WindowsSlideUpTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Windows Fluent UI smooth entrance curve
    final primaryCurve = CurvedAnimation(
      parent: animation,
      curve: const Cubic(0.0, 0.0, 0.0, 1.0),
      reverseCurve: Curves.easeInQuad,
    );

    final secondaryCurve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInQuad,
    );

    // Primary: subtle slide up from bottom + smooth fade in
    final slideUp = Tween<Offset>(
      begin: const Offset(0.0, 0.06),
      end: Offset.zero,
    ).animate(primaryCurve);

    final fadeIn = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(primaryCurve);

    // Secondary: subtle upward drift + fade out
    final slideOut = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0.0, -0.02),
    ).animate(secondaryCurve);

    final fadeOut = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(secondaryCurve);

    return SlideTransition(
      position: slideOut,
      child: FadeTransition(
        opacity: fadeOut,
        child: SlideTransition(
          position: slideUp,
          child: FadeTransition(
            opacity: fadeIn,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A state-preserving AnimatedIndexedStack that smoothly transitions between
/// children using Samsung-style horizontal slide-over on mobile and Windows-style
/// vertical slide-up on desktop/computer with lazy child activation.
class ObsidianAnimatedIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget>? children;
  final IndexedWidgetBuilder? itemBuilder;
  final int itemCount;
  final Duration duration;

  /// Pages that keep their state, and any work in progress, while another page is shown.
  final Set<int> keepState;

  const ObsidianAnimatedIndexedStack({
    super.key,
    required this.index,
    this.children,
    this.itemBuilder,
    int? itemCount,
    this.keepState = const {},
    this.duration = const Duration(milliseconds: 260),
  })  : itemCount = itemCount ?? (children != null ? children.length : 0),
        assert(children != null || (itemBuilder != null && itemCount != null),
            'Either children or (itemBuilder and itemCount) must be provided.');

  @override
  State<ObsidianAnimatedIndexedStack> createState() => _ObsidianAnimatedIndexedStackState();
}

class _ObsidianAnimatedIndexedStackState extends State<ObsidianAnimatedIndexedStack>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _curvedAnimation;
  final Set<int> _activatedIndices = {};
  final Map<int, GlobalKey> _stateKeys = {};
  int _currentIndex = 0;
  int _previousIndex = 0;
  bool _isMovingForward = true;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.index;
    _previousIndex = widget.index;
    _activatedIndices.add(widget.index);

    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _curvedAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {});
      }
    });
    _controller.value = 1.0;
  }

  @override
  void didUpdateWidget(ObsidianAnimatedIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != _currentIndex) {
      setState(() {
        _previousIndex = _currentIndex;
        _currentIndex = widget.index;
        _isMovingForward = _currentIndex >= _previousIndex;
        _activatedIndices.add(widget.index);
      });
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _isMobile(BuildContext context) {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = _isMobile(context);

    // Transitions configuration
    final Animation<Offset> currentSlide;
    final Animation<double> currentFade;
    final Animation<Offset> previousSlide;
    final Animation<double> previousFade;

    if (isMobile) {
      final startOffset = _isMovingForward ? const Offset(0.3, 0.0) : const Offset(-0.3, 0.0);
      currentSlide = Tween<Offset>(
        begin: startOffset,
        end: Offset.zero,
      ).animate(_curvedAnimation);

      currentFade = Tween<double>(
        begin: 0.0,
        end: 1.0,
      ).animate(_curvedAnimation);

      final endOffset = _isMovingForward ? const Offset(-0.2, 0.0) : const Offset(0.2, 0.0);
      previousSlide = Tween<Offset>(
        begin: Offset.zero,
        end: endOffset,
      ).animate(_curvedAnimation);

      previousFade = Tween<double>(
        begin: 1.0,
        end: 0.0,
      ).animate(_curvedAnimation);
    } else {
      currentSlide = Tween<Offset>(
        begin: const Offset(0.0, 0.04),
        end: Offset.zero,
      ).animate(_curvedAnimation);

      currentFade = Tween<double>(
        begin: 0.0,
        end: 1.0,
      ).animate(_curvedAnimation);

      previousSlide = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.02),
      ).animate(_curvedAnimation);

      previousFade = Tween<double>(
        begin: 1.0,
        end: 0.0,
      ).animate(_curvedAnimation);
    }

    final isAnimating = _controller.isAnimating && _currentIndex != _previousIndex;

    Widget getChild(int idx) {
      if (widget.itemBuilder != null) {
        return widget.itemBuilder!(context, idx);
      }
      return widget.children![idx];
    }

    return Stack(
      fit: StackFit.expand,
      children: List.generate(widget.itemCount, (index) {
        // Lazy activation: unvisited screens are not built or mounted
        if (!_activatedIndices.contains(index)) {
          return const SizedBox.shrink();
        }

        final isCurrent = index == _currentIndex;
        final isPrevious = index == _previousIndex;
        // The wrappers below differ between hidden, moving and shown, which would otherwise rebuild the page from nothing.
        final childWidget = widget.keepState.contains(index)
            ? KeyedSubtree(key: _stateKeys.putIfAbsent(index, GlobalKey.new), child: getChild(index))
            : getChild(index);

        // Static non-transitioning state
        if (!isAnimating) {
          if (isCurrent) {
            return KeyedSubtree(
              key: ValueKey('obsidian_indexed_page_$index'),
              child: TickerMode(
                enabled: true,
                child: childWidget,
              ),
            );
          }
          return KeyedSubtree(
            key: ValueKey('obsidian_indexed_page_$index'),
            child: Offstage(
              offstage: true,
              child: IgnorePointer(
                ignoring: true,
                child: TickerMode(
                  enabled: false,
                  child: childWidget,
                ),
              ),
            ),
          );
        }

        // Active animation state
        if (isCurrent) {
          return KeyedSubtree(
            key: ValueKey('obsidian_indexed_page_$index'),
            child: SlideTransition(
              position: currentSlide,
              child: FadeTransition(
                opacity: currentFade,
                child: TickerMode(
                  enabled: true,
                  child: childWidget,
                ),
              ),
            ),
          );
        }

        if (isPrevious) {
          return KeyedSubtree(
            key: ValueKey('obsidian_indexed_page_$index'),
            child: IgnorePointer(
              ignoring: true,
              child: SlideTransition(
                position: previousSlide,
                child: FadeTransition(
                  opacity: previousFade,
                  child: TickerMode(
                    enabled: false,
                    child: childWidget,
                  ),
                ),
              ),
            ),
          );
        }

        return KeyedSubtree(
          key: ValueKey('obsidian_indexed_page_$index'),
          child: Offstage(
            offstage: true,
            child: IgnorePointer(
              ignoring: true,
              child: TickerMode(
                enabled: false,
                child: childWidget,
              ),
            ),
          ),
        );
      }),
    );
  }
}
