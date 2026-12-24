import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khaata/common/helpers.dart';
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

  test('integer cents parsing preserves signs and decimal minor units', () {
    expect(parseRawAmount('12.34', 1), 1234);
    expect(parseRawAmount('12', -1), -1200);
    expect(parseRawAmount('0.01', -1), -1);
    expect(parseRawAmount(null, 1), isNull);
    expect(parseTransactionAmount(1234), '12.34');
    expect(parseTransactionAmount(-1234), '-12.34');
    expect(parseTransactionAmount(-1234, stripSign: true), '12.34');
    expect(parseTransactionAmount(1234, explicitSign: true), '+12.34');
  });

  test(
    'income is positive and spending is exposed as an absolute amount',
    () async {
      final accountId = await accounts.createAccount('Checking');
      await transactions.createTransaction(accountId, 2500);
      await transactions.createTransaction(accountId, -750);

      expect(await transactions.watchAmounts([accountId]).first, (
        1750,
        2500,
        750,
      ));
    },
  );
}
