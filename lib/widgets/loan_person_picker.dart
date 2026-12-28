import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/loan_people_provider.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';

class LoanPersonPicker extends ConsumerStatefulWidget {
  const LoanPersonPicker._(this.currentName);

  final String currentName;

  static Future<String?> show(BuildContext context, String currentName) {
    FocusManager.instance.primaryFocus?.unfocus();
    return showPickerSheet<String>(
      context: context,
      builder: (_) => LoanPersonPicker._(currentName),
    );
  }

  @override
  ConsumerState<LoanPersonPicker> createState() => _LoanPersonPickerState();
}

class _LoanPersonPickerState extends ConsumerState<LoanPersonPicker> {
  final _name = TextEditingController();
  final _search = TextEditingController();
  bool _adding = false;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    super.dispose();
  }

  void _startAdding() {
    _name.text = normalizeLoanPerson(widget.currentName);
    setState(() {
      _adding = true;
      _saveFailed = false;
    });
  }

  void _cancelAdding() {
    FocusScope.of(context).unfocus();
    setState(() => _adding = false);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      final name = await saveLoanPerson(
        ref.read(appPreferencesProvider.notifier),
        _name.text,
      );
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, name);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
    }
  }

  Widget _personList(BuildContext context) {
    final people = ref.watch(savedLoanPeopleProvider);
    final query = loanPersonKey(_search.text);
    final matches = query.isEmpty
        ? people
        : people
              .where((person) => loanPersonKey(person).contains(query))
              .toList();
    if (matches.isEmpty) {
      final loading = ref.watch(loanCounterpartiesProvider).isLoading;
      return Padding(
        padding: AppDimensions.formHorizontalPadding.copyWith(
          top: AppDimensions.space16,
          bottom: AppDimensions.space24,
        ),
        child: Center(
          heightFactor: 1,
          child: loading
              ? const CircularProgressIndicator()
              : Text(
                  people.isEmpty
                      ? context.tr('No saved people yet')
                      : context.tr('No matching people'),
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
        ),
      );
    }

    final selectedKey = loanPersonKey(widget.currentName);
    return PickerChoiceList(
      key: ValueKey(query),
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final person = matches[index];
        return PickerChoiceRow(
          key: ValueKey(loanPersonKey(person)),
          leading: const Icon(PhosphorIconsBold.userCircle),
          title: Text(person),
          selected: loanPersonKey(person) == selectedKey,
          onTap: () => Navigator.pop(context, person),
        );
      },
    );
  }

  Widget _personEditor(BuildContext context) => SingleChildScrollView(
    padding: AppDimensions.formHorizontalPadding.copyWith(
      bottom: AppDimensions.space16,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        AppField.text(
          label: context.tr('Name'),
          hint: context.tr('e.g. Raka'),
          controller: _name,
          isRequired: true,
          autofocus: true,
          maxLength: 80,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.words,
        ),
        if (_saveFailed)
          Text(
            context.tr('Could not save this person. Try again.'),
            style: context.text.bodySmall?.copyWith(
              color: context.colors.error,
            ),
          ),
        ActionFooter(
          children: [
            TextButton(
              onPressed: _saving ? null : _cancelAdding,
              child: Text(context.tr('Cancel')),
            ),
            ValueListenableBuilder(
              valueListenable: _name,
              builder: (_, value, _) => FilledButton(
                onPressed: _saving || value.text.trim().isEmpty ? null : _save,
                child: Text(
                  _saving ? context.tr('Saving…') : context.tr('Add'),
                ),
              ),
            ),
          ],
        ),
      ].staggered(dy: 0),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!_adding) {
      return SearchablePickerSheet(
        title: context.tr('Saved people'),
        trailing: PickerSheetAddButton(
          tooltip: context.tr('Add person'),
          onPressed: _startAdding,
        ),
        searchController: _search,
        searchHint: context.tr('Search people'),
        onSearchChanged: (_) => setState(() {}),
        results: _personList(context),
      );
    }
    return PickerSheetBody(
      title: context.tr('Add person'),
      child: _personEditor(context),
    );
  }
}
