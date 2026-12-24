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

  test('isolated accounts are excluded from default totals', () async {
    final regularId = await accounts.createAccount('Regular');
    final isolatedId = await accounts.createAccount(
      'Savings',
      isolatedAccount: true,
    );

    await transactions.createTransaction(regularId, 1000);
    await transactions.createTransaction(isolatedId, 5000);

    expect(await transactions.watchAmounts([]).first, (1000, 1000, 0));
    expect(await transactions.watchAmounts([isolatedId]).first, (
      5000,
      5000,
      0,
    ));
  });

  test(
    'category insights exclude isolated accounts unless explicitly selected',
    () async {
      final regularId = await accounts.createAccount('Regular');
      final isolatedId = await accounts.createAccount(
        'Savings',
        isolatedAccount: true,
      );
      final categoryId = await categories.createCategory('Food');

      await transactions.createTransaction(
        regularId,
        -100,
        categoryId: categoryId,
      );
      await transactions.createTransaction(
        isolatedId,
        -300,
        categoryId: categoryId,
      );

      final defaultRows = await categories.watchTopCategories([]).first;
      expect(defaultRows.single.$3, 100);

      final isolatedRows = await categories.watchTopCategories([
        isolatedId,
      ]).first;
      expect(isolatedRows.single.$3, 300);
    },
  );

  test('counterparty insights exclude isolated accounts unless explicitly selected', () async {
    final regularId = await accounts.createAccount('Regular');
    final isolatedId = await accounts.createAccount(
      'Savings',
      isolatedAccount: true,
    );
    final counterpartyId = await counterparties.createCounterparty('Shop');

    await transactions.createTransaction(
      regularId,
      -200,
      counterpartyId: counterpartyId,
    );
    await transactions.createTransaction(
      isolatedId,
      -400,
      counterpartyId: counterpartyId,
    );

    final defaultRows = await counterparties.watchTopCounterparties([]).first;
    expect(defaultRows.single.$3, 200);

    final isolatedRows = await counterparties.watchTopCounterparties([
      isolatedId,
    ]).first;
    expect(isolatedRows.single.$3, 400);
  });

  test(
    'isolated account inclusion is explicit for transaction history',
    () async {
      final regularId = await accounts.createAccount('Checking');
      final isolatedId = await accounts.createAccount(
        'Savings',
        isolatedAccount: true,
      );

      await transactions.createTransaction(regularId, 100);
      await transactions.createTransaction(isolatedId, 200);

      expect(await transactions.watchTransactions([]).first, hasLength(1));
      expect(
        await transactions
            .watchTransactions([], includeIsolatedAccounts: true)
            .first,
        hasLength(2),
      );
    },
  );
}
