import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';
import 'package:khaata/features/transactions/services/transaction_repository.dart';
import 'package:khaata/features/transactions/services/counterparty_repository.dart';
import 'package:khaata/features/transactions/services/category_repository.dart';

final Uuid _importExportIdGenerator = Uuid();

Map<String, dynamic> _deserializeWithVirtualId(
  DataClass model,
  Map<int, String> virtualIds, {
  String key = 'id',
}) {
  final data = model.toJson();
  final actualId = data[key] as int;
  final virtualId = _importExportIdGenerator.v4();

  data[key] = virtualId;
  virtualIds[actualId] = virtualId;
  return data;
}

Map<String, dynamic> _replaceReferencesWithVirtualIds(
  Map<String, dynamic> data,
  Map<String, Map<int, String>> virtualTables,
) {
  final result = {...data};

  for (final entry in virtualTables.entries) {
    final actualId = result[entry.key];
    result[entry.key] = actualId == null ? null : entry.value[actualId as int];
  }

  return result;
}

List<Map<String, dynamic>> _readJsonList(
  Map<String, dynamic> data,
  String key,
) {
  final value = data[key];
  if (value is! List) {
    throw FormatException('Missing or invalid "$key" list');
  }

  return value.map((entry) {
    if (entry is! Map) {
      throw FormatException('Invalid entry in "$key"');
    }
    return Map<String, dynamic>.from(entry);
  }).toList();
}

/// JSON import/export operations for Khaata data.
///
/// This service owns virtual-ID mapping and database sequencing. It does not
/// perform duplicate detection or merge existing records.
class ImportExportService {
  const ImportExportService({
    required this.accountRepository,
    required this.transactionRepository,
    required this.categoryRepository,
    required this.counterpartyRepository,
  });

  final AccountRepository accountRepository;
  final TransactionRepository transactionRepository;
  final CategoryRepository categoryRepository;
  final CounterpartyRepository counterpartyRepository;

  AppDatabase get _database => accountRepository.db;

  /// Exports all accounts, categories, counterparties, and transactions as JSON.
  Future<Map<String, dynamic>> buildExportData() async {
    final accounts = await accountRepository.watchAccounts().first;
    final transactions = await transactionRepository
        .watchTransactions([], includeIsolatedAccounts: true)
        .first;
    final counterparties = await counterpartyRepository
        .watchCounterparties()
        .first;
    final categories = await categoryRepository.watchCategories().first;

    final accountVirtualIds = <int, String>{};
    final counterpartyVirtualIds = <int, String>{};
    final categoryVirtualIds = <int, String>{};
    final transactionVirtualIds = <int, String>{};

    var accountsData = accounts
        .map((account) => _deserializeWithVirtualId(account, accountVirtualIds))
        .toList();
    var categoriesData = categories
        .map(
          (category) => _deserializeWithVirtualId(category, categoryVirtualIds),
        )
        .toList();
    var counterpartiesData = counterparties
        .map(
          (counterparty) =>
              _deserializeWithVirtualId(counterparty, counterpartyVirtualIds),
        )
        .toList();
    var transactionsData = transactions
        .map(
          (entry) => _deserializeWithVirtualId(entry.$1, transactionVirtualIds),
        )
        .toList();

    counterpartiesData = counterpartiesData
        .map(
          (counterparty) => _replaceReferencesWithVirtualIds(counterparty, {
            'defaultCategoryId': categoryVirtualIds,
          }),
        )
        .toList();

    transactionsData = transactionsData
        .map(
          (transaction) => _replaceReferencesWithVirtualIds(transaction, {
            'accountId': accountVirtualIds,
            'categoryId': categoryVirtualIds,
            'counterpartyId': counterpartyVirtualIds,
            'associatedTransactionId': transactionVirtualIds,
          }),
        )
        .toList();

    return {
      'accounts': accountsData,
      'categories': categoriesData,
      'counterparties': counterpartiesData,
      'transactions': transactionsData,
    };
  }

  /// Imports JSON data in a single Drift transaction.
  Future<void> importData(Map<String, dynamic> data) async {
    final accounts = _readJsonList(data, 'accounts');
    final categories = _readJsonList(data, 'categories');
    final counterparties = _readJsonList(data, 'counterparties');
    final transactions = _readJsonList(data, 'transactions');

    await _database.transaction(() async {
      final accountIds = <dynamic, int>{};
      for (final entry in accounts) {
        final virtualId = entry.remove('id');
        if (virtualId == null) {
          throw const FormatException('Account entry is missing "id"');
        }
        accountIds[virtualId] = await accountRepository.createAccountFromJson(
          entry,
        );
      }

      final categoryIds = <dynamic, int>{};
      for (final entry in categories) {
        final virtualId = entry.remove('id');
        if (virtualId == null) {
          throw const FormatException('Category entry is missing "id"');
        }
        categoryIds[virtualId] = await categoryRepository
            .createCategoryFromJson(entry);
      }

      final counterpartyIds = <dynamic, int>{};
      for (final entry in counterparties) {
        final virtualId = entry.remove('id');
        if (virtualId == null) {
          throw const FormatException('Counterparty entry is missing "id"');
        }

        final defaultCategoryId = entry['defaultCategoryId'];
        entry['defaultCategoryId'] = defaultCategoryId == null
            ? null
            : categoryIds[defaultCategoryId];
        counterpartyIds[virtualId] = await counterpartyRepository
            .createCounterpartyFromJson(entry);
      }

      final transactionIds = <dynamic, int>{};
      final associatedTransactionIds = <int, dynamic>{};

      for (final entry in transactions) {
        final virtualId = entry.remove('id');
        final associatedVirtualId = entry.remove('associatedTransactionId');
        if (virtualId == null) {
          throw const FormatException('Transaction entry is missing "id"');
        }

        final accountVirtualId = entry['accountId'];
        final categoryVirtualId = entry['categoryId'];
        final counterpartyVirtualId = entry['counterpartyId'];

        entry['accountId'] = accountVirtualId == null
            ? null
            : accountIds[accountVirtualId];
        entry['categoryId'] = categoryVirtualId == null
            ? null
            : categoryIds[categoryVirtualId];
        entry['counterpartyId'] = counterpartyVirtualId == null
            ? null
            : counterpartyIds[counterpartyVirtualId];

        final transactionId = await transactionRepository
            .createTransactionFromJson(entry);
        transactionIds[virtualId] = transactionId;

        if (associatedVirtualId != null) {
          associatedTransactionIds[transactionId] = associatedVirtualId;
        }
      }

      for (final entry in associatedTransactionIds.entries) {
        await transactionRepository.updateTransaction(
          entry.key,
          associatedTransactionId: Value(transactionIds[entry.value]),
        );
      }
    });
  }
}
