import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
import 'package:khaata/features/transactions/services/transaction_repository.dart';

void main() {
  late AppDatabase db;
  late AccountRepository accounts;
  late TransactionRepository transactions;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    accounts = AccountRepository(db: db);
    transactions = TransactionRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'reconcileAccount creates the reconciliation adjustment transaction',
    () async {
      final accountId = await accounts.createAccount('Checking');
      final createdAt = DateTime(2026, 3, 4, 9, 45);

      final transactionId = await transactions.reconcileAccount(
        accountId,
        -375,
        createdAt: createdAt,
      );

      final transaction = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(transactionId))).getSingle();

      expect(transaction.accountId, accountId);
      expect(transaction.amount, -375);
      expect(transaction.title, 'Reconcile balance with source');
      expect(transaction.createdAt, createdAt);
    },
  );
}
