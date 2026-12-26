# AGENTS.md — Khaata

This file provides repository context for future coding sessions. It describes the implementation as it exists; it is not a target architecture.

## Project summary

Khaata is a cross-platform Flutter personal-finance tracker using a local SQLite database through Drift. Monetary values are currently represented in minor units (integer cents) and the app uses no remote backend.

- Flutter/Dart SDK constraint: `dart ^3.13.0`
- Main dependencies: Drift, `flutter_bloc`, `go_router`, `shared_preferences`, `file_picker`, `file_saver`, `intl`, and `uuid`
- Database name: `khaata`
- Database schema version: `3`
- Platforms: Android, iOS, Windows, macOS, Linux, and web code are present

## Repository layout

- `lib/main.dart`: initializes preferences, the Drift database, repositories, Bloc, router, and app widget.
- `lib/app/`: top-level `App`, router, navigation shell, theme, and global Bloc state.
- `lib/app/bloc/`: settings and onboarding state backed by `SharedPreferences`.
- `lib/features/dashboard/`: dashboard, overview balance, and quick actions.
- `lib/features/accounts/`: account pages, account modals, dropdowns, reconciliation, and `AccountRepository`.
- `lib/features/transactions/`: transaction, category, and counterparty pages/widgets plus their repositories.
- `lib/features/insights/`: transaction filters, aggregate summary widgets, and the insights page.
- `lib/features/onboarding/`: introductory onboarding flow.
- `lib/features/settings/`: settings UI and file handling; JSON import/export logic lives in `services/import_export.dart`.
- `lib/database/`: Drift table declarations, database setup, migrations, and generated files.
- `lib/database/tables/`: account, transaction, category, and counterparty table definitions.
- `lib/common/`: formatting, colors, and small helpers.
- `lib/widgets/`: shared dialogs and form controls.
- `test/drift/app_database/`: generated database schema fixtures and migration tests.
- `drift_schemas/app_database/`: checked-in Drift schemas for versions 1–3.

## Architecture and data flow

The app uses feature-oriented folders with repositories as the UI-to-database boundary:

`UI widget -> Repository -> Drift/SQLite -> Drift watch stream -> StreamBuilder -> UI`

- `RepositoryProvider` registers `AccountRepository`, `TransactionRepository`, `CategoryRepository`, and `CounterpartyRepository` at startup.
- Feature repositories perform CRUD and reactive aggregate/list queries, and own multi-step operations that must be atomic or coordinated: `TransactionRepository` handles transfers, associated transaction updates, and reconciliation; `AccountRepository` handles account creation with an opening balance and the fallback default account.
- Database mutations are followed by automatic UI refresh because relevant queries use Drift `watch()`/`watchSingle()`.
- Pages usually use `StreamBuilder`, not feature-level Bloc/Cubit classes.
- `AppBloc` manages only global preferences and onboarding state.
- `GoRouter` uses an indexed `StatefulShellRoute` for Dashboard, Accounts, Insights, and Settings. It redirects unfinished onboarding to `/onboarding`.

Do not introduce a separate cache or state layer without first identifying whether Drift streams can supply the same data.

## Database schema

Four tables are declared in `AppDatabase`:

- `Accounts`
  - Integer ID, title, optional description, color ID, creation time, and `isolatedAccount` boolean.
- `Transactions`
  - Integer ID, account, transaction type, integer amount, optional title/description, creation time, optional category, optional counterparty, and optional associated transaction ID.
- `Categories`
  - Integer ID, name, and color ID.
- `Counterparties`
  - Integer ID, name, optional description, and optional default category ID.

Relationships:

- Transaction account → Account: `ON DELETE CASCADE`
- Transaction category → Category: `ON DELETE SET NULL`
- Transaction counterparty → Counterparty: `ON DELETE SET NULL`
- Counterparty default category → Category: `ON DELETE SET NULL`
- Associated transaction → Transaction: `ON DELETE CASCADE`

