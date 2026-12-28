import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/features/page/budget.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/category_emoji_picker.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/pressable.dart';

Map<String, CategoryGlyph> get _expensePresets => {
  tr('Subscriptions'): CategoryGlyph.subscriptions,
  tr('Insurance'): CategoryGlyph.insurance,
  tr('Tolls'): CategoryGlyph.toll,
  tr('Parking'): CategoryGlyph.parking,
  tr('Bank Fees'): CategoryGlyph.fee,
  tr('Fitness'): CategoryGlyph.fitness,
  tr('Charity'): CategoryGlyph.giving,
  tr('Pets'): CategoryGlyph.pets,
  tr('Mobile & Internet'): CategoryGlyph.mobile,
  tr('Public Transport'): CategoryGlyph.publicTransport,
  tr('Rent'): CategoryGlyph.housing,
  tr('Taxes'): CategoryGlyph.tax,
};

Map<String, CategoryGlyph> get _incomePresets => {
  tr('Freelance'): CategoryGlyph.work,
  tr('Gifts'): CategoryGlyph.gift,
  tr('Interest'): CategoryGlyph.savings,
  tr('Rental Income'): CategoryGlyph.housing,
  tr('Refunds'): CategoryGlyph.repayment,
  tr('Cashback'): CategoryGlyph.card,
  tr('Dividends'): CategoryGlyph.investment,
  tr('Commission'): CategoryGlyph.income,
  tr('Sales'): CategoryGlyph.shopping,
};

typedef _CategoryResult = ({CategoryWithIcon category, bool setBudget});

class CategoryPage extends ConsumerStatefulWidget {
  const CategoryPage({
    super.key,
    this.type,
    this.initialName = '',
    this.allowBudget = true,
  });

  static Future<CategoryWithIcon?> open(
    BuildContext context, {
    CategoryType? type,
    String initialName = '',
    bool allowBudget = true,
    Future<void> Function(CategoryWithIcon)? openBudget,
  }) async {
    final result = await Navigator.of(context).push(
      AppRoute.slideUp<_CategoryResult>(
        CategoryPage(
          type: type,
          initialName: initialName,
          allowBudget: allowBudget,
        ),
      ),
    );
    if (context.mounted && result != null && result.setBudget) {
      if (openBudget != null) {
        await openBudget(result.category);
      } else {
        await BudgetPage.open(context, category: result.category);
      }
    }
    return result?.category;
  }

  final bool allowBudget;
  final CategoryType? type;
  final String initialName;

  @override
  ConsumerState<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends ConsumerState<CategoryPage> {
  late final _name = TextEditingController(text: widget.initialName);
  late CategoryType _type = widget.type ?? CategoryType.expense;
  CategoryGlyph? _chosenEmoji;
  bool _setBudget = false;

  Map<String, CategoryGlyph> get _presets => switch (_type) {
    CategoryType.income => _incomePresets,
    CategoryType.expense => _expensePresets,
    _ => const {},
  };

  String get _query => _name.text.trim().toLowerCase();

  CategoryGlyph get _emoji {
    final matching = _presets.entries
        .where((entry) => entry.key.toLowerCase() == _query)
        .firstOrNull;
    return _chosenEmoji ?? matching?.value ?? CategoryGlyph.tag;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _chooseEmoji(Color accent) async {
    final choice = await CategoryEmojiPicker.open(
      context,
      selected: _emoji,
      accent: accent,
    );
    if (mounted && choice != null) setState(() => _chosenEmoji = choice);
  }

  @override
  Widget build(BuildContext context) {
    final existing = ref.watch(categoriesProvider(_type));
    final names = {
      for (final item in existing.value ?? const <CategoryWithIcon>[]) ...[
        item.category.name.toLowerCase(),
        item.category.displayName.toLowerCase(),
      ],
    };
    final canBudget = widget.allowBudget && _type == CategoryType.expense;
    final accent = switch (_type) {
      CategoryType.income => context.extra.success.foreground,
      CategoryType.expense => context.extra.error.foreground,
      _ => context.extra.primaryAction,
    };

    return FormPageScaffold<_CategoryResult>(
      title: switch (widget.type) {
        CategoryType.asset => context.tr('Add Asset Category'),
        CategoryType.income => context.tr('Add Income Category'),
        CategoryType.expense => context.tr('Add Expense Category'),
        _ => context.tr('Add Category'),
      },
      backHeader: true,
      saveLabel: _setBudget && canBudget
          ? context.tr('Continue to budget')
          : context.tr('Save Category'),
      header: widget.type == null
          ? FormTypeTabs(
              labels: {
                CategoryType.expense: context.tr('Expense'),
                CategoryType.income: context.tr('Income'),
              },
              selected: _type,
              onSelected: (type) => setState(() {
                _type = type;
                _setBudget = false;
              }),
            )
          : null,
      listenable: _name,
      isValid: () =>
          _query.isNotEmpty &&
          _name.text.trim().runes.length <= 80 &&
          !names.contains(_query),
      onSave: () async => (
        setBudget: canBudget && _setBudget,
        category: await ref
            .read(categoriesDaoProvider)
            .createUserCategory(name: _name.text, type: _type, glyph: _emoji),
      ),
      optionalActions: canBudget
          ? FormFieldSurface(
              child: Pressable.feedback(
                child: SwitchListTile(
                  contentPadding: AppDimensions.formHorizontalPadding,
                  title: Text(
                    context.tr('Set a budget'),
                    style: context.text.labelMedium,
                  ),
                  value: _setBudget,
                  onChanged: (value) => setState(() => _setBudget = value),
                ),
              ),
            )
          : null,
      body: Reveal(
        dy: 0,
        child: ListenableBuilder(
          listenable: _name,
          builder: (context, _) {
            final duplicate = names.contains(_query);
            final tooLong = _name.text.trim().runes.length > 80;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormFieldHeader(
                  label: context.tr('Category name'),
                  isRequired: true,
                ),
                FormFieldSurface(
                  child: TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    maxLength: 80,
                    decoration: FormFieldSurface.inputDecoration.copyWith(
                      hintText: context.tr('Type a category name'),
                      counterText: '',
                      errorText: duplicate
                          ? context.tr('This category already exists')
                          : tooLong
                          ? context.tr('Use 80 characters or fewer')
                          : null,
                      prefixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            container: true,
                            label: context.tr('Choose category emoji'),
                            button: true,
                            child: Pressable(
                              haptic: true,
                              onTap: () => _chooseEmoji(accent),
                              child: SizedBox.square(
                                dimension: AppDimensions.touchTarget,
                                child: Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: context.colors.surfaceContainer,
                                      shape: BoxShape.circle,
                                    ),
                                    child: SizedBox.square(
                                      dimension: AppDimensions.space32,
                                      child: Center(
                                        child: CategoryEmoji(glyph: _emoji),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: AppDimensions.space24,
                            child: VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: context.colors.outlineVariant,
                            ),
                          ),
                          const SizedBox(width: AppDimensions.space8),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
