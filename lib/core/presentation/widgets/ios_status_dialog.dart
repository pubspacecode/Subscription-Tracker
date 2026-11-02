import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

Future<void> presentIosProcessingDialog(
  BuildContext context, {
  String title = 'Processing file',
  String message = 'Reading transactions securely on this device…',
}) async {
  unawaited(
    _isIOS
        ? showCupertinoDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => PopScope(
              canPop: false,
              child: CupertinoAlertDialog(
                title: Column(
                  children: [
                    const CupertinoActivityIndicator(radius: 16),
                    const SizedBox(height: 12),
                    Text(title),
                  ],
                ),
                content: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(message),
                ),
              ),
            ),
          )
        : showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => PopScope(
              canPop: false,
              child: AlertDialog(
                title: Column(
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    Text(title),
                  ],
                ),
                content: Text(message),
              ),
            ),
          ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 80));
}

void dismissIosProcessingDialog(BuildContext context) {
  Navigator.of(context, rootNavigator: true).pop();
}

Future<void> showIosMessageDialog(
  BuildContext context, {
  required String title,
  required String message,
  String actionLabel = 'OK',
  VoidCallback? onAction,
  String? cancelLabel,
}) async {
  if (_isIOS) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          if (cancelLabel != null)
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(cancelLabel),
            ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onAction?.call();
            },
            child: Text(actionLabel),
          ),
        ],
      ),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        if (cancelLabel != null)
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(cancelLabel),
          ),
        FilledButton(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            onAction?.call();
          },
          child: Text(actionLabel),
        ),
      ],
    ),
  );
}

Future<bool?> showAppConfirmationDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Continue',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) {
  if (_isIOS) {
    return showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: destructive,
            isDefaultAction: !destructive,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        TextButton(
          style: destructive
              ? TextButton.styleFrom(foregroundColor: Colors.redAccent)
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}

Future<void> showAppFeedback(
  BuildContext context,
  String message, {
  String title = 'Notice',
}) async {
  if (_isIOS) {
    await showIosMessageDialog(context, title: title, message: message);
  } else if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
