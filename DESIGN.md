# UangKu design guide

This guide describes the Flutter app on Android and iOS. The Material 3 theme supports System, Light, Dark and Glass Dark. Use the shared widgets and tokens below when extending a screen.

| Design decision | Implementation |
|---|---|
| Colors, elevation and text | [AppColors and ExtraColors](lib/theme/app_colors.dart), [AppSurface](lib/theme/app_surface.dart), [AppTypography](lib/theme/app_typography.dart) |
| Layout and transitions | [AppDimensions](lib/theme/app_dimensions.dart), [AppMotion](lib/core/app_motion.dart) |
| Amounts and numeric entry | [MoneyText](lib/widgets/money_text.dart), [NumberInputBox](lib/widgets/number_input_box.dart), [NumberPad](lib/widgets/number_pad.dart) |
| History rows and symbols | [HistoryTile](lib/widgets/history_tile.dart), [TransactionIcon and CategoryIcon](lib/widgets/category_icon.dart) |

## 1. Non-negotiable implementation rules

- MUST preserve existing business logic, API contracts, authentication, authorization, state management, validation rules, transaction calculations, navigation destinations and analytics behavior.
- MUST inspect existing architecture and reusable widgets before making changes. Extend the shared design system.
- MUST NOT introduce new financial features, fabricated balances, fees, savings goals or transaction states. Examples in this document are illustrative only.
- MUST NOT replace controllers, providers, BLoCs, repositories, services, models, callbacks, form keys or route guards merely to restyle UI.
- MUST preserve focus, input values, scroll position, keyboard behavior, accessibility and existing loading/error/success states.
- MUST keep changes scoped to presentation, theme, layout and motion. If a UX improvement requires a logic change, report it separately for approval.
- MUST use shared semantic tokens and components, never arbitrary per-screen colors or animation timings.
- MUST support all five appearances and preserve the existing theme preference mechanism. Do not add persistence logic without approval.
- MUST not add a package solely for cosmetic animation when Flutter SDK widgets suffice.
- Run formatting, static analysis and relevant existing tests. Report failures and unverified behavior.

## 2. Visual direction

Give each screen one point of emphasis. Overview highlights the wallet balance. Add Transaction highlights the editable amount. History pairs the direction of money movement with the amount. Use sentence-case labels, neutral surfaces and aqua for the primary action.

## 3. Color system

The official brand color is **`Color(0xFF59C7D8)`**. Keep it unchanged in both themes. Use the dark `onPrimary` foreground on this cyan for readable text.

### 3.1 Core semantic tokens

| Token | Light | Dark | Purpose |
|---|---|---|---|
| brandPrimary | #59C7D8 | #59C7D8 | Brand, filled primary actions |
| onPrimary | #10343B | #10343B | Text/icons on brand cyan |
| scaffoldBackgroundColor | #F5F8FA | #10181E | Screen background |
| surface | #FFFFFF | #19252D | Cards and fields |
| surfaceContainer | #EDF2F5 | #22313A | Secondary containers and dark overlays |
| onSurface | #152D36 | #EAF4F6 | Main text |
| onSurfaceVariant | #526873 | #A1B6C0 | Supporting text, dates and input prefixes |
| outlineVariant | #DCE5E9 | #30424C | Dividers and quiet edges |
| outline | #71858F | #708894 | Meaningful control boundaries |
| primaryAction | #196C7C | #83D6E3 | Text links, focus, selected icons |
| primaryContainer | #D5F1F5 | #143F49 | Selected states and highlighted surfaces |
| onPrimaryContainer | #175663 | #83D6E3 | Content on primary container |
| disabledContainer | #E2E8EC | #293740 | Disabled control surface |
| disabledForeground | #8798A1 | #73848E | Disabled controls only |
| scrim | #00000066 | #00000099 | Modal overlay (RRGGBBAA) |

For scrim tokens, convert RRGGBBAA to Flutter AARRGGBB (`0x66000000`, `0x99000000`). All other hex values are opaque RGB.

### 3.2 Accent pairs

Use matched container and foreground tokens for decorative accents. Transaction direction uses the semantic pairs in §3.3.

| Family | Light container | Light foreground | Dark container | Dark foreground |
|---|---|---|---|---|
| Aqua | #D5F1F5 | #175663 | #143F49 | #83D6E3 |
| Mint | #DDF3E6 | #246345 | #183A30 | #9DE3B9 |
| Lavender | #EDE6FA | #65449A | #302640 | #C9B4F4 |
| Peach | #FCE9D8 | #965523 | #422F22 | #F5C59A |
| Blue | #E1ECFC | #315D9B | #21334D | #ABC9FA |
| Rose | #F9E3ED | #98456D | #402735 | #F1B2D1 |

In More, use blue for Loans, aqua for Categories, mint for Budgets, peach for History and lavender for Assets.

### 3.3 Semantic status pairs

| Status | Light foreground / container | Dark foreground / container |
|---|---|---|
| Success | #15803D / #DDF3E6 | #6EE7A0 / #183A30 |
| Warning | #B45309 / #FFF0D8 | #FCD34D / #422F22 |
| Error | #DC2626 / #FEE2E2 | #FCA5A5 / #46262B |
| Info | #2563EB / #E1ECFC | #93C5FD / #21334D |

Use the semantic foreground on neutral surfaces. For tinted surfaces use the pair’s `onContainer` color. Light mode uses #166534 for success, #92400E for warning, #B91C1C for error and #1D4ED8 for info. In dark mode these match each pair’s foreground.

### 3.4 Color rules

