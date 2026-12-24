import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
import 'package:khaata/features/transactions/services/transaction_repository.dart';

void main() {
  late AppDatabase db;
  late AccountRepository accountRepository;
  late TransactionRepository transactionRepository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    accountRepository = AccountRepository(db: db);
    transactionRepository = TransactionRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'createTransfer creates reciprocal linked transactions atomically',
    () async {
      final sourceId = await accountRepository.createAccount('Checking');
      final destinationId = await accountRepository.createAccount('Savings');
      final createdAt = DateTime(2026, 1, 2, 10, 30);

      final (sourceId2, destinationId2) = await transactionRepository
          .createTransfer(sourceId, destinationId, 2500, createdAt: createdAt);

      final source = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(sourceId2))).getSingle();
      final destination = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(destinationId2))).getSingle();

      expect(source.accountId, sourceId);
      expect(source.amount, -2500);
      expect(source.title, 'Transfer to Savings');
      expect(source.associatedTransactionId, destinationId2);

      expect(destination.accountId, destinationId);
      expect(destination.amount, 2500);
      expect(destination.title, 'Received from Checking');
      expect(destination.associatedTransactionId, sourceId2);

      expect(source.createdAt, createdAt);
      expect(destination.createdAt, createdAt);
    },
  );

  test('createTransfer rejects invalid amounts and equal accounts', () async {
    final accountId = await accountRepository.createAccount('Checking');

    expect(
      () => transactionRepository.createTransfer(accountId, accountId, 100),
      throwsArgumentError,
    );
    expect(
      () => transactionRepository.createTransfer(accountId, accountId, 0),
      throwsArgumentError,
    );
  });

  test(
    'linked transaction updates mirror amount, date, and description',
    () async {
      final sourceAccountId = await accountRepository.createAccount('Checking');
      final destinationAccountId = await accountRepository.createAccount(
        'Savings',
      );
      final (sourceId, destinationId) = await transactionRepository
          .createTransfer(sourceAccountId, destinationAccountId, 1000);

      final source = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(sourceId))).getSingle();
      final updatedAt = DateTime(2026, 2, 3, 12, 15);

      await transactionRepository.updateTransactionWithAssociation(
        source,
        title: 'Updated transfer',
        amount: -1500,
        description: 'Updated description',
        createdAt: updatedAt,
      );

      final updatedSource = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(sourceId))).getSingle();
      final updatedDestination = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(destinationId))).getSingle();

      expect(updatedSource.amount, -1500);
      expect(updatedSource.description, 'Updated description');
      expect(updatedSource.createdAt, updatedAt);

      expect(updatedDestination.amount, 1500);
      expect(updatedDestination.description, 'Updated description');
      expect(updatedDestination.createdAt, updatedAt);
    },
  );

  test(
    'reconcileAccount creates the existing reconciliation transaction',
    () async {
      final accountId = await accountRepository.createAccount('Checking');
      final createdAt = DateTime(2026, 3, 4, 9, 45);

      final transactionId = await transactionRepository.reconcileAccount(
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

  test(
    'invalid transfer source leaves no partial transfer transactions',
    () async {
      final destinationId = await accountRepository.createAccount('Savings');

      await expectLater(
        transactionRepository.createTransfer(999, destinationId, 100),
        throwsA(isA<Object>()),
      );

      expect(await db.select(db.transactions).get(), isEmpty);
    },
  );
}
