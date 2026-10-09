import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/contribution_validation.dart';
import '../domain/savings_contribution.dart';
import '../domain/savings_progress_calculator.dart';

final class ContributionLedger {
  const ContributionLedger(
    this.rawEntries,
    this.contributions,
    this.totalAmount,
  );
  final Map<String, dynamic> rawEntries;
  final List<SavingsContribution> contributions;
  final int totalAmount;
}

final class SavingsContributionCodec {
  const SavingsContributionCodec();

  Map<String, dynamic> encodeEntry(int amount, DateTime createdAt) => {
    'amount': amount,
    'createdAt': Timestamp.fromDate(createdAt.toUtc()),
  };

  DomainResult<SavingsContribution> _decodeEntry(
    String uid,
    String goalId,
    String id,
    Object? raw,
  ) {
    if (raw is! Map) return const Failure(DomainErrorCode.invalidData);
    final amount = raw['amount'];
    if (amount is! int) return const Failure(DomainErrorCode.invalidData);
    if (validateContributionAmount(amount) is Failure<int>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final timestamp = raw['createdAt'];
    DateTime? createdAt;
    if (timestamp is Timestamp) {
      createdAt = timestamp.toDate().toUtc();
    } else if (timestamp is DateTime) {
      createdAt = timestamp;
    } else if (timestamp != null) {
      return const Failure(DomainErrorCode.invalidData);
    }
    return Success(
      SavingsContribution(
        id: id,
        goalId: goalId,
        ownerId: uid,
        amount: amount,
        createdAt: createdAt,
      ),
    );
  }

  DomainResult<ContributionLedger> decode(
    String uid,
    String goalId,
    Map<String, dynamic>? data, {
    Object? legacyEntries,
  }) {
    if (data != null) {
      if (data['ownerId'] != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
      if (data['goalId'] != goalId) {
        return const Failure(DomainErrorCode.invalidData);
      }
    }
    final raw = data == null
        ? (legacyEntries ?? <String, dynamic>{})
        : data['entries'];
    if (raw is! Map<String, dynamic>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final entries = <SavingsContribution>[];
    for (final item in raw.entries) {
      final decoded = _decodeEntry(uid, goalId, item.key, item.value);
      if (decoded is Failure<SavingsContribution>) return Failure(decoded.code);
      entries.add((decoded as Success<SavingsContribution>).value);
    }
    final total = calculateSavedAmount(entries.map((entry) => entry.amount));
    if (data != null) {
      if (data['totalAmount'] is! int) {
        return const Failure(DomainErrorCode.invalidData);
      }
      if (data['totalAmount'] != total) {
        return const Failure(DomainErrorCode.invalidData);
      }
    }
    entries.sort((left, right) {
      final leftDate = left.createdAt;
      final rightDate = right.createdAt;
      if (leftDate == null) {
        if (rightDate == null) return left.id.compareTo(right.id);
        return 1;
      }
      if (rightDate == null) return -1;
      final comparison = rightDate.compareTo(leftDate);
      if (comparison == 0) return left.id.compareTo(right.id);
      return comparison;
    });
    return Success(
      ContributionLedger(
        Map.unmodifiable(raw),
        List.unmodifiable(entries),
        total,
      ),
    );
  }
}
