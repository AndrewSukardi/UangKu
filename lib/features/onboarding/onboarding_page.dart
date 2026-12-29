import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/features/settings/backup_page.dart';
import 'package:UangKu/core/assets/profile_avatars.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/page/wallet.dart';
import 'package:UangKu/features/settings/settings_page.dart'
    show ThemeSetting, showAvatarPicker;
import 'package:UangKu/features/wallet/wallet_actions.dart'
    show confirmWalletDeletion;
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/choice_tile.dart';
import 'package:UangKu/widgets/currency_rate_field.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/preference_panel.dart';
import 'package:UangKu/widgets/profile_avatar.dart';
import 'package:UangKu/widgets/wallet_icon.dart';

import 'setup_progress.dart';

part 'setup_steps.dart';

class OnboardingGate extends ConsumerWidget {
  const OnboardingGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(setupRequiredProvider)) return child;
    return ref
        .watch(setupProgressProvider)
        .when(
          data: (progress) => progress == null ? child : _SetupPage(progress),
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => ref.invalidate(setupProgressProvider),
                child: Text(context.tr('Could not load setup. Try again.')),
              ),
            ),
          ),
        );
  }
}

class _SetupPage extends ConsumerStatefulWidget {
  const _SetupPage(this.progress);
  final SetupProgress progress;