- Reserve cyan for the dominant action and selected highlights.
- Keep task screens neutral. More uses a distinct accent for each tool.
- Never use white text on brand cyan. Use `onPrimary`.
- Use `primaryAction` for text links and focus outlines.
- Maintain at least 4.5:1 contrast for normal text and 3:1 for large text, meaningful control boundaries, icons and graphical indicators. Test composited colors against adjacent surfaces.
- Do not use muted divider tokens as the only boundary of a control that needs a visible outline.
- Pair status color with text and/or a recognizable icon. Never rely on color alone.
- Dark mode uses deep tinted surfaces. Keep bright cyan selective.
- Map standard roles to Flutter `ColorScheme` and use the `ExtraColors` theme extension for accents, semantic status and additional roles. Preserve the exact brand color.
- Use the same color role for a component in light and dark mode. Use the scaffold background for page content, `surface` for raised cards and fields, and `AppSurface.overlay` for dialogs, menus, tooltips, and messages. Keep text and icons paired with the surface they appear on.

## 4. Forms

Use Add Transaction as the reference for entry forms. Apply the same spacing, surfaces, field headings, and tab motion wherever those components appear, including wallet, category, and budget forms. Each tab shows the fields and actions required by its own workflow.

### 4.1 Layout and spacing

Use the 8 dp grid from `AppDimensions` for screen, form, sheet, picker, and dialog spacing. Segmented tabs use the 4 dp inset in §5.1.

| Token | Size | Use |
|---|---:|---|
| `AppDimensions.space4` | 4 dp | Fine spacing within controls, segmented insets and badge offsets |
| `AppDimensions.space8` | 8 dp | Gaps between related controls and compact padding inside components |
| `AppDimensions.space16` | 16 dp | Gaps between form fields and standard content insets |
| `AppDimensions.space24` | 24 dp | Gaps between sections and padding inside roomier panels |
| `AppDimensions.space32` | 32 dp | Major section breaks and generous panel padding |

- Use larger multiples of 8 dp when a layout needs more room. Apply safe-area and keyboard insets from Flutter so the content clears system UI.
- Use `FormPageScaffold` and `AppDimensions.formHorizontalPadding` to align the header, tabs, fields and Save on 16 dp side insets. Give the docked keypad 8 dp side and bottom margins above the safe area and 8 dp inner padding so the keys align with the fields.
- Start with 56 dp digit rows. On full-page forms, size the four rows to match the last measured system keyboard height for the current screen size. Keep the rows between 48 and 72 dp and in place when calculator controls open.
- Use `NumberPadDock` in full-page forms, edit sheets and balance adjustments. Slide the whole panel up from the bottom and back down on dismissal. Keep the keys at full size and scroll the active field into view as the panel rises. Reverse smoothly if the user reopens it while it closes. Skip the slide for reduced motion.
- During a switch, reserve one area for the system keyboard and amount pad. Reveal the pad as the keyboard recedes. Switching between amount fields keeps the dock in place.
- Center the form title between the close control and any trailing action. Place the type tabs directly below the title.
- Place optional-detail icons and Save at the bottom of the scrollable form. On short forms, align them to the bottom of the page at its full height.
- Keep the compact edit sheet's Cancel and Save row visible while its fields scroll. Use `AppDimensions.touchTarget` for 48 dp touch areas and `AppDimensions.controlHeight` for the 56 dp Save button.

### 4.2 Fields and raised surfaces

- Use `FormFieldSurface` for text fields, closed picker fields, and the amount keypad panel. Use white in light mode and a slightly lighter charcoal than the page in dark mode. Give optional-detail actions flat icon or text buttons. Reserve the brand aqua fill for the primary action.
- Give fields, pickers, and search bars the same rounded ends as the Expense tab. Use `AppDimensions.controlRadius` for the surface, clipping, focus, and error borders. The radius is half the control height up to 28 dp. Use `AppDimensions.cardRadius` for larger panels and `AppDimensions.sheetRadius` for the top corners of sheets. Keep the shared soft shadow and readable hints, labels, and picker icons in both themes.
- Use sentence-case labels above the controls. Append a red asterisk (`*`) to required fields, including required pickers with a default selection. Leave optional labels unmarked. Keep removable fields on the shared `FormFieldHeader`, with the label at the leading edge and a close icon at the trailing edge. Use the same heading, spacing, and raised surface for Description and Repeat.
- Outside app settings, use a trailing filled Phosphor check circle in the accent color for selected rows in both picker modes. In multi-select pickers, show an outlined circle on every unselected row. In single-select pickers, reserve the trailing indicator for the selected row. Make the whole row tappable. Both wallet pickers use `WalletPickerRow` with the wallet icon on the leading edge. Show the currency below the wallet name in the budget picker.
- Use `FormTypeTabs` to choose Wallet or Category at the top of the budget form. Wallet covers all expenses in the selected wallets. Category reveals the required expense category picker. Keep the wallet picker available in both modes.
- With Combine currencies enabled, offer Combined and Per currency for wallet and category budgets. A combined limit uses the master currency at creation and can include wallets in any currency. Preserve that limit’s currency when the master changes. Show missing rates before saving a combined limit.
- In Category → Per currency, use multi-select currency pills for currencies with wallets. Pair each spending limit with a picker restricted to that currency. Share the category and period, then save each limit as an independent budget.
- When a new expense exceeds a matching budget, show a centered warning with the current spend, limit, projected spend and overage for each affected period. Cancel keeps the draft open. Save anyway records the expense.

### 4.3 Add Transaction tabs and amount

Use the same layout and component styles across **Expense**, **Income**, and **Transfer**, in that order. Use a full-width `FormFieldSurface` for the primary amount and budget spending limit. Align both lines to the start with 16 dp padding. Show the label and currency code above the value, such as `Amount (USD)`. Use the 40 sp amount style with tabular figures for the digits and the regular 16 sp body style for the currency symbol. Give the label and currency symbol the secondary text color. Scale long values down to fit on one line.

