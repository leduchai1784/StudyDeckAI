import 'package:flutter/material.dart';
import 'learning_ui.dart' show AppStatePanel;
import 'learning_state_kind.dart';

class LoadingState extends AppStatePanel {
  const LoadingState(
      {super.key, super.title, super.message, bool refreshing = false})
      : super(
            kind: refreshing
                ? LearningStateKind.refreshing
                : LearningStateKind.loading);
}

class EmptyState extends AppStatePanel {
  const EmptyState({super.key, super.title, super.message})
      : super(kind: LearningStateKind.empty);
}

class ErrorState extends AppStatePanel {
  const ErrorState(
      {super.key, super.title, super.message, required VoidCallback onRetry})
      : super(kind: LearningStateKind.error, onRetry: onRetry);
}

class OfflineState extends AppStatePanel {
  const OfflineState(
      {super.key, super.title, super.message, required VoidCallback onRetry})
      : super(kind: LearningStateKind.offline, onRetry: onRetry);
}
