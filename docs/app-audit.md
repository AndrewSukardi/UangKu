# UangKu performance and unused component audit

## 0.0.2 build 4 cleanup

**29 December 2026**

The existing ARM64 APK and the rebuilt APK both report version 0.0.2 and Android version code 2004. The APK shrank by **588,512 bytes (1.11%)**. The main savings came from removing duplicate Android resources. Flutter had already removed most unused Dart code during compilation.

| ARM64 release | Before | After |
| --- | ---: | ---: |
| APK size in bytes | 53,240,884 | 52,652,372 |
| Compressed Android resources under `res/` in bytes | 1,438,459 | 855,539 |
| PNG files under `res/` | 167 | 152 |
| Compiled Dart library in bytes | 13,566,864 | 13,566,864 |

Flutter analysis passed across the app, tests and tools. All 261 existing tests passed, then the five splash tests passed with the new desktop case included. The ARM64 APK passed ZIP integrity checks. Android resource inspection confirmed that the notification alias points to the monochrome icon. The build uses the existing debug signing key. The iOS catalog and web asset references were checked locally. Device startup and notification delivery were not measured.

The import audit covered the app, tests, project tools and generated Dart files. Seven files had no callers. All eight production forms already used the same top bar, so removing the alternative header also made the old step sheet redundant. The cleanup removed those eight files, 16 unused Riverpod providers, obsolete form and calculator code, and unused data access methods and converters. The database schema, migrations and stored values are unchanged by this cleanup.

The Android build now uses one splash image per density for both themes and both launch paths. The launch and privacy layouts share those resources and still resolve different day and night backgrounds. The iOS asset catalog and web splash also share identical foreground images across themes. Android notifications use a retained resource alias for the existing monochrome artwork because the plugin looks up the icon by name.

The app still uses both scanners, avatar sets, statement fonts and the Glass Dark shader. The native cryptography plugin registers automatically and Flutter's adaptive controls use Cupertino glyphs. Keep those dependencies when checking direct import counts. The Quick Add sheet remains covered by tests even though the main navigation opens the transaction form directly.

When regenerating splash resources, check for duplicate Android 12 and night images. Verify that both Android 12 theme files and the native launch artwork loader still use the same drawable. If an incremental Android build loses background resources, refresh the resource tasks from the Android directory before rebuilding.

```powershell
.\gradlew.bat :app:packageReleaseResources --rerun :app:mergeReleaseResources --rerun -Ptarget-platform=android-arm64 -Psplit-per-abi=true
```

**27 December 2026 · Android ARM64 size baseline · Windows Flutter tests**

## Optimization results