| Tab | Main details | Optional details when eligible |
|---|---|---|
| Expense | Title, expense category, wallet, and date | Description, Repeat, and installments |
| Income | Title, income category, wallet, and date | Description and Repeat |
| Transfer | From and To wallets, swap action, date and exchange rate for different currencies | Description, Repeat and transfer fee |

- Label the field `Title` and show a relevant example while it is empty. Keep the field's accessible name available after the user enters text.
- Show category and wallet in separate full-width rows. Below the wallet, place date and time in separate controls under one heading. Give the date twice the width of the time and stack the controls on narrow screens or with enlarged text. Format the date using the app language. Reveal counterparty and repayment fields according to the existing transaction rules.
- Use the shared segmented tabs described in §5.1. Keep Expense and Income in the first two positions. Use Transfer as the default third tab when at least two active wallets are available. The 48 dp overflow button lets the user select Loans, Pay credit card, or an available Transfer. Put the selected option in the third tab and move the previous option into the menu if it is still available. Keep the user on Add Transaction and preserve each form draft when switching. Respect reduced motion.
- Use the shared amount, wallet picker, date, and Save controls on Pay credit card. Stack the funding wallet and credit card pickers above the date. Use a same-currency transfer to record the payment.
- Open Loans from More. The plus button starts Borrow on I owe and Lend on Owed to me. Show Loan action above the amount using the same raised tiles as Wallet type. Use hand coins for Lend, a wallet for Borrow, ↓ for Collect and ↑ for Repay. Keep the descriptions available on long press. Use the same vertical arrows in the repayment picker. Entering Loans from Add Transaction starts on Lend and remembers the last action when returning to Loans. Keep lending and borrowing drafts separate.
- Use the same numeric amount keypad as Wallet Adjust when adding or editing a loan, making a payment, or collecting a repayment. Include digit keys, backspace, clear, and hide. Show the decimal separator when the amount field accepts fractional units. Limit loan amounts to positive values and keep the calculator menu out of loan forms. Prefill a single repayment with its outstanding balance and show the keypad when the amount is tapped.
- Show used credit in the credit card picker rows and selected field for expenses and card payments. Prefill the outstanding balance when a card is selected for payment and allow partial payments. Disable Pay credit card when no active card has a balance due.
- Use the shared amount pad for all editable money values. Use `AppField.currency` for transfer fees, monthly installment fees and the received amount in transfer edits. Use the source wallet's precision and zero shortcut for fees and the destination wallet's settings for the received amount. Month counts and interest percentages retain the system keyboard.
- Keep the keypad closed initially. Open it when the user taps anywhere on the amount field. Anchor it to the bottom of the page and scroll only enough to reveal the field. Keep the entered value when the user drags the form, swipes down on the pad, taps elsewhere or presses Hide keypad to close it. Put arithmetic in the calculator menu. On full-page forms, let the icons and Save scroll with the fields.

#### Amount pad shortcuts

Use one per-currency shortcut for every `NumberPad`. The bottom-left button appends zeros to the number being entered. Keep a single `0` in the center. For IDR, tapping `5` then `000` enters `5.000`.

| Currency and setting | Bottom left | Center | Bottom right |
|---|---|---|---|
| IDR by default | `000` | `0` | `,` disabled |
| Other whole-unit amounts | Selected `0`, `00` or `000` | `0` | `,` disabled |
| Fractional currencies and exchange rates | Selected `0`, `00` or `000` | `0` | Decimal separator enabled |

Store each choice in `currencies.zero_shortcut`. IDR starts with `000` and other currencies start with `00`. New currencies offer all three choices. In More → App settings → Currency, tapping a keypad pill cycles `0` → `00` → `000` → `0` and saves immediately. Put the base currency pill in the base card and the others beside their rates. Tapping the rest of a currency row opens a centered exchange rate dialog with Cancel and Save rate. Keep decimal precision independent of the shortcut. For wallet adjustments, place the sign button above Hide keypad so the bottom-left key stays available.

#### Cross-currency transfers

For a new transfer between different currencies, show **Exchange rate** below Date. The helper reads `1 USD in IDR` when the source is USD and the destination is IDR. The user supplies the rate offline.

- Open the shared docked `NumberPad` from `AppField.number`. Show digits, a decimal comma, backspace, clear and hide. The transfer amount uses the source currency’s shortcut. The rate uses the destination currency’s shortcut. Only one pad is visible at a time.
- Preserve up to 32 characters of rate input, including the separator. A rate such as `0,0000666667` needs more precision than the currency amount. The rate has no currency prefix, grouping, sign or calculator controls.
- Show **Amount received** in the destination currency below the field as soon as the conversion is valid. Round the result to destination minor units. Keep Save disabled for a missing or invalid conversion.
- Reset the rate when the currency pair changes, including swaps. Hide the field for same-currency transfers and credit card payments. Editing an existing cross-currency transfer exposes the saved received amount directly.

### 4.4 Optional details

- Place icons for unused optional details directly above Save. Give each icon a tooltip. Tapping an icon reveals its field in the scrollable content and brings it into view. Closing the field clears its value and restores the icon.
- Style Repeat like Description. Use the shared heading and close icon above a neutral raised surface. Put the animated frequency tabs and interval controls together, then show the optional end date as a standard date field. Use supporting text for the next occurrence.
- Apply the same reveal-and-remove pattern to wallet notes and custom budget names. In category creation, use a labeled switch for the optional follow-up to Budget. Saving an expense category with this switch enabled opens a separate spending-limit form with the new category selected.

