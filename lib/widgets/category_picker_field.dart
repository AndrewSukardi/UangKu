import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/features/page/category.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';

// Tile geometry. The branch line is derived from these, so change them here only.
const double _lineStroke = 2; // line thickness
const double _lineTopInset =
    4; // space between the parent tile and where the line starts
const double _lineEndInset =
    4; // space between the line's end and the child tile
const double _curveRadius = 10; // roundness of the elbow
const double _tileHeight = PickerChoiceRow.minHeight;
const double _lineX = PickerChoiceRow.inset + PickerChoiceRow.iconDiameter / 2;
const double _branchLength = AppDimensions.space16;
const double _gutter = _lineX + _branchLength; // indent per level
const double _gap = AppDimensions.space8; // space between sibling tiles

class CategoryPickerField extends StatelessWidget {
  final List<CategoryWithIcon> items;
  final int? selectedId;
  final ValueChanged<CategoryWithIcon?> onSelected;
  final CategoryType type;
  final bool allowOverall;
  final bool allowBudget;
  final String? noCategoryLabel;
  final String label;
  final bool isRequired;

  const CategoryPickerField({
    super.key,
    required this.items,
    required this.type,
    this.allowOverall = false,
    this.allowBudget = true,
    this.noCategoryLabel,
    required this.selectedId,
    required this.onSelected,
    this.label = 'Category',
    this.isRequired = false,
  });

  CategoryWithIcon? get _selected {
    for (final i in items) {
      if (i.category.id == selectedId) return i;
    }
    return null;
  }

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showPickerSheet<({CategoryWithIcon? category})>(
      context: context,
      builder: (_) => _CategoryPickerSheet(
        items: items,
        selectedId: selectedId,
        type: type,
        allowOverall: allowOverall,
        allowBudget: allowBudget && !allowOverall,
        noCategoryLabel: allowOverall
            ? context.tr('All expenses')
            : noCategoryLabel,
      ),
    );
    if (context.mounted && picked != null) onSelected(picked.category);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final name =
        selected?.category.displayName ??
        (selectedId != null
            ? context.tr('Category unavailable')
            : allowOverall
            ? context.tr('All expenses')
            : noCategoryLabel ?? context.tr('Choose a category'));
    return FormPickerField(
      label: context.tr(label),
      isRequired: isRequired,
      value: name,
      leading: selected == null
          ? const Icon(PhosphorIconsBold.tag, size: AppDimensions.iconSize)
          : CategorySymbol(item: selected),
      onPressed: () => _open(context),
    );
  }
}

class _CategoryPickerSheet extends StatefulWidget {
  final List<CategoryWithIcon> items;
  final int? selectedId;
  final CategoryType type;
  final bool allowOverall;
  final bool allowBudget;
  final String? noCategoryLabel;

  const _CategoryPickerSheet({
    required this.items,
    required this.type,
    required this.selectedId,
    required this.allowOverall,
    required this.allowBudget,
    required this.noCategoryLabel,
  });

  @override
  State<_CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _Node {
  _Node(this.item);
  final CategoryWithIcon item;
  final List<_Node> children = [];
  int get id => item.category.id;
  late final glyph = CategoryGlyph.resolve(item.icon?.value);
}

class _CategoryPickerSheetState extends State<_CategoryPickerSheet> {
  AppColorPair? get _selectionColors => switch (widget.type) {
    CategoryType.expense => context.extra.error,
    CategoryType.income => context.extra.success,
    CategoryType.asset || CategoryType.other => null,
  };

  static const _groupIcons = {
    CategoryGroup.everyday: PhosphorIconsRegular.shoppingCart,
    CategoryGroup.shopping: PhosphorIconsRegular.shoppingBag,
    CategoryGroup.home: PhosphorIconsRegular.house,
    CategoryGroup.health: PhosphorIconsRegular.heartbeat,
    CategoryGroup.leisure: PhosphorIconsRegular.airplaneTilt,
    CategoryGroup.finance: PhosphorIconsRegular.wallet,
    CategoryGroup.other: PhosphorIconsRegular.dotsThreeCircle,
  };

