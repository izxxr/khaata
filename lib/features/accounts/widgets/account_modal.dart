import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:khaata/app/style.dart';
import 'package:khaata/common/formatters.dart';
import 'package:khaata/common/helpers.dart';
import 'package:khaata/common/khaata_colors.dart';
import 'package:khaata/database/database.dart';
import 'package:khaata/widgets/color_dropdown_menu.dart';
import 'package:khaata/widgets/confirm_dialog.dart';
import 'package:khaata/features/accounts/services/account_repository.dart';

Future<void> showAccountCreationModal(
  BuildContext context,
  Account? account,
) async {
  await showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => AccountModal(account: account),
  );
}

class AccountModal extends StatefulWidget {
  const AccountModal({super.key, this.account});

  final Account? account;

  @override
  State<AccountModal> createState() => _AccountModalState();
}

class _AccountModalState extends State<AccountModal> {
  final _formKey = GlobalKey<FormState>();

  late String title;
  late String description;
  late bool isolatedAccount;
  late KhaataColors color;
  int? openingBalance;

  @override
  void initState() {
    super.initState();

    title = widget.account?.title ?? '';
    description = widget.account?.description ?? '';
    isolatedAccount = widget.account?.isolatedAccount ?? false;
    color = widget.account != null
        ? KhaataColors.fromId(widget.account!.color)
        : KhaataColors.slate;
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Account',
      message: 'Are you sure? This action is irreversible.',
    );

    if (!confirmed || !mounted) return;

    await context.read<AccountRepository>().deleteAccount(widget.account!.id);

    if (!mounted) return;
    context.go('/accounts');
  }

  Future<void> _saveAccount() async {
    if (!_formKey.currentState!.validate()) return;

    _formKey.currentState!.save();

    final repository = context.read<AccountRepository>();

    if (widget.account != null) {
      await repository.updateAccount(
        widget.account!.id,
        title: title,
        description: description,
        color: color,
        isolatedAccount: isolatedAccount,
      );
    } else {
      await repository.createAccountWithOpeningBalance(
        title,
        description: description,
        color: color,
        isolatedAccount: isolatedAccount,
        openingBalance: openingBalance,
      );
    }

    _formKey.currentState!.reset();

    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.globalPadding),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.account != null
                            ? 'Update Account'
                            : 'Create Account',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      SizedBox(height: AppSpacing.sm),
                      Text(
                        '${widget.account != null ? 'Modify' : 'Enter'} the account details',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: Theme.of(context).hintColor),
                      ),
                    ],
                  ),
                  Spacer(),
                  if (widget.account != null)
                    IconButton(
                      onPressed: _deleteAccount,
                      icon: Icon(Icons.delete),
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .errorContainer,
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .onErrorContainer,
                      ),
                    ),
                  if (widget.account != null) SizedBox(width: AppSpacing.sm),
                  IconButton(
                    onPressed: _saveAccount,
                    icon: Icon(Icons.done),
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primaryContainer,
                    ),
                  ),
                ],
              ),
              SizedBox(height: AppSpacing.xl),
              TextFormField(
                decoration: InputDecoration(
                  label: Text('Account name'),
                  hint: Text('Bank, cash, wallet, etc.'),
                ),
                initialValue: widget.account?.title,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Account name is required.';
                  }
                  if (value.length < 2) {
                    return 'Account name must be at least 2 characters.';
                  }
                  return null;
                },
                onSaved: (newValue) {
                  title = newValue ?? '';
                },
              ),
              SizedBox(height: AppSpacing.md),
              TextFormField(
                decoration: InputDecoration(
                  label: Text('Description (optional)'),
                ),
                initialValue: widget.account?.description,
                onSaved: (newValue) {
                  description = newValue ?? '';
                },
              ),
              SizedBox(height: AppSpacing.md),
              ColorDropdownMenu(
                initialSelection: color,
                onSelected: (newValue) {
                  color = newValue;
                },
              ),
              SizedBox(height: AppSpacing.md),
              if (widget.account == null)
                TextFormField(
                  decoration: InputDecoration(
                    label: Text('Opening Balance (optional)'),
                  ),
                  inputFormatters: [amountFormatter],
                  keyboardType: TextInputType.number,
                  onSaved: (newValue) {
                    final amount = parseRawAmount(newValue, 1);
                    openingBalance = amount == 0 ? null : amount;
                  },
                ),
              SizedBox(height: AppSpacing.sm),
              FormField<bool>(
                initialValue: isolatedAccount,
                builder: (field) {
                  return CheckboxListTile(
                    title: const Text('Isolated account'),
                    value: field.value,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (value) async {
                      var confirmed = true;

                      if (value == true) {
                        confirmed = await showConfirmDialog(
                          context,
                          title: 'Mark as isolated',
                          message: 'An isolated account\'s transactions and balance will not be included in total balance.\n\nAre you sure you would like to continue?',
                        );
                      }

                      if (confirmed) {
                        isolatedAccount = value ?? false;
                        field.didChange(value);
                      }
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