### 4.5 Calendar and time picker

- Use `Pressable` scale feedback for date and time controls. Keep hover and pressed backgrounds transparent and preserve visible keyboard focus.
- Use one date picker dialog for Add Transaction, Custom ranges, and full weeks. Share `AppCalendar` with Analytics, including the Monday-first grid, circular selection, and today outline. Center all three 20 dp carets vertically with the month label. Align the previous and next arrows with Saturday and Sunday, keeping 48 dp tap targets.
- Point the caret beside the month and year to the right while the day grid is visible. Rotate it a quarter turn down as the wheels open and back to the right as they close. Match the calendar crossfade with the shared 180 ms ease-out motion and skip animation when reduced motion is enabled.
- Align the shared date and time tabs and the action row to the same 16 dp side padding inside the dialog. Keep 16 dp above the tabs and below the actions. Use a 48 dp minimum height for both rows and 8 dp of internal padding across the footer buttons.
- Place Today or Now at the leading edge as an accent text action. Group a neutral text Cancel and a brand aqua OK at the trailing edge.

## 5. Overview and shared components

- **Interface icons.** Use Phosphor glyphs from `phosphoricons_flutter` for controls, navigation, and inline indicators. Inherit the shared 20 dp size from `AppTheme`. When a component needs an explicit size, use `AppDimensions.iconSize` so its icons match the rest of the screen. Use filled variants to mark selected states where appropriate.
- **Icon buttons.** Center the 20 dp glyph inside a 48 dp touch area. Give the Add Transaction overflow button a circular `RaisedSurface` with the same height, padding, surface color, outline, and shadow as the tab track. Keep secondary icon buttons flat for optional details, Swap, carousel arrows, and swipe actions.
- **Profile avatars.** Mix illustrated human and animal portraits in one image-only picker with screen-reader labels. Give picker buttons 8 dp of padding and mark the current choice with an accent ring. Allow a small gap above each head and crop the clothing into the lower edge of the circle. Use transparent portrait artwork and let `PortraitAvatar` supply the circular background from the active color scheme. Use the same crop in the picker, Settings, and main header. Keep the saved identifier stable when artwork is refreshed.
- **Analytics.** Use the existing pie slice navigation icon and the Analytics title. Show Week, Month, Year, and Custom in one `FormTypeTabs` control with Month selected initially. Open Calendar from the header. Keep the full transaction history and its filters under More.
- **Offline conversion.** More → App settings → Currency sets the master currency and the optional Combine currencies switch. Enter rates locally as the value of one foreign unit in the master currency. Show the last update date. Offer a saved rate on transfers and allow users to save a new quote separately from fees.
- **Combined view.** Use the latest saved rates for the Home balance. Mark estimates with ≈ and expand to show balances in their original currencies. Use the rate effective at each transaction for spending, income, charts and budget warnings. The first saved rate covers older transactions. If a rate is missing, show the affected currencies separately with an action to set the rate.
- **Combined analytics.** With conversion enabled, open on Combined and retain individual currency pills. Include a Spending by currency card with converted amounts and shares. Show combined limits in Combined and individual limits under their respective currencies.
- **Analytics filters.** Put a 48 dp circular funnel button 8 dp to the right of the date picker. Highlight it when any filter is active. Use the History filter sheet. Show Currency only when multiple currencies are available, then Wallet and Category. Allow multiple wallets and categories. Keep Reset and the live result count visible. Keep currency shortcuts in sync and retain filters across period changes. Apply filters to spending, income, comparisons and category totals. Compare filtered spending with full applicable budget limits. Calendar and History keep their own views.
- **Category filter.** Show All categories, expense and income shortcuts, selected categories and a searchable Choose categories action. Include subcategories when selecting a parent. Choosing a child narrows that branch and keeps unrelated selections. Include ancestor budgets when filtering a subcategory.
- **Currency filters.** When multiple currencies are in use, show All and the currency codes as compact wrapping pills on Analytics and Budgets. Give the selected pill an aqua fill and outline. Start Analytics on the preferred currency when available. For All, give each currency a heading, separate cash flow, an independently selectable spending chart, budget progress and top categories. Keep the date range shared. Open Budgets from a chart with that currency selected. Opening Budgets directly shows all limits grouped by currency.
- **Period control.** Below the tabs, use a raised pill with a subtle outline. For Week, Month, and Year, place previous and next arrows at the edges with 48 dp touch targets. Center the calendar icon, semibold date label, and down caret together. Tap the center to open the picker. Disable Next at the current period. For Custom, align the prompt or selected dates to the left and the down caret to the right with 16 dp insets. Omit the calendar icon and both side arrows. Make the full pill tappable. Remember each tab’s dates while the page stays open. Cancel preserves the selection.
- **Week picker.** Use the Monday-first `AppCalendar` grid. Show adjacent-month dates to keep each week complete. A single tap selects Monday through Sunday. Highlight all seven days, show the exact dates above the grid, and offer This week, Cancel, and OK.
- **Month and year pickers.** Share `CalendarWheels` with Add Transaction. Month uses a scrolling month and year side by side. Year shows a single year wheel. Offer This month or This year as the quick action.
- **Custom dates.** Start with “Select date range” and no dates selected. Wait for a confirmed selection in the shared calendar before loading any analytics cards. Include both endpoints and keep the last confirmed dates when the picker is dismissed. Show the day count with net cash flow. Divide spending into up to five consecutive intervals and label the selected interval on tap. Keep cash flow, categories, and the daily average tied to the full range.
- **Period budget.** For Custom, prorate each active limit in the selected currency by calendar days in each weekly, monthly, or yearly cycle, respecting the configured start day. Show the estimates separately with a link to Budgets. Keep saved limits unchanged.
- **Analytics cards.** Stack net cash flow, spending trend, budget progress, and top categories on `RaisedSurface` cards with 16 dp padding and gaps. Use tabular figures and the existing currency formatting. Keep currencies separate unless Combine currencies is enabled. Exclude transfers from income and spending.
- **Net cash flow.** Keep date selection in the period control. Give the signed net amount the strongest type, mint for a surplus and the error color for a deficit. Place total income and expenses below a divider. Show the spending change against the preceding period only when there is a positive baseline.
- **Spending trend.** Show only dates in the selected range. Week shows all seven weekdays and dates from Monday to Sunday, including days without spending. Month groups dates by Monday–Sunday weeks, clipped at both month boundaries. Year shows January through December. Highlight the current interval or the last interval for past periods. Tap a bar to reveal its dates and spending below the chart. Keep all other cards tied to the full selection. Expose each interval and amount to screen readers. Calculate the daily average through today for the current period.
- **Budgets and categories.** Match active limits to the selected currency and frequency. Use spending within the exact calendar dates shown in the picker, respecting each budget’s wallet and category filters. Keep overlapping limits separate and label historical comparisons as using current limits. Show the five largest expense categories for the same dates, with amounts and percentages of all spending, including uncategorized expenses.
- **Analytics calendar.** Show `AppCalendar` inline above the selected day's transactions. Display the weeks that overlap the month. Center activity dots 4 dp below the date circle, using blue for income, red for expenses, and purple for both. Enable dates with transactions, including transfers. Use neutral gray for empty date numbers in both themes.
- **Wallet overview.** Place Total balance on a soft aqua wash and give the amount the full available width. With conversion off, sum active non-credit wallets in the master currency. Keep the visibility control beside the title and omit the wallet selector and count. Show monthly income and expenses above the Income, Expense and Transfer actions. Choose the wallet in the transaction form.
- **Home insights.** Show the share of this month’s income saved after expenses. Give the two largest spending categories side-by-side cards with soft icon backgrounds. Show the percentage of a matching monthly budget used, or label the category’s share of spending when there is no single matching budget. See breakdown opens the Analytics tab. Tapping a category card opens the full spending list.
- **Home lists.** Show up to two upcoming payments in due-date order. Use the All Debt Pay button for card bills and the same button for recurring expenses. Confirm the amount, wallet and scheduled date before recording an expense early. Keep subsequent dates on the original schedule.
- **Latest receivables and debts.** Give each section its own raised card with up to two outstanding personal balances, ordered by the latest amount lent or borrowed. Share the progress indicators, details and Collect or Pay actions with All Debt. View all opens All Debt with only receivables selected for Latest receivables and the full list for Latest debts.
- **Recent activity.** Show the three most recent transactions across wallets. Use thin dividers and keep the category badges and preferred time format.
- **Wallet page.** Use one continuous scaffold background behind the header, deck, chooser and History in both themes. Share wallet tints between Overview and Wallet. Soften custom tints as needed to keep supporting text readable.
- **Wallet history.** Place All, Money in and Money out below the heading as text-only `FilterPill` controls. Mark the selected filter with an aqua outline, a `primaryContainer` fill and a semibold label. Omit the checkmark. Group entries by local date in one `RaisedSurface` per day with thin dividers between rows. See §5.4 for the row layout.
- **Filter sheets.** Use the same wrapping `FilterPill` controls in History, All Debt and Receivables. Keep 48 dp tap targets. Mark selected options with a check, an aqua outline and a `primaryContainer` fill. Group options by type, wallet and date where applicable. Count active groups beside the sheet title and keep Reset and the live result count visible while the choices scroll. In Filter transactions, keep the drag handle and omit the close icon and horizontal dividers. Dismissing the sheet discards draft changes.
- **Filter dates.** Offer Today, This week, This month and Last 30 days alongside the shared custom calendar and multi-month picker. Weeks start on Monday. Include both endpoints and count today as the last of the 30 days.
- **Wallet activity.** Use the same card dimensions for every wallet type and both faces in the wallet deck. Match the front's surface on the back. Group the current period and chevron in a single top-right button on every wallet. The button replaces the totals and actions with a transparent period list inside the card. Show a trailing checkmark on the current range and keep the card the same size when the list opens. Show income in mint and expenses in rose, and animate the bars when the date range changes. Keep wallet actions below the totals.
- **Wallet chooser.** Use compact card fronts in the carousel and reorder view. Start at 208 dp tall and let the height grow with card width on larger screens.
- **Credit card wallets.** Follow the shared wallet card surface, theme colors, and activity layout. Show the next due date beside the plain Credit label when a due day is configured. Show used credit, utilization, and remaining credit on the front. Keep the wallet's balance visibility control and hide the usage figures when the balance is hidden. Show expenses on the back with Edit, Payment, Archive, and Delete. Open the shared credit card payment form with the card selected and the outstanding balance prefilled. Disable Payment when the card has no balance due.
- **Credit card activity.** Only credit cards show History and Debt in an icon-led `FormTypeTabs` pill below the deck. Open on History with the existing filters and See all action. In Debt, use a raised statement card with the amount due, a due or overdue badge, the recorded minimum when available, and Pay bill. Use the same payment form and eligibility as Payment on the card back.
- **Unbilled spending.** When the last statement has no outstanding payment and the open cycle has a balance, show the due date for the upcoming statement on the card. In Debt, label the amount Unbilled balance, show the closing date, and keep Pay bill disabled until a payment is due. Exclude reserved installment principal from the unbilled amount.
- **Installments.** Below the statement, show the active count and one raised surface with dividers. Each row shows the category, plan name, remaining scheduled amount, next charge, and progress bar. Count installments posted to the card separately from payments toward the statement.
- **Lists and pickers.** Align icons, text, and trailing values in rows. Keep picker options transparent in both themes. Use spacing or quiet dividers to group options. Indicate selection with a check or another recognizable cue.
- **Sheets.** Use a solid surface, rounded top corners and a clear title. Keep search and existing creation actions reachable.
- **Typography.** Use the platform font and the shared `AppTypography` scale. Use tabular figures for changing values and the 40 sp display style for the primary editable transaction amount.
- **Displayed amounts.** Use `MoneyText` or inline `moneySpan` for cards, history, analytics, summaries and dialogs. Render the sign, currency and digits with the same font size, weight, color and baseline. Scale the whole value together when space is limited. Wallet deck balances use `displaySmall` at 32 sp and weight 600. History amounts use `titleSmall` at 16 sp and weight 600.
- **Signs and separators.** Use `formatMoney` for signed amounts. Put one space after the ASCII sign and one after the currency, as in `+ Rp 80.000`, `- Rp 80.000` and `- $ 12,50`. Use periods for thousands and a comma for fractions. Show a plus for positive flows and changes. Ordinary positive balances and zero amounts have no sign.
- **Editable amounts.** Retain the smaller, muted 16 sp regular prefix from `currencyPrefixStyle` in inputs. The main transaction and budget digits use 40 sp at weight 700. See §4.3 for the keypad and rate field.
- **Cards and grouped content.** Reveal each card or panel as one unit. Place one `Reveal` outside the surface so its shadow, background, border, dividers, rows, amounts, icons, progress bars and actions share the same fade and movement. Include the group heading and total on All Debt and the date on each History card. Keep the contents of an animated surface free of nested entrance animations. Let a dialog, dropdown or expanding section carry its fixed contents through its own transition.
- **Entrance motion.** Stagger separate cards, standalone fields and independent choices from top to bottom. Start items on the same row together, including wrapped controls and grid cells. Space row starts up to 70 ms apart and shorten the interval on dense screens so the last row starts within 350 ms. Fade each item over 350 ms with `Curves.easeOutCubic`. Lift cards and rows by 12 dp and keep editable fields stationary. Use `Reveal` for one item, `.staggered()` for sibling items, and `revealItems` for lazy builders. Skip layout gaps, dividers and offscreen items. Respect reduced motion.
- **Motion and interaction.** Start a fresh sequence for newly mounted items or when a hidden tab becomes active. Keep existing rows stable during data refreshes and typing. Preserve layout, hit targets, semantics and focus. Show content immediately for reduced motion or accessible navigation. Keep selection, keyboard and expansion transitions independent.