  final _search = TextEditingController();
  CategoryGroup? _group;
  final _roots = <_Node>[];
  final _parentOf = <int, int>{};
  final _open = <int>{}; // opened by the user (or by the selected category)
  final _forceClosed =
      <int>{}; // closed by the user while a search auto-opened it

  @override
  void initState() {
    super.initState();
    final nodes = {for (final i in widget.items) i.category.id: _Node(i)};
    for (final n in nodes.values) {
      final p = n.item.category.parentId;
      if (p != null && nodes.containsKey(p)) {
        nodes[p]!.children.add(n);
        _parentOf[n.id] = p;
      } else {
        _roots.add(n);
      }
    }
    // Open the ancestors of the selected category.
    var id = widget.selectedId;
    while (id != null && _parentOf.containsKey(id)) {
      id = _parentOf[id];
      _open.add(id!);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ── search helpers ──
  String get _q => _search.text.trim().toLowerCase();
  bool _self(_Node n) =>
      n.item.category.displayName.toLowerCase().contains(_q) ||
      n.glyph.matches(_q);
  bool _desc(_Node n) => n.children.any((c) => _self(c) || _desc(c));
  bool _visible(_Node n) => _q.isEmpty || _self(n) || _desc(n);

  bool _expanded(_Node n) {
    if (n.children.isEmpty || _forceClosed.contains(n.id)) return false;
    return _open.contains(n.id) || (_q.isNotEmpty && _desc(n));
  }

  List<_Node> _kids(_Node n) {
    if (_q.isEmpty) return n.children;
    if (_desc(n)) {
      return n.children.where(_visible).toList(); // matching branches only
    }
    return n.children; // opened by hand, nothing matches inside
  }

  void _toggle(_Node n) => setState(() {
    if (_expanded(n)) {
      _open.remove(n.id);
      _forceClosed.add(n.id);
    } else {
      _forceClosed.remove(n.id);
      _open.add(n.id);
    }
  });

  Widget _nodeView(_Node n) {
    final expanded = _expanded(n);
    final kids = expanded ? _kids(n) : const <_Node>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CategoryTile(
          item: n.item,
          selectionColors: _selectionColors,
          selected: n.id == widget.selectedId,
          hasChildren: n.children.isNotEmpty,
          expanded: expanded,
          onToggle: () => _toggle(n),
          onTap: () => Navigator.pop(context, (category: n.item)),
        ),
        AnimatedSize(
          duration: AppMotion.fastFor(context),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var k = 0; k < kids.length; k++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: _gutter,
                        child: CustomPaint(
                          painter: _BranchPainter(
                            isFirst: k == 0,
                            isLast: k == kids.length - 1,
                            color: context.colors.outlineVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(
                            top: _gap,
                          ), // same gap as parent to parent
                          child: _nodeView(kids[k]),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  CategoryWithIcon? get _exactMatch => widget.items
      .where((item) => item.category.displayName.toLowerCase() == _q)
      .firstOrNull;

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    final typed = _search.text.trim();
    final category = await CategoryPage.open(
      context,
      type: widget.type,
      allowBudget: widget.allowBudget,
      initialName: typed.runes.length <= 80 && _exactMatch == null ? typed : '',
    );
    if (mounted && category != null) {
      Navigator.pop(context, (category: category));
    }
  }

  void _submit(String value) {
    final match = _exactMatch;
    if (match != null) {
      Navigator.pop(context, (category: match));
    } else if (value.trim().isNotEmpty && value.trim().runes.length <= 80) {
      _create();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rootGroups = _roots.map((node) => node.glyph.group).toSet();
    final groups = CategoryGroup.values.where(rootGroups.contains).toList();
    final roots = _roots
        .where(
          (node) =>
              (_group == null || node.glyph.group == _group) && _visible(node),
        )
        .toList();
    final typed = _search.text.trim();

    return SearchablePickerSheet(
      title: context.tr('Categories'),
      trailing: PickerSheetAddButton(
        tooltip: context.tr('Add category'),
        onPressed: _create,
      ),
      tabs: groups.isEmpty
          ? null
          : CategoryPickerTabs(
              allLabel: context.tr('All categories'),
              loopOnOverflow: true,
              groups: [
                for (final group in groups)
                  (label: group.label, icon: _groupIcons[group]!),
              ],
              onSelected: (index) => setState(
                () => _group = index == 0 ? null : groups[index - 1],
              ),
            ),
      searchController: _search,
      searchHint: context.tr('Search categories'),
      onSearchChanged: (_) => setState(_forceClosed.clear),
      onSearchSubmitted: _submit,
      results: ListView(
        key: ValueKey((_group, _q)),
        primary: false,
        shrinkWrap: true,
        padding: AppDimensions.formHorizontalPadding.copyWith(
          top: AppDimensions.space8,
          bottom: AppDimensions.space24,
        ),
        children: [
          if (_group == null && typed.isEmpty)
            if (widget.noCategoryLabel case final label?)
              Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: PickerChoiceRow(
                  leading: Icon(
                    widget.allowOverall
                        ? PhosphorIconsRegular.chartPieSlice
                        : PhosphorIconsRegular.tag,
                  ),
                  title: Text(label),
                  selected: widget.selectedId == null,
                  selectionColors: _selectionColors,
                  onTap: () => Navigator.pop(context, (
                    category: null as CategoryWithIcon?,
                  )),
                ),
              ),
          if (roots.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDimensions.space24,
              ),
              child: Center(
                child: Text(
                  typed.isEmpty
                      ? context.tr('No categories yet')
                      : context.tr('No matching categories'),
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          for (final root in roots)
            Padding(
              padding: const EdgeInsets.only(bottom: _gap),
              child: _nodeView(root),
            ),
        ].staggered(),
      ),
    );
  }
}

/// Thread line: runs down from the parent's icon and curves into each child tile.
class _BranchPainter extends CustomPainter {
  final bool isFirst, isLast;
  final Color color;
  _BranchPainter({
    required this.isFirst,
    required this.isLast,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const mid = _gap + _tileHeight / 2; // center of the child's own tile
    const startY = 0.0;
    final top = isFirst
        ? _lineTopInset
        : startY; // small gap under the parent tile
    final endX = size.width - _lineEndInset; // small gap before the child tile

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _lineStroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    if (isLast) {
      path
        ..moveTo(_lineX, top)
        ..lineTo(_lineX, mid - _curveRadius);
    } else {
      path
        ..moveTo(_lineX, top)
        ..lineTo(_lineX, size.height) // continues to the next sibling
        ..moveTo(_lineX, mid - _curveRadius);
    }
    path
      ..quadraticBezierTo(_lineX, mid, _lineX + _curveRadius, mid)
      ..lineTo(endX, mid);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BranchPainter old) =>
      old.isFirst != isFirst || old.isLast != isLast || old.color != color;
}

class _CategoryTile extends StatelessWidget {
  final CategoryWithIcon item;
  final AppColorPair? selectionColors;
  final bool selected, hasChildren, expanded;
  final VoidCallback onTap, onToggle;

  const _CategoryTile({
    required this.item,
    required this.selectionColors,
    required this.selected,
    required this.hasChildren,
    required this.expanded,
    required this.onTap,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return PickerChoiceRow(
      title: Text(item.category.displayName),
      leading: CategoryIcon(
        item: item,
        background: Colors.transparent,
        size: PickerChoiceRow.iconDiameter,
      ),
      selected: selected,
      selectionColors: selectionColors,
      onTap: onTap,
      trailing: hasChildren
          ? IconButton(
              tooltip: expanded
                  ? context.tr('Collapse category')
                  : context.tr('Expand category'),
              onPressed: onToggle,
              icon: AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: AppMotion.fastFor(context),
                child: Icon(
                  PhosphorIconsBold.caretDown,
                  size: AppDimensions.iconSize,
                  color: selected
                      ? selectionColors?.onContainer ??
                            context.colors.onSurfaceVariant
                      : context.colors.onSurfaceVariant,
                ),
              ),
            )
          : null,
    );
  }
}
