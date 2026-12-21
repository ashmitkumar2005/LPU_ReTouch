import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/submission_controller.dart';
import 'package:lpu_touch/core/submission/submission_outcome.dart';
import 'package:lpu_touch/core/submission/submission_state.dart';

void main() {
  group('A. submission foundation', () {
    test('01. initial state is idle', () {
      final controller = SubmissionController();
      addTearDown(controller.dispose);

      expect(controller.status, SubmissionStatus.idle);
      expect(controller.outcome, isNull);
      expect(controller.isBusy, isFalse);
      expect(controller.canStart, isTrue);
    });

    test('02. successful operation transitions correctly', () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);
      final statuses = <SubmissionStatus>[];
      controller.addListener(() => statuses.add(controller.status));

      final gate = Completer<SubmissionOutcome>();
      final future = controller.run(() => gate.future);
      expect(controller.status, SubmissionStatus.submitting);
      gate.complete(
        const SubmissionOutcome.confirmedSuccess('Submitted successfully.'),
      );
      final outcome = await future;

      expect(outcome?.isSuccess, isTrue);
      expect(controller.status, SubmissionStatus.succeeded);
      expect(controller.outcome?.message, 'Submitted successfully.');
      expect(statuses, [SubmissionStatus.submitting, SubmissionStatus.succeeded]);
      expect(controller.isBusy, isFalse);
    });

    test('03. validation failure releases the guard', () {
      final controller = SubmissionController();
      addTearDown(controller.dispose);

      expect(controller.beginValidation(), isTrue);
      expect(controller.status, SubmissionStatus.validating);
      expect(controller.isBusy, isTrue);

      controller.cancelValidation();

      expect(controller.status, SubmissionStatus.idle);
      expect(controller.isBusy, isFalse);
      expect(controller.beginSubmission(), isTrue);
    });

    test('04. rapid duplicate calls execute once', () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);
      final gate = Completer<SubmissionOutcome>();
      var executions = 0;

      Future<SubmissionOutcome> operation() async {
        executions++;
        return gate.future;
      }

      final first = controller.run(operation);
      final second = controller.run(operation);
      await Future<void>.delayed(Duration.zero);
      expect(executions, 1);
      expect(await second, isNull);

      gate.complete(const SubmissionOutcome.confirmedSuccess('ok'));
      final outcome = await first;
      expect(outcome?.isSuccess, isTrue);
      expect(executions, 1);
    });

    test('05. duplicate invocation before first async completion executes once',
        () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);
      final gate = Completer<SubmissionOutcome>();
      var executions = 0;

      final first = controller.run(() {
        executions++;
        return gate.future;
      });
      final duplicate = controller.run(() async {
        executions++;
        return const SubmissionOutcome.confirmedSuccess('duplicate');
      });

      expect(await duplicate, isNull);
      expect(executions, 1);
      expect(controller.status, SubmissionStatus.submitting);

      gate.complete(const SubmissionOutcome.confirmedRejection('rejected'));
      final outcome = await first;
      expect(outcome?.isRejection, isTrue);
      expect(executions, 1);
      expect(controller.isBusy, isFalse);
    });

    test('06. exceptions release the active operation guard', () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);

      final outcome = await controller.run(() async {
        throw StateError('synthetic failure');
      });

      expect(outcome?.isUncertain, isTrue);
      expect(controller.status, SubmissionStatus.uncertain);
      expect(controller.isBusy, isFalse);

      final retry = await controller.run(
        () async => const SubmissionOutcome.confirmedSuccess('recovered'),
      );
      expect(retry?.isSuccess, isTrue);
      expect(controller.status, SubmissionStatus.succeeded);
    });

    test('07. independent submission operations do not block each other',
        () async {
      final first = SubmissionController();
      final second = SubmissionController();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final gate = Completer<SubmissionOutcome>();
      var secondExecutions = 0;

      final firstFuture = first.run(() => gate.future);
      final secondOutcome = await second.run(() async {
        secondExecutions++;
        return const SubmissionOutcome.confirmedSuccess('second ok');
      });

      expect(first.isBusy, isTrue);
      expect(second.isBusy, isFalse);
      expect(secondOutcome?.isSuccess, isTrue);
      expect(secondExecutions, 1);

      gate.complete(const SubmissionOutcome.confirmedSuccess('first ok'));
      expect((await firstFuture)?.isSuccess, isTrue);
    });

    test('08. subsequent deliberate submission is possible after rejection',
        () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);

      final rejected = await controller.run(
        () async =>
            const SubmissionOutcome.confirmedRejection('Please fix the form.'),
      );
      expect(rejected?.isRejection, isTrue);
      expect(controller.status, SubmissionStatus.rejected);
      expect(controller.isBusy, isFalse);
      expect(controller.outcome?.message, 'Please fix the form.');

      final accepted = await controller.run(
        () async => const SubmissionOutcome.confirmedSuccess('Accepted.'),
      );
      expect(accepted?.isSuccess, isTrue);
      expect(controller.status, SubmissionStatus.succeeded);
      expect(controller.outcome?.message, 'Accepted.');
    });

    test('09. disposal during an active operation is safe', () async {
      final controller = SubmissionController();
      final gate = Completer<SubmissionOutcome>();
      var notificationsAfterDispose = 0;
      controller.addListener(() {
        if (controller.isDisposed) notificationsAfterDispose++;
      });

      final future = controller.run(() => gate.future);
      expect(controller.isBusy, isTrue);
      controller.dispose();
      expect(controller.isDisposed, isTrue);

      gate.complete(const SubmissionOutcome.confirmedSuccess('late'));
      final outcome = await future;
      expect(outcome?.isSuccess, isTrue);
      expect(notificationsAfterDispose, 0);
      expect(controller.beginSubmission(), isFalse);
      expect(() => controller.complete(
            const SubmissionOutcome.uncertain(),
          ), returnsNormally);
    });

    test('10. rebuilding does not reset in-flight protection', () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);
      final gate = Completer<SubmissionOutcome>();
      var executions = 0;

      final first = controller.run(() {
        executions++;
        return gate.future;
      });

      // Repeated state reads model widget rebuilds reading the same controller.
      for (var i = 0; i < 5; i++) {
        expect(controller.isBusy, isTrue);
        expect(controller.status, SubmissionStatus.submitting);
        expect(controller.beginSubmission(), isFalse);
      }
      expect(await controller.run(() async {
        executions++;
        return const SubmissionOutcome.confirmedSuccess('duplicate');
      }), isNull);
      expect(executions, 1);

      gate.complete(const SubmissionOutcome.confirmedSuccess('done'));
      expect((await first)?.isSuccess, isTrue);
      expect(controller.isBusy, isFalse);
    });
  });
}
