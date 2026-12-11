import 'package:flutter/widgets.dart';

import 'account.dart';

/// Live account settings for routes (e.g. play) that snapshot values at push.
class AccountScope extends InheritedWidget {
  const AccountScope({
    super.key,
    required this.account,
    required super.child,
  });

  final GizmoAccount account;

  static GizmoAccount? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AccountScope>()
        ?.account;
  }

  @override
  bool updateShouldNotify(AccountScope oldWidget) =>
      !GizmoAccount.playSettingsEqual(oldWidget.account, account);
}