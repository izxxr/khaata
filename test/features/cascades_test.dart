import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
import 'package:khaata/features/transactions/services/category_repository.dart';
import 'package:khaata/features/transactions/services/counterparty_repository.dart';
import 'package:khaata/features/transactions/services/transaction_repository.dart';

void main() {
  late AppDatabase db;
  late AccountRepository accounts;
  late TransactionRepository transactions;
  late CategoryRepository categories;
  late CounterpartyRepository counterparties;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    accounts = AccountRepository(db: db);
    transactions = TransactionRepository(db: db);
    categories = CategoryRepository(db: db);
    counterparties = CounterpartyRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test('deleting an account cascades to all of its transactions', () async {
    final accountId = await accounts.createAccount('Checking');
    await transactions.createTransaction(accountId, 100);

    await accounts.deleteAccount(accountId);

    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test(
    'deleting categories and counterparties sets transaction references null',
    () async {
      final accountId = await accounts.createAccount('Checking');
      final categoryId = await categories.createCategory('Food');
      final counterpartyId = await counterparties.createCounterparty(
        'Shop',
        defaultCategoryId: categoryId,
      );
      final transactionId = await transactions.createTransaction(
        accountId,
        -100,
        categoryId: categoryId,
        counterpartyId: counterpartyId,
      );

      await categories.deleteCategory(categoryId);

      var transaction = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(transactionId))).getSingle();
      expect(transaction.categoryId, isNull);
      expect(transaction.counterpartyId, counterpartyId);

      await counterparties.deleteCounterparty(counterpartyId);

      transaction = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(transactionId))).getSingle();
      expect(transaction.counterpartyId, isNull);
    },
  );
}
