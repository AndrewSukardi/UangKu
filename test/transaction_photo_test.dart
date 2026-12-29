import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/transaction_edit_form_data.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/features/page/transaction.dart';
import 'package:UangKu/features/wallet/transaction_preview_dialog.dart';
import 'package:UangKu/services/receipt_scanner.dart';
import 'package:UangKu/services/transaction_photo.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/transaction_photo.dart';
import 'support/wallet_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'compresses a tall, noisy PNG to a bounded JPEG without stretching',
    () async {
      final random = Random(1);
      final source = img.Image(width: 900, height: 1800);
      final bytes = source.getBytes();
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = random.nextInt(256);
      }
      final jpeg = await compressPhoto(
        await ui.ImmutableBuffer.fromUint8List(img.encodePng(source, level: 0)),
      );
      expect(jpeg.length, lessThanOrEqualTo(maxPhotoBytes));
      final decoded = img.decodeJpg(jpeg)!;
      expect(decoded.height, lessThanOrEqualTo(1600));
      expect(decoded.width / decoded.height, closeTo(.5, .01));
    },
  );

  final original = img.encodeJpg(img.Image(width: 40, height: 60));
  final replacement = img.encodeJpg(img.Image(width: 50, height: 50));

  testWidgets('photo header matches Description and clears all draft photos', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var clears = 0;
    for (final width in [390.0, 320.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Padding(
              padding: AppDimensions.formHorizontalPadding,
              child: Column(
                children: [
                  FormFieldHeader(label: 'Description', onClose: () {}),
                  PhotoAttachments(
                    photos: [original, replacement],
                    onChanged: (_) {},
                    onAdd: () {},
                    onClear: () => clears++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final description = tester.widget<Text>(find.text('Description'));
      expect(tester.widget<Text>(find.text('Photos')).style, description.style);
      final clear = find.byTooltip('Remove all photos');
      expect(
        tester.getCenter(clear).dx,
        tester.getCenter(find.byTooltip('Remove description')).dx,
      );
      expect(
        tester.getCenter(clear).dx,
        greaterThan(tester.getCenter(find.text('Add')).dx),
      );
      expect(
        tester.getCenter(clear).dy,
        closeTo(tester.getCenter(find.byTooltip('Add photo')).dy, 1),
      );
      await tester.tap(clear);
      await tester.pumpAndSettle();
    }
    expect(clears, 2);
  });

  testWidgets(
    'Manage scrolls after four rows and shrinks as photos are removed',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final photos = List.filled(7, original)..last = replacement;
      var remaining = photos;
      final scanned = <Uint8List>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Padding(
              padding: AppDimensions.formHorizontalPadding,
              child: PhotoAttachments(
                photos: photos,
                onAdd: () {},
                onClear: () {},
                onChanged: (value) => remaining = value,
                onReplace: (_) {},
                onScan: scanned.addAll,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(4));
      expect(find.byTooltip('Remove photo'), findsNothing);
      expect(find.text('7 attached'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      await tester.tap(find.text('Scan all 7 receipts'));
      expect(scanned, orderedEquals(photos));
      await tester.tap(find.text('+3'));
      await tester.pumpAndSettle();
      expect(find.text('Photo_04.jpg'), findsOneWidget);
      expect(find.text('Scan this receipt'), findsNothing);
      expect(find.byTooltip('Remove photo'), findsNothing);
      expect(find.byTooltip('Replace photo'), findsNothing);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      expect(find.text('Manage photos'), findsOneWidget);
      expect(find.text('Scroll for more'), findsOneWidget);
      expect(find.byType(Scrollbar), findsNothing);
      final list = find.byType(ListView);
      final sheet = find.byType(BottomSheet);
      final fullHeight = tester.getSize(sheet).height;
      final rowHeight =
          tester.getTopLeft(find.text('Photo_02.jpg')).dy -
          tester.getTopLeft(find.text('Photo_01.jpg')).dy;
      expect(tester.getSize(list).height, rowHeight * 4);
      expect(find.text('Photo_04.jpg').hitTestable(), findsOneWidget);
      expect(find.text('Photo_05.jpg').hitTestable(), findsNothing);
      await tester.drag(list, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(find.text('Photo_07.jpg').hitTestable(), findsOneWidget);
      expect(tester.getSize(sheet).height, fullHeight);
      for (var i = 6; i >= 1; i--) {
        await tester.tap(find.byTooltip('Remove photo').hitTestable().last);
        await tester.pumpAndSettle();
        expect(remaining, hasLength(i));
        expect(remaining.contains(replacement), isFalse);
        expect(tester.getSize(list).height, rowHeight * min(4, i));
        expect(
          find.text('Scroll for more'),
          i > 4 ? findsOneWidget : findsNothing,
        );
      }
      await tester.tap(find.byTooltip('Remove photo'));
      await tester.pumpAndSettle();
      expect(remaining, isEmpty);
      expect(sheet, findsNothing);
    },
  );

  testWidgets(
    'details show four thumbnails and open the selected gallery page',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AlertDialog(
              content: SizedBox(
                width: double.maxFinite,
                child: PhotoAttachments(photos: List.filled(7, original)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(4));
      expect(find.text('7 attached'), findsOneWidget);
      expect(find.text('+3'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(Image).first).dy,
        tester.getTopLeft(find.byType(Image).last).dy,
      );
      await tester.tap(find.text('+3'));
      await tester.pumpAndSettle();
      expect(find.text('Photo_04.jpg'), findsOneWidget);
      expect(find.textContaining('4 of 7 · '), findsOneWidget);
      expect(find.text('Scan this receipt'), findsNothing);
      await tester.tap(find.byTooltip('Next photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photo_05.jpg'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(find.text('Photo_06.jpg'), findsOneWidget);
      await tester.tap(
        find.bySemanticsLabel('View photo, Photo_07.jpg').hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Photo_07.jpg'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Next photo'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      final viewer = find.byType(InteractiveViewer);
      final center = tester.getCenter(viewer);
      final top = await tester.startGesture(center - const Offset(0, 30));
      final bottom = await tester.startGesture(center + const Offset(0, 30));
      await top.moveBy(const Offset(0, -30));
      await bottom.moveBy(const Offset(0, 30));
      await tester.pump();
      await top.moveBy(const Offset(0, -30));
      await bottom.moveBy(const Offset(0, 30));
      await top.up();
      await bottom.up();
      await tester.pumpAndSettle();
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      await tester.drag(viewer, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(find.text('Photo_07.jpg'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous photo'));
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), 1);
      expect(find.text('Photo_06.jpg'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.text('+3'), findsOneWidget);
    },
  );

  testWidgets('Manage scans only the selected photo after a deletion', (
    tester,
  ) async {
    final scanned = <Uint8List>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PhotoAttachments(
            photos: [original, replacement],
            onChanged: (_) {},
            onScan: scanned.addAll,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove photo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Photo options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan this receipt'));
    await tester.pumpAndSettle();
    expect(scanned.single, same(replacement));
    expect(find.byType(BottomSheet), findsNothing);
  });

  test(
    'saves and edits the photo independently from the description',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = await createCashWallet(db);
      final category =
          (await db.categoriesDao
                  .watchCategories(type: CategoryType.expense)
                  .first)
              .first;
      final unit = (await db.select(db.currencies).get()).firstWhere(
        (e) => e.code == wallet.currency,
      );
      final dao = db.transactionsDao;
      final draft = TransactionFormData()
        ..setWallet(wallet.id, wallet.type, wallet.currency)
        ..setCategory(category.id)
        ..amount.value = 15000
        ..description = 'Lunch'
        ..setPhoto(original);
      addTearDown(draft.dispose);
      final id = await draft.save(dao, db.plansDao);
      expect(await dao.watchPhoto(id).first, original);
      final entry = (await dao.getEntry(id))!;
      expect(entry.description, 'Lunch');
      final edit = TransactionEditFormData(
        TransactionListItem(tx: entry, wallet: wallet),
        unit,
        null,
      );
      addTearDown(edit.dispose);
      edit.description = '';
      await edit.save(dao, db.plansDao);
      expect(await dao.watchPhoto(id).first, original);
      edit.setPhoto(replacement);
      expect(await dao.watchPhoto(id).first, original);
      await edit.save(dao, db.plansDao);
      expect(await dao.watchPhoto(id).first, replacement);
      edit.setPhotos([replacement, original]);
      await edit.save(dao, db.plansDao);
      expect(await dao.watchPhotos(id).first, [replacement, original]);
      await expectLater(
        dao.setPhotos(id, [original, Uint8List(maxPhotoBytes + 1)]),
        throwsA(anything),
      );
      expect(await dao.watchPhotos(id).first, [replacement, original]);
      edit.setPhoto(null);
      await edit.save(dao, db.plansDao);
      expect(await dao.watchPhoto(id).first, isNull);

      await dao.setPhoto(id, original);
      await dao.deleteEntry(id);
      expect(await db.select(db.transactionPhotos).get(), isEmpty);
      draft.setPhoto(Uint8List(maxPhotoBytes + 1));
      await expectLater(draft.save(dao, db.plansDao), throwsA(anything));
      expect(await db.select(db.transactions).get(), isEmpty);
    },
  );

  test(
    'a loan photo belongs to its disbursement, even on a shared plan',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wallet = await createCashWallet(db);
      final draft = TransactionFormData(loanAction: LoanAction.borrow)
        ..setWallet(wallet.id, wallet.type, wallet.currency)
        ..amount.value = 25000
        ..counterparty = 'Ana';
      addTearDown(draft.dispose);
      final plan = await draft.save(db.transactionsDao, db.plansDao);
      draft.setPhotos([original, replacement]);
      expect(await draft.save(db.transactionsDao, db.plansDao), plan);
      final txs = await db.select(db.transactions).get();
      expect(txs, hasLength(2));
      expect(
        await db.transactionsDao
            .watchPhotos(txs.map((tx) => tx.id).reduce(max))
            .first,
        [original, replacement],
      );
      expect(
        await db.transactionsDao
            .watchPhotos(txs.map((tx) => tx.id).reduce(min))
            .first,
        isEmpty,
      );
    },
  );

  testWidgets(
    'saved photos open in details and editor cancellation keeps the photo',
    (tester) async {
      await initializeDateFormatting('en');
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      late TransactionListItem entry;
      late Currency currency;
      await tester.runAsync(() async {
        final wallet = await createCashWallet(db);
        final id = await db.transactionsDao.addEntry(
          type: TxType.expense,
          walletId: wallet.id,
          amountMinor: 20000,
          occurredAt: DateTime(2026),
        );
        await db.transactionsDao.setPhotos(id, [original, replacement]);
        entry = TransactionListItem(
          tx: (await db.transactionsDao.getEntry(id))!,
          wallet: wallet,
        );
        currency = (await db.select(db.currencies).get()).firstWhere(
          (e) => e.code == wallet.currency,
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            receiptReaderProvider.overrideWithValue((_) async => 'Receipt'),
            transactionPhotoLimitProvider.overrideWithValue(1),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: TransactionDetailsContent(
                  entry: entry,
                  title: 'Repayment',
                  currencies: {currency.code: currency},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final attachments = find.byType(PhotoAttachments);
      expect(tester.widget<PhotoAttachments>(attachments).photos, [
        original,
        replacement,
      ]);
      expect(find.byTooltip('Replace photo'), findsNothing);
      expect(find.text('2 attached'), findsOneWidget);
      expect(find.byTooltip('Remove photo'), findsNothing);
      Future<void> verifyViewOnly(Finder label) async {
        expect(find.text('Scan receipt'), findsNothing);
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        await tester.tap(label);
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.text('Scan this receipt'), findsNothing);
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(CloseButton),
          ),
        );
        await tester.pumpAndSettle();
      }

      await verifyViewOnly(find.bySemanticsLabel('View photo, Photo_01.jpg'));
      final edit = TransactionPage.edit(
        tester.element(attachments),
        entry,
        currency,
        null,
      );
      await tester.pumpAndSettle();
      final firstPhoto = find.bySemanticsLabel('View photo, Photo_01.jpg');
      await verifyViewOnly(firstPhoto);
      expect(find.byTooltip('Remove all photos'), findsNothing);
      expect(find.byTooltip('Add photo'), findsNothing);
      expect(find.text('2 attached · Limit reached'), findsOneWidget);
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Photo options').first);
      await tester.pumpAndSettle();
      expect(find.text('Scan this receipt'), findsNothing);
      final replace = find.text('Replace photo');
      await tester.ensureVisible(replace);
      await tester.tap(replace);
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Scan receipt'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();
      final remove = find.byTooltip('Remove photo').first;
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('1 attached · Limit reached'), findsOneWidget);
      expect(tester.widget<PhotoAttachments>(attachments).photos, [
        replacement,
      ]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await edit;
      expect(tester.widget<PhotoAttachments>(attachments).photos, [
        original,
        replacement,
      ]);
      expect(find.text('2 attached'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'camera and gallery share a row on a narrow phone without scanning',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark, home: const Scaffold()),
      );
      final choice = choosePhotoSource(
        tester.element(find.byType(Scaffold)),
        canScan: false,
      );
      await tester.pumpAndSettle();

      expect(find.text('Scan receipt'), findsNothing);
      expect(find.byType(Switch), findsNothing);
      final camera = tester.getRect(
        find.widgetWithText(TextButton, 'Take a photo'),
      );
      final gallery = tester.getRect(
        find.widgetWithText(TextButton, 'Choose from gallery'),
      );
      expect(camera.left, AppDimensions.formHorizontalPadding.left);
      expect(gallery.top, camera.top);
      expect(gallery.size, camera.size);
      expect(gallery.left - camera.right, AppDimensions.space8);

      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(await choice, (source: ImageSource.gallery, scan: false));
    },
  );

  testWidgets(
    'camera, cancel, gallery, zoom and remove on the transaction form',
    (tester) async {
      await initializeDateFormatting('en');
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => createCashWallet(db));
      final sources = <ImageSource>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            photoPickerProvider.overrideWithValue((source, {onOriginal}) async {
              sources.add(source);
              return switch (sources.length) {
                1 || 4 => original,
                2 => null,
                _ => replacement,
              };
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const TransactionPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Add photo'));
      await tap(find.text('Take a photo'));
      final preview = find.byType(PhotoAttachments);
      List<Uint8List> attached() =>
          tester.widget<PhotoAttachments>(preview).photos;
      final firstPhoto = find.bySemanticsLabel('View photo, Photo_01.jpg');
      Future<void> replaceFirst() async {
        await tap(find.text('Manage'));
        await tap(find.byTooltip('Photo options').first);
        await tap(find.text('Replace photo'));
      }

      expect(attached(), [original]);
      await replaceFirst();
      await tap(find.text('Choose from gallery'));
      expect(attached(), [original]);
      await replaceFirst();
      await tap(find.text('Choose from gallery'));
      expect(sources, [
        ImageSource.camera,
        ImageSource.gallery,
        ImageSource.gallery,
      ]);
      expect(attached(), [replacement]);
      await tap(find.byTooltip('Add photo'));
      await tap(find.text('Take a photo'));
      expect(find.text('2 attached'), findsOneWidget);
      expect(attached(), [replacement, original]);
      await tap(find.byTooltip('Remove all photos'));
      expect(preview, findsNothing);
      expect(find.byTooltip('Add photo'), findsOneWidget);
      await tap(find.byTooltip('Add photo'));
      await tap(find.text('Choose from gallery'));
      await tap(find.byTooltip('Add photo'));
      await tap(find.text('Choose from gallery'));
      await tap(find.text('Manage'));
      await tap(find.byTooltip('Remove photo').last);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(attached(), [replacement]);
      await tap(firstPhoto);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(CloseButton),
        ),
      );
      await tester.pumpAndSettle();
      await tap(find.text('Manage'));
      await tap(find.byTooltip('Remove photo'));
      expect(preview, findsNothing);
      expect(find.byTooltip('Add photo'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tap(find.byTooltip('Add photo'));
        await tap(find.text('Choose from gallery'));
      }
      expect(find.text('5 attached · Limit reached'), findsOneWidget);
      expect(find.byTooltip('Add photo'), findsNothing);
      await replaceFirst();
      await tap(find.text('Take a photo'));
      expect(attached(), hasLength(5));
      expect(find.byTooltip('Add photo'), findsNothing);
      await tap(find.text('Manage'));
      await tap(find.byTooltip('Remove photo').first);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('4 attached'), findsOneWidget);
      expect(find.byTooltip('Add photo'), findsOneWidget);
      await tap(find.text('Manage'));
      await tap(find.text('Remove all photos'));
      expect(preview, findsNothing);
      expect(find.byTooltip('Add photo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
