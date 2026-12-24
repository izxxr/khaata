import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';

void main() {
  late AppDatabase db;
  late AccountRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repository = AccountRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'createAccountWithOpeningBalance creates account and opening transaction',
    () async {
      final accountId = await repository.createAccountWithOpeningBalance(
        'Checking',
        description: 'Primary account',
        openingBalance: 1250,
      );

      final account = await (db.select(
        db.accounts,
      )..where((a) => a.id.equals(accountId))).getSingle();
      final transactions = await (db.select(
        db.transactions,
      )..where((t) => t.accountId.equals(accountId))).get();

      expect(account.title, 'Checking');
      expect(account.description, 'Primary account');
      expect(transactions, hasLength(1));
      expect(transactions.single.amount, 1250);
      expect(transactions.single.title, 'Opening Balance');
    },
  );

  test(
    'createAccountWithOpeningBalance skips zero and null opening balance',
    () async {
      final zeroAccountId = await repository.createAccountWithOpeningBalance(
        'Zero',
        openingBalance: 0,
      );
      final noBalanceAccountId = await repository
          .createAccountWithOpeningBalance('No balance', openingBalance: null);

      expect(
        await (db.select(
          db.transactions,
        )..where((t) => t.accountId.equals(zeroAccountId))).get(),
        isEmpty,
      );
      expect(
        await (db.select(
          db.transactions,
        )..where((t) => t.accountId.equals(noBalanceAccountId))).get(),
        isEmpty,
      );
    },
  );

  test(
    'ensureAccount returns existing ID or creates Default account',
    () async {
      final accountId = await repository.createAccount('Existing');

      expect(await repository.ensureAccount(accountId), accountId);

      final defaultId = await repository.ensureAccount(null);
      final defaultAccount = await (db.select(
        db.accounts,
      )..where((a) => a.id.equals(defaultId))).getSingle();

      expect(defaultAccount.title, 'Default');
    },
  );
}
