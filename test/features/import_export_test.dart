import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
import 'package:khaata/features/settings/services/import_export.dart';
import 'package:khaata/features/transactions/services/category_repository.dart';
import 'package:khaata/features/transactions/services/counterparty_repository.dart';
import 'package:khaata/features/transactions/services/transaction_repository.dart';

void main() {
  late AppDatabase db;
  late AccountRepository accounts;
  late CategoryRepository categories;
  late CounterpartyRepository counterparties;
  late TransactionRepository transactions;
  late ImportExportService service;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    accounts = AccountRepository(db: db);
    categories = CategoryRepository(db: db);
    counterparties = CounterpartyRepository(db: db);
    transactions = TransactionRepository(db: db);
    service = ImportExportService(
      accountRepository: accounts,
      transactionRepository: transactions,
      categoryRepository: categories,
      counterpartyRepository: counterparties,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'export and import round-trips isolated accounts and transfers',
    () async {
      final checkingId = await accounts.createAccount('Checking');
      final savingsId = await accounts.createAccount(
        'Savings',
        isolatedAccount: true,
      );
      final categoryId = await categories.createCategory('Groceries');
      final counterpartyId = await counterparties.createCounterparty(
        'Market',
        defaultCategoryId: categoryId,
      );

      await transactions.createTransaction(
        checkingId,
        -1250,
        title: 'Shopping',
        categoryId: categoryId,
        counterpartyId: counterpartyId,
      );
      await transactions.createTransfer(checkingId, savingsId, 500);

      final exported = await service.buildExportData();

      expect(exported['accounts'], hasLength(2));
      expect(exported['categories'], hasLength(1));
      expect(exported['counterparties'], hasLength(1));
      expect(exported['transactions'], hasLength(3));

      await db.delete(db.transactions).go();
      await db.delete(db.counterparties).go();
      await db.delete(db.categories).go();
      await db.delete(db.accounts).go();

      await service.importData(exported);

      final importedAccounts = await accounts.watchAccounts().first;
      final importedCategories = await categories.watchCategories().first;
      final importedCounterparties = await counterparties
          .watchCounterparties()
          .first;
      final importedTransactions = await transactions
          .watchTransactions([], includeIsolatedAccounts: true)
          .first;

      expect(importedAccounts, hasLength(2));
      expect(
        importedAccounts.any((account) => account.isolatedAccount),
        isTrue,
      );
      expect(importedCategories, hasLength(1));
      expect(importedCounterparties.single.defaultCategoryId, isNotNull);
      expect(importedTransactions, hasLength(3));

      final associated = importedTransactions
          .map((entry) => entry.$1)
          .where((transaction) => transaction.associatedTransactionId != null)
          .toList();
      expect(associated, hasLength(2));
    },
  );

  test('malformed import leaves existing data unchanged', () async {
    await accounts.createAccount('Existing');

    await expectLater(
      service.importData({'accounts': 'invalid'}),
      throwsA(isA<FormatException>()),
    );

    expect(await accounts.watchAccounts().first, hasLength(1));
  });

  test('import failure rolls back earlier inserted records', () async {
    final malformed = {
      'accounts': [
        {
          'id': 'account-a',
          'title': 'Checking',
          'description': null,
          'color': 0,
          'isolatedAccount': false,
        },
      ],
      'categories': <Map<String, dynamic>>[],
      'counterparties': <Map<String, dynamic>>[],
      'transactions': [
        {
          'id': 'transaction-a',
          'accountId': 'missing-account',
          'amount': 100,
          'title': 'Bad',
          'description': null,
          'createdAt': null,
          'categoryId': null,
          'counterpartyId': null,
          'associatedTransactionId': null,
        },
      ],
    };

    await expectLater(service.importData(malformed), throwsA(isA<Object>()));
    expect(await accounts.watchAccounts().first, isEmpty);
  });
}
