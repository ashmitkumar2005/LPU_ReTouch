import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/design_tokens.dart';
import '../core/theme/app_text_styles.dart';
import '../utils/menu_router.dart';

class LiquidSearchOverlay extends StatefulWidget {
  final Offset origin;
  final List<dynamic> menus;
  final Function(dynamic) onItemSelected;

  const LiquidSearchOverlay({
    super.key,
    required this.origin,
    required this.menus,
    required this.onItemSelected,
  });

  @override
  State<LiquidSearchOverlay> createState() => _LiquidSearchOverlayState();
}

class _LiquidSearchOverlayState extends State<LiquidSearchOverlay> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<dynamic> _results = [];
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutQuart,
    );
    _controller.forward();
    _focusNode.requestFocus();
  }

  void _onSearchChanged(String query) {
    if (query.isEmpty) {
      setState(() => _results = []);
      return;
    }
    final filtered = MenuRouter.visibleMenus(widget.menus).where((m) {
      final text = (m['MenuText'] ?? '').toString().toLowerCase();
      return text.contains(query.toLowerCase());
    }).toList();
    setState(() => _results = filtered);
  }

  void _close() async {
    if (_isClosing) return;
    _isClosing = true;
    _focusNode.unfocus();
    await _controller.reverse();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // Liquid Expansion
            AnimatedBuilder(
              animation: _animation,
              builder: (context, child) {
                return CustomPaint(
                  painter: _LiquidPainter(
                    origin: widget.origin,
                    radiusPercent: _animation.value,
                    color: AppColors.bgDashboard,
                  ),
                  size: MediaQuery.of(context).size,
                );
              },
            ),
            
            // Content
            FadeTransition(
              opacity: CurvedAnimation(
                parent: _controller,
                curve: const Interval(0.5, 1.0, curve: Curves.easeIn),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                  child: Column(
                    children: [
                      const SizedBox(height: AppSpacing.lg),
                      // Search Bar
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: AppColors.bgDashboard,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 12,
                              offset: const Offset(6, 6),
                            ),
                            const BoxShadow(
                              color: Colors.white,
                              blurRadius: 12,
                              offset: Offset(-6, -6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, color: AppColors.textTertiary.withValues(alpha: 0.7), size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                focusNode: _focusNode,
                                onChanged: _onSearchChanged,
                                decoration: InputDecoration(
                                  hintText: 'Search for features...',
                                  hintStyle: AppTextStyles.body.copyWith(color: AppColors.textTertiary.withValues(alpha: 0.6)),
                                  border: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  errorBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                ),
                                style: AppTextStyles.body.copyWith(color: AppColors.textPrimary),
                              ),
                            ),
                            IconButton(
                              onPressed: _close,
                              icon: const Icon(Icons.close_rounded, color: AppColors.textTertiary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      
                      // Results (or full catalogue suggestions when empty)
                      Expanded(
                        child: _results.isEmpty && _searchController.text.isNotEmpty
                            ? Center(
                                child: Text(
                                  'No results found',
                                  style: AppTextStyles.subhead.copyWith(color: AppColors.textTertiary),
                                ),
                              )
                            : Builder(builder: (context) {
                                final list = _searchController.text.isEmpty
                                    ? MenuRouter.visibleMenus(widget.menus)
                                    : _results;
                                return ListView.builder(
                                itemCount: list.length,
                                itemBuilder: (context, index) {
                                  final item = list[index];
                                  final title = (item['MenuText'] ?? '').toString();

                                  String category = "Explore";
                                  final lower = title.toLowerCase();
                                  if (lower.contains('fee') || lower.contains('marks') || lower.contains('result') || lower.contains('report')) category = "Accounts";
                                  if (lower.contains('time') || lower.contains('attendance') || lower.contains('admit') || lower.contains('seating') || lower.contains('exam') || lower.contains('quiz') || lower.contains('timetable')) category = "Academic";
                                  if (lower.contains('drive') || lower.contains('placement')) category = "Career";
                                  if (lower.contains('library') || lower.contains('hostel') || lower.contains('leave') || lower.contains('transport') || lower.contains('mess') || lower.contains('laundry') || lower.contains('doctor') || lower.contains('visitor') || lower.contains('dues') || lower.contains('inventory') || lower.contains('certificate')) category = "Campus";
                                  if (lower.contains('rms') || lower.contains('edurev') || lower.contains('minor') || lower.contains('game') || lower.contains('thrive') || lower.contains('feedback')) category = "Services";

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                                    child: InkWell(
                                      onTap: () {
                                        widget.onItemSelected(item);
                                        _close();
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.all(AppSpacing.lg),
                                        decoration: BoxDecoration(
                                          color: AppColors.bgDashboard,
                                          borderRadius: BorderRadius.circular(20),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.05),
                                              blurRadius: 10,
                                              offset: const Offset(4, 4),
                                            ),
                                            const BoxShadow(
                                              color: Colors.white,
                                              blurRadius: 10,
                                              offset: Offset(-4, -4),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: AppColors.primaryBlue.withValues(alpha: 0.08),
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(MenuRouter.iconFor(title),
                                                  size: 20, color: AppColors.primaryBlue),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    category.toUpperCase(),
                                                    style: AppTextStyles.caption.copyWith(
                                                      color: AppColors.primaryBlue.withValues(alpha: 0.6),
                                                      fontWeight: FontWeight.w700,
                                                      letterSpacing: 1.2,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    title,
                                                    style: AppTextStyles.subhead.copyWith(
                                                      color: AppColors.textPrimary,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const Icon(Icons.north_west_rounded, size: 14, color: AppColors.textTertiary),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                              }),
                      ),
                    ],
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

class _LiquidPainter extends CustomPainter {
  final Offset origin;
  final double radiusPercent;
  final Color color;

  _LiquidPainter({
    required this.origin,
    required this.radiusPercent,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Calculate max radius to cover the screen
    final double maxRadius = _calculateMaxRadius(origin, size);
    final double currentRadius = maxRadius * radiusPercent;

    canvas.drawCircle(origin, currentRadius, paint);
  }

  double _calculateMaxRadius(Offset origin, Size size) {
    final double dx = max(origin.dx, size.width - origin.dx);
    final double dy = max(origin.dy, size.height - origin.dy);
    return sqrt(dx * dx + dy * dy);
  }

  @override
  bool shouldRepaint(_LiquidPainter oldDelegate) {
    return oldDelegate.radiusPercent != radiusPercent || oldDelegate.origin != origin;
  }
}
