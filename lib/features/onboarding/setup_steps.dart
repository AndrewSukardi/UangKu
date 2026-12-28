part of 'onboarding_page.dart';

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: AppDimensions.space8,
    children: [
      // The original transparent artwork includes padding around the bear.
      Align(
        widthFactor: .6,
        heightFactor: .72,
        child: Image.asset(
          'assets/images/logo.png',
          width: AppDimensions.controlHeight,
          height: AppDimensions.controlHeight,
          cacheWidth: 224,
          excludeFromSemantics: true,
        ),
      ),
      Flexible(
        child: Text(
          'UangKu',
          style: context.text.titleLarge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

class _WelcomeStep extends StatelessWidget {
  const _WelcomeStep({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 690;
        final gap = compact ? AppDimensions.space8 : AppDimensions.space16;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: gap,
                bottom: gap,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: gap + AppDimensions.space8,
                children: [
                  const _Brand(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap + AppDimensions.space8,
                    children: [
                      const _Intro(
                        'Calm, clear\nmoney tracking.',
                        'Set up your profile, choose your preferences, then add your wallets.',
                      ),
                      _Benefits(compact: compact),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: [
                      _StepActions(
                        onNext: onStart,
                        label: context.tr('Set up new account'),
                      ),
                      const _RestoreActions(),
                      Text(
                        context.tr(
                          'New setup takes under a minute · 3 quick steps',
                        ),
                        style: context.text.labelSmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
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

class _RestoreActions extends StatelessWidget {
  const _RestoreActions();

  @override
  Widget build(BuildContext context) {
    final style = ElevatedButton.styleFrom(
      foregroundColor: context.colors.onSurface,
      backgroundColor: context.colors.surface,
      side: BorderSide(color: context.colors.outlineVariant),
      padding: const EdgeInsets.all(AppDimensions.space8),
      textStyle: context.text.labelMedium,
    );
    final buttons = [
      for (final (label, icon, page) in const [
        (
          'Restore backup',
          PhosphorIconsRegular.clockCounterClockwise,
          BackupPage.restore(),
        ),
        ('Receive via QR', PhosphorIconsRegular.qrCode, BackupPage.receive()),
      ])
        ElevatedButton.icon(
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).push(AppRoute.slideUp<void>(page)),
          style: style,
          icon: Icon(icon, size: 18),
          label: Text(context.tr(label), textAlign: TextAlign.center),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppDimensions.space8;
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(280)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: buttons,
          );
        }
        return Row(
          spacing: gap,
          children: [for (final button in buttons) Expanded(child: button)],
        );
      },
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final extra = context.extra;
    final detailStyle = compact
        ? context.text.bodySmall
        : context.text.bodyMedium;
    return _Panel(
      children: [
        for (final (icon, pair, title, detail) in [
          (
            PhosphorIconsFill.wallet,
            extra.aqua,
            'One place for every wallet',
            'Track cash, bank accounts, e-wallets, and credit cards together.',
          ),
          (
            PhosphorIconsRegular.currencyCircleDollar,
            extra.mint,
            'Multi-currency built in',
            'Hold balances in IDR, USD, JPY, or SGD with saved rates.',
          ),
          (
            PhosphorIconsRegular.lockSimple,
            extra.blue,
            'Private on your device',
            'Your balances and rates stay local — no bank login required.',
          ),
        ])
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: compact ? AppDimensions.space8 : AppDimensions.space16,
            children: [
              CircleAvatar(
                radius: compact ? AppDimensions.space16 : 20,
                backgroundColor: pair.container,
                foregroundColor: pair.foreground,
                child: Icon(icon),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppDimensions.space4,
                  children: [
                    Text(context.tr(title), style: context.text.titleSmall),
                    Text(
                      context.tr(detail),
                      style: detailStyle?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _SetupHeader extends ConsumerWidget {
  const _SetupHeader({required this.step});
  final int step;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: AppDimensions.formHorizontalPadding.copyWith(
      top: AppDimensions.space16,
    ),
    child: Column(
      spacing: AppDimensions.space16,
      children: [
        Row(
          spacing: AppDimensions.space8,
          children: [
            if (step == 1)
              const Expanded(child: _Brand())
            else ...[
              const ProfileAvatar(size: AppDimensions.space32),
              Expanded(
                child: Text(
                  ref.watch(profileNameProvider),
                  style: context.text.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            Container(
              decoration: BoxDecoration(
                color: context.colors.primaryContainer,
                borderRadius: AppDimensions.controlRadius,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space16,
                vertical: AppDimensions.space4,
              ),
              child: Text(
                context.tr('Step {0} of 3', [step]),
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
        TweenAnimationBuilder<double>(
          tween: Tween(end: step / 3),
          duration: AppMotion.transitionFor(context),
          builder: (context, value, _) => LinearProgressIndicator(
            value: value,
            borderRadius: AppDimensions.controlRadius,
            backgroundColor: context.colors.outlineVariant,
          ),
        ),
      ],
    ),
  );
}

class _StepActions extends StatelessWidget {
  const _StepActions({this.onBack, required this.onNext, required this.label});
  final VoidCallback? onBack, onNext;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppDimensions.space8,
    children: [
      if (onBack != null)
        Expanded(
          child: Tooltip(
            message: MaterialLocalizations.of(context).backButtonTooltip,
            child: OutlinedButton(
              onPressed: onBack,
              style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
              child: const Icon(PhosphorIconsBold.arrowLeft),
            ),
          ),
        ),
      Expanded(
        flex: 3,
        child: FilledButton(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.all(AppDimensions.space8),
          ),
          onPressed: onNext,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppDimensions.space8,
            children: [
              Flexible(child: Text(label, textAlign: TextAlign.center)),
              const Icon(PhosphorIconsBold.arrowRight),
            ],
          ),
        ),
      ),
    ],
  );
}

class _Intro extends StatelessWidget {
  const _Intro(this.title, this.subtitle);
  final String title, subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppDimensions.space8,
    children: [
      Text(context.tr(title), style: context.text.headlineLarge),
      Text(
        context.tr(subtitle),
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RaisedSurface(
    child: Padding(
      padding: const EdgeInsets.all(AppDimensions.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space16,
        children: children,
      ),
    ),
  );
}

class _ProfileStep extends ConsumerWidget {
  const _ProfileStep({required this.name, required this.onChanged});
  final TextEditingController name;
  final void Function(String, String) onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = ref.watch(profilePortraitProvider);
    const size = AppDimensions.controlHeight;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space24,
      children: [
        const _Intro('Make it yours', 'Choose an avatar and enter your name.'),
        _Panel(
          children: [
            Text(context.tr('Choose avatar'), style: context.text.titleMedium),
            SizedBox(
              height: size,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gap = AppDimensions.space8;
                  final count = ((constraints.maxWidth - size) / (size + gap))
                      .floor()
                      .clamp(1, ProfilePortrait.values.length);
                  final portraits = ProfilePortrait.values.take(count).toList();
                  if (!portraits.contains(avatar)) portraits.last = avatar;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final portrait in portraits)
                        Semantics(
                          selected: avatar == portrait,
                          child: SizedBox.square(
                            dimension: size,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                shape: const CircleBorder(),
                                side: avatar == portrait
                                    ? BorderSide(
                                        color: context.colors.primary,
                                        width: 2,
                                      )
                                    : BorderSide.none,
                              ),
                              onPressed: () =>
                                  onChanged(profileAvatarKey, portrait.name),
                              child: PortraitAvatar(
                                portrait: portrait,
                                size: AppDimensions.touchTarget,
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: context.tr('See all'),
                        icon: const Icon(PhosphorIconsBold.dotsThree),
                        onPressed: () async {
                          final picked = await showAvatarPicker(
                            context,
                            avatar,
                          );
                          if (context.mounted && picked != null) {
                            onChanged(profileAvatarKey, picked.name);
                          }
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
            AppField.text(
              label: context.tr('Profile name'),
              controller: name,
              hint: context.tr('Display name'),
              maxLength: 60,
              isRequired: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onChanged: (text) => onChanged(profileNameKey, text),
            ),
          ],
        ),
      ],
    );
  }
}

class _PreferencesStep extends ConsumerWidget {
  const _PreferencesStep({
    required this.base,
    required this.units,
    required this.onCurrencyChanged,
    required this.onChanged,
  });

  final String base;
  final Iterable<Currency> units;
  final ValueChanged<Currency> onCurrencyChanged;
  final void Function(String, String) onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    final theme = ref.watch(appThemeModeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space16,
      children: [
        Text(context.tr('Preferences'), style: context.text.headlineLarge),
        _CurrencyPanel(base: base, units: units, onChanged: onCurrencyChanged),
        _Panel(
          children: [
            Text(context.tr('Theme'), style: context.text.titleMedium),
            _SetupChoices(
              children: [
                for (final (mode, icon, label) in const [
                  (ThemeMode.system, PhosphorIconsRegular.deviceMobile, 'Auto'),
                  (ThemeMode.light, PhosphorIconsRegular.sun, 'Light'),
                  (ThemeMode.dark, PhosphorIconsRegular.moon, 'Dark'),
                ])
                  ChoiceTile(
                    selected: mode == theme,
                    onTap: () => onChanged(appThemeModeKey, mode.name),
                    child: Column(
                      spacing: AppDimensions.space4,
                      children: [
                        Icon(icon),
                        Text(
                          context.tr(label),
                          style: context.text.labelMedium,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            Text(context.tr('Language'), style: context.text.titleMedium),
            for (final item in AppLanguage.values)
              ChoiceTile(
                selected: item == language,
                onTap: () => onChanged(appLanguageKey, item.name),
                child: Row(
                  spacing: AppDimensions.space8,
                  children: [
                    const SizedBox(width: AppDimensions.space4),
                    Expanded(child: Text(item.label)),
                    if (item == language)
                      const Icon(PhosphorIconsFill.checkCircle),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _SetupChoices extends StatelessWidget {
  const _SetupChoices({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = AppDimensions.space8;
      final cols =
          (constraints.maxWidth / MediaQuery.textScalerOf(context).scale(84))
              .floor()
              .clamp(1, 3);
      final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class _CurrencyPanel extends StatelessWidget {
  const _CurrencyPanel({
    required this.base,
    required this.units,
    required this.onChanged,
  });
  final String base;
  final Iterable<Currency> units;
  final ValueChanged<Currency> onChanged;

  @override
  Widget build(BuildContext context) => _Panel(
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppDimensions.space8,
        children: [
          Text(context.tr('Primary currency'), style: context.text.titleMedium),
          Text(
            context.tr(units.firstWhere((c) => c.code == base).name),
            style: context.text.labelSmall?.copyWith(
              color: context.extra.primaryAction,
            ),
          ),
        ],
      ),

      _SetupChoices(
        children: [
          for (final unit in units)
            ChoiceTile(
              selected: unit.code == base,
              onTap: () => onChanged(unit),
              child: Text(
                '${unit.symbol}  ${unit.code}',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    ],
  );
}

class _WalletList extends StatelessWidget {
  const _WalletList({
    required this.wallets,
    required this.rates,
    this.summary = false,
    this.onRemove,
  });
  final List<Wallet> wallets;
  final RateBook rates;
  final bool summary;
  final ValueChanged<Wallet>? onRemove;

  @override
  Widget build(BuildContext context) {
    final totals = <String, BigInt>{};
    for (final wallet in wallets) {
      totals.update(
        wallet.currency,
        (n) => n + BigInt.from(wallet.initialBalanceMinor),
        ifAbsent: () => BigInt.from(wallet.initialBalanceMinor),
      );
    }
    String money(String code, BigInt value) {
      final unit = rates.currencies[code]!;
      return formatMoneyTotal(value, unit.minorUnit, unit.symbol);
    }

    return _Panel(
      children: [
        if (summary) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppDimensions.space8,
            children: [
              Text(
                context.tr('Total starting balance'),
                style: context.text.labelMedium,
              ),
              Text(
                context.tr(wallets.length == 1 ? '{0} wallet' : '{0} wallets', [
                  wallets.length,
                ]),
                style: context.text.labelMedium?.copyWith(
                  color: context.extra.primaryAction,
                ),
              ),
            ],
          ),
          for (final entry in totals.entries)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: MoneyText(
                money(entry.key, entry.value),
                style: context.text.headlineSmall,
              ),
            ),
          const Divider(height: 1),
        ],
        for (final wallet in wallets)
          Row(
            key: ValueKey(wallet.id),
            spacing: AppDimensions.space8,
            children: [
              WalletIcon(
                type: wallet.type,
                size: AppDimensions.space32 + AppDimensions.space8,
                background: walletColorFromHex(
                  wallet.color,
                )?.withValues(alpha: 0.2),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.name,
                      style: context.text.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(wallet.currency, style: context.text.bodySmall),
                  ],
                ),
              ),
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerRight,
                  fit: BoxFit.scaleDown,
                  child: MoneyText(
                    money(
                      wallet.currency,
                      BigInt.from(wallet.initialBalanceMinor),
                    ),
                    style: context.text.titleSmall,
                  ),
                ),
              ),
              if (onRemove case final remove?)
                IconButton(
                  tooltip: context.tr('Remove {0}', [wallet.name]),
                  color: context.extra.error.foreground,
                  icon: const Icon(PhosphorIconsRegular.trash),
                  onPressed: () => remove(wallet),
                ),
            ],
          ),
      ],
    );
  }
}

class _ReadyStep extends StatelessWidget {
  const _ReadyStep({
    required this.wallets,
    required this.rates,
    required this.onStart,
  });
  final List<Wallet> wallets;
  final RateBook rates;
  final ValueChanged<TxType> onStart;

  @override
  Widget build(BuildContext context) {
    final extra = context.extra;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space16,
      children: [
        Center(
          child: CircleAvatar(
            radius: AppDimensions.space32,
            backgroundColor: extra.success.container,
            child: Icon(
              PhosphorIconsFill.checkCircle,
              size: AppDimensions.space32,
              color: extra.success.onContainer,
            ),
          ),
        ),
        Text(
          context.tr('Your wallets are ready'),
          textAlign: TextAlign.center,
          style: context.text.headlineLarge,
        ),
        Text(
          context.tr('Log your first transaction or explore your dashboard.'),
          textAlign: TextAlign.center,
        ),
        _WalletList(wallets: wallets, rates: rates, summary: true),
        Text(
          context.tr('Quick start a transaction'),
          style: context.text.titleSmall,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppDimensions.space8,
          children: [
            for (final (type, label, pair, icon) in [
              (
                TxType.expense,
                'Expense',
                extra.error,
                PhosphorIconsBold.arrowUpRight,
              ),
              (
                TxType.income,
                'Income',
                extra.success,
                PhosphorIconsBold.arrowDownLeft,
              ),
              if (wallets.length > 1)
                (
                  TxType.transfer,
                  'Transfer',
                  extra.aqua,
                  PhosphorIconsBold.arrowsLeftRight,
                ),
            ])
              Expanded(
                child: RaisedSurface(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppDimensions.space16,
                        horizontal: AppDimensions.space4,
                      ),
                    ),
                    onPressed: () => onStart(type),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AppDimensions.space8,
                      children: [
                        CircleAvatar(
                          backgroundColor: pair.container,
                          foregroundColor: pair.onContainer,
                          child: Icon(icon),
                        ),
                        Text(
                          context.tr(label),
                          textAlign: TextAlign.center,
                          style: context.text.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
