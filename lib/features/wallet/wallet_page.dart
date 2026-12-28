import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';
import 'package:UangKu/features/page/wallet.dart' as form;
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/add_icon_button.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/main_header.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/section_heading.dart';
import 'package:UangKu/widgets/wallet_card.dart';

import 'credit_card_activity.dart';
import 'wallet_deck.dart';
import 'wallet_deck_section.dart';
import 'wallet_carousel_page.dart';
import 'wallet_history.dart';
import 'wallet_actions.dart';
import 'wallet_activity_chart.dart';
import 'wallet_loading.dart';

enum _ActivityPeriod {
  week('Last 7 days', days: 7),
  thirtyDays('Last 30 days', days: 30),
  thisMonth('This month'),
  month('Last 1 month', months: 1),
  quarter('Last 3 months', months: 3);

  const _ActivityPeriod(this._label, {this.days, this.months});

  final String _label;
  String get label => tr(_label);
  final int? days, months;

  static const walletPeriods = [week, thirtyDays, thisMonth];
  static const creditPeriods = [week, month, quarter];

  DateTime firstDay(DateTime today) {
    if (days case final count?) {
      return today.subtract(Duration(days: count - 1));
    }
    final monthCount = months;
    if (monthCount == null) return DateTime.utc(today.year, today.month);
    final startMonth = today.month - monthCount;
    final daysInStartMonth = DateTime.utc(today.year, startMonth + 1, 0).day;
    final cutoffDay = math.min(today.day, daysInStartMonth);
    return DateTime.utc(today.year, startMonth, cutoffDay + 1);
  }
}

// The shell follows the card animation while search stays inside the chooser.
class WalletChooserNotification extends Notification {
  const WalletChooserNotification(this.progress);

  final Animation<double> progress;
}

class WalletPage extends ConsumerStatefulWidget {
  const WalletPage({super.key});

  @override
  ConsumerState<WalletPage> createState() => _WalletPageState();
}

typedef _WalletCardLayout = ({Rect bounds, Size size, Matrix4 transform});
typedef _WalletCardFlight = ({
  int walletId,
  _WalletCardLayout deck,
  _WalletCardLayout carousel,
});
typedef _WalletPreview = ({int walletId, _WalletCardLayout layout});
typedef _WalletPreviewFlight = ({
  _WalletPreview? deck,
  _WalletPreview? carousel,
});

const _stackedAt = 0.22;
const _centeredAt = 0.58;
const _stackPreviews = Interval(0, _stackedAt, curve: Curves.easeInOutCubic);
const _moveStack = Interval(
  _stackedAt,
  _centeredAt,
  curve: Curves.easeInOutCubic,
);
const _unfoldPreviews = Interval(_centeredAt, 1, curve: Curves.easeInOutCubic);

