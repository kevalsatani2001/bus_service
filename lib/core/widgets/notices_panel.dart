import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';
import 'package:bus_service/core/widgets/translated_text.dart';

/// Shared two-way Notice & Support panel:
/// - Owner/SubAdmin mode (`isAdminMode == true`): sends notices to all/one agency & resolves incoming issues.
/// - Agency mode (`isAdminMode == false`): reads Owner notices & sends support/bug issues to App Owner.
class PlatformNoticesPanel extends StatefulWidget {
  final bool isAdminMode;
  final Color accentColor;
  final List<Tenant> agencies;
  final String currentTenantId;
  final String currentAgencyName;

  const PlatformNoticesPanel({
    super.key,
    required this.isAdminMode,
    required this.accentColor,
    this.agencies = const [],
    this.currentTenantId = '',
    this.currentAgencyName = '',
  });

  @override
  State<PlatformNoticesPanel> createState() => _PlatformNoticesPanelState();
}

class _PlatformNoticesPanelState extends State<PlatformNoticesPanel> {
  final _titleCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  final _historySearchCtrl = TextEditingController();

  late String _targetTenantId;
  late NoticeCategory _selectedCategory;
  int _mobilePaneIndex = 0; // 0 = Inbox/History, 1 = Compose
  String _historySearchQuery = '';
  String _historyFilter = 'all'; // 'all', 'unread', 'urgent', 'issues', 'resolved'
  bool _sending = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _targetTenantId = widget.isAdminMode ? '__ALL__' : widget.currentTenantId;
    _selectedCategory =
        widget.isAdminMode ? NoticeCategory.announcement : NoticeCategory.support;
    _loadInitial();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    _historySearchCtrl.dispose();
    super.dispose();
  }

  AuthUserSession? _readSession() {
    try {
      return context.read<AuthBloc>().state.session;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    final session = _readSession();
    if (session != null) {
      await NoticeService.instance.loadNoticesForSession(
        session,
        forceRefresh: forceRefresh,
      );
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _submitNotice(AppL10n l10n) async {
    final session = _readSession();
    if (session == null || _sending) return;
    final title = _titleCtrl.text.trim();
    final msg = _messageCtrl.text.trim();
    if (title.isEmpty || msg.isEmpty) return;

    setState(() => _sending = true);
    try {
      final direction = widget.isAdminMode
          ? NoticeDirection.ownerToAgency
          : NoticeDirection.agencyToOwner;
      final selectedAgency = widget.agencies
          .where((a) => a.id == _targetTenantId)
          .firstOrNull;
      final agencyName = widget.isAdminMode
          ? (_targetTenantId == '__ALL__'
              ? l10n.allAgenciesTarget
              : (selectedAgency?.name ?? _targetTenantId))
          : (widget.currentAgencyName.isNotEmpty
              ? widget.currentAgencyName
              : session.name);

      await NoticeService.instance.sendNotice(
        session: session,
        direction: direction,
        targetTenantId:
            widget.isAdminMode ? _targetTenantId : session.tenantId,
        agencyName: agencyName,
        category: _selectedCategory,
        title: title,
        message: msg,
      );

      _titleCtrl.clear();
      _messageCtrl.clear();
      if (mounted) {
        setState(() => _mobilePaneIndex = 0);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.noticeSentSnack),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  IconData _categoryIcon(NoticeCategory c) => switch (c) {
        NoticeCategory.announcement => Icons.campaign_outlined,
        NoticeCategory.billing => Icons.payments_outlined,
        NoticeCategory.maintenance => Icons.build_circle_outlined,
        NoticeCategory.urgent => Icons.priority_high_rounded,
        NoticeCategory.bug => Icons.bug_report_outlined,
        NoticeCategory.support => Icons.support_agent_rounded,
      };

  Color _categoryColor(NoticeCategory c) => switch (c) {
        NoticeCategory.urgent => AppDesign.coral,
        NoticeCategory.billing => Colors.teal,
        NoticeCategory.maintenance => AppDesign.amber,
        NoticeCategory.bug => Colors.deepOrange,
        _ => widget.accentColor,
      };

  String _formatShortDate(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} • $h:$m ${dt.hour >= 12 ? "PM" : "AM"}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final session = _readSession();
    final dark = AppDesign.isDark(context);
    final adaptiveAccent = AppDesign.adaptiveAccent(context, widget.accentColor);
    final categories = widget.isAdminMode
        ? const [
            NoticeCategory.announcement,
            NoticeCategory.billing,
            NoticeCategory.maintenance,
            NoticeCategory.urgent,
          ]
        : const [
            NoticeCategory.support,
            NoticeCategory.bug,
            NoticeCategory.billing,
            NoticeCategory.urgent,
          ];

    final heroBanner = ValueListenableBuilder<List<PlatformNotice>>(
      valueListenable: NoticeService.instance.noticesNotifier,
      builder: (context, items, _) {
        final unreadCount = items.where((n) => !n.isRead).length;
        final urgentCount =
            items.where((n) => n.category == NoticeCategory.urgent).length;
        final openIssuesCount = items
            .where((n) =>
                (n.category == NoticeCategory.bug ||
                    n.category == NoticeCategory.support) &&
                !n.resolved)
            .length;
        return Container(
          decoration: AppDesign.obsidianHeroDecoration(
            accent: widget.accentColor,
            borderRadius: BorderRadius.circular(24),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(
              children: [
                AppDesign.heroBlendArtwork(
                  assetPath: 'assets/images/agency_portal_hero.jpg',
                  width: 340,
                  opacity: 0.34,
                ),
                Positioned(
                  right: -24,
                  top: -24,
                  child: AppDesign.ambientOrb(
                    color: widget.accentColor,
                    size: 150,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 14,
                    runSpacing: 12,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppDesign.glowingIconBox(
                            icon: widget.isAdminMode
                                ? Icons.campaign_rounded
                                : Icons.support_agent_rounded,
                            color: widget.accentColor,
                            size: 50,
                            iconSize: 24,
                            radius: 15,
                          ),
                          const SizedBox(width: 14),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppDesign.premiumPageTitle(
                                  context,
                                  widget.isAdminMode
                                      ? l10n.ownerToAgencyTitle
                                      : l10n.agencyToOwnerTitle,
                                  accent: widget.accentColor,
                                  fontSize: 20,
                                  onDarkSurface: true,
                                  showAccentBar: false,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.isAdminMode
                                      ? l10n.sentNoticesHistoryTitle
                                      : l10n.ownerNoticesTitle,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.74),
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          AppDesign.statusBadge(
                            label: '${items.length} ${l10n.inboxNoticeTab}',
                            color: Colors.white,
                            backgroundColor: Colors.white.withValues(alpha: 0.14),
                            icon: Icons.mark_email_read_outlined,
                          ),
                          if (unreadCount > 0)
                            AppDesign.statusBadge(
                              label: '$unreadCount ${l10n.filterUnreadChip}',
                              color: AppDesign.amber,
                              showDot: true,
                            ),
                          if (urgentCount > 0)
                            AppDesign.statusBadge(
                              label: '$urgentCount ${l10n.filterUrgentChip}',
                              color: AppDesign.coral,
                            ),
                          if (openIssuesCount > 0)
                            AppDesign.statusBadge(
                              label: '$openIssuesCount ${l10n.filterIssuesChip}',
                              color: const Color(0xFF93C5FD),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    final composerCard = Container(
      decoration: AppDesign.cardDecorationOf(
        context,
        radius: 22,
        shadowColor: widget.accentColor,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3.5,
              decoration: BoxDecoration(
                gradient: AppDesign.heroGradient(widget.accentColor),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppDesign.iconBadge(
                        icon: Icons.edit_notifications_rounded,
                        color: widget.accentColor,
                        size: 42,
                        iconSize: 21,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.isAdminMode
                              ? l10n.ownerToAgencyTitle
                              : l10n.agencyToOwnerTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            color: AppDesign.inkOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (widget.isAdminMode) ...[
                    DropdownButtonFormField<String>(
                      value: _targetTenantId,
                      isExpanded: true,
                      decoration: premiumInputDecoration(
                        context,
                        label: l10n.selectTargetAgencyLabel,
                        prefixIcon: Icons.storefront_outlined,
                        accent: widget.accentColor,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '__ALL__',
                          child: Text(l10n.allAgenciesTarget),
                        ),
                        ...widget.agencies.map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} (${a.id})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _targetTenantId = v);
                      },
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    l10n.noticeCategoryLabel.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: adaptiveAccent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: categories.map((c) {
                      return AppDesign.filterChipPill(
                        context,
                        label: l10n.noticeCategoryText(c.name),
                        selected: _selectedCategory == c,
                        accent: _categoryColor(c),
                        icon: _categoryIcon(c),
                        onTap: () => setState(() => _selectedCategory = c),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _titleCtrl,
                    maxLength: 90,
                    buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
                    decoration: premiumInputDecoration(
                      context,
                      label: l10n.noticeTitleLabel,
                      prefixIcon: Icons.title_rounded,
                      accent: widget.accentColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _messageCtrl,
                    maxLines: 4,
                    maxLength: 500,
                    buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
                    decoration: premiumInputDecoration(
                      context,
                      label: l10n.noticeMessageLabel,
                      prefixIcon: Icons.notes_rounded,
                      accent: widget.accentColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppDesign.primaryButton(
                    label: l10n.sendNoticeBtn,
                    color: widget.accentColor,
                    icon: Icons.send_rounded,
                    loading: _sending,
                    onPressed: () => _submitNotice(l10n),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final feedCard = Container(
      decoration: AppDesign.cardDecorationOf(context, radius: 22),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3.5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    adaptiveAccent.withValues(alpha: 0.7),
                    AppDesign.emerald.withValues(alpha: 0.6),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppDesign.iconBadge(
                        icon: Icons.forum_outlined,
                        color: widget.accentColor,
                        size: 38,
                        iconSize: 19,
                        radius: 11,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.isAdminMode
                              ? '${l10n.incomingIssuesTitle} / ${l10n.sentNoticesHistoryTitle}'
                              : l10n.ownerNoticesTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            color: AppDesign.inkOf(context),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.refresh,
                        icon: Icon(Icons.refresh_rounded, color: adaptiveAccent),
                        onPressed: () => _loadInitial(forceRefresh: true),
                      ),
              if (session != null)
                ValueListenableBuilder<List<PlatformNotice>>(
                  valueListenable: NoticeService.instance.noticesNotifier,
                  builder: (context, items, _) {
                    if (items.isEmpty) return const SizedBox.shrink();
                    return PopupMenuButton<String>(
                      tooltip: l10n.clearReadNoticesBtn,
                      icon: const Icon(Icons.delete_sweep_outlined),
                      onSelected: (choice) async {
                        final count = await NoticeService.instance.clearNotices(
                          session,
                          onlyReadOrResolved: choice == 'clear_read',
                        );
                        if (mounted && count > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.noticesClearedSnack),
                            ),
                          );
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'clear_read',
                          child: Row(
                            children: [
                              const Icon(Icons.done_all_rounded, size: 18),
                              const SizedBox(width: 8),
                              Text(l10n.clearReadNoticesBtn),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'clear_all',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.delete_sweep_rounded,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                l10n.clearAllNoticesBtn,
                                style: const TextStyle(color: Colors.redAccent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else
            ValueListenableBuilder<List<PlatformNotice>>(
              valueListenable: NoticeService.instance.noticesNotifier,
              builder: (context, notices, _) {
                final q = _historySearchQuery.trim().toLowerCase();
                final filteredNotices = notices.where((n) {
                  if (_historyFilter == 'unread' && n.isRead) return false;
                  if (_historyFilter == 'urgent' &&
                      n.category != NoticeCategory.urgent) {
                    return false;
                  }
                  if (_historyFilter == 'issues' &&
                      n.category != NoticeCategory.bug &&
                      n.category != NoticeCategory.support) {
                    return false;
                  }
                  if (_historyFilter == 'resolved' && !n.resolved) return false;
                  if (q.isNotEmpty) {
                    final hay =
                        '${n.title} ${n.message} ${n.agencyName} ${n.senderName}'
                            .toLowerCase();
                    if (!hay.contains(q)) return false;
                  }
                  return true;
                }).toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (notices.isNotEmpty) ...[
                      AppDesign.filterSearchField(
                        context,
                        controller: _historySearchCtrl,
                        query: _historySearchQuery,
                        hintText: l10n.searchNoticesHint,
                        accent: widget.accentColor,
                        onChanged: (v) =>
                            setState(() => _historySearchQuery = v),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            AppDesign.filterChipPill(
                              context,
                              label: l10n.filterAll,
                              count: notices.length,
                              selected: _historyFilter == 'all',
                              accent: widget.accentColor,
                              onTap: () => setState(() => _historyFilter = 'all'),
                            ),
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: l10n.filterUnreadChip,
                              count: notices.where((n) => !n.isRead).length,
                              selected: _historyFilter == 'unread',
                              accent: widget.accentColor,
                              onTap: () => setState(() => _historyFilter =
                                  _historyFilter == 'unread' ? 'all' : 'unread'),
                            ),
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: l10n.filterUrgentChip,
                              count: notices
                                  .where((n) =>
                                      n.category == NoticeCategory.urgent)
                                  .length,
                              selected: _historyFilter == 'urgent',
                              accent: AppDesign.coral,
                              onTap: () => setState(() => _historyFilter =
                                  _historyFilter == 'urgent' ? 'all' : 'urgent'),
                            ),
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: l10n.filterIssuesChip,
                              count: notices
                                  .where((n) =>
                                      n.category == NoticeCategory.bug ||
                                      n.category == NoticeCategory.support)
                                  .length,
                              selected: _historyFilter == 'issues',
                              accent: AppDesign.amber,
                              onTap: () => setState(() => _historyFilter =
                                  _historyFilter == 'issues' ? 'all' : 'issues'),
                            ),
                            const SizedBox(width: 6),
                            AppDesign.filterChipPill(
                              context,
                              label: l10n.filterResolvedChip,
                              count: notices.where((n) => n.resolved).length,
                              selected: _historyFilter == 'resolved',
                              accent: AppDesign.emerald,
                              onTap: () => setState(() => _historyFilter =
                                  _historyFilter == 'resolved'
                                      ? 'all'
                                      : 'resolved'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (filteredNotices.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            notices.isEmpty
                                ? l10n.noNoticesYet
                                : l10n.noItemsMatchFilter,
                            style: TextStyle(color: AppDesign.inkMutedOf(context)),
                          ),
                        ),
                      )
                    else
                      ...filteredNotices.map((n) {
                    final isIncoming = widget.isAdminMode
                        ? n.direction == NoticeDirection.agencyToOwner
                        : n.direction == NoticeDirection.ownerToAgency;
                    final chipColor = n.category == NoticeCategory.urgent
                        ? Colors.redAccent
                        : (isIncoming ? widget.accentColor : Colors.blueGrey);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppDesign.surfaceSubtleOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isIncoming && !n.isRead
                              ? chipColor.withValues(alpha: 0.55)
                              : AppDesign.borderOf(context),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AppDesign.statusBadge(
                                label: l10n.noticeCategoryText(n.category.name),
                                color: chipColor,
                                icon: _categoryIcon(n.category),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _formatShortDate(n.createdAt),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppDesign.inkMutedOf(context),
                                ),
                              ),
                              Expanded(
                                child: TranslatedText(
                                  n.agencyName.isNotEmpty
                                      ? n.agencyName
                                      : n.senderName,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppDesign.inkMutedOf(context),
                                  ),
                                ),
                              ),
                              if (n.resolved)
                                AppDesign.statusBadge(
                                  label: l10n.resolvedBadge,
                                  color: AppDesign.emerald,
                                ),
                              if (session != null) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: l10n.deleteNoticeTooltip,
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(),
                                  padding: const EdgeInsets.all(4),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: AppDesign.inkMutedOf(context),
                                  ),
                                  onPressed: () => NoticeService.instance
                                      .deleteNotice(session, n),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          TranslatedText(
                            n.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          TranslatedText(
                            n.message,
                            style: TextStyle(
                              fontSize: 12.8,
                              color: AppDesign.inkOf(context),
                              height: 1.35,
                            ),
                          ),
                          if (session != null && (isIncoming || widget.isAdminMode)) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (isIncoming && !n.isRead)
                                  TextButton.icon(
                                    onPressed: () => NoticeService.instance
                                        .markRead(session, n),
                                    icon: const Icon(Icons.done_all_rounded, size: 16),
                                    label: Text(l10n.markReadBtn),
                                  ),
                                if (widget.isAdminMode &&
                                    n.direction == NoticeDirection.agencyToOwner &&
                                    !n.resolved)
                                  TextButton.icon(
                                    onPressed: () => NoticeService.instance
                                        .markResolved(session, n),
                                    icon: const Icon(Icons.check_circle_outline, size: 16),
                                    label: Text(l10n.resolveIssueBtn),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                  ],
                );
              },
            ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        if (isWide) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heroBanner,
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: composerCard),
                    const SizedBox(width: 20),
                    Expanded(flex: 6, child: feedCard),
                  ],
                ),
              ],
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heroBanner,
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceOf(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppDesign.borderOf(context)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _mobilePaneIndex = 0),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                          decoration: BoxDecoration(
                            gradient: _mobilePaneIndex == 0
                                ? AppDesign.heroGradient(widget.accentColor)
                                : null,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.inbox_rounded,
                                size: 17,
                                color: _mobilePaneIndex == 0
                                    ? Colors.white
                                    : AppDesign.inkMutedOf(context),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  l10n.inboxNoticeTab,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: _mobilePaneIndex == 0
                                        ? Colors.white
                                        : AppDesign.inkOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _mobilePaneIndex = 1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                          decoration: BoxDecoration(
                            gradient: _mobilePaneIndex == 1
                                ? AppDesign.heroGradient(widget.accentColor)
                                : null,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.edit_note_rounded,
                                size: 19,
                                color: _mobilePaneIndex == 1
                                    ? Colors.white
                                    : AppDesign.inkMutedOf(context),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  l10n.composeNoticeTab,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: _mobilePaneIndex == 1
                                        ? Colors.white
                                        : AppDesign.inkOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _mobilePaneIndex == 0 ? feedCard : composerCard,
              ),
            ],
          ),
        );
      },
    );
  }
}
