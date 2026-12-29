import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';

// Archived categories can still have transactions in the selected period.
final filterCategoriesProvider = StreamProvider.autoDispose(
  (ref) => ref
      .watch(categoriesDaoProvider)
      .watchCategoriesWithIcon(includeArchived: true)
      .map(FilterCategories.new),
);

class FilterCategories {
  FilterCategories(List<CategoryWithIcon> items)
    : byId = {
        for (final item in items)
          if (item.category.type == CategoryType.expense ||
              item.category.type == CategoryType.income)
            item.category.id: item,
      };

  final Map<int, CategoryWithIcon> byId;

  Iterable<int> ancestors(int id) sync* {
    final seen = {id};
    var parent = byId[id]?.category.parentId;
    while (parent != null && seen.add(parent)) {
      yield parent;
      parent = byId[parent]?.category.parentId;
    }
  }

  Set<int> matching(Set<int> ids) => ids.isEmpty
      ? const {}
      : {
          ...ids,
          for (final id in byId.keys)
            if (ancestors(id).any(ids.contains)) id,
        };

  Set<int> toggle(Set<int> ids, int id) {
    final result = {...ids};
    if (result.remove(id)) return result;
    // Choosing a child narrows its branch. Choosing the parent broadens it.
    result.removeAll(ancestors(id));
    result.removeWhere((other) => ancestors(other).contains(id));
    return result..add(id);
  }

  Iterable<CategoryWithIcon> _roots(CategoryType type) => byId.values.where(
    (item) =>
        item.category.type == type &&
        item.category.parentId == null &&
        !item.category.isArchived,
  );

  List<Widget> pills(
    BuildContext context,
    Set<int> selected,
    ValueChanged<Set<int>> onChanged,
  ) {
    final visible = {
      ..._roots(CategoryType.expense).take(3),
      ..._roots(CategoryType.income).take(2),
      for (final id in selected) ?byId[id],
    };
    return [
      FilterPill(
        label: context.tr('All categories'),
        selected: selected.isEmpty,
        onPressed: () => onChanged({}),
      ),
      for (final item in visible)
        FilterPill(
          label: item.category.displayName,
          icon: CategorySymbol(item: item, size: AppDimensions.space16),
          selected: selected.contains(item.category.id),
          onPressed: () => onChanged(toggle(selected, item.category.id)),
        ),
      if (byId.length > visible.length)
        FilterPill(
          label: context.tr('Choose categories'),
          selected: false,
          icon: const Icon(
            PhosphorIconsRegular.magnifyingGlass,
            size: AppDimensions.space16,
          ),
          onPressed: () async {
            final result = await _choose(context, selected);
            if (context.mounted && result != null) onChanged(result);
          },
        ),
    ];
  }

  Future<Set<int>?> _choose(BuildContext context, Set<int> selected) {
    var draft = selected;
    var query = '';
    final parents = {for (final item in byId.values) ?item.category.parentId};
    String detail(Category category) => [
      context.tr(category.type == CategoryType.income ? 'Income' : 'Expense'),
      if (byId[category.parentId] case final parent?)
        parent.category.displayName,
      if (parents.contains(category.id)) context.tr('Includes subcategories'),
      if (category.isArchived) context.tr('Archived'),
    ].join(' · ');
    return showPickerSheet<Set<int>>(
      context: context,
      compactMaxFraction: .9,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final items = byId.values.where((item) {
            final category = item.category;
            return query.isEmpty ||
                category.displayName.toLowerCase().contains(query) ||
                ancestors(category.id).any(
                  (id) =>
                      byId[id]?.category.displayName.toLowerCase().contains(
                        query,
                      ) ??
                      false,
                );
          }).toList();
          return SearchablePickerSheet(
            title: context.tr('Choose categories'),
            searchHint: context.tr('Search categories'),
            onSearchChanged: (text) =>
                update(() => query = text.trim().toLowerCase()),
            footer: PickerApplyFooter(
              onApply: () => Navigator.pop(context, draft),
            ),
            results: items.isEmpty
                ? PickerEmptyState(context.tr('No matching categories'))
                : PickerChoiceList(
                    hasFooter: true,
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final item = items[i];
                      final category = item.category;
                      return PickerChoiceRow(
                        key: ValueKey(category.id),
                        leading: CategorySymbol(item: item),
                        title: Text(category.displayName),
                        detail: Text(detail(category)),
                        selected: draft.contains(category.id),
                        multiSelect: true,
                        onTap: () =>
                            update(() => draft = toggle(draft, category.id)),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}
