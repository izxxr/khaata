import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
import 'package:khaata/features/insights/widgets/filters_modal.dart';
import 'package:khaata/features/transactions/services/category_repository.dart';
import 'package:khaata/features/transactions/services/counterparty_repository.dart';
import 'package:khaata/features/transactions/services/transaction_repository.dart';

void main() {
  late AppDatabase db;
  late AccountRepository accountRepository;
  late TransactionRepository transactionRepository;
  late CategoryRepository categoryRepository;
  late CounterpartyRepository counterpartyRepository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    accountRepository = AccountRepository(db: db);
    transactionRepository = TransactionRepository(db: db);
    categoryRepository = CategoryRepository(db: db);
    counterpartyRepository = CounterpartyRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'transaction date filters include exact after and before boundaries',
    () async {
      final accountId = await accountRepository.createAccount('Checking');
      final after = DateTime(2026, 4, 1, 0, 0);
      final before = DateTime(2026, 4, 30, 23, 59, 59, 999);

      await transactionRepository.createTransaction(
        accountId,
        100,
        title: 'At start',
        createdAt: after,
      );
      await transactionRepository.createTransaction(
        accountId,
        200,
        title: 'Middle',
        createdAt: DateTime(2026, 4, 15),
      );
      await transactionRepository.createTransaction(
        accountId,
        300,
        title: 'At end',
        createdAt: before,
      );
      await transactionRepository.createTransaction(
        accountId,
        400,
        title: 'After end',
        createdAt: DateTime(2026, 5, 1).add(const Duration(days: 31)),
      );

      final transactions = await transactionRepository
          .watchTransactions([accountId], after: after, before: before)
          .first;

      expect(
        transactions.map((entry) => entry.$1.title),
        containsAll(['At start', 'Middle', 'At end']),
      );
      expect(transactions, hasLength(3));

      final amounts = await transactionRepository
          .watchAmounts([accountId], after: after, before: before)
          .first;
      expect(amounts.$1, 600);
    },
  );

  test('category and counterparty aggregates use the same inclusive date boundaries', () async {
    final accountId = await accountRepository.createAccount('Checking');
    final categoryId = await categoryRepository.createCategory('Food');
    final counterpartyId = await counterpartyRepository.createCounterparty(
      'Shop',
    );
    final after = DateTime(2026, 5, 1);
    final before = DateTime(2026, 5, 31, 23, 59, 59, 999);

    await transactionRepository.createTransaction(
      accountId,
      -100,
      categoryId: categoryId,
      counterpartyId: counterpartyId,
      createdAt: after,
    );
    await transactionRepository.createTransaction(
      accountId,
      -200,
      categoryId: categoryId,
      counterpartyId: counterpartyId,
      createdAt: before,
    );
    await transactionRepository.createTransaction(
      accountId,
      -500,
      categoryId: categoryId,
      counterpartyId: counterpartyId,
      createdAt: DateTime(2026, 6, 1),
    );

    final categoryRows = await categoryRepository
        .watchTopCategories([accountId], after: after, before: before)
        .first;
    final counterpartyRows = await counterpartyRepository
        .watchTopCounterparties([accountId], after: after, before: before)
        .first;

    expect(categoryRows.single.$3, 300);
    expect(counterpartyRows.single.$3, 300);
  });

  test('custom range end date is converted to the end of that day', () {
    final end = Filters.endOfDay(DateTime(2026, 6, 15, 10, 30));

    expect(end.year, 2026);
    expect(end.month, 6);
    expect(end.day, 15);
    expect(end.hour, 23);
    expect(end.minute, 59);
    expect(end.second, 59);
    expect(end.millisecond, 999);
  });
}
