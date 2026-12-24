import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/database/tables/transaction.dart';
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

  test(
    'search matches title, description, and generated untitled titles',
    () async {
      final accountId = await accounts.createAccount('Checking');
      await transactions.createTransaction(
        accountId,
        -100,
        title: 'Groceries',
        description: 'Weekly shop',
      );
      await transactions.createTransaction(accountId, 200);
      await transactions.createTransaction(accountId, -300);

      final titleMatches = await transactions.watchTransactions([
        accountId,
      ], searchQuery: 'groceries').first;
      expect(titleMatches, hasLength(1));

      final descriptionMatches = await transactions.watchTransactions([
        accountId,
      ], searchQuery: 'weekly').first;
      expect(descriptionMatches, hasLength(1));

      final incomingMatches = await transactions.watchTransactions([
        accountId,
      ], searchQuery: 'incoming').first;
      expect(incomingMatches, hasLength(1));
      expect(incomingMatches.single.$1.getTitle(), 'Incoming transaction');

      final outgoingMatches = await transactions.watchTransactions([
        accountId,
      ], searchQuery: 'outgoing').first;
      expect(outgoingMatches, hasLength(1));
      expect(outgoingMatches.single.$1.getTitle(), 'Outgoing transaction');
    },
  );

  test(
    'history exclusions remove selected category and counterparty IDs',
    () async {
      final accountId = await accounts.createAccount('Checking');
      final excludedCategoryId = await categories.createCategory('Excluded');
      final includedCategoryId = await categories.createCategory('Included');
      final excludedCounterpartyId = await counterparties.createCounterparty(
        'Bad',
      );
      final includedCounterpartyId = await counterparties.createCounterparty(
        'Good',
      );

      await transactions.createTransaction(
        accountId,
        -100,
        categoryId: excludedCategoryId,
        counterpartyId: includedCounterpartyId,
      );
      await transactions.createTransaction(
        accountId,
        -200,
        categoryId: includedCategoryId,
        counterpartyId: excludedCounterpartyId,
      );
      await transactions.createTransaction(
        accountId,
        -300,
        categoryId: includedCategoryId,
        counterpartyId: includedCounterpartyId,
      );

      final categoryFiltered = await transactions
          .watchTransactions(
            [accountId],
            excludeCategoryIds: [excludedCategoryId],
          )
          .first;
      expect(categoryFiltered, hasLength(2));

      final counterpartyFiltered = await transactions
          .watchTransactions(
            [accountId],
            excludeCounterpartyIds: [excludedCounterpartyId],
          )
          .first;
      expect(counterpartyFiltered, hasLength(2));
    },
  );
}