### 5.1 Segmented tabs

- Use `FormTypeTabs` for short, single-selection rows such as Week, Month, and Year. Give each tab equal width and center its label. Optional leading icons use `AppDimensions.iconSize`.
- Use a `surface` track with a quiet `outlineVariant` border. Fill the selected tab with `primaryContainer` and use `onPrimaryContainer` for its label and icon. Use `onSurfaceVariant` for inactive labels and icons. Set labels in `labelMedium` with semibold weight on the selected tab and medium weight on the others.
- Use `AppDimensions.segmentedControlInset` for 4 dp between tabs and between the track edge and the selected fill. Give labels 8 dp of internal padding and keep the tap area at least 48 dp high. Let the row grow when labels wrap. Keep formatted date and time values on one line.
- Use the default pill appearance of `FormTypeTabs` throughout the app. Match the Expense tab with a stadium shape for both the `surface` track and the aqua selected fill.
- Slide the selected fill using `AppMotion.transitionFor(context)` and `Curves.easeOutCubic` in `SegmentedTabTrack`. Keep the current selection exposed to assistive technology and honor reduced motion.
- Use `CategoryPickerTabs` for scrollable icon tabs in pickers, with the same spacing and colors, 48 dp targets, and a tooltip for each icon. Give the track and selected fill a stadium shape.
- In Choose Categories, keep all icons visible when they fit. On overflow, let the whole row loop in both directions, including All categories. Show half of the next icon at the trailing edge. Tapping it brings it fully into view. Swiping only moves the row and keeps the active filter.

