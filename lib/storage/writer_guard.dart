import '../domain/event.dart';

/// Current-session uncertain append, not persisted restart-recovery authority.
class WriterGuardFailure extends FormatFailure {
  WriterGuardFailure(super.message);
  WriterGuardFailure.unresolvedAppend()
    : super(
        'An earlier Save in this session has an uncertain result. Retry it before saving again.',
      );
}

/// A peer's action is held until a record it depends on arrives by folder
/// sync. Nothing is wrong locally; the same write succeeds once it arrives.
class HeldForSyncFailure extends FormatFailure {
  HeldForSyncFailure()
    : super(
        'Waiting for related changes from folder sync. Try again once they arrive.',
      );
}
