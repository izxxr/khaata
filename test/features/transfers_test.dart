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
    'createTransfer creates reciprocal linked transactions atomically',
    () async {
      final sourceId = await accounts.createAccount('Checking');
      final destinationId = await accounts.createAccount('Savings');
      final createdAt = DateTime(2026, 1, 2, 10, 30);

      final (sourceId2, destinationId2) = await transactions.createTransfer(
        sourceId,
        destinationId,
        2500,
        createdAt: createdAt,
      );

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
    final accountId = await accounts.createAccount('Checking');

    expect(
      () => transactions.createTransfer(accountId, accountId, 100),
      throwsArgumentError,
    );
    expect(
      () => transactions.createTransfer(accountId, accountId, 0),
      throwsArgumentError,
    );
  });

  test(
    'linked transaction updates mirror amount, date, and description',
    () async {
      final sourceAccountId = await accounts.createAccount('Checking');
      final destinationAccountId = await accounts.createAccount('Savings');
      final (sourceId, destinationId) = await transactions.createTransfer(
        sourceAccountId,
        destinationAccountId,
        1000,
      );

      final source = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(sourceId))).getSingle();
      final updatedAt = DateTime(2026, 2, 3, 12, 15);

      await transactions.updateTransactionWithAssociation(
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
    'invalid transfer source leaves no partial transfer transactions',
    () async {
      final destinationId = await accounts.createAccount('Savings');

      await expectLater(
        transactions.createTransfer(999, destinationId, 100),
        throwsA(isA<Object>()),
      );

      expect(await db.select(db.transactions).get(), isEmpty);
    },
  );

  test('deleting one side cascades to the associated transfer side', () async {
    final sourceId = await accounts.createAccount('Checking');
    final destinationId = await accounts.createAccount('Savings');
    final (sourceTransactionId, destinationTransactionId) = await transactions
        .createTransfer(sourceId, destinationId, 500);

    await transactions.deleteTransaction(sourceTransactionId);

    expect(
      await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(destinationTransactionId))).get(),
      isEmpty,
    );
  });
}
