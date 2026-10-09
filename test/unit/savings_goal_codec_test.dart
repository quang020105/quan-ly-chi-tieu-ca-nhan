import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/data/savings_goal_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';

void main() {
  const codec = SavingsGoalCodec();
  test(
    'new goal document uses integer money and excludes embedded history',
    () {
      final deadline =
          (CalendarDate.create(2024, 2, 29) as Success<CalendarDate>).value;
      final document = codec.newDocument(
        'owner',
        SavingsGoalDraft(
          name: 'Goal',
          targetAmount: 1000000000,
          deadline: deadline,
        ),
      );
      final goal = (codec.decode('id', document) as Success<SavingsGoal>).value;
      expect(goal.ownerId, 'owner');
      expect(goal.targetAmount, 1000000000);
      expect(goal.targetAmount, isA<int>());
      expect(goal.savedAmount, 0);
      expect(goal.deadline, deadline);
      expect(document.containsKey('contributions'), isFalse);
      expect(
        codec
            .editableFields(
              const SavingsGoalDraft(name: 'Edited', targetAmount: 1),
            )
            .keys,
        unorderedEquals(['name', 'targetAmount', 'deadline']),
      );
    },
  );
  test(
    'decode rejects invalid storage data rather than rounding or normalizing it',
    () {
      expect(
        (codec.decode('missing', null) as Failure).code,
        DomainErrorCode.notFound,
      );
      final base = codec.newDocument(
        'owner',
        const SavingsGoalDraft(name: 'Goal', targetAmount: 1),
      );
      for (final override in <Map<String, dynamic>>[
        {'ownerId': null},
        {'name': ''},
        {'name': 1},
        {'targetAmount': 1.5},
        {'targetAmount': 0},
        {'savedAmount': 1.5},
        {'contributions': []},
        {'deadline': '2026-01-01'},
        {
          'deadline': {'year': '2026', 'month': 1, 'day': 1},
        },
        {
          'deadline': {'year': 2026, 'month': 13, 'day': 1},
        },
      ]) {
        expect(
          (codec.decode('id', {...base, ...override}) as Failure).code,
          DomainErrorCode.invalidData,
        );
      }
    },
  );
}