The [original audit](#original-audit) and its [inventory](component-audit.csv) describe the working tree before optimization. The following measurements use the same [history benchmark](../tool/history_benchmark_test.dart) on Windows, with a warmup and five timed samples per operation.

| Operation | Before | After |
|---|---:|---:|
| Load 1,000 transactions | 47.7 ms | 17.4 ms |
| Load 10,000 transactions | 441.5 ms | 170.1 ms |
| Prepare day groups for 1,000 transactions | 33.2 ms | 26.1 ms |
| Prepare day groups for 10,000 transactions | 325.0 ms | 239.3 ms |
| Preview 50 of 1,000 transactions | 6.0 ms | 6.7 ms |
| Preview 50 of 10,000 transactions | 30.1 ms | 35.2 ms |
| Repeat sync of 46 unchanged banks, including triggers | 92 SQLite row changes | 0 SQLite row changes |
| ARM64 release APK | 41,408,732 bytes | 39,576,086 bytes |

The APK shrank by **1.75 MiB (4.43%)**. The final archive contains the 25,563-byte preview, both logos, 20 avatars and the 533-byte Cupertino icon font. The APK uses the project's existing debug signing configuration.

The full feed loads each referenced wallet, category, plan and icon once per snapshot. It preserves all matching rows for charts and totals. Day grouping skips sorting when rows are already in order. The limited preview still uses the original join and was slower in this run. Timings measure in-memory data preparation. Phone rendering, storage and startup need separate device measurements.

Startup overlaps artwork decoding with preferences and restore recovery. Analytics batches the year’s 12 monthly summaries and prior year into a single live query and reuses combined currency calculations until their inputs change. More reads the purchase count directly. The [regression tests](../test/history_optimization_test.dart) compare history against the joined query, keep exchange rates active during wallet edits and check tied timestamps, transfers, currency totals, date boundaries and catalog repairs.

The app now bundles the 192 px launcher preview, both runtime logos and the existing avatars. The original launcher inputs stay in the project for generation. When updating the launcher, refresh `assets/images/icon_preview.png` from the Android xxxhdpi launcher image. Four unused direct dependencies and three development dependencies from U5 were removed. Keep `cupertino_icons` because Flutter referenced this font during release icon processing.

Static analysis passed. All 188 tests passed, including the four new regression cases. The Android build still reports the existing Kotlin Gradle plugin warning for `cryptography_flutter`.

## Original audit

Start with **P1** for large transaction histories, **P2** for startup writes and **S1** for download size. Removing old Dart files mainly helps maintenance. A release build can already omit unreachable code.

[Filter the component inventory](component-audit.csv) by status or report ID. It covers 190 Dart files under `lib`, 30 files under `assets`, and 34 direct runtime and development dependencies. No runtime changes or removals were made.

| Mark | Interpretation |
|---|---|
| UNUSED | Entire file outside the application and test graphs, or an image without a reference |
| PARTIAL | Only the named members in a file appear unused |
| BUILD ONLY | Keep the original for generation and exclude the extra runtime copy |
| OPTIMIZE | Active code or assets worth changing or measuring |
| CANDIDATE / REVIEW | Verify dependencies, business requirements or platform behavior before removal |
| REACHABLE / GENERATED / KEEP | In the import graph, generated output or required input. Reachability alone does not establish that every member runs |

## Speed and memory

### P1 · High · Page wallet and global history

[Wallet](../lib/features/wallet/wallet_page.dart#L836) and [History](../lib/features/chart/chart_history.dart#L240) can load an entire matching history. The [DAO](../lib/core/database/daos/transactions_dao.dart#L209) joins wallets, purchases, categories, destination wallets, icons and plans. It orders by timestamp and ID. [Wallet history](../lib/features/wallet/wallet_history.dart#L65) and [chart transactions](../lib/features/chart/chart_transactions.dart#L48) create a row closure per entry before their lazy lists render. [Grouping](../lib/widgets/history_day_card.dart#L11) makes an indexed copy, sorts it again and builds day groups.

| Synthetic wallet | Full joined feed | First 50 joined rows | Group full feed |
|---|---:|---:|---:|
| 1,000 entries | 47.7 ms | 6.0 ms | 33.2 ms |
| 10,000 entries | 441.5 ms | 30.1 ms | 325.0 ms |

[Reproducible benchmark](../tool/history_benchmark_test.dart) uses the real DAO, in-memory Drift, one IDR wallet, one income per hour, one warmup and the median of five runs per operation. It lets the prior stream expire and checks that the first 50 IDs match. Grouping includes timestamp parsing and closure construction. Results are desktop test timings. They exclude rendering, physical storage, transfers and phone startup.

1. Use a first page around 50 with a cursor on `(occurred_at, id)` for older entries. Reset it when filters change. Apply incoming and outgoing filters before limiting, including destination transfers.
2. Fetch activity totals for the entire selected period separately. A page limit on the existing shared feed would undercount the wallet chart.
3. Merge sorted transactions, reconciliations and opening rows once per data or filter change. Preserve stable ordering at equal timestamps and combine days spanning page boundaries.
4. Verify scrolling, edit and delete events, transfers, equal timestamps and complete totals against the original results. Profile the first frame and scrolling on a phone. Inspect the query plan before adding indexes. [Several indexes already exist](../lib/core/database/sql_objects.dart#L52).

### P2 · High · Avoid rewriting unchanged banks on startup

[Database opening](../lib/core/database/app_database.dart#L79) runs [bank synchronization](../lib/core/database/daos/banks_dao.dart#L21) even with an unchanged catalog. The benchmark recorded **92 SQLite row changes for 46 built-ins** on a repeat sync, including the [timestamp trigger](../lib/core/database/sql_objects.dart#L255). This measures row operations, not disk writes or elapsed startup time.

Update only when a managed field differs, using null-safe comparisons. Keep inserting missing banks and preserve IDs, archive flags and custom entries. Test that the second unchanged sync yields zero changes, then change one catalog field and verify it propagates.

### P3 · High · Shorten the path to an interactive screen

[main.dart](../lib/main.dart#L24) waits for preferences, [pending restore recovery](../lib/services/backup/backup_data.dart#L258) including database opening, and [artwork decoding](../lib/services/app_appearance.dart#L16) before Flutter draws. With artwork and normal motion, [LaunchSplash](../lib/widgets/launch_splash.dart#L28) waits for a 1,080 ms animation before a 160 ms fade. Preparation overlaps animation. These durations are configured values, not a measured launch time.

Measure cold launch to first frame and first usable Home separately. Start independent artwork loading alongside preference recovery, preserve the recovery gate before showing user data, and allow an earlier fade when ready. Respect reduced motion. On [resume](../lib/main.dart#L111), coalesce overlapping catch-up jobs and trace repeated invalidations after the camera, sign-in and Files close. Keep recurring postings, time changes and reminders correct.

### Other optimization targets

| ID | Priority | Evidence and next change |
|---|---|---|
| P4 | High for large histories | [Analytics](../lib/features/chart/chart_insights.dart#L78) watches one summary per bucket, up to 12 for a standard year, plus the previous period. Combined mode can also load two periods of detailed entries and construct [CombinedCashFlow](../lib/features/chart/combined_cash_flow.dart#L20) in build. Batch native-currency summaries by bucket. Use a narrow projection for conversion, cache by range, rates and entries, and preserve per-entry rounding. [Home](../lib/core/providers/home_providers.dart#L92) can use the same projection. Recent activity already limits its feed to three. |
| P5 | Medium | [More](../lib/features/more/more_page.dart#L25) observes full lists for counters. Start with a purchase count in place of the [ordered wallet join](../lib/core/database/daos/asset_purchases_dao.dart#L16). [All Debts](../lib/features/page/all_debt_page.dart#L219) opens a statement stream per qualifying card. Fetch due minimums together if profiles show costly fan-out. Check updates while switching tabs. |
| P6 | Medium for large files | [Backup capture](../lib/services/backup/backup_data.dart#L56) holds table rows and serialized data. [Merge](../lib/services/backup/backup_merge.dart#L77) builds lookup maps. [Export](../lib/services/export/transaction_export.dart#L51) materializes a selected range. Measure peak memory on large restores and exports, then batch or stream the largest intermediate buffers. Retain authenticated encryption, atomic rollback, size limits and existing background encoding. |
| P7 | Medium | [Setup drafts](../lib/features/onboarding/onboarding_page.dart#L171) encode each change and call setState. [Profile name](../lib/features/onboarding/setup_steps.dart#L434) writes on each edit through a [serialized queue](../lib/core/providers/app_preferences.dart#L130). Coalesce queued intermediate values for the same key and flush on navigation or backgrounding. Retest immediate restart and keyboard handoff. |

## Release size

The measured ARM64 APK was **41,408,732 bytes (39.49 MiB)**. Native libraries including Dart AOT account for 31,086,232 bytes, Flutter assets for 6,067,199 bytes and DEX for 1,531,945 bytes. These are ZIP entry sizes in one APK. Store download, installed size and iOS sizes differ.

| ID | Mark | Evidence and recommendation |
|---|---|---|
| S1 | Exclude from Flutter bundle | [pubspec.yaml](../pubspec.yaml#L90) includes the entire images directory. Two unreferenced JPGs and a generator-only PNG total **695,004 bytes** in the APK. Explicitly declare the runtime files `icon.png`, `logo.png` and `logo_resize.png` first. Keep the monochrome source for launcher generation. Rebuild and compare APK entries. |
| S2 | Optimize artwork | The 2,000 × 2,000 launcher source occupies **1,145,514 bytes** and its [settings preview](../lib/features/settings/launcher_icon_setting.dart#L132) requests only 132 px. Give the preview a smaller file and keep the generator original out of the runtime bundle. All 20 [avatars](../lib/core/assets/profile_avatars.dart#L3) are used. They occupy **2,971,396 bytes**, measure 284–449 px and [decode at 224 px](../lib/widgets/profile_avatar.dart#L50). Compare optimized transparent variants at actual display sizes. Check dark edges, high-density screens and existing saved portraits. |
| S3 | Keep offline QR unless requirements change | Barcode scanning accounts for a 4,946,720-byte native library and 880,888 bytes of models. These are gross component sizes. The [optional unbundled Android model](https://pub.dev/packages/mobile_scanner/versions/7.5.1) requires [Google Play Services to download it](https://developers.google.com/ml-kit/vision/barcode-scanning/android). That can delay first-use QR restore. Keep the current behavior for reliable offline transfers. |
| S4 | Optional | [SuccessIndicator](../lib/widgets/success_indicator.dart#L31) is the only Lottie consumer. Its file occupies 97,806 APK bytes and Lottie accounts for 374,255 decompressed AOT symbol bytes. Compare a small Flutter animation or the existing static badge only if the visual change is acceptable. Measure a rebuilt APK. Shared image and PDF code may remain. |

### Exact S1 inventory

| File | APK bytes | Action |
|---|---:|---|
| `assets/images/icon-2.jpg` | 65,279 | Unused candidate |
| `assets/images/icon-resized.jpg` | 478,846 | Unused candidate |
| `assets/images/monochrome.png` | 150,879 | Preserve [generator input](../pubspec.yaml#L122), omit extra Flutter copy |

Keep the Roboto license with the statement fonts. Keep the logo used by [PDF export](../lib/services/export/statement_pdf.dart#L39) and the separate native splash artwork. The Google APIs package accounted for about 70 KiB of AOT symbols in this build. Replacing the Drive client is a low priority.

## Unused component register

### U1 · Seven entire files

No import, export or part path from `lib/main.dart` or the 30 regular test entry points reached these files. Check external consumers before removal.

| File | Component or replacement |
|---|---|
| [create_budget.dart](../lib/features/chart/create_budget.dart) | Empty. Active budget form lives in [budget.dart](../lib/features/page/budget.dart). |
| [router_icon.dart](../lib/utils/router_icon.dart) | RouterIcon and RouterIconText |
| [wizard.dart](../lib/utils/wizard.dart) | Duplicate StepHeader and StepDotsIndicator. The active header lives in step_sheet.dart. |
| [dashed_button.dart](../lib/widgets/dashed_button.dart) | DashedButton and DashedBorderPainter |
| [date_pciker_old.dart](../lib/widgets/date_pciker_old.dart) | Old picker. Keep [app_date_picker.dart](../lib/widgets/app_date_picker.dart). |
| [phosphor_toggle.dart](../lib/widgets/phosphor_toggle.dart) | PhosphorToggle |
| [quick_add_row.dart](../lib/widgets/quick_add_row.dart) | QuickAddRow. Keep [QuickAddSheet](../lib/features/sheet/action_sheet.dart#L29). |

### U2 · Individual members in active files

- [step_sheet.dart](../lib/features/sheet/step_sheet.dart#L11) has four classes with no observed callers. Review `ActionSheetStep`, `PlaceholderStep`, `TransferDetailsStep` and `ConfirmationStep`. Keep `StepHeader` and its indicator for [FormPageScaffold](../lib/features/form_page_scaffold.dart#L320).
- [transaction.dart](../lib/features/page/transaction.dart#L41) has `transactionColor`. [transaction_form_data.dart](../lib/features/form_data/transaction_form_data.dart#L88) has the sample `buildRow`. Keep the transaction step validation used by `isFormValid`.
- [wallet_form_data.dart](../lib/features/form_data/wallet_form_data.dart#L10) contains the isolated `WalletMode`, `mode`, `setMode` and `bankHint`. Keep `WalletStep` validation.
- [number_pad.dart](../lib/widgets/number_pad.dart#L98) has `prettyExpression`, `canReset` and `tapPercent` without live callers. The percent button is commented out. Keep the active formatter and verify number entry tests.
- [converters.dart](../lib/core/database/converters.dart#L21) has four enum/converter pairs without consumers elsewhere, including generated code. Review `InterestBasis`, `InstallmentStatus`, `LoanType` and `LoanStatus`. Preserve persisted values and verify Drift regeneration before cleanup.

### U3 · Riverpod

[database_providers.dart](../lib/core/providers/database_providers.dart#L88) contains 15 provider roots with no non-comment consumer in the app or tests.

| Lines | Candidates |
|---|---|
| 88–155 | `appStartupProvider`, `iconsProvider`, `banksProvider`, `netWorthProvider`, `netWorthWithPlansProvider` |
| 256–280 | `recentTransactionsProvider`, `monthSummaryProvider`, `daySummaryProvider`, `categoryTotalsProvider` |
| 309–314 | `cardScheduleProvider`, `dueCardRemindersProvider` |
| 347–386 | `plansProvider`, `cardInstallmentPlansProvider`, `planPaymentsProvider`, `monthlyLoadProvider` |

Review `iconsDaoProvider`, `BankQuery` and `PlanQuery` once their only consumers are removed. Startup catch-up runs in [main.dart](../lib/main.dart#L127). Keep the underlying DAOs and check their direct callers. Removing unwatched providers primarily reduces source complexity.

### U4 · Public database operations to review

These methods had no other live identifier hits. They may be intentionally reserved for future UI. Avoid deleting database tables, triggers or stored data based on these findings.

| DAO | Methods |
|---|---|
| [Banks](../lib/core/database/daos/banks_dao.dart#L96) | `watchBank`, `setCustomAppearance`, `deleteCustomBank` |
| [Budgets](../lib/core/database/daos/budgets_dao.dart#L173), [categories](../lib/core/database/daos/categories_dao.dart#L170), [wallets](../lib/core/database/daos/wallets_dao.dart#L72) | `deleteBudget`, `deleteCategory`, `watchWallet` |
| [Icons](../lib/core/database/daos/icons_dao.dart#L49) | `iconIdByFile`, `watchIcon`, `renameIcon`, `deleteCustomIcon` |
| [Transactions](../lib/core/database/daos/transactions_dao.dart#L1130), [plans](../lib/core/database/daos/plans_dao.dart#L170) | `getRuleDates`, `updateRule`, `cancelPlan` |
| [Credit cards](../lib/core/database/daos/credit_cards_dao.dart#L116) | `setStatementPaid`, `deleteStatement`, `setReminderEnabled`, `deleteReminder`, `markNotified` |

Keep test-used APIs such as `watchProgressFor`, `saveStatement` and `buildSchedule`. Legacy icon and bank identifiers still support seeding and saved records. Keep the Android and iOS file channels for restore, export and manual cloud saves.

### U5 · Dependency candidates

| Group | Candidates | Verification |
|---|---|---|
| Direct | `flutter_secure_storage`, `dio`, `flutter_svg`, `cupertino_icons`, `riverpod_annotation` | No application imports found. Secure storage still registers native plugins. Verify native builds and migration expectations. Cupertino's font is already reduced to 533 compressed bytes. |
| Development | `riverpod_generator`, `freezed`, `json_serializable` | No corresponding annotations or generated models found. Retain `build_runner` and `drift_dev`. Regenerate in a clean branch and inspect the diff. |

Keep `cryptography_flutter`. The Flutter plugin registrant invokes it automatically. The Android build warned that its Kotlin plugin integration needs future migration. Keep the active Google Sign-In, HTTP, Drive, QR and PDF dependencies. Check the resolved dependency graph after any edits.

## Verification and limits

- Followed local imports, exports and parts from the production and test roots. Cross-checked identifier hits against tests, generated Drift code, native registration, dynamic asset paths and build configuration. This is a static candidate list. A reachable file can still contain unused members.
- `dart analyze lib test tool` reported no issues. **184 tests passed** in the main suite. The separate performance probe passed. Test logs include notification initialization and multiple-database warnings. Verify notification scheduling on a real device before changing lifecycle logic.
- The ARM64 build succeeded. Size figures come from its ZIP entries and Flutter AOT analysis. AOT symbol counts are attribution estimates and should not be added to APK file sizes. The [release flavor](../android/app/build.gradle.kts) currently uses debug signing. Use this build for measurement only.
- No device frame traces, iOS builds, live account transfers or production datasets were used. The desktop and web targets were not profiled. Recheck the same build and benchmark after each change, then validate startup and scrolling on a representative Android phone and iPhone.

```sh
dart analyze lib test tool
flutter test --no-pub --concurrency=2 --reporter expanded
flutter test --no-pub tool/history_benchmark_test.dart --reporter expanded
flutter build apk --release --no-pub --analyze-size --target-platform android-arm64 --split-per-abi
```