#### Floating bottom navigation

- Keep the navigation group 50 dp tall and up to 300 dp wide. Use a stadium outline for the tab bar. Keep the 8 dp minimum side insets, 24 dp minimum bottom inset, and system safe area. Align the expanded wallet search and reorder controls to the same edges.
- Opening the wallet chooser shrinks the bar into a 48 dp circular search button. Tapping it expands the field in place and filters wallets by wallet or bank name. Show Cancel and Save in that space during reordering. Restore navigation when the chooser closes.
- Use the compact dock for both Hide on scroll and Always visible in Settings → Appearance → Navigation bar. Under Add button, show two text-only choices. Default to FAB in center, with a 16 dp plus in a 38 dp circle between Wallet and Analytics. FAB on right places a separate circular button with a 20 dp plus to the right of the bar. Use `primary` for the circle and `onPrimary` for the plus. Remember the selection.
- Keep Overview, Wallet, Analytics and More in that order with their 20 dp Phosphor icons. Give all controls inside `SegmentedTabTrack` equal width. Show icons only and keep their positions fixed as the `primaryContainer` pill slides between destinations. Use `onPrimaryContainer` for the selected icon and `onSurfaceVariant` for inactive icons. Preserve screen reader labels, the selected state, and 48 dp minimum tap targets.
- Tapping the plus opens Add Transaction and preserves the selected destination. Holding the plus has no action. Hide the separate button with the bar during wallet selection.

