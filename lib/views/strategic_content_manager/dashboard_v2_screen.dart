import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/call_service.dart';
import '../../modules/chat/call_screen.dart';
import '../../view_models/auth_view_model.dart';
import '../../view_models/home_view_model.dart';
import '../../view_models/brand_view_model.dart';
import '../../view_models/plan_view_model.dart';
import '../../models/plan.dart';
import '../../models/brand.dart';
import '../../core/app_localizations.dart';
import '../../widgets/day_detail_sheet.dart';
import '../../services/dashboard_alert_service.dart';
import '../../view_models/collaboration_view_model.dart';

class DashboardV2Screen extends StatelessWidget {
  const DashboardV2Screen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: DashboardContent());
  }
}

// ─── Dashboard Content ────────────────────────────────────────────────────────

class DashboardContent extends StatefulWidget {
  const DashboardContent({super.key});

  @override
  State<DashboardContent> createState() => _DashboardContentState();
}

class _DashboardContentState extends State<DashboardContent>
    with WidgetsBindingObserver {
  String? _selectedBrandId; // null = All Brands
  bool _profileChecked = false;

  static const _brandColors = [
    Color(0xFFFF6B6B),
    Color(0xFF6BCB77),
    Color(0xFF4D96FF),
    Color(0xFFFFD93D),
    Color(0xFFC77DFF),
    Color(0xFFFF9F1C),
  ];

  Color _colorForIndex(int i) => _brandColors[i % _brandColors.length];

  List<_TrendSectionColors> _trendSectionColors(ColorScheme cs) {
    return [
      _TrendSectionColors(
        background: cs.primaryContainer,
        title: cs.onPrimaryContainer,
        subtitle: cs.onPrimaryContainer.withValues(alpha: 0.84),
      ),
      _TrendSectionColors(
        background: cs.secondaryContainer,
        title: cs.onSecondaryContainer,
        subtitle: cs.onSecondaryContainer.withValues(alpha: 0.84),
      ),
      _TrendSectionColors(
        background: cs.tertiaryContainer,
        title: cs.onTertiaryContainer,
        subtitle: cs.onTertiaryContainer.withValues(alpha: 0.84),
      ),
      _TrendSectionColors(
        background: cs.surfaceContainerHighest,
        title: cs.onSurface,
        subtitle: cs.onSurfaceVariant,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
      _initCallService();
    });
  }

  void _initCallService() {
    final callService = CallService();
    callService.connect();
    callService.onIncomingCall.listen((data) {
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => CallScreen(
              remoteUserId: data['callerId']!,
              remoteUserName: data['callerName']!,
              isIncoming: true,
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-fetch notifications whenever the user brings the app to foreground
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<CollaborationViewModel>().loadNotifications();
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    final brandVm = context.read<BrandViewModel>();
    final planVm = context.read<PlanViewModel>();
    final collabVm = context.read<CollaborationViewModel>();
    await Future.wait([
      brandVm.loadBrands(),
      planVm.loadPlans(),
      collabVm.loadNotifications(),
    ]);
    if (!mounted) return;
    await planVm.loadAllCalendar();
    if (!mounted) return;
    // Load AI alerts after calendar is ready (uses cached result if < 24 h old)
    await planVm.loadAiAlerts(brands: brandVm.brands);

    if (mounted) _checkProfileCompletion();
  }

  void _checkProfileCompletion() {
    if (_profileChecked) return;
    _profileChecked = true;

    final authVm = context.read<AuthViewModel>();
    final user = authVm.currentUser;
    if (user == null) return;

    final isIncomplete = (user.username?.isEmpty ?? true) ||
        (user.skills?.isEmpty ?? true) ||
        (user.interests?.isEmpty ?? true);

    if (isIncomplete) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Text('👋 ', style: TextStyle(fontSize: 24)),
              Expanded(
                child: Text(
                  ctx.tr('profile_incomplete_title'),
                  style: const TextStyle(
                    fontFamily: 'Syne',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Text(ctx.tr('profile_incomplete_msg')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('later')),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.push('/edit-profile');
              },
              child: Text(ctx.tr('complete_now')),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<BrandViewModel, PlanViewModel>(
      builder: (context, brandVm, planVm, _) {
        final brands = brandVm.brands;
        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);

        // ─── Filtered entries & plans ─────────────────────────────────────
        final allEntries = planVm.allCalendarEntries;
        final entries = _selectedBrandId == null
            ? allEntries
            : allEntries.where((e) => e.brandId == _selectedBrandId).toList();

        final activePlans = planVm.plans
            .where((p) => p.status == PlanStatus.active)
            .toList();
        final filteredActive = _selectedBrandId == null
            ? activePlans
            : activePlans.where((p) => p.brandId == _selectedBrandId).toList();

        // ─── Stats ────────────────────────────────────────────────────────
        final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
        final weekEnd = weekStart.add(const Duration(days: 6));
        final thisWeekCount = entries.where((e) {
          final d = DateTime(
            e.scheduledDate.year,
            e.scheduledDate.month,
            e.scheduledDate.day,
          );
          return !d.isBefore(weekStart) && !d.isAfter(weekEnd);
        }).length;

        int avgPromo = 0;
        if (filteredActive.isNotEmpty) {
          int total = 0;
          for (final p in filteredActive) {
            total += ((p.contentMixPreference['promotional'] ?? 0) as num)
                .toInt();
          }
          avgPromo = total ~/ filteredActive.length;
        }

        // ─── Active campaign ──────────────────────────────────────────────
        final activeCampaign = filteredActive.isNotEmpty
            ? filteredActive.first
            : null;
        String campaignBrandName = '';
        if (activeCampaign != null) {
          campaignBrandName =
              brands
                  .where((b) => b.id == activeCampaign.brandId)
                  .map((b) => b.name)
                  .firstOrNull ??
              '—';
        }

        // ─── Next 7 days entries ──────────────────────────────────────────
        final next7End = todayStart.add(const Duration(days: 7));
        final next7Entries = entries.where((e) {
          final d = DateTime(
            e.scheduledDate.year,
            e.scheduledDate.month,
            e.scheduledDate.day,
          );
          return !d.isBefore(todayStart) && d.isBefore(next7End);
        }).toList();

        // ─── AI Alerts (Gemini-powered, 24 h cache) ───────────────────────
        final aiAlerts = planVm.aiAlerts;

        final isLoading =
            (brandVm.isLoading || planVm.isLoading) &&
            brands.isEmpty &&
            planVm.plans.isEmpty;

        if (isLoading) {
          return const SafeArea(
            child: Center(child: CircularProgressIndicator()),
          );
        }

        return SafeArea(
          child: RefreshIndicator(
            onRefresh: _loadData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
              child: Consumer<HomeViewModel>(
                builder: (context, vm, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopBar(context),
                    const SizedBox(height: 24),
                    _buildBrandsSwitcher(context, brands),
                    const SizedBox(height: 24),
                    _buildStatsGrid(
                      context,
                      thisWeekCount: thisWeekCount,
                      activePlansCount: filteredActive.length,
                      brandsCount: brands.length,
                      avgPromo: avgPromo,
                    ),
                    const SizedBox(height: 32),
                    _buildAgentAccessSection(context),
                    const SizedBox(height: 20),
                    _buildFullAgentAccessSection(context),
                    const SizedBox(height: 32),
                    _buildSectionHeader(context, 'Quick Actions'),
                    _buildGeneratorsGrid(context, vm),
                    const SizedBox(height: 24),
                    _buildTrendsSection(context, vm),
                    const SizedBox(height: 24),
                    _buildLibraryButton(context),
                    const SizedBox(height: 32),
                    _buildSectionHeader(
                      context,
                      'Active Campaign',
                      onSeeAll: () => context.push('/projects'),
                    ),
                    _buildActiveCampaignStrip(
                      context,
                      activeCampaign,
                      campaignBrandName,
                      filteredActive.length,
                    ),
                    const SizedBox(height: 24),
                    _buildSectionHeader(context, 'Next 7 Days'),
                    _buildWeekPreview(
                      context,
                      todayStart,
                      next7Entries,
                      planVm.plans,
                      brands,
                    ),
                    const SizedBox(height: 24),
                    _buildSectionHeader(
                      context,
                      'AI Suggestions',
                      onSeeAll: planVm.isLoadingAlerts
                          ? null
                          : () => planVm.refreshAiAlerts(brands: brands),
                    ),
                    _buildAIPanel(
                      context,
                      aiAlerts,
                      isLoading: planVm.isLoadingAlerts,
                      lastRefreshed: planVm.alertsLastRefreshed,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── Top bar ─────────────────────────────────────────────────────────────────

  Widget _buildTopBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final authVm = context.watch<AuthViewModel>();
    final fullName =
        authVm.displayName ?? authVm.email?.split('@').first ?? '—';
    final firstName = fullName.split(' ').first;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('hello'),
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              '$firstName 👋',
              style: GoogleFonts.syne(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
        GestureDetector(
          onTap: () => Scaffold.of(context).openDrawer(),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Icon(
              Icons.menu_rounded,
              size: 20,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Consumer<CollaborationViewModel>(
          builder: (context, collabVm, _) {
            final count = collabVm.unreadNotificationsCount;
            return GestureDetector(
              onTap: () => context.push('/notifications'),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Center(
                  child: Badge(
                    label: Text('$count'),
                    isLabelVisible: count > 0,
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 20,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ─── Brand switcher ──────────────────────────────────────────────────────────

  Widget _buildBrandsSwitcher(BuildContext context, List<Brand> brands) {
    final colorScheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _BrandPill(
            label: 'All Brands',
            color: colorScheme.primary,
            isActive: _selectedBrandId == null,
            onTap: () => setState(() => _selectedBrandId = null),
          ),
          ...brands.asMap().entries.map((entry) {
            final idx = entry.key;
            final brand = entry.value;
            return Padding(
              padding: const EdgeInsets.only(left: 10),
              child: _BrandPill(
                label: brand.name,
                color: _colorForIndex(idx),
                isActive: _selectedBrandId == brand.id,
                onTap: () => setState(
                  () => _selectedBrandId == brand.id
                      ? _selectedBrandId = null
                      : _selectedBrandId = brand.id,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─── Agent Access section ──────────────────────────────────────────────────

  Widget _buildAgentAccessSection(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/campaign-manager'), // Use the Campaign Manager Hub
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF7C3AED), Color(0xFFA855F7)], // var(--grad-p) equivalent
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
            color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.5, end: 1.0),
                duration: const Duration(seconds: 1),
                curve: Curves.easeInOut,
                builder: (context, val, child) {
                  return Container(
                    width: 8, height: 8,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4ADE80),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF4ADE80).withValues(alpha: val * 0.5),
                          blurRadius: 10 * val,
                          spreadRadius: 2 * val,
                        )
                      ],
                    ),
                  );
                },
                onEnd: () {
                  // Loop animation by rebuilding (simplified pulse)
                },
              ),
              const SizedBox(width: 8),
              Text(
                'Campaign Manager',
                style: GoogleFonts.syne(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Agent IA en surveillance continue. 2 alertes détectées.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _buildVmMetric('94%', 'DNA Score')),
                const SizedBox(width: 10),
                Expanded(child: _buildVmMetric('2.8x', 'ROI Actuel')),
                const SizedBox(width: 10),
                Expanded(child: _buildVmMetric('+14%', 'Delta 24h')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFullAgentAccessSection(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/agent-full-access'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.bolt_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Agent Full Access',
                    style: GoogleFonts.syne(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Décomposeur IA & Orchestration Stratégique',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVmMetric(String val, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(val, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Space Mono')),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.7))),
        ],
      ),
    );
  }

  // ─── Stats grid ──────────────────────────────────────────────────────────────

  Widget _buildStatsGrid(
    BuildContext context, {
    required int thisWeekCount,
    required int activePlansCount,
    required int brandsCount,
    required int avgPromo,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final promoOk = avgPromo <= 40;
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.4,
      children: [
        _StatCard(
          label: 'This Week',
          value: '$thisWeekCount',
          sub: 'Posts planned',
          isHighlight: thisWeekCount > 0,
        ),
        _StatCard(
          label: 'Active',
          value: '$activePlansCount',
          sub: 'Campaigns running',
        ),
        _StatCard(label: 'Brands', value: '$brandsCount', sub: 'In workspace'),
        _StatCard(
          label: 'Promo %',
          value: activePlansCount > 0 ? '$avgPromo%' : '—',
          sub: activePlansCount > 0
              ? (promoOk ? 'OK · under 40%' : 'High · over 40%')
              : 'No active plans',
          valueColor: activePlansCount > 0
              ? (promoOk ? colorScheme.tertiary : const Color(0xFFFF6B6B))
              : colorScheme.onSurfaceVariant,
        ),
      ],
    );
  }

  // ─── Generators grid ─────────────────────────────────────────────────────────

    Widget _buildGeneratorsGrid(BuildContext context, HomeViewModel vm) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
      childAspectRatio: 1.35,
      children: vm.generatorList.map((e) {
        final visual = _quickActionVisualForType(e.typeId);
        return _QuickToolCard(
          label: context.tr('gen_${e.typeId}'),
          logoUrl: visual.logoUrl,
          onTap: () => context.push(_formRouteForType(e.typeId)),
        );
      }).toList(),
    );
    }

    _QuickActionVisual _quickActionVisualForType(String typeId) {
    switch (typeId) {
      case 'camera-coach':
        return const _QuickActionVisual(
          logoUrl: 'assets/images/camera_logo-removebg-preview.png',
        );
      case 'video':
        return const _QuickActionVisual(
          logoUrl: 'assets/images/video_logo-removebg-preview.png',
        );
      case 'product':
        return const _QuickActionVisual(
          logoUrl: 'assets/images/productidea_logo-removebg-preview.png',
        );
      case 'slogans':
        return const _QuickActionVisual(
          logoUrl: 'assets/images/slogans_logo-removebg-preview.png',
        );
      default:
        return const _QuickActionVisual(
          logoUrl: 'assets/images/video_logo-removebg-preview.png',
        );
    }
    }

  String _formRouteForType(String typeId) {
    switch (typeId) {
      case 'camera-coach':
        return '/camera-coach';
      case 'video':
        return '/video-ideas-form';
      case 'product':
        return '/product-ideas-form';
      case 'slogans':
        return '/slogans-form';
      default:
        return '/criteria';
    }
  }

  // ─── Trends section ───────────────────────────────────────────────────────────

  Widget _buildTrendsSection(BuildContext context, HomeViewModel vm) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('trends'),
              style: GoogleFonts.syne(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
            TextButton(
              onPressed: () => _showTrendsMenuSheet(context),
              child: Text(context.tr('see_all'),
                  style:
                      TextStyle(color: colorScheme.primary, fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: vm.trendingList.map((t) {
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _TrendingChip(label: t),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Future<void> _showTrendsMenuSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        final colorScheme = Theme.of(sheetContext).colorScheme;
        final bottomInset = MediaQuery.of(sheetContext).padding.bottom;
        final trendColors = _trendSectionColors(colorScheme);

        return FractionallySizedBox(
          heightFactor: 0.82,
          child: Container(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 12 + bottomInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Explore Trends',
                    style: GoogleFonts.syne(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const gap = 8.0;
                          const baseTop = 136.0;
                          const baseMid = 124.0;
                          const baseBottom = 176.0;
                          final baseTotal =
                              baseTop + baseMid + baseMid + baseBottom + (gap * 3);
                          final scale = (constraints.maxHeight / baseTotal)
                              .clamp(0.82, 1.2);

                          final topHeight = baseTop * scale;
                          final midHeight = baseMid * scale;
                          final bottomHeight =
                              constraints.maxHeight - topHeight - midHeight - midHeight - (gap * 3);

                          return Column(
                            children: [
                              SizedBox(
                                height: topHeight,
                                child: _TrendsPanelSection(
                                  title: 'YouTube Trends',
                                  subtitle: 'Explore viral videos\nand channels',
                                  background: trendColors[0].background,
                                  titleColor: trendColors[0].title,
                                  subtitleColor: trendColors[0].subtitle,
                                  logoUrl: 'assets/images/Youtube_logo-removebg-preview.png',
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    context.push('/social-video-trends');
                                  },
                                ),
                              ),
                              const SizedBox(height: gap),
                              SizedBox(
                                height: midHeight,
                                child: _TrendsPanelSection(
                                  title: 'Instagram Trends',
                                  subtitle: 'Explore viral photos\nand reels',
                                  background: trendColors[1].background,
                                  titleColor: trendColors[1].title,
                                  subtitleColor: trendColors[1].subtitle,
                                  logoUrl: 'assets/images/insta_logo-removebg-preview.png',
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    context.push('/trends');
                                  },
                                ),
                              ),
                              const SizedBox(height: gap),
                              SizedBox(
                                height: midHeight,
                                child: _TrendsPanelSection(
                                  title: 'Facebook Trends',
                                  subtitle: 'Discover social buzz\nand communities',
                                  background: trendColors[2].background,
                                  titleColor: trendColors[2].title,
                                  subtitleColor: trendColors[2].subtitle,
                                  logoIcon: Icons.facebook,
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    context.push('/trends');
                                  },
                                ),
                              ),
                              const SizedBox(height: gap),
                              SizedBox(
                                height: bottomHeight,
                                child: _TrendsPanelSection(
                                  title: 'TikTok Trends',
                                  subtitle: 'Discover new creative\nshort videos',
                                  background: trendColors[3].background,
                                  titleColor: trendColors[3].title,
                                  subtitleColor: trendColors[3].subtitle,
                                  logoUrl: 'assets/images/tiktok_logo-removebg-preview.png',
                                  showCta: true,
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    context.push('/trends');
                                  },
                                  onCtaTap: () {
                                    Navigator.of(sheetContext).pop();
                                    context.push('/trends');
                                  },
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── Library button ──────────────────────────────────────────────────────────

  Widget _buildLibraryButton(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: () => context.push('/saved-ideas'),
      icon: const Icon(Icons.folder_rounded, size: 20),
      label: Text(context.tr('library_saved')),
      style: OutlinedButton.styleFrom(
        foregroundColor: colorScheme.onSurface,
        side: BorderSide(color: colorScheme.outlineVariant),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ─── Section header ──────────────────────────────────────────────────────────

  Widget _buildSectionHeader(
    BuildContext context,
    String title, {
    VoidCallback? onSeeAll,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontFamily: 'Syne',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          if (onSeeAll != null)
            GestureDetector(
              onTap: onSeeAll,
              child: Text(
                'See all →',
                style: TextStyle(fontSize: 12, color: colorScheme.primary),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Active campaign strip ───────────────────────────────────────────────────

  Widget _buildActiveCampaignStrip(
    BuildContext context,
    Plan? campaign,
    String brandName,
    int totalActive,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    if (campaign == null) {
      return GestureDetector(
        onTap: () => context.push('/projects/flow'),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            border: Border.all(color: colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.add_circle_outline_rounded,
                color: colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Start your first campaign',
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final now = DateTime.now();
    final elapsed = now.difference(campaign.startDate).inDays;
    final currentWeek = (elapsed ~/ 7).clamp(0, campaign.durationWeeks - 1) + 1;
    final totalWeeks = campaign.durationWeeks;
    final progressPercent = ((currentWeek / totalWeeks) * 100).round().clamp(
      0,
      100,
    );

    return GestureDetector(
      onTap: () => context.push('/projects'),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          border: Border.all(
            color: colorScheme.primary.withValues(alpha: 0.25),
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Text(
              campaign.objective.emoji,
              style: const TextStyle(fontSize: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    campaign.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$brandName · Week $currentWeek of $totalWeeks',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (totalActive > 1)
                    Text(
                      '+${totalActive - 1} more active',
                      style: TextStyle(
                        fontSize: 10,
                        color: colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              '$progressPercent%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Next 7 days ─────────────────────────────────────────────────────────────

  Widget _buildWeekPreview(
    BuildContext context,
    DateTime todayStart,
    List<CalendarEntry> entries,
    List<Plan> plans,
    List<Brand> brands,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    const dayLabels = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

    final List<Widget> children = [];
    for (int i = 0; i < 7; i++) {
      if (i > 0) children.add(const SizedBox(width: 6));
      final day = todayStart.add(Duration(days: i));
      final dayKey = DateTime(day.year, day.month, day.day);
      final dayEntries = entries.where((e) {
        final d = DateTime(
          e.scheduledDate.year,
          e.scheduledDate.month,
          e.scheduledDate.day,
        );
        return d == dayKey;
      }).toList();
      final count = dayEntries.length;
      final label = dayLabels[day.weekday - 1];
      children.add(
        _DayPreview(
          label: label,
          count: count > 0 ? '$count' : '—',
          hasPost: count > 0,
          isToday: i == 0,
          dotColor: count > 0
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest,
          onTap: () => showDayDetailSheet(
            context,
            date: day,
            entries: dayEntries,
            plans: plans,
            brands: brands,
          ),
        ),
      );
    }

    return Row(children: children);
  }

  // ─── AI panel ────────────────────────────────────────────────────────────────

  Widget _buildAIPanel(
    BuildContext context,
    List<DashboardAlert> alerts, {
    bool isLoading = false,
    DateTime? lastRefreshed,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            cs.primary.withValues(alpha: 0.06),
            cs.secondary.withValues(alpha: 0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header row ──────────────────────────────────────────────────
          Row(
            children: [
              const Text('🤖', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Text(
                'STRATEGIC ALERTS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: cs.primary,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              if (isLoading)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: cs.primary,
                  ),
                )
              else if (lastRefreshed != null)
                Text(
                  'Updated ${_timeAgo(lastRefreshed)}',
                  style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Alert rows ──────────────────────────────────────────────────
          if (isLoading && alerts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Gemini is analyzing your schedule…',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            )
          else
            ...alerts.asMap().entries.map((entry) {
              final idx = entry.key;
              final alert = entry.value;
              return Column(
                children: [
                  if (idx > 0) Divider(color: cs.outlineVariant, height: 16),
                  _AISuggestion(
                    dotColor: alert.dotColor(cs),
                    text: alert.message,
                  ),
                ],
              );
            }),
        ],
      ),
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

// ─── Reusable widgets ─────────────────────────────────────────────────────────

class _TrendingChip extends StatelessWidget {
  final String label;

  const _TrendingChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _TrendSectionColors {
  final Color background;
  final Color title;
  final Color subtitle;

  const _TrendSectionColors({
    required this.background,
    required this.title,
    required this.subtitle,
  });
}

class _TrendsPanelSection extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color background;
  final Color titleColor;
  final Color subtitleColor;
  final String? logoUrl;
  final IconData? logoIcon;
  final VoidCallback onTap;
  final VoidCallback? onCtaTap;
  final bool showCta;

  const _TrendsPanelSection({
    required this.title,
    required this.subtitle,
    required this.background,
    required this.titleColor,
    required this.subtitleColor,
    this.logoUrl,
    this.logoIcon,
    required this.onTap,
    this.onCtaTap,
    this.showCta = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxHeight < 118;
        final contentPadding = EdgeInsets.fromLTRB(
          16,
          isCompact ? 10 : 14,
          16,
          isCompact ? 8 : 12,
        );
        final logoSize = (constraints.maxHeight * (showCta ? 0.42 : 0.72))
            .clamp(isCompact ? 84.0 : 96.0, 132.0);
        final titleSize = isCompact ? 16.0 : 18.0;
        final subtitleSize = isCompact ? 11.0 : 12.0;

        return Material(
          color: background,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: contentPadding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.syne(
                            fontSize: titleSize,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: subtitleSize,
                            height: 1.25,
                            color: subtitleColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (showCta) ...[
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: onCtaTap ?? onTap,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 0),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              foregroundColor: titleColor,
                            ),
                            child: const Text('Explore'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: logoSize,
                    height: logoSize,
                    child: logoIcon != null
                        ? Icon(
                            logoIcon,
                            size: logoSize * 0.48,
                            color: titleColor,
                          )
                        : Image.asset(
                            logoUrl ?? '',
                            fit: BoxFit.contain,
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickToolCard extends StatelessWidget {
  final String label;
  final String logoUrl;
  final VoidCallback onTap;

  const _QuickToolCard({
    required this.label,
    required this.logoUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final cardColor = isDark
        ? colorScheme.surfaceContainerHighest
        : colorScheme.inverseSurface;
    final topStripColor = theme.scaffoldBackgroundColor;
    final textColor = isDark ? colorScheme.onSurface : colorScheme.onInverseSurface;

    return LayoutBuilder(
      builder: (context, constraints) {
        final topStripHeight = constraints.maxHeight * 0.2;
        final bodyHeight = constraints.maxHeight - topStripHeight;

        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: topStripHeight,
                  child: ColoredBox(color: topStripColor),
                ),
                Positioned(

                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: bodyHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  top: 0,
                  bottom: 12,
                  child: IgnorePointer(
                    child: Image.asset(
                      logoUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return Center(
                          child: Text(
                            'Image error',
                            style: TextStyle(color: textColor, fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 70,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(20),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.4),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.syne(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                      height: 1.1,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickActionVisual {
  final String logoUrl;

  const _QuickActionVisual({
    required this.logoUrl,
  });
}

class _BrandPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool isActive;
  final VoidCallback? onTap;

  const _BrandPill({
    required this.label,
    required this.color,
    this.isActive = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? color.withValues(alpha: 0.1)
              : colorScheme.surfaceContainerHighest,
          border: Border.all(
            color: isActive ? color : colorScheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurface,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final bool isHighlight;
  final Color? valueColor;

  const _StatCard({
    required this.label,
    required this.value,
    required this.sub,
    this.isHighlight = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        border: Border.all(
          color: isHighlight ? colorScheme.primary : colorScheme.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              color: colorScheme.onSurfaceVariant,
              letterSpacing: 1,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Syne',
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: valueColor ?? colorScheme.onSurface,
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayPreview extends StatelessWidget {
  final String label;
  final Color dotColor;
  final String count;
  final bool hasPost;
  final bool isToday;
  final VoidCallback? onTap;

  const _DayPreview({
    required this.label,
    required this.dotColor,
    required this.count,
    this.hasPost = false,
    this.isToday = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: isToday
                ? colorScheme.primary.withValues(alpha: 0.06)
                : colorScheme.surfaceContainerHighest,
            border: Border.all(
              color: isToday
                  ? colorScheme.primary.withValues(alpha: 0.5)
                  : hasPost
                  ? colorScheme.primary.withValues(alpha: 0.3)
                  : colorScheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  color: isToday
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                count,
                style: TextStyle(
                  fontSize: 10,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AISuggestion extends StatelessWidget {
  final Color dotColor;
  final String text;

  const _AISuggestion({required this.dotColor, required this.text});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
