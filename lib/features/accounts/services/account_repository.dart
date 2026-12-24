import 'package:drift/drift.dart';
import 'package:khaata/common/khaata_colors.dart';
import 'package:khaata/database/database.dart';

/// Repository for managing accounts stored in SQLite database
class AccountRepository {
  const new({required this.db});

  final AppDatabase db;

  /// Streams the list of all accounts stored in database.
  ///
  /// This uses Drift's watch and streams the accounts once the underlying
  /// accounts data changes.
  Stream<List<Account>> watchAccounts() {
    return db.select(db.accounts).watch();
  }

  /// Streams a single account from its ID.
  Stream<Account> watchAccount(int id) {
    return (db.select(
      db.accounts,
    )..where((a) => a.id.equals(id))).watchSingle();
  }

  /// Creates account from the provided JSON data.
  ///
  /// Returns the ID of created account.
  Future<int> createAccountFromJson(Map<String, dynamic> data) async {
    return await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            title: data["title"],
            description: wrapValue(data["description"]),
            color: wrapValue(data["color"]),
            isolatedAccount: wrapValue(data["isolatedAccount"]),
          ),
        );
  }

  /// Creates a new account with given details.
  ///
  /// Returns the ID of created account.
  Future<int> createAccount(
    String title, {
    String? description,
    KhaataColors color = .slate,
    bool isolatedAccount = false,
  }) async {
    // Account.id is an integer with auto-increment and insert() returns rowid
    // which will be equivalent to Account.id in this case.
    // This will need to be changed if in future, Account.id uses some other scheme
    // of IDs.
    return await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            title: title,
            description: Value(description),
            color: Value(color.id),
            isolatedAccount: Value(isolatedAccount),
          ),
        );
  }

  /// Creates an account and its opening balance atomically.
  ///
  /// Opening balance is stored as a normal transaction titled "Opening Balance".
  Future<int> createAccountWithOpeningBalance(
    String title, {
    String? description,
    KhaataColors color = .slate,
    bool isolatedAccount = false,
    int? openingBalance,
  }) {
    return db.transaction(() async {
      final accountId = await createAccount(
        title,
        description: description,
        color: color,
        isolatedAccount: isolatedAccount,
      );

      if (openingBalance != null && openingBalance != 0) {
        await db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                amount: openingBalance,
                title: const Value('Opening Balance'),
                createdAt: Value(DateTime.now()),
              ),
            );
      }

      return accountId;
    });
  }

  /// Returns an existing account ID or creates the fallback "Default" account.
  Future<int> ensureAccount(int? accountId) async {
    if (accountId != null) return accountId;
    return createAccount('Default');
  }

  /// Updates an account.
  Future<void> updateAccount(
    int id, {
    String? title,
    String? description,
    KhaataColors? color,
    bool? isolatedAccount,
  }) async {
    await (db.update(db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        title: title != null ? Value(title) : Value.absent(),
        description: description != null ? Value(description) : Value.absent(),
        color: color != null ? Value(color.id) : Value.absent(),
        isolatedAccount: isolatedAccount != null
            ? Value(isolatedAccount)
            : Value.absent(),
      ),
    );
  }

  /// Deletes an account.
  Future<void> deleteAccount(int id) async {
    await (db.delete(db.accounts)..where((a) => a.id.equals(id))).go();
  }
}
