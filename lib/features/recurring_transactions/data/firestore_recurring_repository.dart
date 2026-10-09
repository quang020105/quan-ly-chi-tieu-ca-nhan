import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../../../core/time/calendar_date.dart';
import '../../../core/time/clock.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_validation.dart';
import '../../transactions/data/transaction_codec.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_request_validation.dart';
import '../domain/recurring_commit_validation.dart';
import '../domain/recurring_date_calculator.dart';
import '../domain/recurring_occurrence_validator.dart';
import '../domain/recurring_repository.dart';
import '../domain/recurring_schedule.dart';
import '../domain/recurring_use_cases.dart';
import 'recurring_codec.dart';

final class FirestoreRecurringRepository
    implements RecurringScheduleRepository, RecurringOccurrenceRepository {
  const FirestoreRecurringRepository(
    this.firestore,
    this.session,
    this.clock, {
    this.dates = const RecurringDateCalculator(),
  });
  final fs.FirebaseFirestore firestore;
  final AuthSession session;
  final Clock clock;
  final RecurringDateCalculator dates;
  final codec = const RecurringCodec();
  final transactions = const TransactionCodec();
  fs.CollectionReference<Map<String, dynamic>> _collection(
    String uid,
    String name,
  ) => firestore.collection('users').doc(uid).collection(name);
  fs.DocumentReference<Map<String, dynamic>> _schedule(String uid, String id) =>
      _collection(uid, 'recurringSchedules').doc(id);
  void _session(String uid) {
    if (session.currentUser?.id != uid) {
      throw const _RecurringFailure(DomainErrorCode.unauthenticated);
    }
  }

  void _id(String id) {
    if (validateTransactionRequestId(id) is Failure<String>) {
      throw const _RecurringFailure(DomainErrorCode.notFound);
    }
  }

  T _value<T>(DomainResult<T> result) {
    if (result is Failure<T>) throw _RecurringFailure(result.code);
    return (result as Success<T>).value;
  }

  RecurringSchedule _read(
    fs.DocumentSnapshot<Map<String, dynamic>> doc,
    String uid,
  ) {
    final item = _value(codec.decode(doc.id, doc.data()));
    if (item.ownerId != uid) {
      throw const _RecurringFailure(DomainErrorCode.permissionDenied);
    }
    return item;
  }

  Future<DomainResult<T>> _run<T>(Future<T> Function(String uid) action) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      final value = await action(uid);
      _session(uid);
      return Success(value);
    } catch (error) {
      return Failure(_error(error));
    }
  }

  DomainErrorCode _error(Object error) {
    if (error is _RecurringFailure) return error.code;
    if (error is fs.FirebaseException) return mapFirebaseError(error.code);
    return DomainErrorCode.unknown;
  }

  Category _category(
    fs.DocumentSnapshot<Map<String, dynamic>> doc,
    String uid,
    TransactionType type,
  ) {
    final data = doc.data();
    if (data == null) {
      throw const _RecurringFailure(
        DomainErrorCode.transactionCategoryNotFound,
      );
    }
    if (data['ownerId'] != uid) {
      throw const _RecurringFailure(DomainErrorCode.permissionDenied);
    }
    final name = data['name'], rawType = data['type'];
    if (name is! String) {
      throw const _RecurringFailure(DomainErrorCode.invalidData);
    }
    if (rawType is! String) {
      throw const _RecurringFailure(DomainErrorCode.invalidData);
    }
    final category = Category(
      id: doc.id,
      ownerId: uid,
      name: name,
      type: _value(validateCategoryType(rawType)),
    );
    return _value(validateRecurringCategory(category, uid, type));
  }

  RecurringDraft _withName(RecurringDraft draft, String name) => RecurringDraft(
    frequency: draft.frequency,
    endDate: draft.endDate,
    transaction: TransactionDraft(
      type: draft.transaction.type,
      amount: draft.transaction.amount,
      categoryId: draft.transaction.categoryId,
      categoryName: name,
      transactionDate: draft.nextDueDate,
      note: draft.transaction.note,
    ),
  );
  void _validate(RecurringDraft draft) {
    _value(
      validateRecurringInput(
        RecurringInput(
          type: draft.transaction.type.name,
          amount: draft.transaction.amount,
          categoryId: draft.transaction.categoryId,
          nextDueDate:
              '${draft.nextDueDate.year}-${draft.nextDueDate.month}-${draft.nextDueDate.day}',
          frequency: draft.frequency.name,
          note: draft.transaction.note,
          endDate: draft.endDate == null
              ? null
              : '${draft.endDate!.year}-${draft.endDate!.month}-${draft.endDate!.day}',
        ),
      ),
    );
    _id(draft.transaction.categoryId);
  }

  Future<DomainResult<void>> _save(
    String id,
    RecurringDraft draft,
    bool update,
  ) => _run((uid) async {
    _id(id);
    _validate(draft);
    await firestore.runTransaction((tx) async {
      _session(uid);
      final existing = await tx.get(_schedule(uid, id));
      RecurringSchedule? current;
      if (update) {
        current = _read(existing, uid);
      } else if (existing.exists) {
        // Retrying creation uses the same id; never overwrite an existing schedule.
        final previous = _read(existing, uid);
        if (!sameRecurringDraft(previous.draft, draft)) {
          throw const _RecurringFailure(DomainErrorCode.idempotencyConflict);
        }
        return;
      }
      final category = _category(
        await tx.get(
          _collection(uid, 'categories').doc(draft.transaction.categoryId),
        ),
        uid,
        draft.transaction.type,
      );
      final ready = _withName(draft, category.name);
      _session(uid);
      if (current == null) {
        tx.set(_schedule(uid, id), codec.document(uid, ready));
      } else {
        tx.update(_schedule(uid, id), {
          ...codec.draft(ready),
          'revision': current.revision + 1,
        });
      }
    });
  });
  @override
  Future<DomainResult<void>> create(String id, RecurringDraft draft) =>
      _save(id, draft, false);
  @override
  Future<DomainResult<void>> update(String id, RecurringDraft draft) =>
      _save(id, draft, true);
  @override
  Future<DomainResult<void>> setStatus(String id, RecurringStatus status) =>
      _run((uid) async {
        _id(id);
        await firestore.runTransaction((tx) async {
          _session(uid);
          final current = _read(await tx.get(_schedule(uid, id)), uid);
          _session(uid);
          tx.update(_schedule(uid, id), {
            'status': status.name,
            'revision': current.revision + 1,
          });
        });
      });
  @override
  Future<DomainResult<void>> delete(String id) => _run((uid) async {
    _id(id);
    await firestore.runTransaction((tx) async {
      _session(uid);
      _read(await tx.get(_schedule(uid, id)), uid);
      _session(uid);
      tx.delete(_schedule(uid, id));
    }); // Financial history and immutable idempotency receipts are retained.
  });
  @override
  Future<DomainResult<RecurringSchedule>> get(String id) => _run((uid) async {
    _id(id);
    return _read(
      await _schedule(
        uid,
        id,
      ).get(const fs.GetOptions(source: fs.Source.server)),
      uid,
    );
  });
  List<RecurringSchedule> _list(
    fs.QuerySnapshot<Map<String, dynamic>> snapshot,
    String uid,
  ) {
    final items = snapshot.docs.map((doc) => _read(doc, uid)).toList();
    items.sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
    return List.unmodifiable(items);
  }

  @override
  Future<DomainResult<List<RecurringSchedule>>> getAll() => _run(
    (uid) async => _list(
      await _collection(uid, 'recurringSchedules')
          .where('ownerId', isEqualTo: uid)
          .get(const fs.GetOptions(source: fs.Source.server)),
      uid,
    ),
  );
  @override
  Stream<DomainResult<List<RecurringSchedule>>> watchAll() {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return _collection(uid, 'recurringSchedules')
        .where('ownerId', isEqualTo: uid)
        .snapshots(includeMetadataChanges: true)
        .transform(
          StreamTransformer.fromHandlers(
            handleData: (snapshot, sink) {
              try {
                _session(uid);
                if (snapshot.metadata.hasPendingWrites) return;
                sink.add(Success(_list(snapshot, uid)));
              } catch (error) {
                sink.add(Failure(_error(error)));
              }
            },
            handleError: (error, stack, sink) =>
                sink.add(Failure(_error(error))),
          ),
        );
  }

  bool _processed(
    fs.DocumentSnapshot<Map<String, dynamic>> doc,
    String uid,
    String scheduleId,
    CalendarDate due,
  ) {
    if (!doc.exists) return false;
    final data = doc.data()!;
    if (data['ownerId'] != uid) {
      throw const _RecurringFailure(DomainErrorCode.permissionDenied);
    }
    if (data['scheduleId'] != scheduleId) {
      throw const _RecurringFailure(DomainErrorCode.invalidData);
    }
    if (data['transactionId'] != occurrenceKey(scheduleId, due)) {
      throw const _RecurringFailure(DomainErrorCode.invalidData);
    }
    if (data['dueKey'] != recurringDateKey(due)) {
      throw const _RecurringFailure(DomainErrorCode.invalidData);
    }
    return true;
  }

  @override
  Future<DomainResult<bool>> isProcessed(
    String scheduleId,
    CalendarDate dueDate,
  ) => _run((uid) async {
    _id(scheduleId);
    return _processed(
      await _collection(uid, 'recurringOccurrences')
          .doc(occurrenceKey(scheduleId, dueDate))
          .get(const fs.GetOptions(source: fs.Source.server)),
      uid,
      scheduleId,
      dueDate,
    );
  });
  @override
  Future<DomainResult<OccurrenceOutcome>> commitOccurrence(
    RecurringSchedule expected,
    TransactionDraft transaction,
    CalendarDate nextDueDate,
  ) => _run((uid) async {
    if (expected.ownerId != uid) {
      throw const _RecurringFailure(DomainErrorCode.permissionDenied);
    }
    _id(expected.id);
    final key = occurrenceKey(expected.id, expected.nextDueDate);
    return firestore.runTransaction((tx) async {
      _session(uid);
      final markerRef = _collection(uid, 'recurringOccurrences').doc(key);
      if (_processed(
        await tx.get(markerRef),
        uid,
        expected.id,
        expected.nextDueDate,
      )) {
        return OccurrenceOutcome.alreadyProcessed;
      }
      final current = _read(await tx.get(_schedule(uid, expected.id)), uid);
      _value(validateOccurrenceCommit(current, expected, clock.today()));
      final calculated = _value(
        dates.next(current.nextDueDate, current.draft.frequency),
      );
      if (nextDueDate != calculated) {
        throw const _RecurringFailure(DomainErrorCode.invalidData);
      }
      if (!sameTransactionRequest(current.draft.transaction, transaction)) {
        throw const _RecurringFailure(DomainErrorCode.recurringScheduleChanged);
      }
      final financialRef = _collection(uid, 'transactions').doc(key);
      final receiptRef = _collection(uid, 'transactionRequests').doc(key);
      if ((await tx.get(financialRef)).exists) {
        throw const _RecurringFailure(DomainErrorCode.idempotencyConflict);
      }
      if ((await tx.get(receiptRef)).exists) {
        throw const _RecurringFailure(DomainErrorCode.idempotencyConflict);
      }
      final category = _category(
        await tx.get(
          _collection(uid, 'categories').doc(transaction.categoryId),
        ),
        uid,
        transaction.type,
      );
      final ready = _withName(
        RecurringDraft(
          transaction: transaction,
          frequency: current.draft.frequency,
        ),
        category.name,
      ).transaction;
      _session(uid);
      tx.set(financialRef, transactions.document(uid, key, ready));
      tx.set(receiptRef, transactions.receipt(uid, key, ready));
      tx.set(markerRef, {
        'ownerId': uid,
        'scheduleId': current.id,
        'dueDate': recurringDateMap(current.nextDueDate),
        'dueKey': recurringDateKey(current.nextDueDate),
        'transactionId': key,
      });
      tx.update(_schedule(uid, current.id), {
        'nextDueDate': recurringDateMap(calculated),
        'nextDueKey': recurringDateKey(calculated),
        'lastOccurrenceKey': key,
        'revision': current.revision + 1,
      });
      return OccurrenceOutcome.created;
    });
  });
}

final class _RecurringFailure implements Exception {
  const _RecurringFailure(this.code);
  final DomainErrorCode code;
}
