import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/pressable.dart';

final NumberFormat _rp = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

Future<void> showBookmarkSheet(BuildContext context, TransactionFormData form) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showPickerSheet<void>(
    context: context,
    builder: (_) => _BookmarkSheet(form: form),
  );
}

class _BookmarkSheet extends ConsumerStatefulWidget {
  final TransactionFormData form;
  const _BookmarkSheet({required this.form});

  @override
  ConsumerState<_BookmarkSheet> createState() => _BookmarkSheetState();
}

class _BookmarkSheetState extends ConsumerState<_BookmarkSheet> {
  String _query = '';

  TransactionFormData get _form => widget.form;

  String get _typeLabel => switch (_form.type) {
    TxType.expense => tr('Expense'),
    TxType.income => tr('Income'),
    TxType.transfer => tr('Transfer'),
  };

  WalletBalance? _wallet(int? id) {
    final wallets =
        ref.read(walletBalancesProvider).value ?? const <WalletBalance>[];
    for (final w in wallets) {
      if (w.walletId == id) return w;
    }
    return null;
  }

  void _apply(TxBookmark b) {
    final from = _wallet(b.walletId);
    if (from == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('The wallet of this bookmark is gone.'))),
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    _form.applyBookmark(b, from: from, to: _wallet(b.toWalletId));
    HapticFeedback.selectionClick();
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr('Filled from "{0}". Date set to now.', [b.name])),
        ),
      );
  }

  Future<void> _rename(TxBookmark b) async {
    final ctrl = TextEditingController(text: b.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Rename bookmark')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormFieldHeader(label: ctx.tr('Name'), isRequired: true),
            FormFieldSurface(
              child: TextField(
                controller: ctrl,
                autofocus: true,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: FormFieldSurface.inputDecoration.copyWith(
                  hintText: ctx.tr('e.g. {0}', [ctx.tr('Groceries')]),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.trim().isNotEmpty) {
      await ref.read(transactionsDaoProvider).renameBookmark(b.id, name);
    }
  }

  Future<void> _onMenu(String action, TxBookmark b) async {
    final dao = ref.read(transactionsDaoProvider);
    switch (action) {
      case 'add':
        final saved = await runWalletAction(
          context,
          dao.attachedDatabase,
          {b.walletId},
          () async {
            await dao.addFromBookmark(b.id);
          },
        );
        if (!saved) return;
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(tr('Added "{0}"', [b.name]))));
      case 'rename':
        await _rename(b);
      case 'delete':
        await dao.deleteBookmark(b.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(bookmarksProvider).value ?? const <TxBookmark>[];
    final items = all.where((b) => b.type == _form.type).toList();
    final hasData = items.isNotEmpty;
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? items
        : items.where((b) => b.name.toLowerCase().contains(q)).toList();

    return SearchablePickerSheet(
      title: context.tr('{0} bookmarks', [_typeLabel]),
      showSearch: hasData,
      searchHint: context.tr('Search bookmarks'),
      onSearchChanged: (v) => setState(() => _query = v),
      results: filtered.isEmpty
          ? PickerEmptyState(
              hasData
                  ? context.tr('No results')
                  : context.tr(
                      'No {0} bookmarks yet.\nTap the bookmark button after saving a transaction.',
                      [_typeLabel.toLowerCase()],
                    ),
            )
          : PickerChoiceList(
              itemCount: filtered.length,
              itemBuilder: (context, i) {
                final b = filtered[i];
                final from = _wallet(b.walletId);
                final to = _wallet(b.toWalletId);
                final sub = b.type == TxType.transfer
                    ? '${from?.name ?? '?'} → ${to?.name ?? '?'}'
                    : (from?.name ?? context.tr('Wallet removed'));
                return _BookmarkTile(
                  key: ValueKey(b.id),
                  bookmark: b,
                  subtitle: sub,
                  onTap: () => _apply(b),
                  onMenu: (a) => _onMenu(a, b),
                );
              },
            ),
    );
  }
}

class _BookmarkTile extends StatelessWidget {
  final TxBookmark bookmark;
  final String subtitle;
  final VoidCallback onTap;
  final ValueChanged<String> onMenu;

  const _BookmarkTile({
    super.key,
    required this.bookmark,
    required this.subtitle,
    required this.onTap,
    required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final gray = context.colors.onSurfaceVariant;
    final accent = switch (bookmark.type) {
      TxType.expense => context.extra.error,
      TxType.income => context.extra.success,
      TxType.transfer => context.extra.info,
    };
    final isInstallment = bookmark.installmentJson != null;

    return PickerChoiceRow(
      leading: Icon(
        PhosphorIconsFill.bookmarkSimple,
        color: accent.onContainer,
      ),
      title: Text(bookmark.name),
      detail: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          MoneyText(
            '${_rp.format(bookmark.amountMinor)}'
            '${isInstallment ? context.tr(' · Installment') : ''}',
            symbol: 'Rp',
            style: context.text.bodySmall?.copyWith(color: gray),
          ),
          Text(subtitle),
        ],
      ),
      onTap: onTap,
      trailing: PopupMenuButton<String>(
        icon: Icon(PhosphorIconsBold.dotsThreeVertical, color: gray),
        onSelected: onMenu,
        itemBuilder: (_) => [
          if (!isInstallment)
            PopupMenuItem(
              value: 'add',
              child: Pressable.feedback(child: Text(context.tr('Add now'))),
            ),
          PopupMenuItem(
            value: 'rename',
            child: Pressable.feedback(child: Text(context.tr('Rename'))),
          ),
          PopupMenuItem(
            value: 'delete',
            child: Pressable.feedback(child: Text(context.tr('Delete'))),
          ),
        ],
      ),
    );
  }
}