  @override
  ConsumerState<_SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<_SetupPage> {
  late final _prefs = ref.read(appPreferencesProvider.notifier);
  late final _name = TextEditingController(
    text: ref.read(settingProvider(profileNameKey)),
  );
  late SetupStep _step = widget.progress.step;
  late final _wallets = [...widget.progress.wallets];
  late RateBook _rates = widget.progress.rates;
  late String _base =
      _rates.currencies[ref.read(settingProvider(defaultCurrencyKey))]?.code ??
      'IDR';
  late final _form = widget.progress.restoreWallet(_base);
  late final _rate = TextEditingController(
    text: widget.progress.draft['base'] == _base
        ? widget.progress.draft['rate']
        : '',
  );
  late final _ratePad = DecimalAmountPadController.rate(_rate);
  Currency get _unit => _rates.currencies[_form.currency]!;
  late final _balancePad = MinorAmountPadController(
    _form.initialBalance,
    () => _unit.minorUnit,
    maxDigits: 15,
  );
  late final _limitPad = MinorAmountPadController(
    _form.creditLimit,
    () => _unit.minorUnit,
    maxDigits: 15,
  );
  AmountEntryController get _amountPad =>
      _form.isCredit ? _limitPad : _balancePad;
  AmountEntryController get _pad => _ratePad.isOpen ? _ratePad : _amountPad;
  late final _changes = Listenable.merge([
    _form,
    _form.nameController,
    _form.initialBalance,
    _form.statementDayController,
    _form.dueDayController,
    _rate,
  ]);
  bool _busy = false;
  bool _resetting = false;
  final _walletFormKey = GlobalKey<FormState>();
  String? _lastDraft;
  bool get _needsRate => _form.currency != _base;
  ManualRate? get _savedRate => _rates.rate(_form.currency, _base);
  bool get _canAdd =>
      _form.isValid &&
      (!_needsRate ||
          (_rate.text.isEmpty
              ? _savedRate != null
              : ManualRate.parse(_rate.text) != null));
  bool get _hasWalletDraft =>
      _form.name.isNotEmpty ||
      _form.selectedBank.value != null ||
      _form.initialBalance.value != 0 ||
      _form.creditLimit.value != 0 ||
      _form.statementDayController.text.isNotEmpty ||
      _form.dueDayController.text.isNotEmpty ||
      _rate.text.isNotEmpty ||
      !_form.isCash ||
      _form.currency != _base ||
      !_form.isDefaultColor;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_onDraftChanged);
  }

  @override
  void dispose() {
    _changes.removeListener(_onDraftChanged);
    _name.dispose();
    _balancePad.dispose();
    _limitPad.dispose();
    _ratePad.dispose();
    _rate.dispose();
    _form.dispose();
    super.dispose();
  }

  void _report(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Could not save: {0}', [localizedError(error)]),
        ),
      ),
    );
  }

  void _store(String key, String value) {
    unawaited(_prefs.set(key, value).catchError(_report));
  }

  String _snapshot(SetupStep step) =>
      SetupProgress.encode(step, _wallets.length, _form, _base, _rate.text);

  void _onDraftChanged() {
    if (_resetting || _busy) return;
    final value = _snapshot(_step);
    if (_lastDraft == value) return;
    _lastDraft = value;
    _store(setupKey, value);
    setState(() {});
  }

  void _changeCurrency(Currency next) {
    if (_form.currency == next.code) return;
    final old = _unit.minorUnit;
    _pad.done();
    _resetting = true;
    _rate.clear();
    _form.setCurrency(next.code);
    for (final amount in [_form.initialBalance, _form.creditLimit]) {
      amount.value = rescaleMinorAmount(
        amount.value,
        old,
        next.minorUnit,
        999999999999999,
      );
    }
    _balancePad.refresh();
    _limitPad.refresh();
    _resetting = false;
    _onDraftChanged();
  }

  void _chooseBase(Currency unit) {
    if (unit.code == _base) return;
    final followsBase = _form.currency == _base;
    _base = unit.code;
    _store(defaultCurrencyKey, _base);
    if (followsBase) {
      _changeCurrency(unit);
    } else {
      _rate.clear();
      _onDraftChanged();
    }
    setState(() {});
  }

  void _clearForm() {
    _resetting = true;
    _form.setTakenNames(_wallets.map((w) => w.name));
    _form.setKind(WalletKind.cash);
    _form.setColor(null);
    _form.setCurrency(_base);
    _form.nameController.clear();
    _form.statementDayController.clear();
    _form.dueDayController.clear();
    _balancePad.clear();
    _limitPad.clear();
    _rate.clear();
    // Clearing controllers counts as interaction. Keep the form mounted
    // and hide validation until the next wallet is edited.
    _walletFormKey.currentState?.clearError();
    _resetting = false;
    _onDraftChanged();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    _pad.done();
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _report(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveStep(SetupStep step) async {
    final value = _snapshot(step);
    await _prefs.set(setupKey, value);
    if (!mounted) return;
    _lastDraft = value;
    setState(() => _step = step);
  }

  Future<void> _addWallet() async {
    final db = ref.read(appDatabaseProvider);
    final id = await _form.create(db, base: _base, rate: _rate.text);
    final wallet = await db.walletsDao.getWallet(id);
    if (!mounted) return;
    setState(() {
      _wallets.add(wallet!);
      _clearForm();
    });
    _rates = await db.loadRates();
  }

  void _removeWallet(Wallet wallet) => _run(() async {
    if (!await confirmWalletDeletion(context, wallet.name) || !mounted) return;
    await ref.read(walletsDaoProvider).deleteWallet(wallet.id);
    if (!mounted) return;
    _wallets.removeWhere((item) => item.id == wallet.id);
    _form.setTakenNames(_wallets.map((item) => item.name));
    await _saveStep(SetupStep.wallets);
  });

  void _next() => _run(() async {
    if (_step == SetupStep.profile) {
      await _prefs.set(profileNameKey, _name.text.trim());
    } else if (_step == SetupStep.currency) {
      await _prefs.set(defaultCurrencyKey, _base);
    } else if (_step == SetupStep.wallets) {
      if (_canAdd) {
        await _addWallet();
      } else if (_hasWalletDraft) {
        if (!await _confirmDiscardWallet() || !mounted) return;
        _clearForm();
      }
    }
    if (mounted) await _saveStep(SetupStep.values[_step.index + 1]);
  });

  Future<bool> _confirmDiscardWallet() async {
    final proceed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (context) => AlertDialog(
        title: Text(context.tr('Unsaved wallet changes')),
        content: Text(
          context.tr(
            'Discard this unfinished wallet and continue with the wallets in your list?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Keep editing')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Proceed')),
          ),
        ],
      ),
    );
    return proceed ?? false;
  }

  void _back() {
    if (_pad.isOpen) {
      _pad.done();
    } else if (_step != SetupStep.welcome) {
      _run(() => _saveStep(SetupStep.values[_step.index - 1]));
    }
  }

  void _finish([TxType? type]) => _run(() async {
    await _prefs.set(setupKey, setupComplete);
    if (mounted && type != null) {
      unawaited(TransactionPage.open(context, type: type));
    }
  });

  @override
  Widget build(BuildContext context) {
    final ready = _step == SetupStep.ready;
    final count = _wallets.length + (_canAdd ? 1 : 0);
    final content = switch (_step) {
      SetupStep.welcome => _WelcomeStep(onStart: _next),
      SetupStep.profile => _ProfileStep(name: _name, onChanged: _store),
      SetupStep.currency => _PreferencesStep(
        base: _base,
        units: _rates.currencies.values,
        onCurrencyChanged: _chooseBase,
        onChanged: _store,
      ),
      SetupStep.wallets => _walletStep(),
      SetupStep.ready => _ReadyStep(
        wallets: _wallets,
        rates: _rates,
        onStart: _finish,
      ),
    };

    return ListenableBuilder(
      listenable: Listenable.merge([_name, _balancePad, _limitPad, _ratePad]),
      builder: (context, _) {
        final pad = _pad;
        final keyboard = NumberPad.docked(
          context,
          pad,
          enableCalculator: false,
          zeroShortcut: pad == _ratePad
              ? _rates.currencies[_base]?.zeroShortcut
              : _unit.zeroShortcut,
        );
        final inset = NumberPadDock.keyboardInsetOf(context);
        final body = _step == SetupStep.welcome
            ? content
            : Column(
                children: [
                  if (!ready) _SetupHeader(step: _step.index),
                  Expanded(child: _scrollable(content, pad)),
                  if (keyboard == null && inset == 0) _actions(count),
                  // During keyboard handoff the two panels share the same space.
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: inset),
                    child: NumberPadDock(
                      keyboardInset: inset,
                      child: keyboard == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.all(
                                AppDimensions.space8,
                              ),
                              child: keyboard,
                            ),
                    ),
                  ),
                ],
              );
        return PopScope(
          canPop: !_busy && _step == SetupStep.welcome,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _back();
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: SafeArea(
              maintainBottomViewPadding: true,
              child: AbsorbPointer(
                absorbing: _busy,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: body,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _scrollable(Widget content, AmountEntryController pad) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          if (pad.isOpen) pad.ensureFieldVisible();
          return false;
        },
        child: NotificationListener<ScrollStartNotification>(
          onNotification: (n) {
            if (n.dragDetails != null) pad.done();
            return false;
          },
          child: SingleChildScrollView(
            key: ValueKey(_step),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: AppDimensions.formHorizontalPadding.copyWith(
              top: AppDimensions.space24,
              bottom: AppDimensions.space24,
            ),
            child: content,
          ),
        ),
      );

  Widget _actions(int count) => Padding(
    padding: AppDimensions.formHorizontalPadding.copyWith(
      top: AppDimensions.space8,
      bottom: AppDimensions.space16,
    ),
    child: _StepActions(
      onBack: _step == SetupStep.ready ? null : _back,
      onNext: switch (_step) {
        SetupStep.profile when _name.text.trim().isEmpty => null,
        SetupStep.wallets when count == 0 => null,
        SetupStep.ready => _finish,
        _ => _next,
      },
      label: switch (_step) {
        SetupStep.currency => context.tr('Set up your wallets'),
        SetupStep.wallets when count == 1 => context.tr(
          'Continue with 1 wallet',
        ),
        SetupStep.wallets when count > 1 => context.tr(
          'Continue with {0} wallets',
          [count],
        ),
        SetupStep.ready => context.tr('Go to home screen'),
        _ => context.tr('Continue'),
      },
    ),
  );

  Widget _walletStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppDimensions.space16,
    children: [
      const _Intro(
        'Set up your wallets',
        'Start with one wallet or add several before your first transaction.',
      ),
      _Panel(
        children: [
          Form(
            key: _walletFormKey,
            child: WalletDetailsView(
              formData: _form,
              setup: true,
              amountPad: _amountPad,
              currency: _unit,
              currencies: _rates.currencies.values.toList(),
              banksFor: ref.read(banksDaoProvider).watchBanks,
              onCurrencySelected: _changeCurrency,
              showInitialBalance: true,
              rateField: _needsRate
                  ? CurrencyRateField(
                      key: ValueKey(_form.currency),
                      source: _form.currency,
                      base: _base,
                      pad: _ratePad,
                      saved: _savedRate,
                      allowSaved: true,
                    )
                  : null,
            ),
          ),
          _walletActions(),
        ],
      ),
      if (_wallets.isNotEmpty) ...[
        Text(context.tr('Your wallets'), style: context.text.titleMedium),
        _WalletList(wallets: _wallets, rates: _rates, onRemove: _removeWallet),
      ],
    ],
  );

  Widget _walletActions() {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: AppDimensions.space16,
          vertical: AppDimensions.space8,
        ),
      ),
      textStyle: WidgetStatePropertyAll(context.text.labelMedium),
    );
    final clear = OutlinedButton(
      onPressed: _hasWalletDraft ? _clearForm : null,
      style: style.copyWith(
        side: WidgetStatePropertyAll(
          BorderSide(color: context.colors.outlineVariant),
        ),
      ),
      child: Text(context.tr('Clear')),
    );
    final add = ElevatedButton.icon(
      onPressed: !_canAdd
          ? null
          : () => _run(() async {
              await _addWallet();
              if (mounted) await _saveStep(SetupStep.wallets);
            }),
      style: style.copyWith(elevation: const WidgetStatePropertyAll(0)),
      icon: const Icon(
        PhosphorIconsBold.plusCircle,
        size: AppDimensions.space16,
      ),
      label: Text(
        context.tr('Add wallet to list'),
        textAlign: TextAlign.center,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(240)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppDimensions.space8,
            children: [clear, add],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              clear,
              Expanded(child: add),
            ],
          ),
        );
      },
    );
  }
}