### 5.2 Surface depth

- Glass Dark uses [GlassStyle](lib/theme/glass.dart). Wrap new page routes in `PageBackdrop` so their transparent scaffolds have an opaque gradient behind them. The main tabs and `AppRoute.slideUp` already provide it.
- Use translucent panels for grouped content. Apply the shared glass finish to control surfaces, including compact section actions such as See breakdown. Clip backdrop filters to the exact control shape. Keep labels and icons above the filter.
- Use a light blur on the dock and compact action pills. Where shader filters are available, magnify the background by 2% and bend it slightly at the rim. Use a denser tint and a 7 sigma blur on sheets. Repeated rows, keypad keys and list cards use highlights and translucent fills without a backdrop filter per item. Keep financial status colors and user-selected wallet tints legible. High-contrast mode uses the solid theme of the selected brightness.

- Use `AppSurface.shadows` for custom raised surfaces such as wallet cards and form panels. Use `RaisedSurface` when the surface also needs a Material for interactive content. Keep the component's existing radius, padding, and semantic colors.
- In light mode, use the white surface and shared soft shadow for raised panels. Place accent color on the existing action, icon, selection, or wallet tint.
- In dark mode, use the charcoal `surface` against the darker screen background. Raised panels use the quiet `outlineVariant` edge where their shape needs definition. Dialogs, menus, and sheets use the lighter `surfaceContainer` tone. Dark surfaces use tonal separation and zero shadow.
- Use the shared `AppSurface.elevation` and shadow color through `AppTheme` for Material buttons and overlays. Keep inline text actions, list rows, badges, and decorative icons flat.

### 5.3 Actions and modal footers

- Use one `FilledButton` with brand aqua and `onPrimary` for form and confirmation actions such as OK, Apply filters, Save, Record payment, and Record collection. Use the semantic error fill for a destructive confirmation.
- Use flat `TextButton` or `IconButton` controls for secondary actions. Leave the resting fill, outline, and shadow clear. Use `onSurface` for neutral actions such as Cancel and Reset. Use `AppTheme.dismissAction` with `onSurfaceVariant` for Done and other read-only dialog dismissals. Use `primaryAction` for contextual links and semantic foregrounds for actions such as Delete. Keep the tap target at least 48 dp and show keyboard focus.
- In read-only detail dialogs, use `AppTheme.contextualAction` for actions that open another screen. In Loan details, place Done to the left of Pay or Collect at the trailing edge and use the standard semibold label weight for both. Done uses muted `onSurfaceVariant` text. Pay and Collect use `primaryAction` text with a transparent background and no outline or shadow. They open the repayment form, where Record payment and Record collection are filled confirmation buttons. In Transaction details, Done is the sole dismiss action and uses the same neutral, semibold style.
- Use `SectionHeading` for a section title and optional trailing action. Align the edge of the compact `SectionAction` button with the content edge. Use the heading color for its label and trailing chevron. Apply this style to See all, Filters, Pay all, Collect all and Budgets.
- Use `titleMedium` for dialog titles. Give standard dialog content and footers 24 dp side insets and 16 dp below the last action. Use `ActionFooter` for trailing groups in custom dialogs, sheets, and forms, with 8 dp between controls horizontally and when they stack. Match sheet and form footers to their own content insets.
- Use `DetailDialog` and `DetailRow` for read-only details. Align the title, divider, and labels to the leading content edge. Align values and the last action label to the trailing content edge. Use 8 dp between detail rows and 16 dp between the two columns. Leave 16 dp below the details and below the footer. Leave 16 dp between visible footer labels when they fit on one line and maintain 48 dp tap targets. Let actions stack at large text sizes.
- Apply the app palette and button theme to framework pickers. Keep contrasting fills on selected dates and options, segmented tracks, field surfaces, and keypad keys where they communicate state or support input.

### 5.4 History rows and transaction details

Use `HistoryTile` in Wallet, More → History and the Analytics calendar. Lead with the direction icon, then place the title above the supporting detail. Right-align the amount above the time. Use 16 dp side padding, 12 dp vertical padding and 12 dp between the icon and text. Keep long titles to one line with an ellipsis. At large text sizes or narrow widths, let the title wrap and move the amount and time below the labels.

| Entry | Main icon | Amount |
|---|---|---|
| Income, including a collected repayment | One centered ↙ on green | `+ Rp 80.000` |
| Expense, including a debt payment | One centered ↗ on red | `- Rp 80.000` |
| Transfer | ↗ above ↙ without a badge | Signed for a selected wallet, unsigned across all wallets |
| Balance adjustment | Scales | Signed difference with the previous and updated balances below the title |
| Initial balance | Wallet | Original nonzero balance at wallet creation, with the wallet name below the title. Show it in Wallet → All and History without adding it to transaction totals. |

