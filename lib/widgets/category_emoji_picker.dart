import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/widgets/reveal.dart';

class CategoryEmojiPicker extends StatefulWidget {
  const CategoryEmojiPicker._({required this.selected, required this.accent});

  final CategoryGlyph selected;
  final Color accent;

  static Future<CategoryGlyph?> open(
    BuildContext context, {
    required CategoryGlyph selected,
    required Color accent,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    return showPickerSheet<CategoryGlyph>(
      context: context,
      builder: (_) => CategoryEmojiPicker._(selected: selected, accent: accent),
    );
  }

  @override
  State<CategoryEmojiPicker> createState() => _CategoryEmojiPickerState();
}

class _CategoryEmojiPickerState extends State<CategoryEmojiPicker> {
  static const _sectionIcons = {
    EmojiSection.finance: PhosphorIconsRegular.wallet,
    EmojiSection.food: PhosphorIconsRegular.coffee,
    EmojiSection.transport: PhosphorIconsRegular.car,
    EmojiSection.entertainment: PhosphorIconsRegular.filmSlate,
    EmojiSection.shopping: PhosphorIconsRegular.shoppingBag,
    EmojiSection.debt: PhosphorIconsRegular.handshake,
    EmojiSection.targets: PhosphorIconsRegular.target,
    EmojiSection.travel: PhosphorIconsRegular.airplaneTilt,
    EmojiSection.nature: PhosphorIconsRegular.pawPrint,
    EmojiSection.activities: PhosphorIconsRegular.soccerBall,
    EmojiSection.objects: PhosphorIconsRegular.lightbulb,
    EmojiSection.symbols: PhosphorIconsRegular.hash,
  };

  final _search = TextEditingController();
  EmojiSection? _section;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const grid = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: AppDimensions.touchTarget + AppDimensions.space8,
      mainAxisExtent: AppDimensions.touchTarget,
      crossAxisSpacing: AppDimensions.space8,
      mainAxisSpacing: AppDimensions.space8,
    );
    final query = _search.text.trim();
    final sections = <EmojiSection, List<CategoryGlyph>>{};
    for (final glyph in CategoryGlyph.values) {
      final section = glyph.section;
      if (_sectionIcons.containsKey(section) &&
          (_section == null || _section == section) &&
          (query.isEmpty || glyph.matches(query))) {
        (sections[section] ??= []).add(glyph);
      }
    }

    return SearchablePickerSheet(
      title: context.tr('Choose an emoji'),
      tabs: CategoryPickerTabs(
        allLabel: context.tr('All emoji'),
        groups: [
          for (final MapEntry(key: section, value: icon)
              in _sectionIcons.entries)
            (label: section.label, icon: icon),
        ],
        onSelected: (index) => setState(
          () => _section = index == 0
              ? null
              : _sectionIcons.keys.elementAt(index - 1),
        ),
      ),
      searchController: _search,
      searchHint: context.tr('Search emoji / Cari emoji'),
      onSearchChanged: (_) => setState(() {}),
      results: sections.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDimensions.space24,
              ),
              child: Center(
                heightFactor: 1,
                child: Text(
                  context.tr('No matching emoji'),
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            )
          : CustomScrollView(
              key: ValueKey((_section, query)),
              primary: false,
              shrinkWrap: true,
              slivers: [
                for (final section in _sectionIcons.keys)
                  if (sections[section] case final choices?) ...[
                    SliverToBoxAdapter(
                      child: Reveal(
                        child: Padding(
                          padding: AppDimensions.formHorizontalPadding.copyWith(
                            top: AppDimensions.space16,
                            bottom: AppDimensions.space8,
                          ),
                          child: Semantics(
                            header: true,
                            child: Text(
                              section.label,
                              style: context.text.labelLarge,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: AppDimensions.formHorizontalPadding,
                      sliver: SliverGrid.builder(
                        gridDelegate: grid,
                        itemCount: choices.length,
                        itemBuilder: revealItems((context, index) {
                          final choice = choices[index];
                          return _EmojiTile(
                            glyph: choice,
                            selected: choice == widget.selected,
                            accent: widget.accent,
                            onTap: () => Navigator.pop(context, choice),
                          );
                        }, dy: 0),
                      ),
                    ),
                  ],
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppDimensions.space16),
                ),
              ],
            ),
    );
  }
}

class _EmojiTile extends StatelessWidget {
  const _EmojiTile({
    required this.glyph,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final CategoryGlyph glyph;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.tr(glyph.label),
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: context.tr(glyph.label),
        selected: selected,
        child: Pressable(
          haptic: true,
          pressedScale: .9,
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: AppDimensions.controlRadius,
              color: selected ? accent.withValues(alpha: 0.12) : null,
              border: selected ? Border.all(color: accent) : null,
            ),
            child: Center(
              child: CategoryEmoji(glyph: glyph, size: AppDimensions.space24),
            ),
          ),
        ),
      ),
    );
  }
}
