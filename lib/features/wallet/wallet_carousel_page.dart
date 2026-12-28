import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/floating_bottom_bar.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/wallet_card.dart';

typedef WalletCarouselCardBuilder =
    Widget Function(WalletWithIcon item, {Widget? balanceAction});

class WalletCarousel extends ConsumerStatefulWidget {
  const WalletCarousel({
    super.key,
    required this.selectedId,
    required this.centerCard,
    required this.hideCenteredCard,
    required this.previewKeys,
    required this.movingPreviewIds,
    required this.cardBuilder,
    required this.entrance,
    required this.onClose,
  });

  final int selectedId;
  final GlobalKey centerCard;
  final bool hideCenteredCard;
  final Map<int, GlobalKey> previewKeys;
  final Map<int, int> movingPreviewIds;
  final WalletCarouselCardBuilder cardBuilder;
  final Animation<double> entrance;
  final void Function(int? id, Map<int, int>? carouselNeighbors) onClose;

  @override
  ConsumerState<WalletCarousel> createState() => _WalletChooserState();
}

class _WalletChooserState extends ConsumerState<WalletCarousel>
    with SingleTickerProviderStateMixin {
  final _feedback = GlobalKey<AppSnackBarHostState>();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  late final AnimationController _placementProgress;
  bool _searchExpanded = false;
  bool _closing = false;
  bool _savingPin = false;
  bool _savingOrder = false;
  int? _liftedId;
  int _position = 0;
  late int _centerId = widget.selectedId;

  @override
  void initState() {
    super.initState();
    _placementProgress = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _placementProgress.dispose();
    super.dispose();
  }

  void _expandSearch() {
    setState(() => _searchExpanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searchExpanded) _searchFocus.requestFocus();
    });
  }

  void _collapseSearch() {
    _searchFocus.unfocus();
    setState(() {
      _search.clear();
      _searchExpanded = false;
    });
  }

  void _tapBackground() {
    if (_searchExpanded && _search.text.trim().isEmpty) {
      _collapseSearch();
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  void _close(List<WalletWithIcon> visible, {int? id, int? centeredId}) {
    if (_closing || !widget.entrance.isCompleted) return;
    setState(() {
      _closing = true;
      _searchExpanded = false;
    });
    FocusScope.of(context).unfocus();
    final target = id ?? widget.selectedId;
    final center = visible.indexWhere(
      (item) => item.wallet.id == (id ?? centeredId),
    );
    final neighbors = center < 0 || visible[center].wallet.id != target
        ? null
        : {
            if (visible.length > 1)
              for (final slot in [-1, 1])
                slot: visible[(center + slot) % visible.length].wallet.id,
          };
    widget.onClose(id, neighbors);
  }

  Future<void> _togglePin(int id) async {
    setState(() => _savingPin = true);
    final current = ref.read(settingProvider(pinnedWalletKey));
    try {
      await ref
          .read(appPreferencesProvider.notifier)
          .set(pinnedWalletKey, current == '$id' ? '' : '$id');
    } catch (_) {
      _feedback.currentState?.show(
        tr('Could not update the pinned wallet.'),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _savingPin = false);
    }
  }

  void _liftWallet(int id, int position) {
    FocusScope.of(context).unfocus();
    _placementProgress.duration = AppMotion.emphasizedFor(context);
    _placementProgress.forward(from: 0);
    setState(() {
      _centerId = id;
      _liftedId = id;
      _position = position;
    });
  }

  void _cancelPlacement() {
    if (_savingOrder) return;
    _placementProgress.stop();
    setState(() => _liftedId = null);
  }

  Future<void> _placeWallet(int id, int? previousId, int? nextId) async {
    if (_savingOrder) return;
    setState(() => _savingOrder = true);
    try {
      await ref
          .read(walletsDaoProvider)
          .placeWallet(id, previousId: previousId, nextId: nextId);
      if (!mounted) return;
      _placementProgress.duration = AppMotion.emphasizedFor(context);
      await _placementProgress.reverse().orCancel;
      if (mounted) setState(() => _liftedId = null);
    } on TickerCanceled {
      return;
    } catch (_) {
      _feedback.currentState?.show(
        tr('Could not reorder wallets.'),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _savingOrder = false);
    }
  }

  Widget _pinButton(int id, int? pinnedId) => IconButton(
    tooltip: id == pinnedId ? tr('Unpin wallet') : tr('Pin wallet'),
    isSelected: id == pinnedId,
    icon: const Icon(
      PhosphorIconsRegular.pushPin,
      size: AppDimensions.iconSize,
    ),
    selectedIcon: const Icon(
      PhosphorIconsFill.pushPin,
      size: AppDimensions.iconSize,
    ),
    onPressed: _savingPin ? null : () => _togglePin(id),
  );

  @override
  Widget build(BuildContext context) {
    final wallets = ref.watch(walletsWithIconProvider(const WalletFilter()));
    final items = wallets.value ?? const <WalletWithIcon>[];
    final query = _search.text.trim().toLowerCase();
    final terms = query.split(RegExp(r'\s+'));
    final visible = query.isEmpty
        ? items
        : items.where((item) {
            final text = [
              item.wallet.name,
              item.bank?.name,
              item.bank?.shortName,
              item.bank?.code,
            ].nonNulls.join(' ').toLowerCase();
            return terms.every(text.contains);
          }).toList();
    final centered =
        visible.where((item) => item.wallet.id == _centerId).firstOrNull ??
        visible.firstOrNull;
    final lifted = items
        .where((item) => item.wallet.id == _liftedId)
        .firstOrNull;
    final pinnedId = int.tryParse(
      ref.watch(settingProvider(pinnedWalletKey)) ?? '',
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (lifted != null) {
          _cancelPlacement();
        } else {
          _close(visible, centeredId: centered?.wallet.id);
        }
      },
      child: FadeTransition(
        opacity: widget.entrance,
        child: AnimatedBuilder(
          animation: widget.entrance,
          builder: (context, child) => IgnorePointer(
            ignoring: !widget.entrance.isCompleted,
            child: child,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onTap: lifted == null ? _tapBackground : null,
            child: AppSnackBarHost(
              key: _feedback,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Scaffold has already resized the body around the keyboard.
                  final keyboardOpen = View.of(context).viewInsets.bottom > 0;
                  return _buildChooser(
                    items,
                    visible,
                    centered,
                    wallets.hasError,
                    pinnedId,
                    lifted,
                    keyboardOpen: keyboardOpen,
                    compact:
                        constraints.maxHeight <
                        AppDimensions.bottomNavigationClearance * 2,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChooser(
    List<WalletWithIcon> items,
    List<WalletWithIcon> visible,
    WalletWithIcon? centered,
    bool hasError,
    int? pinnedId,
    WalletWithIcon? lifted, {
    required bool keyboardOpen,
    required bool compact,
  }) {
    final remaining = lifted == null
        ? const <WalletWithIcon>[]
        : items.where((item) => item.wallet.id != lifted.wallet.id).toList();
    final position = _position.clamp(0, remaining.length);
    final canLift = items.length > 1 && centered != null;
    final canPlace = lifted != null && !_savingOrder;
    final hintStyle = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final bottomInset = keyboardOpen
        ? AppDimensions.space8
        : math.max(
            FloatingBottomBar.bottomInset,
            MediaQuery.viewPaddingOf(context).bottom,
          );

    void place() => _placeWallet(
      lifted!.wallet.id,
      position > 0 ? remaining[position - 1].wallet.id : null,
      position < remaining.length ? remaining[position].wallet.id : null,
    );

    return Column(
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: AppMotion.transitionFor(context),
            layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
            transitionBuilder: (child, animation) =>
                child is _WalletPlacement || child is _WalletCarousel
                ? child
                : FadeTransition(opacity: animation, child: child),
            child: lifted != null
                ? _WalletPlacement(
                    key: ValueKey(lifted.wallet.id),
                    lifted: lifted,
                    remaining: remaining,
                    position: position,
                    progress: _placementProgress,
                    cardBuilder: widget.cardBuilder,
                    saving: _savingOrder,
                    onPositionChanged: (position) {
                      if (!_savingOrder) setState(() => _position = position);
                    },
                    onPlace: place,
                  )
                : centered == null
                ? Center(
                    child: Text(
                      hasError
                          ? tr('Could not load wallets.')
                          : items.isEmpty
                          ? tr('No wallets yet.')
                          : tr('No matching wallets.'),
                    ),
                  )
                : _WalletCarousel(
                    wallets: visible,
                    selectedId: centered.wallet.id,
                    centerCard: widget.centerCard,
                    hideCenteredCard: widget.hideCenteredCard,
                    previewKeys: widget.previewKeys,
                    movingPreviewIds: widget.movingPreviewIds,
                    cardBuilder: (item, centered) => widget.cardBuilder(
                      item,
                      balanceAction: centered
                          ? _pinButton(item.wallet.id, pinnedId)
                          : null,
                    ),
                    onCenterChanged: (id) => setState(() => _centerId = id),
                    onChoose: (id) => _close(visible, id: id),
                    onLift: canLift
                        ? (id) => _liftWallet(
                            id,
                            items.indexWhere((item) => item.wallet.id == id),
                          )
                        : null,
                  ),
          ),
        ),
        if (!compact && !keyboardOpen && (canLift || lifted != null))
          Padding(
            padding: AppDimensions.formHorizontalPadding,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Visibility(
                  visible: !_savingOrder,
                  maintainState: true,
                  maintainAnimation: true,
                  maintainSize: true,
                  child: Text(
                    lifted == null
                        ? tr('Swipe a wallet up to reorder')
                        : tr('Swipe down to confirm order'),
                    textAlign: TextAlign.center,
                    style: hintStyle,
                  ),
                ),
                if (_savingOrder)
                  Positioned.fill(
                    child: Center(child: Text(tr('Saving…'), style: hintStyle)),
                  ),
              ],
            ),
          ),
        Padding(
          // Keep the editor mounted when the reorder hint appears or disappears.
          key: const ValueKey('wallet-chooser-footer'),
          padding: EdgeInsets.only(
            top: AppDimensions.space8,
            bottom: bottomInset,
          ),
          child: SafeArea(
            top: false,
            bottom: false,
            minimum: const EdgeInsets.symmetric(
              horizontal: FloatingBottomBar.horizontalInset,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: FloatingBottomBar.maxWidth,
                ),
                child: IndexedStack(
                  // Reserve the same card area while switching footer controls.
                  alignment: Alignment.bottomCenter,
                  index: lifted == null ? 0 : 1,
                  children: [
                    _buildSearch(visible),
                    _buildReorderActions(
                      onCancel: canPlace ? _cancelPlacement : null,
                      onSave: canPlace ? place : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReorderActions({
    required VoidCallback? onCancel,
    required VoidCallback? onSave,
  }) {
    const padding = EdgeInsets.symmetric(
      horizontal: AppDimensions.space16,
      vertical: AppDimensions.space8,
    );
    return Row(
      spacing: AppDimensions.space8,
      children: [
        Expanded(
          child: TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppDimensions.controlHeight),
            ),
            child: Text(tr('Cancel'), textAlign: TextAlign.center),
          ),
        ),
        Expanded(
          child: FilledButton(
            onPressed: onSave,
            style: FilledButton.styleFrom(padding: padding),
            child: Text(tr('Save'), textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }

  Widget _buildSearch(List<WalletWithIcon> visible) => Center(
    key: const ValueKey('wallet-chooser-search'),
    child: LayoutBuilder(
      builder: (context, constraints) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: _searchExpanded ? 1 : 0),
        duration: AppMotion.transitionFor(context),
        curve: Curves.easeInOutCubic,
        child: _searchField(visible),
        builder: (context, progress, editor) {
          final expandedWidth = constraints.maxWidth;
          final compactWidth = math.min(
            expandedWidth,
            AppDimensions.touchTarget,
          );
          final radius = BorderRadius.lerp(
            AppDimensions.iconButtonRadius,
            AppDimensions.controlRadius,
            progress,
          )!;
          return SizedBox(
            width: compactWidth + (expandedWidth - compactWidth) * progress,
            child: FormFieldSurface(
              borderRadius: radius,
              border: Border.all(color: context.colors.outlineVariant),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_searchExpanded || progress > 0)
                    ExcludeSemantics(
                      excluding: !_searchExpanded,
                      child: IgnorePointer(
                        ignoring: !_searchExpanded,
                        child: Opacity(
                          opacity: const Interval(0.3, 1).transform(progress),
                          // Keep the editor centered while the surface reveals it.
                          child: OverflowBox(
                            minWidth: expandedWidth,
                            maxWidth: expandedWidth,
                            fit: OverflowBoxFit.deferToChild,
                            child: editor,
                          ),
                        ),
                      ),
                    ),
                  if (progress < 0.5)
                    IgnorePointer(
                      ignoring: _searchExpanded,
                      child: Opacity(
                        opacity: 1 - const Interval(0, 0.5).transform(progress),
                        child: SizedBox.square(
                          dimension: AppDimensions.touchTarget,
                          child: IconButton(
                            tooltip: context.tr('Search wallets'),
                            onPressed: _searchExpanded ? null : _expandSearch,
                            icon: const Icon(PhosphorIconsBold.magnifyingGlass),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _searchField(List<WalletWithIcon> visible) {
    final count = visible.length;
    return TextField(
      controller: _search,
      focusNode: _searchFocus,
      canRequestFocus: _searchExpanded,
      textInputAction: TextInputAction.search,
      style: context.text.bodyMedium,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) {
        if (count == 1) _close(visible, id: visible.single.wallet.id);
      },
      decoration:
          FormFieldSurface.searchDecoration(
            context,
            tr('Search wallets or banks'),
          ).copyWith(
            isDense: true,
            constraints: const BoxConstraints(
              minHeight: AppDimensions.touchTarget,
            ),
            contentPadding: const EdgeInsets.symmetric(
              vertical: AppDimensions.space8,
            ),
            suffixIcon: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppDimensions.space8,
                end: AppDimensions.space16,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                widthFactor: 1,
                heightFactor: 1,
                child: Semantics(
                  label: tr('{0} matching {1}', [
                    count,
                    count == 1 ? tr('wallet') : tr('wallets'),
                  ]),
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimensions.space8 + AppDimensions.space4,
                      vertical: AppDimensions.space4,
                    ),
                    decoration: BoxDecoration(
                      color: context.colors.primaryContainer,
                      borderRadius: AppDimensions.controlRadius,
                    ),
                    child: Text(
                      '$count',
                      style: context.text.labelSmall?.copyWith(
                        color: context.colors.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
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

class _WalletCarousel extends StatefulWidget {
  const _WalletCarousel({
    required this.wallets,
    required this.selectedId,
    required this.centerCard,
    required this.hideCenteredCard,
    required this.previewKeys,
    required this.movingPreviewIds,
    required this.cardBuilder,
    required this.onCenterChanged,
    required this.onChoose,
    required this.onLift,
  });

  final List<WalletWithIcon> wallets;
  final int selectedId;
  final GlobalKey centerCard;
  final bool hideCenteredCard;
  final Map<int, GlobalKey> previewKeys;
  final Map<int, int> movingPreviewIds;
  final Widget Function(WalletWithIcon, bool centered) cardBuilder;
  final ValueChanged<int> onCenterChanged;
  final ValueChanged<int> onChoose;
  final ValueChanged<int>? onLift;

  @override
  State<_WalletCarousel> createState() => _WalletCarouselState();
}

class _WalletCarouselState extends State<_WalletCarousel>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  int get _center => math.max(
    0,
    widget.wallets.indexWhere((item) => item.wallet.id == widget.selectedId),
  );
  double _dragDistance = 0;
  double _liftStart = 0;
  bool _dragging = false;

  @override
  void didUpdateWidget(_WalletCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.wallets, widget.wallets)) {
      _dragging = false;
      _turn.value = 0;
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _startDrag() {
    if (_turn.isAnimating) return;
    _dragging = true;
    _dragDistance = 0;
  }

  void _updateDrag(double delta, double width) {
    if (!_dragging) return;
    _dragDistance -= delta;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _turn.value = (_dragDistance / (width * 0.55)).clamp(-0.9, 0.9);
    }
  }

  void _endDrag(double velocity) {
    if (!_dragging) return;
    _dragging = false;
    final step = velocity.abs() >= 450
        ? -velocity.sign.toInt()
        : _dragDistance.abs() >= AppDimensions.touchTarget
        ? _dragDistance.sign.toInt()
        : 0;
    _rotate(step);
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    _rotate(0);
  }

  Future<bool> _rotate(int step) async {
    if (_turn.isAnimating || _dragging) return false;
    final duration = AppMotion.transitionFor(context);
    if (duration != Duration.zero && _turn.value != step) {
      try {
        await _turn
            .animateTo(
              step.toDouble(),
              duration: duration,
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      } on TickerCanceled {
        return false;
      }
    }
    if (!mounted) return false;
    final index = (_center + step) % widget.wallets.length;
    widget.onCenterChanged(widget.wallets[index].wallet.id);
    _turn.value = 0;
    return true;
  }

  void _lift(int id) {
    if (!_turn.isAnimating && !_dragging) widget.onLift?.call(id);
  }

  Future<void> _choose(int id, int slot) async {
    if (_turn.isAnimating || _dragging) return;
    if (slot == 0) {
      widget.onChoose(id);
      return;
    }
    if (!await _rotate(slot) || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.selectedId == id) widget.onChoose(id);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _endReorder(int id, DragEndDetails details) {
    if (_verticalSwipe(details, details.globalPosition.dy - _liftStart) < 0) {
      _lift(id);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, stage) {
      final canRotate = widget.wallets.length > 1;
      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: canRotate ? (_) => _startDrag() : null,
            onHorizontalDragUpdate: canRotate
                ? (details) =>
                      _updateDrag(details.primaryDelta!, stage.maxWidth)
                : null,
            onHorizontalDragEnd: canRotate
                ? (details) => _endDrag(details.primaryVelocity ?? 0)
                : null,
            onHorizontalDragCancel: canRotate ? _cancelDrag : null,
            child: ClipRect(
              child: AnimatedBuilder(
                animation: _turn,
                builder: (context, _) => _buildCards(stage),
              ),
            ),
          ),
          if (canRotate && stage.maxHeight >= AppDimensions.touchTarget)
            _CarouselArrows(
              previousLabel: context.tr('Previous wallet'),
              nextLabel: context.tr('Next wallet'),
              onPrevious: () => _rotate(-1),
              onNext: () => _rotate(1),
            ),
        ],
      );
    },
  );

  Widget _buildCards(BoxConstraints stage) {
    final count = widget.wallets.length;
    final center = _center;
    final size = _CarouselCard.sizeFor(stage.maxWidth);
    final fit = _CarouselCard.fitFor(stage, size);
    final radius = _CarouselCard.radiusFor(stage.maxWidth, size, fit);
    final slots = [
      for (var slot = -2; slot <= 2; slot++)
        if ((count > 1 || slot == 0) && (slot - _turn.value).abs() < 1.5)
          (index: slot, offset: slot - _turn.value),
    ]..sort((a, b) => b.offset.abs().compareTo(a.offset.abs()));

    return Stack(
      fit: StackFit.expand,
      children: [
        for (final slot in slots)
          Center(
            key: ValueKey(slot.index),
            child: _buildCard(
              slot.index,
              slot.offset,
              widget.wallets[(center + slot.index) % count],
              size,
              fit,
              radius,
            ),
          ),
      ],
    );
  }

  Widget _buildCard(
    int slot,
    double offset,
    WalletWithIcon item,
    Size size,
    double fit,
    double radius,
  ) {
    final id = item.wallet.id;
    final centered = offset.abs() < 0.5;
    final canLift = centered && widget.onLift != null;
    return _CarouselCard(
      offset: offset,
      size: size,
      fit: fit,
      radius: radius,
      cardKey: slot == 0 ? widget.centerCard : widget.previewKeys[slot],
      hidden: slot == 0
          ? widget.hideCenteredCard
          : widget.movingPreviewIds[slot] == id,
      child: GestureDetector(
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: canLift
            ? (details) => _liftStart = details.globalPosition.dy
            : null,
        onVerticalDragEnd: canLift
            ? (details) => _endReorder(id, details)
            : null,
        child: Semantics(
          button: true,
          selected: centered,
          hint: tr('Switch to this wallet'),
          customSemanticsActions: canLift
              ? {
                  CustomSemanticsAction(
                    label: tr('Lift wallet to reorder'),
                  ): () =>
                      _lift(id),
                }
              : null,
          child: Pressable(
            onTap: () => _choose(id, slot),
            child: widget.cardBuilder(item, centered),
          ),
        ),
      ),
    );
  }
}

class _CarouselCard extends StatelessWidget {
  const _CarouselCard({
    required this.offset,
    required this.size,
    required this.fit,
    required this.radius,
    required this.child,
    this.cardKey,
    this.hidden = false,
  });

  static const _angleStep = math.pi / 3;
  static const _rotation = 0.6;
  static const _perspective = 0.0015;

  final double offset;
  final Size size;
  final double fit;
  final double radius;
  final Widget child;
  final GlobalKey? cardKey;
  final bool hidden;

  static Size sizeFor(double stageWidth) {
    final width = math.min(stageWidth * 0.72, 460.0);
    return Size(
      width,
      math.max(WalletCardSurface.carouselMinHeight, width * 0.62),
    );
  }

  static double fitFor(BoxConstraints stage, Size size) =>
      math.min(1.0, stage.maxHeight * 0.8 / size.height);

  static double radiusFor(double stageWidth, Size size, double fit) =>
      math.min(stageWidth * 0.43, size.width * 0.69) * fit;

  static double _scale(double depth) => 0.64 + 0.36 * depth;

  static double get sideScale => _scale(math.cos(_angleStep));

  static double sideDrop(double fit) =>
      (1 - math.cos(_angleStep)) * AppDimensions.space32 * fit;

  static double placementRadius(Size size, double fit, double gap) {
    final side = math.sin(_angleStep);
    final angle = side * _rotation;
    final halfWidth = size.width * sideScale * fit / 2;
    final projectedHalfWidth = halfWidth * math.cos(angle);
    final depth = _perspective * halfWidth * math.sin(angle);
    return (projectedHalfWidth / (1 - depth) + gap / 2) / side;
  }

  @override
  Widget build(BuildContext context) {
    // Adjacent cards sit back on the arc and pass behind the centered card.
    final angle = offset * _angleStep;
    final depth = math.cos(angle);
    final side = math.sin(angle);
    final scale = _scale(depth) * fit;
    final card = SizedBox.fromSize(
      size: size * scale,
      child: FittedBox(
        child: Opacity(
          key: cardKey,
          opacity: hidden ? 0 : 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: size.width,
              maxWidth: size.width,
              minHeight: size.height,
            ),
            child: child,
          ),
        ),
      ),
    );
    return Transform.translate(
      offset: Offset(side * radius, (1 - depth) * AppDimensions.space32 * fit),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, _perspective)
          ..rotateY(-side * _rotation),
        child: Opacity(
          opacity: ((1.5 - offset.abs()) * 2).clamp(0.0, 1.0),
          child: card,
        ),
      ),
    );
  }
}

class _CarouselArrows extends StatelessWidget {
  const _CarouselArrows({
    required this.previousLabel,
    required this.nextLabel,
    required this.onPrevious,
    required this.onNext,
  });

  final String previousLabel;
  final String nextLabel;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppDimensions.space8 / 2),
    child: Row(
      textDirection: TextDirection.ltr,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: previousLabel,
          onPressed: onPrevious,
          icon: const Icon(PhosphorIconsBold.caretLeft),
        ),
        IconButton(
          tooltip: nextLabel,
          onPressed: onNext,
          icon: const Icon(PhosphorIconsBold.caretRight),
        ),
      ],
    ),
  );
}

int _verticalSwipe(DragEndDetails details, double distance) {
  final velocity = details.primaryVelocity ?? 0;
  if (velocity.abs() >= 450) return velocity.sign.toInt();
  return distance.abs() >= AppDimensions.touchTarget
      ? distance.sign.toInt()
      : 0;
}

class _WalletPlacement extends StatefulWidget {
  const _WalletPlacement({
    super.key,
    required this.lifted,
    required this.remaining,
    required this.position,
    required this.progress,
    required this.cardBuilder,
    required this.saving,
    required this.onPositionChanged,
    required this.onPlace,
  });

  final WalletWithIcon lifted;
  final List<WalletWithIcon> remaining;
  final int position;
  final Animation<double> progress;
  final WalletCarouselCardBuilder cardBuilder;
  final bool saving;
  final ValueChanged<int> onPositionChanged;
  final VoidCallback onPlace;

  @override
  State<_WalletPlacement> createState() => _WalletPlacementState();
}

class _WalletPlacementState extends State<_WalletPlacement> {
  late final _pages = PageController(
    initialPage: widget.position + 1,
    keepPage: false,
  );
  double _dragDistance = 0;

  int get _positionCount => widget.remaining.length + 1;

  int _positionForPage(int page) => (page - 1) % _positionCount;

  @override
  void didUpdateWidget(_WalletPlacement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remaining.length != widget.remaining.length ||
        (!oldWidget.saving && widget.saving)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) {
          _pages.jumpToPage(widget.position + 1);
        }
      });
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _recenterPage() {
    if (!_pages.hasClients || _pages.position.isScrollingNotifier.value) {
      return;
    }
    final page = _pages.page?.round();
    // The first and last pages repeat the opposite edge of the loop.
    if (page != null && (page == 0 || page == _positionCount + 1)) {
      _pages.jumpToPage(_positionForPage(page) + 1);
    }
  }

  void _step(int direction) {
    if (!_pages.hasClients || _pages.position.isScrollingNotifier.value) {
      return;
    }
    _recenterPage();
    final page = (_pages.page?.round() ?? widget.position + 1) + direction;
    final duration = AppMotion.transitionFor(context);
    if (duration == Duration.zero) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildPreviewPage(
    BuildContext context,
    int position,
    Size size,
    double fit,
    double radius,
    double drop,
    double progress, {
    required bool canScroll,
  }) {
    final remaining = widget.remaining;
    if (remaining.isEmpty) return const SizedBox.shrink();
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final (direction, index, number) in [
          (-1, position - 1, (position - 1) % _positionCount + 1),
          (1, position, (position + 1) % _positionCount + 1),
        ])
          Center(
            child: Transform.translate(
              offset: Offset(0, drop),
              child: _CarouselCard(
                offset: direction.toDouble(),
                size: size,
                fit: fit,
                radius: radius,
                child: Semantics(
                  hint: canScroll
                      ? context.tr('Move to position {0}', [number])
                      : null,
                  child: Pressable(
                    onTap: canScroll ? () => _step(direction) : null,
                    child: widget.cardBuilder(
                      remaining[index % remaining.length],
                      balanceAction: progress == 0
                          ? null
                          : ExcludeSemantics(
                              child: Opacity(
                                opacity: progress,
                                child: ClipRect(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    widthFactor: progress,
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        start: AppDimensions.space8,
                                      ),
                                      child: Text(
                                        '$number',
                                        style: context.text.labelSmall
                                            ?.copyWith(
                                              color: context.colors.onSurface,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position;

    return LayoutBuilder(
      builder: (context, stage) {
        if (stage.maxWidth == 0 || stage.maxHeight == 0) {
          return const SizedBox.shrink();
        }
        final size = _CarouselCard.sizeFor(stage.maxWidth);
        final fit = _CarouselCard.fitFor(stage, size);
        final height = size.height * fit;
        final spaceBelowCard = stage.maxHeight - height;
        final gap = math.min(AppDimensions.space8, spaceBelowCard * 0.2);
        final positionGap = math.min(
          AppDimensions.touchTarget + AppDimensions.space8,
          stage.maxWidth / 3,
        );
        final previewFit = math.min(
          fit * 0.72,
          math.min(
            (spaceBelowCard - gap) / size.height,
            (stage.maxWidth - positionGap) /
                (2 * size.width * _CarouselCard.sideScale),
          ),
        );
        final stripHeight = size.height * previewFit;
        final liftDistance = (stripHeight + gap) / 2;
        final bottomInset = math.max(
          0.0,
          (spaceBelowCard - gap - stripHeight) / 2,
        );
        final initialRadius = _CarouselCard.radiusFor(
          stage.maxWidth,
          size,
          fit,
        );
        final radius = _CarouselCard.placementRadius(
          size,
          previewFit,
          positionGap,
        );
        final drop = (height + gap) / 2 - _CarouselCard.sideDrop(previewFit);
        final canScroll = _positionCount > 1 && !widget.saving;
        return Semantics(
          customSemanticsActions: widget.saving
              ? null
              : {
                  CustomSemanticsAction(label: context.tr('Place wallet here')):
                      widget.onPlace,
                },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onVerticalDragStart: (_) => _dragDistance = 0,
            onVerticalDragUpdate: (details) =>
                _dragDistance += details.primaryDelta!,
            onVerticalDragEnd: (details) {
              if (!widget.saving &&
                  _verticalSwipe(details, _dragDistance) > 0) {
                widget.onPlace();
              }
            },
            child: AnimatedBuilder(
              animation: widget.progress,
              child: widget.cardBuilder(widget.lifted),
              builder: (context, liftedCard) {
                final progress = widget.progress.value;
                final lift = const Interval(
                  0,
                  0.82,
                  curve: Curves.easeOutCubic,
                ).transform(progress);
                final settle = const Interval(
                  0.18,
                  1,
                  curve: Curves.easeOutCubic,
                ).transform(progress);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    NotificationListener<ScrollEndNotification>(
                      onNotification: (notification) {
                        if (notification.depth == 0) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _recenterPage();
                          });
                        }
                        return false;
                      },
                      child: PageView.builder(
                        controller: _pages,
                        physics: canScroll
                            ? null
                            : const NeverScrollableScrollPhysics(),
                        itemCount: _positionCount + 2,
                        onPageChanged: (page) =>
                            widget.onPositionChanged(_positionForPage(page)),
                        itemBuilder: (context, page) => _buildPreviewPage(
                          context,
                          _positionForPage(page),
                          size,
                          fit + (previewFit - fit) * settle,
                          initialRadius + (radius - initialRadius) * settle,
                          drop * settle,
                          settle,
                          canScroll: canScroll,
                        ),
                      ),
                    ),
                    Center(
                      child: Transform.translate(
                        offset: Offset(0, -liftDistance * lift),
                        child: _CarouselCard(
                          offset: 0,
                          size: size,
                          fit: fit,
                          radius: 0,
                          child: liftedCard!,
                        ),
                      ),
                    ),
                    Positioned(
                      key: const ValueKey('wallet-reorder-position'),
                      left: 0,
                      right: 0,
                      bottom: bottomInset,
                      height: stripHeight,
                      child: Opacity(
                        opacity: settle,
                        child: Center(
                          child: IgnorePointer(
                            child: Semantics(
                              label: context.tr('Position {0} of {1}', [
                                position + 1,
                                _positionCount,
                              ]),
                              liveRegion: true,
                              child: Icon(
                                PhosphorIconsRegular.arrowDown,
                                size: AppDimensions.iconSize,
                                color: context.colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (stage.maxHeight >= AppDimensions.touchTarget)
                      _CarouselArrows(
                        previousLabel: context.tr('Previous position'),
                        nextLabel: context.tr('Next position'),
                        onPrevious: canScroll ? () => _step(-1) : null,
                        onNext: canScroll ? () => _step(1) : null,
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