- **Day headings.** Use `HistoryDayCard` to group each local day's rows in a single raised card with thin dividers. In Wallet and More → History, use Today and Yesterday for the current and previous local days and the full date for all other days. Refresh the headings at local midnight and when the app resumes. In the Analytics calendar, omit the date heading and its spacing because the calendar already shows the selected day.
- **Calendar totals.** Below the calendar, show the selected day's total amount on the left and its transaction count on the right. Use History's calculation, summing absolute amounts once per row and keeping currencies separate. Show zero for an empty day.
- **Time.** Follow More → App settings → Time format. Support 24-hour time (`HH:mm`, the default) and 12-hour time (`h:mm a`). Place the time below all amounts, including the second currency for transfers. Match the detail text with `bodySmall` and `onSurfaceVariant`. Keep the full date and time available to screen readers and in transaction details.
- **Direction icons.** Use a 40 dp circle in lists and 48 dp in the detail dialog. Use the success, error or aqua container for income, expense or transfer respectively. Draw the arrows in `onContainer` in light mode and `onSurface` in dark mode.
- **Category.** For income and expenses with a category, place a circular badge at the bottom right. Give it half the main circle's diameter including a transparent gap that reveals the row or dialog background. Use the same fill as the main circle. The repayment badge uses ↓ for a collection and ↑ for a debt payment in the same color as the main arrow. Other categories retain their chosen emoji.
- **Text.** Wallet, More → History and the Analytics calendar share `HistoryTransactionRow`. For transfers, show `Cash to Cash 2` with the note or `Transfer` below. For other entries, show the category, note or type in Wallet and the wallet name in History and Calendar. If the subtitle would repeat the title, use the wallet name.
- **Transfers.** Keep the paired arrows in both wallets. The sending wallet shows the negative debit including fees. The receiving wallet shows the positive amount in its own currency. In all-wallet history, show the source amount and add the received amount on a second line when currencies differ. The detail dialog separates Sent, Received and Fee.
- **Interaction.** Tap a transaction to open its details. Wallet history supports swipe actions for Duplicate, Edit and Delete. See all carries the selected wallet into History. More → History starts with all wallets and offers wallet, type and date filters.

### 5.5 More

- In More, give History and All Debts a full row each, in that order. Place Categories beside Budgets in the third row and Loans beside Assets in the fourth. Use current counts and status summaries on the tool cards.
- In All Debt, show a thin aqua bar and the percentage paid for personal IOUs or collected for money owed to you. Keep credit card rows free of progress indicators. Tapping a card opens its transaction or linked history. Keep Pay and Collect separate from the row tap.
- Personal IOUs, money owed to you and active card installments open a two-page dialog. Show the original transaction or purchase on the first page and payment history on the second. Support horizontal swipes and two centered, tappable dots in the footer. Show only posted charges for the selected installment plan. Keep card bill payments separate.
- Keep one App settings shortcut below the tools on More. Place Currency, Recurring, Backup & restore and Transfer data in the Preferences panel inside App settings. Show the selected currency code and symbol and the number of scheduled recurring rules. Show local and cloud backup dates separately. Offer QR transfer and file restore during setup.
- App settings groups avatar and display name, appearance, the app icon on supported devices and the Last wallet / Pinned wallet preference. Use the same theme bottom sheet for System, Light, Dark and Glass Dark in settings and setup. Highlight selected settings with a border and fill, without checkmarks. Offer White, Aqua and Midnight icons independently, with Aqua as the default. Play the startup animation automatically and respect reduced motion.
- Loans separates **I owe** from **Owed to me**. Show outstanding and settled entries by person. Use Pay or Collect for a single entry and Pay all or Collect all for a group. Keep amounts in different currencies separate.

## 6. Verification

- Try `5` then `000` in IDR. Switch the bottom-left shortcut to `00` and reopen the app. Verify the comma stays on the right for every currency and only accepts input for fractional amounts and exchange rates.
- For a cross-currency transfer, switch between Amount, Exchange rate and Transfer fee. Enter a small fractional rate, check the received preview and save. Verify the rate clears on swap and the field disappears when both currencies match. Reopen the transfer and verify that the fee and received amount can be edited independently.
- Check matching sign, symbol and digit styles on wallet cards, history and dialogs. Confirm the smaller input prefix remains visible. Compare a transfer from each wallet and from all wallets, including a fee and differing currencies.
- Check that times line up with the right edge of amounts, category badges sit at the bottom right of their icons, and Today and Yesterday follow the local calendar. Verify both transfer arrows remain legible in light and dark themes.

- Check Analytics with an empty period, overlapping budgets, multiple currencies, a week crossing New Year, a one-day custom range, and a leap year. Verify both wheel pickers and that the range includes the entire final day. Verify the arrows advance one period, Next stops at the current period, and tapping a bar shows its amount without changing range totals. Check that Calendar and More → History still open.

- Switch through all four destinations in both themes. Check that the plus stays centered, the bar remains icon-only, and both add gestures work. Verify accessible names and tap targets on narrow screens and with enlarged text.
- Check Expense, Income, and Transfer in both themes. Verify the shared layout, relevant fields, quick tab switches, and reduced-motion behavior.
- Check tab insets, label wrapping, selection contrast, and tap targets in both themes. Verify that picker tabs still scroll and that the wallet activity selector still applies the selected date range.
- Check wallet cards, form fields, floating controls, and overlays in both themes. Verify the shared light shadow, the dark surface separation, and readable focus states.
- Check wallet, category, and budget forms for consistent insets and control styles. Check long values, enlarged text, inline errors, and back navigation with an in-progress form.
- Verify both navigation layouts, including the 16 dp centered plus and the 20 dp separate plus. Check that new layouts use the shared spacing tokens.
- Verify that revealing an amount field keeps the keypad open. Drag the form to dismiss the pad and check that the amount stays filled and Save is reachable.
- Verify that optional fields appear when tapped and restore their icons when removed. Check the Repeat frequency, interval, and end date, and verify that the calendar footer aligns with the date and time tabs.
- Check trailing section actions, dialog and sheet footers, swipe actions, and wallet reorder controls in both themes. Verify content-edge alignment, neutral secondary actions, accent text links, and filled primary confirmations.
- Compare the Debt and Receivable detail footers in both themes. Check the gap from Done to Pay and Collect, the position of the last label, and the right alignment of the detail values. Check Transaction details against the same content and footer insets.
- Run formatting, analysis, and relevant Flutter tests for implementation changes.