class _WalletPageState extends ConsumerState<WalletPage>
    with SingleTickerProviderStateMixin {
  final _feedback = GlobalKey<AppSnackBarHostState>();
  final _scene = GlobalKey();
  final _deckCard = GlobalKey();
  final _centerCard = GlobalKey();
  final _deckPreviews = {-1: GlobalKey(), 1: GlobalKey()};
  final _carouselPreviews = {-1: GlobalKey(), 1: GlobalKey()};
  late final _chooserProgress = AnimationController(vsync: this)
    ..addStatusListener(_onChooserStatus);
  GoRouterDelegate? _routerDelegate;
  int? _selectedId;
  int? _chooserId;
  _WalletCardFlight? _flight;
  Map<int, _WalletPreviewFlight> _previewFlights = const {};
  _ActivityPeriod _period = _ActivityPeriod.week;
  _ActivityPeriod _creditPeriod = _ActivityPeriod.week;
  bool _balancesHidden = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final delegate = GoRouter.maybeOf(context)?.routerDelegate;
    if (_routerDelegate == delegate) return;
    _routerDelegate?.removeListener(_onRouteChanged);
    _routerDelegate = delegate;
    delegate?.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    _routerDelegate?.removeListener(_onRouteChanged);
    _chooserProgress.dispose();
    super.dispose();
  }

  void _onRouteChanged() {
    if (_routerDelegate?.currentConfiguration.uri.path != '/wallet') {
      if (_chooserId != null) {
        setState(() {
          _chooserId = null;
          _flight = null;
          _previewFlights = const {};
        });
        _chooserProgress.value = 0;
      }
      _resetSelection();
    }
  }

  void _resetSelection() {
    if (_selectedId != null) setState(() => _selectedId = null);
  }

  void _onChooserStatus(AnimationStatus status) {
    if (status.isAnimating) return;
    setState(() {
      _flight = null;
      _previewFlights = const {};
      if (status == AnimationStatus.dismissed) _chooserId = null;
    });
  }

  _WalletCardLayout? _cardLayout(GlobalKey key) {
    final scene = _scene.currentContext?.findRenderObject();
    final card = key.currentContext?.findRenderObject();
    if (scene is! RenderBox || card is! RenderBox || !card.hasSize) return null;
    final transform = card.getTransformTo(scene);
    final bounds = MatrixUtils.transformRect(
      transform,
      Offset.zero & card.size,
    );
    if (!bounds.isFinite ||
        bounds.isEmpty ||
        !scene.paintBounds.overlaps(bounds)) {
      return null;
    }
    return (bounds: bounds, size: card.size, transform: transform);
  }

  void _openCarousel(int id) {
    if (_chooserId != null) return;
    setState(() => _chooserId = id);
    WalletChooserNotification(_chooserProgress.view).dispatch(context);
    final duration = AppMotion.emphasizedFor(context);
    if (duration == Duration.zero) {
      _chooserProgress.value = 1;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _chooserId != id) return;
      _prepareFlight(id);
      _animateChooser(opening: true, duration: duration);
    });
  }

  void _closeCarousel(int? id, Map<int, int>? carouselNeighbors) {
    final chooserId = _chooserId;
    if (chooserId == null || !_chooserProgress.isCompleted) return;
    _selectAvailableWallet(id);
    final duration = AppMotion.emphasizedFor(context);
    if (duration == Duration.zero) {
      _chooserProgress.value = 0;
      return;
    }
    // Lay out the selected wallet in the deck before measuring the return position.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _chooserId != chooserId) return;
      if (carouselNeighbors != null) {
        _prepareFlight(id ?? chooserId, carouselNeighbors: carouselNeighbors);
      }
      _animateChooser(opening: false, duration: duration);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _animateChooser({required bool opening, required Duration duration}) {
    final staged = _previewFlights.isNotEmpty;
    final total = staged ? duration + AppMotion.transition : duration;
    final curve = staged ? Curves.linear : Curves.easeInOutCubic;
    if (opening) {
      _chooserProgress.animateTo(1, duration: total, curve: curve);
    } else {
      _chooserProgress.animateBack(0, duration: total, curve: curve);
    }
  }

  void _prepareFlight(int id, {Map<int, int>? carouselNeighbors}) {
    final deck = _cardLayout(_deckCard);
    final carousel = _cardLayout(_centerCard);
    if (deck == null || carousel == null) return;
    final wallets =
        ref.read(walletsWithIconProvider(const WalletFilter())).value ?? [];
    final center = wallets.indexWhere((item) => item.wallet.id == id);
    final previews = <int, _WalletPreviewFlight>{};
    if (center >= 0 && wallets.length > 1) {
      // The left preview switches to the previous wallet while covered by the stack.
      for (final slot in [-1, 1]) {
        final ahead = slot == 1 ? 1 : 2;
        final from = ahead < wallets.length
            ? _cardLayout(_deckPreviews[slot]!)
            : null;
        final carouselId = carouselNeighbors == null
            ? wallets[(center + slot) % wallets.length].wallet.id
            : carouselNeighbors[slot];
        final to = carouselId == null
            ? null
            : _cardLayout(_carouselPreviews[slot]!);
        if (from == null && to == null) continue;
        previews[slot] = (
          deck: from == null
              ? null
              : (
                  walletId:
                      wallets[(center + ahead) % wallets.length].wallet.id,
                  layout: from,
                ),
          carousel: to == null || carouselId == null
              ? null
              : (walletId: carouselId, layout: to),
        );
      }
    }
    setState(() {
      _flight = (walletId: id, deck: deck, carousel: carousel);
      _previewFlights = previews;
    });
  }

  void _selectAvailableWallet(int? id) {
    if (!mounted || id == null) return;
    final active = ref
        .read(walletsWithIconProvider(const WalletFilter()))
        .value;
    if (active?.any((item) => item.wallet.id == id) ?? false) {
      _selectWallet(id);
    }
  }

  Future<void> _selectWallet(int id) async {
    if (_selectedId != id) setState(() => _selectedId = id);
    try {
      await ref.read(appPreferencesProvider.notifier).set(lastWalletKey, '$id');
    } catch (_) {
      if (mounted) {
        _feedback.currentState?.show(
          tr('Could not remember this wallet.'),
          error: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallets = ref.watch(walletsWithIconProvider(const WalletFilter()));
    final balances = ref.watch(walletBalancesProvider);
    final currencies = ref.watch(currenciesProvider);
    final openingMode = ref.watch(walletOpeningModeProvider);
    ref.listen(walletOpeningModeProvider, (_, _) => _resetSelection());
    final lastId = int.tryParse(
      ref.watch(settingProvider(lastWalletKey)) ?? '',
    );
    final pinnedId = int.tryParse(
      ref.watch(settingProvider(pinnedWalletKey)) ?? '',
    );
    final items = wallets.value;
    WalletWithIcon? walletById(int? id) => id == null
        ? null
        : items?.where((entry) => entry.wallet.id == id).firstOrNull;
    final item =
        walletById(_selectedId) ??
        (openingMode == WalletOpeningMode.pinned
            ? walletById(pinnedId)
            : null) ??
        walletById(lastId) ??
        items?.firstOrNull;
    final amounts = {
      for (final balance in balances.value ?? <WalletBalance>[])
        balance.walletId: balance,
    };
    final units = {
      for (final unit in currencies.value ?? <Currency>[]) unit.code: unit,
    };

    final today = ref.watch(localDayProvider);
    WalletCard buildCard(
      WalletWithIcon entry, {
      Widget? balanceAction,
      VoidCallback? onToggleBalance,
      double minHeight = WalletCardSurface.activityHeight,
    }) {
      final wallet = entry.wallet;
      final account = amounts[wallet.id];
      final balance = account?.balanceMinor;
      final unit = units[wallet.currency];
      WalletCreditUsage? creditUsage;
      if (wallet.type == WalletType.creditCard &&
          balance != null &&
          unit != null) {
        final card = CreditCardSummary(
          walletId: wallet.id,
          name: wallet.name,
          currency: wallet.currency,
          balanceMinor: balance - account!.reservedMinor,
          creditLimitMinor: wallet.creditLimitMinor,
        );
        final available = card.availableMinor;
        final limit = card.creditLimitMinor;
        creditUsage = (
          used: _money(card.usedMinor, unit),
          available: available == null ? '—' : _money(available, unit),
          utilization: limit == null || limit <= 0
              ? null
              : card.usedMinor / limit,
        );
      }
      return WalletCard.deck(
        type: wallet.type,
        isEmergency: wallet.isEmergency,
        name: wallet.name,
        color: walletDisplayColor(entry),
        value: balance ?? 0,
        formattedBalance: balance == null || unit == null
            ? '—'
            : _money(balance, unit),
        creditUsage: creditUsage,
        creditLabel: wallet.type == WalletType.creditCard
            ? _creditLabel(wallet.dueDay, today, account)
            : null,
        balanceHidden: _balancesHidden,
        onToggleBalance: onToggleBalance,
        balanceAction: balanceAction,
        minHeight: minHeight,
      );
    }

    return Scaffold(
      appBar: MainHeader(
        backgroundColor: context.theme.scaffoldBackgroundColor,
        title: context.tr('Wallet'),
        actions: [
          AddIconButton(
            tooltip: context.tr('Add wallet'),
            onPressed: () async {
              final id = await form.WalletPage.open(context);
              if (mounted && id != null) await _selectWallet(id);
            },
          ),
          if (item != null && balances.hasValue && currencies.hasValue)
            IconButton(
              tooltip: _chooserId == null
                  ? context.tr('Switch wallet')
                  : context.tr('Close wallet chooser'),
              onPressed: () {
                if (_chooserId == null) {
                  final card = _deckCard.currentContext
                      ?.findAncestorStateOfType<_FlipCardState>();
                  if (card == null) {
                    _openCarousel(item.wallet.id);
                  } else {
                    card.openCarousel();
                  }
                } else if (_chooserProgress.isCompleted) {
                  Navigator.of(context).maybePop();
                }
              },
              icon: const Icon(PhosphorIconsRegular.squaresFour),
            ),
        ],
      ),
      body: AppSnackBarHost(
        key: _feedback,
        child: Builder(
          builder: (context) {
            if (wallets.hasError || balances.hasError || currencies.hasError) {
              return Center(child: Text(context.tr('Could not load wallets.')));
            }
            if (items == null ||
                balances.value == null ||
                currencies.value == null) {
              return _WalletPageLoading(walletCount: items?.length ?? 1);
            }
            if (item == null) {
              return Center(child: Text(context.tr('No wallets yet.')));
            }
            final currency = units[item.wallet.currency];
            if (amounts[item.wallet.id] == null || currency == null) {
              return Center(
                child: Text(context.tr('Wallet balance unavailable.')),
              );
            }
            final chooserId = _chooserId;
            final flight = _flight;
            final movingWallet = walletById(flight?.walletId);
            final showFlight = flight != null && movingWallet != null;
            final deckPreviewIds = {
              for (final MapEntry(key: slot, value: preview)
                  in _previewFlights.entries)
                if (preview.deck case final deck?) slot: deck.walletId,
            };
            final carouselPreviewIds = {
              for (final MapEntry(key: slot, value: preview)
                  in _previewFlights.entries)
                if (preview.carousel case final carousel?)
                  slot: carousel.walletId,
            };
            return Stack(
              key: _scene,
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                AnimatedBuilder(
                  animation: _chooserProgress,
                  builder: (context, child) => Offstage(
                    offstage: _chooserProgress.isCompleted,
                    child: ExcludeFocus(
                      excluding: chooserId != null,
                      child: ExcludeSemantics(
                        excluding: chooserId != null,
                        child: IgnorePointer(
                          ignoring: chooserId != null,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                  child: _WalletActivity(
                    item: item,
                    wallets: items,
                    balances: amounts,
                    currencies: units,
                    currency: currency,
                    period: item.wallet.type == WalletType.creditCard
                        ? _creditPeriod
                        : _period,
                    onPeriodSelected: (period) => setState(() {
                      if (item.wallet.type == WalletType.creditCard) {
                        _creditPeriod = period;
                      } else {
                        _period = period;
                      }
                    }),
                    cardBuilder: (entry) => buildCard(
                      entry,
                      onToggleBalance: () =>
                          setState(() => _balancesHidden = !_balancesHidden),
                    ),
                    onSelect: _selectWallet,
                    onOpenCarousel: () => _openCarousel(item.wallet.id),
                    deckCard: _deckCard,
                    hideActiveCard: showFlight,
                    previewKeys: _deckPreviews,
                    movingPreviewIds: deckPreviewIds,
                    chooserProgress: _chooserProgress,
                  ),
                ),
                if (chooserId != null)
                  WalletCarousel(
                    selectedId: chooserId,
                    centerCard: _centerCard,
                    hideCenteredCard: showFlight,
                    previewKeys: _carouselPreviews,
                    movingPreviewIds: carouselPreviewIds,
                    cardBuilder: (entry, {balanceAction}) => buildCard(
                      entry,
                      balanceAction: balanceAction,
                      minHeight: WalletCardSurface.carouselMinHeight,
                    ),
                    entrance: _chooserProgress,
                    onClose: _closeCarousel,
                  ),
                if (showFlight) ...[
                  for (final MapEntry(key: slot, value: preview)
                      in _previewFlights.entries)
                    _MovingWalletPreview(
                      key: ValueKey(('moving-wallet-preview', slot)),
                      animation: _chooserProgress,
                      stack: flight,
                      flight: preview,
                      lift: slot == 1 ? AppDimensions.space16 : 0,
                      deckCard: switch (walletById(preview.deck?.walletId)) {
                        final wallet? => buildCard(wallet),
                        null => null,
                      },
                      carouselCard: switch (walletById(
                        preview.carousel?.walletId,
                      )) {
                        final wallet? => buildCard(wallet),
                        null => null,
                      },
                    ),
                  _MovingWalletCard(
                    animation: _previewFlights.isEmpty
                        ? _chooserProgress
                        : _chooserProgress.drive(CurveTween(curve: _moveStack)),
                    flight: flight,
                    pinned: movingWallet.wallet.id == pinnedId,
                    balanceHidden: _balancesHidden,
                    cardBuilder: (action) =>
                        buildCard(movingWallet, balanceAction: action),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MovingWalletPreview extends StatelessWidget {
  const _MovingWalletPreview({
    super.key,
    required this.animation,
    required this.stack,
    required this.flight,
    required this.lift,
    required this.deckCard,
    required this.carouselCard,
  });

  final Animation<double> animation;
  final _WalletCardFlight stack;
  final _WalletPreviewFlight flight;
  final double lift;
  final Widget? deckCard;
  final Widget? carouselCard;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: ClipRect(
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final progress = animation.value;
              final deck = flight.deck;
              final carousel = flight.carousel;
              if (progress < _stackPreviews.end && deck != null) {
                return _projectCard(
                  deck.layout,
                  stack.deck,
                  _stackPreviews.transform(progress),
                  deckCard,
                );
              }
              if (progress > _unfoldPreviews.begin && carousel != null) {
                final t = _unfoldPreviews.transform(progress);
                return _projectCard(
                  stack.carousel,
                  carousel.layout,
                  t,
                  carouselCard,
                  rise: lift * math.sin(math.pi * t),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    ),
  );

  Widget _projectCard(
    _WalletCardLayout start,
    _WalletCardLayout end,
    double t,
    Widget? child, {
    double rise = 0,
  }) {
    // Project a unit rectangle to preserve the scale and perspective at each end.
    final from = start.transform.clone()
      ..scaleByDouble(start.size.width, start.size.height, 1, 1);
    final to = end.transform.clone()
      ..scaleByDouble(end.size.width, end.size.height, 1, 1);
    final size = Size.lerp(start.size, end.size, t)!;
    final transform = Matrix4.fromList([
      for (var i = 0; i < 16; i++)
        from.storage[i] + (to.storage[i] - from.storage[i]) * t,
    ])..scaleByDouble(1 / size.width, 1 / size.height, 1, 1);
    return OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: size.width,
      maxWidth: size.width,
      minHeight: size.height,
      maxHeight: size.height,
      child: Transform.translate(
        offset: Offset(0, -rise),
        child: Transform(transform: transform, child: child),
      ),
    );
  }
}

class _MovingWalletCard extends StatelessWidget {
  const _MovingWalletCard({
    required this.animation,
    required this.flight,
    required this.pinned,
    required this.balanceHidden,
    required this.cardBuilder,
  });

  final Animation<double> animation;
  final _WalletCardFlight flight;
  final bool pinned;
  final bool balanceHidden;
  final Widget Function(Widget) cardBuilder;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final progress = animation.value;
      return Positioned.fromRect(
        rect: Rect.lerp(flight.deck.bounds, flight.carousel.bounds, progress)!,
        child: IgnorePointer(
          key: const ValueKey('moving-wallet-card'),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.fill,
              child: SizedBox.fromSize(
                size: Size.lerp(
                  flight.deck.size,
                  flight.carousel.size,
                  progress,
                ),
                child: cardBuilder(
                  SizedBox.square(
                    dimension: AppDimensions.touchTarget,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(
                          opacity: 1 - progress,
                          child: Icon(
                            balanceHidden
                                ? PhosphorIconsRegular.eyeSlash
                                : PhosphorIconsRegular.eye,
                            size: AppDimensions.iconSize,
                            color: context.colors.onSurface,
                          ),
                        ),
                        Opacity(
                          opacity: progress,
                          child: Icon(
                            pinned
                                ? PhosphorIconsFill.pushPin
                                : PhosphorIconsRegular.pushPin,
                            size: AppDimensions.iconSize,
                            color: context.colors.onSurfaceVariant,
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
      );
    },
  );
}

class _WalletPageLoading extends StatelessWidget {
  const _WalletPageLoading({required this.walletCount});

  final int walletCount;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(
      bottom: AppDimensions.bottomNavigationClearance,
    ),
    children: [
      WalletDeckSection(
        child: Padding(
          padding: WalletDeck.paddingFor(walletCount),
          child: const WalletCardSkeleton(),
        ),
      ),
      Padding(
        padding: AppDimensions.formHorizontalPadding,
        child: SectionHeading(title: context.tr('History')),
      ),
      const WalletHistoryLoading(),
    ],
  );
}

String _creditLabel(int? dueDay, DateTime today, WalletBalance? account) {
  if (dueDay == null) return tr('Credit');
  if (account != null &&
      account.paymentDueMinor == 0 &&
      account.unbilledStatementDate == null) {
    return tr('Credit · Due day {0}', [dueDay]);
  }
  final due = cardPaymentDate(account, dueDay, today);
  final label = due.isBefore(DateUtils.dateOnly(today))
      ? tr('Overdue')
      : tr('Due');
  return tr('Credit · {0} {1}', [
    label,
    (isChinese ? DateFormat.MMMd() : DateFormat('d MMM', appLocaleName)).format(
      due,
    ),
  ]);
}

String _money(int minor, Currency unit) =>
    formatMoney(minor, unit.minorUnit, unit.symbol);

class _WalletActivity extends ConsumerWidget {
  const _WalletActivity({
    required this.item,
    required this.wallets,
    required this.balances,
    required this.currencies,
    required this.currency,
    required this.period,
    required this.onPeriodSelected,
    required this.cardBuilder,
    required this.onSelect,
    required this.onOpenCarousel,
    required this.deckCard,
    required this.hideActiveCard,
    required this.previewKeys,
    required this.movingPreviewIds,
    required this.chooserProgress,
  });

  final WalletWithIcon item;
  final List<WalletWithIcon> wallets;
  final Map<int, WalletBalance> balances;
  final Map<String, Currency> currencies;
  final Currency currency;
  final _ActivityPeriod period;
  final ValueChanged<_ActivityPeriod> onPeriodSelected;
  final Widget Function(WalletWithIcon) cardBuilder;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenCarousel;
  final GlobalKey deckCard;
  final bool hideActiveCard;
  final Map<int, GlobalKey> previewKeys;
  final Map<int, int> movingPreviewIds;
  final Animation<double> chooserProgress;

  Widget _periodControl(
    BuildContext context,
    bool showPeriods,
    ValueChanged<bool> setPeriodsVisible,
  ) {
    return Tooltip(
      message: showPeriods
          ? context.tr('Close activity periods')
          : context.tr('Activity period'),
      child: TextButton(
        onPressed: () => setPeriodsVisible(!showPeriods),
        style: TextButton.styleFrom(
          minimumSize: const Size(0, AppDimensions.touchTarget),
          padding: const EdgeInsets.all(AppDimensions.space4),
          foregroundColor: context.colors.onSurface,
          textStyle: context.text.labelMedium,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppDimensions.space8,
          children: [
            Flexible(child: Text(period.label, textAlign: TextAlign.end)),
            AnimatedRotation(
              turns: showPeriods ? 0.5 : 0,
              duration: AppMotion.fastFor(context),
              child: const Icon(
                PhosphorIconsBold.caretDown,
                size: AppDimensions.iconSize,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = item.wallet;
    final isCredit = wallet.type == WalletType.creditCard;
    final selectedIndex = wallets.indexWhere((w) => w.wallet.id == wallet.id);
    final history = ref.watch(
      transactionsProvider(TransactionFilter(walletId: wallet.id)),
    );
    final entries = history.value ?? const <TransactionListItem>[];
    final historyList = WalletHistory(
      key: ValueKey(('history', wallet.id)),
      wallet: wallet,
      currency: currency,
      currencies: currencies,
      history: history,
      title: isCredit ? context.tr('Transactions') : context.tr('History'),
    );
    final now = ref.watch(localDayProvider);
    // Compare calendar days in UTC so a local daylight-saving change cannot
    // move a transaction into a neighboring day on the chart.
    final today = DateTime.utc(now.year, now.month, now.day);
    final firstDay = period.firstDay(today);
    final dayCount = today.difference(firstDay).inDays + 1;
    final income = List.filled(dayCount, 0);
    final expenses = List.filled(dayCount, 0);
    for (final entry in entries) {
      final tx = entry.tx;
      final occurred = tx.occurredAtDate;
      final day = DateTime.utc(occurred.year, occurred.month, occurred.day);
      final index = day.difference(firstDay).inDays;
      if (index < 0) break;
      if (index >= dayCount || tx.type == TxType.transfer) continue;
      final series = tx.type == TxType.income ? income : expenses;
      series[index] += tx.amountMinor;
    }
    final incomeBars = isCredit ? const <int>[] : walletActivityBars(income);
    final expenseBars = walletActivityBars(expenses);
    final peak = [...incomeBars, ...expenseBars].fold<int>(1, math.max);
    final tint = walletDisplayColor(item);
    final activityError = history.hasError
        ? context.tr('Could not load activity.')
        : null;
    final activityLoading = !history.hasValue && activityError == null;
    final totals = IndexedStack(
      index: activityLoading || activityError != null ? 1 : 0,
      children: [
        Row(
          spacing: AppDimensions.space16,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isCredit)
              _ActivityTotal(
                label: context.tr('Income'),
                amount: _money(
                  income.fold(0, (sum, day) => sum + day),
                  currency,
                ),
                values: income,
                bars: incomeBars,
                peak: peak,
                color: context.extra.mint.foreground,
              ),
            _ActivityTotal(
              label: context.tr('Expenses'),
              amount: _money(
                expenses.fold(0, (sum, day) => sum + day),
                currency,
              ),
              values: expenses,
              bars: expenseBars,
              peak: peak,
              color: context.extra.rose.foreground,
            ),
          ],
        ),
        if (activityError case final message?)
          Text(message)
        else if (activityLoading)
          WalletActivitySkeleton(seriesCount: isCredit ? 1 : 2),
      ],
    );
    final actions = WalletActions(
      item: item,
      currency: currency,
      balance: balances[wallet.id]!.balanceMinor,
      paymentDueMinor: balances[wallet.id]!.paymentDueMinor,
      hasTransactions: entries.isNotEmpty,
    );
    final divider = Divider(
      height: 1,
      thickness: 1,
      color: context.colors.outlineVariant,
    );
    final deck = WalletDeck(
      walletIds: [for (final w in wallets) w.wallet.id],
      selectedIndex: selectedIndex,
      onSelect: (index) => onSelect(wallets[index].wallet.id),
      previewBuilder: (index) {
        final preview = wallets[index];
        final ahead = (index - selectedIndex) % wallets.length;
        final slot = switch (ahead) {
          1 => 1,
          2 => -1,
          _ => null,
        };
        if (slot == null) return cardBuilder(preview);
        return Opacity(
          key: previewKeys[slot],
          opacity: movingPreviewIds[slot] == preview.wallet.id ? 0 : 1,
          child: cardBuilder(preview),
        );
      },
      activeCard: _FlipCard(
        key: ValueKey(wallet.id),
        onOpenCarousel: onOpenCarousel,
        cardKey: deckCard,
        hidden: hideActiveCard,
        front: cardBuilder(item),
        backBuilder: (showPeriods, setPeriodsVisible) => WalletCardSurface(
          tint: tint,
          minHeight: WalletCardSurface.activityHeight,
          child: Column(
            mainAxisAlignment: showPeriods
                ? MainAxisAlignment.start
                : MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppDimensions.space8,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: isCredit
                          ? Text(
                              _creditLabel(
                                wallet.dueDay,
                                today,
                                balances[wallet.id],
                              ),
                              style: context.text.labelSmall,
                            )
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                color: context.colors.secondaryContainer,
                                borderRadius: AppDimensions.controlRadius,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppDimensions.space8,
                                  vertical: AppDimensions.space4,
                                ),
                                child: Text(
                                  walletTypeLabel(wallet.type),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.labelSmall,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space8),
                  Flexible(
                    flex: isCredit ? 1 : 2,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _periodControl(
                        context,
                        showPeriods,
                        setPeriodsVisible,
                      ),
                    ),
                  ),
                ],
              ),
              IndexedStack(
                index: showPeriods ? 1 : 0,
                alignment: AlignmentDirectional.bottomStart,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      totals,
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppDimensions.space8,
                        ),
                        child: divider,
                      ),
                      actions,
                    ],
                  ),
                  TickerMode(
                    enabled: showPeriods,
                    child: _WalletPeriodList(
                      options: isCredit
                          ? _ActivityPeriod.creditPeriods
                          : _ActivityPeriod.walletPeriods,
                      period: period,
                      onSelected: (selection) {
                        setPeriodsVisible(false);
                        onPeriodSelected(selection);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return CustomScrollView(
      slivers: [
        SliverLayoutBuilder(
          builder: (context, constraints) {
            // Move the history clear even when the list is already scrolled.
            final travel =
                constraints.viewportMainAxisExtent + constraints.scrollOffset;
            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: WalletDeckSection(
                    chooserProgress: chooserProgress,
                    child: Reveal(dy: 0, child: deck),
                  ),
                ),
                AnimatedBuilder(
                  animation: chooserProgress,
                  builder: (context, child) => SliverPadding(
                    padding: EdgeInsets.only(
                      top: travel * chooserProgress.value,
                    ),
                    sliver: child,
                  ),
                  child: SliverMainAxisGroup(
                    slivers: [
                      if (isCredit)
                        CreditCardActivity(
                          key: ValueKey(wallet.id),
                          wallet: wallet,
                          balance: balances[wallet.id]!,
                          currency: currency,
                          history: historyList,
                        )
                      else
                        historyList,
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: SizedBox(
                          height: AppDimensions.bottomNavigationClearance,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FlipCard extends StatefulWidget {
  const _FlipCard({
    required super.key,
    required this.front,
    required this.backBuilder,
    required this.onOpenCarousel,
    required this.cardKey,
    required this.hidden,
  });
  final Widget front;
  final Widget Function(bool showPeriods, ValueChanged<bool> setPeriodsVisible)
  backBuilder;
  final VoidCallback onOpenCarousel;
  final GlobalKey cardKey;
  final bool hidden;
  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard>
    with AutomaticKeepAliveClientMixin {
  bool _back = false;
  bool _showPeriods = false;
  bool _browseAfterFlip = false;

  @override
  bool get wantKeepAlive => _back;

  void openCarousel() {
    if (_browseAfterFlip) return;
    if (_back) {
      setState(() {
        _back = false;
        _showPeriods = false;
        _browseAfterFlip = AppMotion.transitionFor(context) != Duration.zero;
      });
      updateKeepAlive();
    }
    if (!_browseAfterFlip) widget.onOpenCarousel();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final back = widget.backBuilder(
      _showPeriods,
      (visible) => setState(() => _showPeriods = visible),
    );
    return Semantics(
      button: true,
      hint: context.tr('Tap to flip. Long press to browse wallets.'),
      child: Pressable(
        onTap: () {
          if (_browseAfterFlip) return;
          setState(() {
            _back = !_back;
            _showPeriods = false;
          });
          updateKeepAlive();
        },
        onLongPress: openCarousel,
        child: Opacity(
          key: widget.cardKey,
          opacity: widget.hidden ? 0 : 1,
          child: TweenAnimationBuilder<double>(
            // The deck's shared key moves between wallets during a swipe.
            key: widget.key,
            duration: AppMotion.transitionFor(context),
            curve: Curves.easeInOut,
            tween: Tween(end: _back ? 1 : 0),
            onEnd: () {
              if (!_browseAfterFlip) return;
              _browseAfterFlip = false;
              widget.onOpenCarousel();
            },
            builder: (context, value, _) {
              final showBack = value >= 0.5;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY((value - (showBack ? 1 : 0)) * math.pi),
                child: IndexedStack(
                  sizing: StackFit.expand,
                  index: showBack ? 1 : 0,
                  children: [widget.front, back],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WalletPeriodList extends StatelessWidget {
  const _WalletPeriodList({
    required this.options,
    required this.period,
    required this.onSelected,
  });

  final List<_ActivityPeriod> options;
  final _ActivityPeriod period;
  final ValueChanged<_ActivityPeriod> onSelected;

  @override
  Widget build(BuildContext context) {
    final rowStyle = TextButton.styleFrom(
      minimumSize: const Size(0, AppDimensions.touchTarget),
      padding: AppDimensions.formHorizontalPadding.copyWith(
        top: AppDimensions.space4,
        bottom: AppDimensions.space4,
      ),
      backgroundColor: Colors.transparent,
      foregroundColor: context.colors.onSurface,
      textStyle: context.text.labelMedium,
    );
    return Padding(
      key: const ValueKey('wallet-period-list'),
      padding: const EdgeInsets.all(AppDimensions.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final option in options)
            Semantics(
              selected: option == period,
              child: TextButton(
                onPressed: () => onSelected(option),
                style: rowStyle,
                child: Row(
                  spacing: AppDimensions.space8,
                  children: [
                    Expanded(child: Text(option.label)),
                    if (option == period) const Icon(PhosphorIconsBold.check),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActivityTotal extends StatelessWidget {
  const _ActivityTotal({
    required this.label,
    required this.amount,
    required this.values,
    required this.peak,
    required this.color,
    required this.bars,
  });
  final String label, amount;
  final List<int> values;
  final List<int> bars;
  final int peak;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final inline =
        MediaQuery.sizeOf(context).width >= 320 &&
        MediaQuery.textScalerOf(context).scale(12) <= 16;
    final caption = Text(
      label,
      style: context.text.labelSmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    );
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: MoneyText(
        amount,
        maxLines: 1,
        style: context.text.titleSmall?.copyWith(
          color: color,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
    );
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WalletActivityChart(
            values: values,
            peak: peak,
            color: color,
            bars: bars,
          ),
          const SizedBox(height: AppDimensions.space4),
          if (inline)
            Row(
              spacing: AppDimensions.space4,
              children: [
                caption,
                Expanded(child: value),
              ],
            )
          else ...[
            caption,
            value,
          ],
        ],
      ),
    );
  }
}
