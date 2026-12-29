import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/categories_dao.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/category_icon.dart';

/// Outline versions of preset symbols for the category list only.
/// Keep the emoji chosen by the user for their own categories.
class CategoryListBadge extends StatelessWidget {
  const CategoryListBadge({super.key, required this.item});

  final CategoryWithIcon item;

  static const _icons = {
    CategoryGlyph.accessories: PhosphorIconsRegular.diamond,
    CategoryGlyph.apartment: PhosphorIconsRegular.buildings,
    CategoryGlyph.baby: PhosphorIconsRegular.baby,
    CategoryGlyph.beauty: PhosphorIconsRegular.flowerLotus,
    CategoryGlyph.bills: PhosphorIconsRegular.lightning,
    CategoryGlyph.bonus: PhosphorIconsRegular.gift,
    CategoryGlyph.books: PhosphorIconsRegular.books,
    CategoryGlyph.business: PhosphorIconsRegular.storefront,
    CategoryGlyph.calendar: PhosphorIconsRegular.calendar,
    CategoryGlyph.card: PhosphorIconsRegular.creditCard,
    CategoryGlyph.clothes: PhosphorIconsRegular.tShirt,
    CategoryGlyph.coffee: PhosphorIconsRegular.coffee,
    CategoryGlyph.debt: PhosphorIconsRegular.handCoins,
    CategoryGlyph.dining: PhosphorIconsRegular.forkKnife,
    CategoryGlyph.education: PhosphorIconsRegular.graduationCap,
    CategoryGlyph.electronics: PhosphorIconsRegular.devices,
    CategoryGlyph.entertainment: PhosphorIconsRegular.ticket,
    CategoryGlyph.family: PhosphorIconsRegular.usersThree,
    CategoryGlyph.fee: PhosphorIconsRegular.bank,
    CategoryGlyph.fitness: PhosphorIconsRegular.barbell,
    CategoryGlyph.food: PhosphorIconsRegular.forkKnife,
    CategoryGlyph.fuel: PhosphorIconsRegular.gasPump,
    CategoryGlyph.gift: PhosphorIconsRegular.gift,
    CategoryGlyph.giving: PhosphorIconsRegular.handHeart,
    CategoryGlyph.groceries: PhosphorIconsRegular.shoppingCart,
    CategoryGlyph.haircut: PhosphorIconsRegular.scissors,
    CategoryGlyph.health: PhosphorIconsRegular.heartbeat,
    CategoryGlyph.heart: PhosphorIconsRegular.heart,
    CategoryGlyph.hospital: PhosphorIconsRegular.stethoscope,
    CategoryGlyph.housing: PhosphorIconsRegular.house,
    CategoryGlyph.income: PhosphorIconsRegular.money,
    CategoryGlyph.insurance: PhosphorIconsRegular.shieldCheck,
    CategoryGlyph.internet: PhosphorIconsRegular.wifiHigh,
    CategoryGlyph.investment: PhosphorIconsRegular.chartLineUp,
    CategoryGlyph.medal: PhosphorIconsRegular.medal,
    CategoryGlyph.medicine: PhosphorIconsRegular.pill,
    CategoryGlyph.mobile: PhosphorIconsRegular.deviceMobile,
    CategoryGlyph.parking: PhosphorIconsRegular.carSimple,
    CategoryGlyph.pets: PhosphorIconsRegular.pawPrint,
    CategoryGlyph.publicTransport: PhosphorIconsRegular.train,
    CategoryGlyph.repairs: PhosphorIconsRegular.wrench,
    CategoryGlyph.repayment: PhosphorIconsRegular.arrowUUpLeft,
    CategoryGlyph.sale: PhosphorIconsRegular.receipt,
    CategoryGlyph.savings: PhosphorIconsRegular.piggyBank,
    CategoryGlyph.scooter: PhosphorIconsRegular.moped,
    CategoryGlyph.shopping: PhosphorIconsRegular.shoppingBag,
    CategoryGlyph.skincare: PhosphorIconsRegular.drop,
    CategoryGlyph.snacks: PhosphorIconsRegular.popcorn,
    CategoryGlyph.subscriptions: PhosphorIconsRegular.repeat,
    CategoryGlyph.tag: PhosphorIconsRegular.tag,
    CategoryGlyph.takeout: PhosphorIconsRegular.bag,
    CategoryGlyph.tax: PhosphorIconsRegular.percent,
    CategoryGlyph.transport: PhosphorIconsRegular.bus,
    CategoryGlyph.travel: PhosphorIconsRegular.airplaneTilt,
    CategoryGlyph.wallet: PhosphorIconsRegular.wallet,
    CategoryGlyph.water: PhosphorIconsRegular.drop,
    CategoryGlyph.work: PhosphorIconsRegular.briefcase,
  };

  @override
  Widget build(BuildContext context) {
    final extra = context.extra;
    final glyph = CategoryGlyph.resolve(item.icon?.value);
    final tint = switch (glyph) {
      CategoryGlyph.food || CategoryGlyph.dining => extra.aqua,
      CategoryGlyph.groceries => extra.warning,
      CategoryGlyph.housing || CategoryGlyph.apartment => extra.rose,
      CategoryGlyph.transport || CategoryGlyph.publicTransport => extra.blue,
      _ => switch (glyph.group) {
        CategoryGroup.everyday => extra.aqua,
        CategoryGroup.finance => extra.mint,
        CategoryGroup.health => extra.rose,
        CategoryGroup.home => extra.lavender,
        CategoryGroup.leisure => extra.blue,
        CategoryGroup.shopping => extra.peach,
        CategoryGroup.other => extra.lavender,
      },
    };
    final icon = item.category.sortOrder == CategoriesDao.userCategorySortOrder
        ? null
        : _icons[glyph];
    return IconBadge(
      size: AppDimensions.space32 + AppDimensions.space8,
      background: tint.container,
      child: icon == null
          ? CategorySymbol(item: item)
          : Icon(icon, size: AppDimensions.iconSize, color: tint.onContainer),
    );
  }
}