Migrations are at schema version 3. Version 1→2 adds categories/counterparties and rebuilds the transactions table to establish cascade behavior. Version 2→3 adds `associatedTransactionId` and `defaultCategoryId`.

Foreign keys are enabled with `PRAGMA foreign_keys = ON` before the database opens.

## Business rules

- Store money as integer cents, not `double` values.
- `income > 0`, `expense < 0`, and reconciled adjustments may be either sign.
- Display conversion uses `amount / 100` and up to two decimal places.
- `parseRawAmount()` is the helper for converting entered text to cents.
- Isolated accounts are excluded from overall totals and default insight filters.
- When a user explicitly selects isolated accounts in the account filter, include their transactions in insights and history as selected.
- Date filters are inclusive at both the `after` and `before` boundaries; custom range end dates are normalized to the end of that day.
- Overall balance is the sum of transactions.
- Income is the sum of positive transactions.
- Spending is returned/displayed as the absolute sum of negative transactions.
- A transaction title may be `null`/empty; `getTitle()` generates “Incoming transaction” or “Outgoing transaction”.
- A counterparty default category is applied by the transaction modal only if no category is already selected.
- Transfers are implemented as two normal transactions with opposite signs linked through `associatedTransactionId`; they are not yet a distinct database transaction type.
- Account deletion removes associated transactions through the foreign-key cascade.
- Category and counterparty deletion set references on transactions to `null`.
- Deleting a transaction with an associated transfer counterpart can cascade-delete that counterpart.
- Reconciliation creates a transaction representing the difference between actual and recorded account balance.
- Opening balance creates a normal transaction titled “Opening Balance”.

## Common UI and coding conventions

- Follow the existing feature folder structure and use repositories for database access.
- Prefer `StreamBuilder`/Dart streams for data that should react to Drift changes.
- Prefer repository methods over direct database calls inside feature widgets.
- Preserve existing null-aware `Value<T>`/`Value.absent()` patterns when updating Drift companions.
- Use `context.read<T>()` to access repositories and `AppBloc`; use `context.watch`/`BlocBuilder` where reactive UI rebuilds are needed.
- Reuse `KhaataColors`, `AmountEntry`, `DropdownWithAction`, `ConfirmDialog`, date-time picker, and the existing modal patterns.
- Format with `dart format` and run `flutter analyze` after implementation changes.
- Generated Drift code and migration schema fixtures should not be edited manually.
- The codebase currently uses Dart constructor syntax such as `const new(...)`; preserve the surrounding style unless deliberately changing a broader convention.

## Import/export

`ImportExportService` in `lib/features/settings/services/import_export.dart` handles JSON serialization, virtual UUID mapping, foreign-key remapping, and database sequencing. Settings owns file selection and saving. Integer database IDs are replaced by temporary UUID virtual IDs during export so they can be remapped during import.

Import runs in a single Drift transaction, inserts records in dependency order, and resolves associated transaction IDs in a second pass. Import adds data alongside existing records. Duplicate detection and merging are not implemented yet and should not be assumed.

## Development commands

Run these from the repository root:

```sh
flutter pub get
flutter analyze
flutter test
flutter test test/drift/app_database/migration_test.dart
```

Regenerate Drift and build_runner output after table or database changes:

```sh
dart run build_runner build --delete-conflicting-outputs
```

For a platform build:

```sh
flutter build apk --release
flutter build windows --release
flutter build linux --release
```

Use the platform-specific build command appropriate to the target.

## Testing notes

- Migration tests verify all generated Drift schema transitions.
- Focused repository test files in `test/features/` cover accounts/opening balances, cents and totals, isolated accounts, transfers, reconciliation, filters/date boundaries, transaction search, import/export, and foreign-key cascades.
- Add Drift tests for database behavior and Flutter tests for widgets when changing repositories or UI flows.
- Migration changes require both generated Drift code and schema fixture updates to remain consistent.
