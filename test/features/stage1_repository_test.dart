import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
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

  test('isolated accounts are excluded from default totals', () async {
    final regularId = await accountRepository.createAccount('Regular');
    final isolatedId = await accountRepository.createAccount(
      'Savings',
      isolatedAccount: true,
    );

    await transactionRepository.createTransaction(regularId, 1000);
    await transactionRepository.createTransaction(isolatedId, 5000);

    expect(await transactionRepository.watchAmounts([]).first, (1000, 1000, 0));
    expect(await transactionRepository.watchAmounts([isolatedId]).first, (
      5000,
      5000,
      0,
    ));
  });

  test(
    'category insights exclude isolated accounts unless explicitly selected',
    () async {
      final regularId = await accountRepository.createAccount('Regular');
      final isolatedId = await accountRepository.createAccount(
        'Savings',
        isolatedAccount: true,
      );
      final categoryId = await categoryRepository.createCategory('Food');

      await transactionRepository.createTransaction(
        regularId,
        -100,
        categoryId: categoryId,
      );
      await transactionRepository.createTransaction(
        isolatedId,
        -300,
        categoryId: categoryId,
      );

      final defaultRows = await categoryRepository.watchTopCategories([]).first;
      expect(defaultRows.single.$3, 100);

      final isolatedRows = await categoryRepository.watchTopCategories([
        isolatedId,
      ]).first;
      expect(isolatedRows.single.$3, 300);
    },
  );

  test('counterparty insights exclude isolated accounts unless explicitly selected', () async {
    final regularId = await accountRepository.createAccount('Regular');
    final isolatedId = await accountRepository.createAccount(
      'Savings',
      isolatedAccount: true,
    );
    final counterpartyId = await counterpartyRepository.createCounterparty(
      'Shop',
    );

    await transactionRepository.createTransaction(
      regularId,
      -200,
      counterpartyId: counterpartyId,
    );
    await transactionRepository.createTransaction(
      isolatedId,
      -400,
      counterpartyId: counterpartyId,
    );

    final defaultRows = await counterpartyRepository
        .watchTopCounterparties([])
        .first;
    expect(defaultRows.single.$3, 200);

    final isolatedRows = await counterpartyRepository.watchTopCounterparties([
      isolatedId,
    ]).first;
    expect(isolatedRows.single.$3, 400);
  });
}
