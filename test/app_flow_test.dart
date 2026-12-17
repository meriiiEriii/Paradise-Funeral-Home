import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:inventory/auth/auth_session.dart';
import 'package:inventory/data/app_preferences.dart';
import 'package:inventory/data/customer_store.dart';
import 'package:inventory/main.dart';
import 'package:inventory/models/app_notification.dart';
import 'package:inventory/models/customer.dart';
import 'package:inventory/models/customer_draft.dart';
import 'package:inventory/models/overdue_reminder.dart';
import 'package:inventory/models/package_template.dart';
import 'package:inventory/models/staff_request.dart';
import 'package:inventory/utils/validators.dart';
import 'package:inventory/widgets/archive_table.dart';
import 'package:inventory/widgets/customer_table.dart';
import 'package:inventory/widgets/record_table.dart';
import 'package:inventory/widgets/status_badge.dart';

import 'support/fake_auth_session.dart';
import 'support/fake_firestore_repository.dart';

Customer _customer({
  required String id,
  String name = 'Test Customer',
  double cost = 1000,
  double paid = 0,
  DateTime? dueDate,
  DateTime? dateAdded,
  AccountStatus status = AccountStatus.active,
}) {
  return Customer(
    id: id,
    dateAdded: dateAdded,
    name: name,
    address: 'Test Address',
    contactNumber: '09170000000',
    package: 'Test Package',
    items: [PackageItem(name: 'Item', amount: cost)],
    amountPaid: paid,
    dueDate: dueDate ?? DateTime.now().add(const Duration(days: 30)),
    accountStatus: status,
  );
}

CustomerStore _seedStore() {
  final store = CustomerStore();
  final now = DateTime.now();

  store.addCustomer(
    _customer(
      id: 'CUS-0001',
      name: 'Maria Santos',
      cost: 2000,
      paid: 500,
      dateAdded: now.subtract(const Duration(hours: 2)),
      dueDate: now.add(const Duration(days: 30)),
    ),
  );
  store.addCustomer(
    _customer(
      id: 'CUS-0002',
      name: 'Jose Dela Cruz',
      cost: 2000,
      dateAdded: now.subtract(const Duration(hours: 1)),
      dueDate: now.subtract(const Duration(days: 120)),
    ),
  );
  store.addCustomer(
    _customer(
      id: 'CUS-0003',
      name: 'Ana Reyes',
      cost: 1000,
      paid: 1000,
      dateAdded: now,
      dueDate: now.subtract(const Duration(days: 5)),
    ),
  );

  return store;
}

Future<void> _pumpApp(
  WidgetTester tester,
  CustomerStore store, {
  String initialLocation = '/dashboard',
  ValueChanged<ThemeMode>? onThemeChanged,
  AuthSession? session,
  AppPreferences? preferences,
}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    CIPMSApp(
      store: store,
      session: session ?? FakeAuthSession.admin(),
      preferences: preferences,
      initialLocation: initialLocation,
      onThemeChanged: onThemeChanged,
    ),
  );
  await tester.pumpAndSettle();
}

/// Desktop starts with the sidebar hidden; opens it for navigation tests.
Future<void> _openSidebar(WidgetTester tester) async {
  final navVisible = find.text('Management System').evaluate().isNotEmpty;
  if (navVisible) return;
  final menu = find.byTooltip('Open menu');
  if (menu.evaluate().isNotEmpty) {
    await tester.tap(menu);
    await tester.pumpAndSettle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CustomerStore', () {
    test('serializes and restores customers', () {
      final store = _seedStore();
      final restored = CustomerStore();
      restored.loadFromJson(store.toJson());

      expect(restored.allCustomers.length, 3);
      final maria = restored.getCustomerById('CUS-0001')!;
      expect(maria.name, 'Maria Santos');
      expect(maria.items.length, 1);
      expect(maria.amountPaid, 500);
      expect(maria.accountStatus, AccountStatus.active);
      expect(
        restored.getCustomerById('CUS-0002')!.accountStatus,
        AccountStatus.delayed,
      );
      expect(
        restored.getCustomerById('CUS-0003')!.accountStatus,
        AccountStatus.active,
      );
      expect(
        maria.dueDate.millisecondsSinceEpoch,
        store.getCustomerById('CUS-0001')!.dueDate.millisecondsSinceEpoch,
      );
    });

    test('generates unique ids after deletions', () {
      final store = CustomerStore();
      store.addCustomer(_customer(id: store.generateCustomerId()));
      store.addCustomer(_customer(id: store.generateCustomerId()));
      store.deleteCustomer('CUS-0001');

      expect(store.generateCustomerId(), 'CUS-0003');
    });

    test('final payment by the admin archives the account right away', () {
      final store = CustomerStore();
      store.addCustomer(_customer(id: 'CUS-0001'));

      store.recordPayment('CUS-0001', 400);
      final partial = store.getCustomerById('CUS-0001')!;
      expect(partial.accountStatus, AccountStatus.active);
      expect(partial.amountPaid, 400);
      expect(partial.lastPaymentDate, isNotNull);

      store.recordPayment('CUS-0001', 600);
      final settled = store.getCustomerById('CUS-0001')!;
      expect(settled.accountStatus, AccountStatus.completed);
      expect(settled.remainingBalance, 0);
      // Archived accounts leave the dashboard and the paid queue.
      expect(store.activeCustomers, isEmpty);
      expect(store.paidCustomers, isEmpty);
      expect(store.completedCustomers.length, 1);
    });

    test('restore keeps delayed accounts active with a future due date', () {
      final now = DateTime.now();
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0001',
          dueDate: now.subtract(const Duration(days: 120)),
          status: AccountStatus.delayed,
        ),
      );

      store.restoreToActive(store.getCustomerById('CUS-0001')!);
      final restored = store.getCustomerById('CUS-0001')!;
      expect(restored.accountStatus, AccountStatus.active);
      expect(restored.dueDate.isAfter(now), isTrue);

      store.applyBusinessRules();
      expect(
        store.getCustomerById('CUS-0001')!.accountStatus,
        AccountStatus.active,
      );
    });

    test('restore keeps a fully paid account active', () {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0001',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.completed,
        ),
      );

      store.restoreToActive(store.getCustomerById('CUS-0001')!);
      store.applyBusinessRules();

      expect(
        store.getCustomerById('CUS-0001')!.accountStatus,
        AccountStatus.active,
      );
    });

    test('applies approved discount to total due and balance', () {
      final customer = Customer(
        id: 'CUS-0099',
        name: 'Discounted',
        address: 'Test Address',
        contactNumber: '09170000000',
        package: 'Test Package',
        items: [PackageItem(name: 'Item', amount: 1000)],
        approvedDiscount: 250,
        amountPaid: 300,
        dueDate: DateTime.now().add(const Duration(days: 30)),
      );

      expect(customer.totalPackageCost, 1000);
      expect(customer.totalDue, 750);
      expect(customer.remainingBalance, 450);
      expect(customer.totalDueCentavos, 75000);
      expect(customer.remainingBalanceCentavos, 45000);
      expect(customer.hasPendingDiscountRequest, isFalse);

      final pending = customer.copyWith(pendingDiscountRequestId: 'DR-0001');
      expect(pending.hasPendingDiscountRequest, isTrue);
      expect(
        pending
            .copyWith(pendingDiscountRequestId: null)
            .hasPendingDiscountRequest,
        isFalse,
      );
    });

    test('importCustomers skips duplicate ids', () async {
      final store = _seedStore();
      final imported = await store.importCustomers([
        _customer(id: 'CUS-0001', name: 'Duplicate'),
        _customer(id: 'CUS-0100', name: 'Imported Customer'),
      ]);

      expect(imported, 1);
      expect(store.getCustomerById('CUS-0100')?.name, 'Imported Customer');
    });

    test(
      'discount request applies on approval and clears the pending flag',
      () async {
        final store = CustomerStore();
        await store.addCustomer(
          _customer(id: 'CUS-0001', cost: 1000, paid: 200),
        );

        await store.requestDiscount('CUS-0001', 100, 'Loyal client');
        final pending = store.getCustomerById('CUS-0001')!;
        expect(pending.hasPendingDiscountRequest, isTrue);
        expect(store.pendingDiscountRequestCount, 1);
        // 1 customerAdded announcement + 1 discount request.
        expect(store.unreadNotificationCount(adminUser), 2);

        await store.approveDiscountRequest(
          store.pendingDiscountRequests.first.id,
        );

        final approved = store.getCustomerById('CUS-0001')!;
        expect(approved.approvedDiscount, 100);
        expect(approved.totalDue, 900);
        expect(approved.remainingBalance, 700);
        expect(approved.hasPendingDiscountRequest, isFalse);
        expect(store.pendingDiscountRequestCount, 0);
        expect(
          store.notifications.any(
            (notification) =>
                notification.type == AppNotificationType.discountApproved &&
                notification.recipientUid == 'local-user',
          ),
          isTrue,
        );
        expect(store.unreadNotificationCount(adminUser), 2);
      },
    );

    test('rejected discount clears pending and allows a new request', () async {
      final store = CustomerStore();
      await store.addCustomer(_customer(id: 'CUS-0001', cost: 1000));

      await store.requestDiscount('CUS-0001', 150, 'First attempt');
      await store.rejectDiscountRequest(
        store.pendingDiscountRequests.first.id,
        note: 'Not eligible',
      );

      final rejected = store.getCustomerById('CUS-0001')!;
      expect(rejected.hasPendingDiscountRequest, isFalse);
      expect(rejected.approvedDiscount, 0);
      expect(store.pendingDiscountRequestCount, 0);

      await store.requestDiscount('CUS-0001', 80, 'Second attempt');
      expect(store.pendingDiscountRequestCount, 1);
      expect(
        store.getCustomerById('CUS-0001')!.hasPendingDiscountRequest,
        isTrue,
      );
    });

    test('staff payment request applies on admin approval', () async {
      final store = CustomerStore();
      await store.addCustomer(_customer(id: 'CUS-0001', cost: 1000, paid: 200));

      // Staff submits a partial payment for approval.
      await store.requestPayment('CUS-0001', 300);
      expect(store.pendingPaymentRequests.length, 1);
      expect(store.pendingPaymentRequests.first.kind, 'partial');
      expect(store.getCustomerById('CUS-0001')!.amountPaid, 200);
      // The admin is notified; the payment is not applied yet.
      expect(
        store.notifications.any(
          (n) => n.type == AppNotificationType.paymentRequested,
        ),
        isTrue,
      );

      // Admin approves - the payment is applied.
      await store.approvePaymentRequest(store.pendingPaymentRequests.first.id);
      expect(store.getCustomerById('CUS-0001')!.amountPaid, 500);
      expect(store.pendingPaymentRequests.length, 0);

      // A full payment request marks the account as pending approval for
      // both roles and places it in the paid queue.
      await store.requestPayment('CUS-0001', 500);
      expect(store.pendingPaymentRequests.first.kind, 'full');
      expect(
        store.statusFor(store.getCustomerById('CUS-0001')!),
        CustomerStatus.pendingApproval,
      );
      expect(store.paidCustomers.length, 1);

      // The admin's approval settles and archives the account.
      await store.approvePaymentRequest(store.pendingPaymentRequests.first.id);
      expect(store.getCustomerById('CUS-0001')!.remainingBalance, 0);
      expect(
        store.getCustomerById('CUS-0001')!.accountStatus,
        AccountStatus.completed,
      );
      expect(store.paidCustomers, isEmpty);
      expect(store.completedCustomers.length, 1);
    });

    test('notifications can be marked read per user', () async {
      final store = CustomerStore();
      await store.addCustomer(_customer(id: 'CUS-0001', cost: 1000));

      await store.requestDiscount('CUS-0001', 100, 'Loyal client');
      final notification = store.notifications.first;
      // 1 customerAdded announcement + 1 discount request.
      expect(store.unreadNotificationCount(adminUser), 2);

      await store.markNotificationRead(notification.id, adminUser.uid);
      expect(store.unreadNotificationCount(adminUser), 1);
    });

    test('notifications can be marked unread per user', () async {
      final store = CustomerStore();
      await store.addCustomer(_customer(id: 'CUS-0001', cost: 1000));

      await store.requestDiscount('CUS-0001', 100, 'Loyal client');
      final notification = store.notifications.first;
      await store.markNotificationRead(notification.id, adminUser.uid);
      expect(store.unreadNotificationCount(adminUser), 1);

      await store.markNotificationUnread(notification.id, adminUser.uid);
      expect(store.unreadNotificationCount(adminUser), 2);
    });

    test('delete all clears every notification the user can see', () async {
      final store = CustomerStore();
      await store.addCustomer(_customer(id: 'CUS-0001', cost: 1000));

      await store.requestDiscount('CUS-0001', 100, 'Loyal client');
      expect(store.notificationsFor(adminUser), isNotEmpty);

      await store.deleteAllNotifications(adminUser);

      expect(store.notificationsFor(adminUser), isEmpty);
      expect(store.unreadNotificationCount(adminUser), 0);
    });

    testWidgets('the notifications page shows 20 at a time with a see-'
        'previous button', (tester) async {
      final store = CustomerStore();
      final now = DateTime.now();
      // 25 read notifications: the Read tab shows 20, then loads the rest.
      for (var i = 0; i < 25; i++) {
        store.insertNotification(
          AppNotification(
            id: 'N${i.toString().padLeft(2, '0')}',
            type: AppNotificationType.customerAdded,
            title: 'Notice $i',
            message: 'Notice $i body',
            audienceRole: 'admin',
            customerId: 'CUS-0001',
            // Staggered minutes so the newest is first.
            createdAt: now.subtract(Duration(minutes: i)),
            readBy: [adminUser.uid],
            createdByUid: 'system',
          ),
        );
      }
      await _pumpApp(tester, store, initialLocation: '/notifications');

      // Switch to the Read tab.
      await tester.tap(find.text('Read (25)'));
      await tester.pumpAndSettle();
      // The newest notice is at the top; the older ones are not loaded yet.
      expect(find.text('Notice 0'), findsOneWidget);
      expect(find.text('Notice 24'), findsNothing);

      // Loading the previous page reveals the rest.
      await tester.scrollUntilVisible(
        find.text('See previous notifications'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('See previous notifications'));
      await tester.pumpAndSettle();
      expect(find.text('See previous notifications'), findsNothing);

      // The oldest notices are now loaded too.
      await tester.scrollUntilVisible(
        find.text('Notice 24'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Notice 24'), findsOneWidget);
    });

    test('unpaid accounts show Unpaid instead of Partial', () {
      final unpaid = _customer(id: 'CUS-0001');
      expect(unpaid.paymentStatus, PaymentStatus.unpaid);

      final partial = _customer(id: 'CUS-0002', paid: 500);
      expect(partial.paymentStatus, PaymentStatus.partiallyPaid);

      final fullyPaid = _customer(id: 'CUS-0003', cost: 1000, paid: 1000);
      expect(fullyPaid.paymentStatus, PaymentStatus.fullyPaid);

      final overdue = _customer(
        id: 'CUS-0004',
        paid: 300,
        dueDate: DateTime.now().subtract(const Duration(days: 10)),
      );
      expect(overdue.paymentStatus, PaymentStatus.overdue);
    });

    test('customer lists show the newest customers first', () async {
      final store = CustomerStore();
      await store.addCustomer(
        Customer(
          id: 'CUS-0001',
          name: 'Older Customer',
          address: 'Test Address',
          contactNumber: '09170000001',
          package: 'Test Package',
          items: [PackageItem(name: 'Item', amount: 100)],
          dateAdded: DateTime(2026, 1, 1),
          dueDate: DateTime(2027, 2, 1),
        ),
      );
      await store.addCustomer(
        Customer(
          id: 'CUS-0002',
          name: 'Newest Customer',
          address: 'Test Address',
          contactNumber: '09170000002',
          package: 'Test Package',
          items: [PackageItem(name: 'Item', amount: 100)],
          dateAdded: DateTime(2026, 3, 1),
          dueDate: DateTime(2027, 3, 15),
        ),
      );

      expect(store.allCustomers.first.id, 'CUS-0002');
      expect(store.activeCustomers.first.id, 'CUS-0002');
      expect(store.searchActiveCustomers('').first.id, 'CUS-0002');
      expect(store.searchAllCustomers('').first.id, 'CUS-0002');
    });
  });

  group('validateContactNumber', () {
    test('accepts 11-digit Philippine numbers', () {
      expect(validateContactNumber('09171234567'), isNull);
      expect(validateContactNumber('0917-123-4567'), isNull);
      expect(validateContactNumber('0917 123 4567'), isNull);
    });

    test('rejects malformed numbers with clear messages', () {
      expect(validateContactNumber(''), 'Contact number is required.');
      expect(validateContactNumber('0917123456'), contains('11 digits'));
      expect(validateContactNumber('639171234567'), contains('11 digits'));
      expect(validateContactNumber('02123456789'), contains('start with 09'));
    });
  });

  group('AppPreferences', () {
    test('persists and reloads customers', () async {
      final prefs = await AppPreferences.load();
      await prefs.saveStore(_seedStore());

      final restored = CustomerStore();
      prefs.loadStore(restored);

      expect(restored.allCustomers.length, 3);
      expect(restored.getCustomerById('CUS-0001')!.name, 'Maria Santos');
    });

    test('persists the selected theme', () async {
      final prefs = await AppPreferences.load();
      expect(prefs.loadThemeMode(), ThemeMode.light);

      await prefs.saveThemeMode(ThemeMode.dark);
      expect(prefs.loadThemeMode(), ThemeMode.dark);
    });

    test('ignores malformed stored data', () async {
      SharedPreferences.setMockInitialValues({
        'cipms.customers.v1': '[{"items": [1]}]',
      });
      final prefs = await AppPreferences.load();
      final store = CustomerStore();

      expect(() => prefs.loadStore(store), returnsNormally);
      expect(store.allCustomers, isEmpty);
    });

    test('ignores stored values of the wrong type', () async {
      SharedPreferences.setMockInitialValues({
        'cipms.customers.v1': 42,
        'cipms.theme.v1': 7,
      });
      final prefs = await AppPreferences.load();
      final store = CustomerStore();

      expect(() => prefs.loadStore(store), returnsNormally);
      expect(store.allCustomers, isEmpty);
      expect(prefs.loadThemeMode(), ThemeMode.light);
    });
  });

  group('Routing', () {
    testWidgets('deep links open the requested route', (tester) async {
      await _pumpApp(tester, _seedStore(), initialLocation: '/search');
      expect(find.text('Masterlist'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('all customers page lists every record immediately', (
      tester,
    ) async {
      await _pumpApp(tester, _seedStore(), initialLocation: '/search');

      expect(find.text('Masterlist'), findsWidgets);
      // Newest first: Ana, then Jose.
      expect(find.text('Ana Reyes'), findsOneWidget);
      expect(find.text('Jose Dela Cruz'), findsOneWidget);

      // Maria's older record sits below the fold.
      final listScrollable = find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.dragUntilVisible(
        find.text('Maria Santos'),
        listScrollable,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(find.text('Maria Santos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('discount approvals shows a discount history tab', (
      tester,
    ) async {
      final store = _seedStore();
      await store.requestDiscount('CUS-0001', 200, 'Goodwill discount');
      await store.approveDiscountRequest(
        store.pendingDiscountRequests.first.id,
      );
      await store.requestDiscount('CUS-0002', 150, 'Damaged item credit');
      await store.rejectDiscountRequest(
        store.pendingDiscountRequests.first.id,
        note: 'Not eligible',
      );

      await _pumpApp(tester, store, initialLocation: '/approvals');
      expect(find.text('Requests (0)'), findsOneWidget);
      expect(find.text('Discount History (2)'), findsOneWidget);

      await tester.tap(find.text('Discount History (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Rejected'), findsOneWidget);

      // The details stay hidden until a row is pressed, and only one row
      // is open at a time.
      await tester.tap(find.text('Maria Santos').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Goodwill discount'), findsWidgets);

      await tester.tap(find.text('Jose Dela Cruz').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Goodwill discount'), findsNothing);
      expect(find.textContaining('Damaged item credit'), findsWidgets);
      expect(find.textContaining('Not eligible'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deep links open a customer profile', (tester) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/customer/CUS-0001',
      );
      expect(find.text('Customer Profile'), findsOneWidget);
      expect(find.text('Maria Santos'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('unknown customer ids show the not-found state', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/customer/missing',
      );
      expect(find.text('Customer not found'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('theme changes are reported to the persistence callback', (
      tester,
    ) async {
      ThemeMode? changed;
      await _pumpApp(
        tester,
        _seedStore(),
        onThemeChanged: (mode) => changed = mode,
      );

      await tester.tap(find.byTooltip('Switch to dark mode'));
      await tester.pumpAndSettle();

      expect(changed, ThemeMode.dark);
    });

    testWidgets('dark mode persists across an app restart', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await AppPreferences.load();
      final store = _seedStore();
      final session = FakeAuthSession.admin();

      Future<void> pumpApp() async {
        await tester.pumpWidget(
          CIPMSApp(
            store: store,
            session: session,
            preferences: prefs,
            initialThemeMode: prefs.loadThemeMode(),
            onThemeChanged: prefs.saveThemeMode,
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpApp();
      await tester.tap(find.byTooltip('Switch to dark mode'));
      await tester.pumpAndSettle();
      expect(prefs.loadThemeMode(), ThemeMode.dark);

      // A fresh app instance (simulated restart) must restore dark mode.
      await pumpApp();
      final scaffold = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(scaffold).brightness, Brightness.dark);
    });

    testWidgets('theme is re-applied from preferences on session changes', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'cipms.theme.v1': 'dark'});
      final prefs = await AppPreferences.load();
      final session = FakeAuthSession.admin();

      await tester.pumpWidget(
        CIPMSApp(
          store: _seedStore(),
          session: session,
          preferences: prefs,
          initialThemeMode: prefs.loadThemeMode(),
          onThemeChanged: prefs.saveThemeMode,
        ),
      );
      await tester.pumpAndSettle();

      // Sign-out (and sign-in) events must not reset the theme to light.
      await session.signOut();
      await tester.pumpAndSettle();

      final scaffold = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(scaffold).brightness, Brightness.dark);
      expect(tester.takeException(), isNull);
    });

    testWidgets('payment from a profile updates the shared store', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/customer/CUS-0001');

      await tester.tap(find.text('Record Payment'));
      await tester.pumpAndSettle();
      expect(find.text('Process Payment'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '1500');
      await tester.tap(find.text('Record Payment').last);
      await tester.pumpAndSettle();

      final maria = store.getCustomerById('CUS-0001')!;
      expect(maria.amountPaid, 2000);
      // An admin-recorded full payment archives the account right away.
      expect(maria.accountStatus, AccountStatus.completed);
      expect(find.textContaining('Payment of'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin approves a discount request from approvals', (
      tester,
    ) async {
      final store = _seedStore();
      await store.requestDiscount('CUS-0001', 200, 'Goodwill discount');

      await _pumpApp(tester, store, initialLocation: '/approvals');
      expect(find.text('Discount Approvals'), findsWidgets);
      expect(find.textContaining('200.00'), findsWidgets);

      // The actions are hidden inside the row; expanding reveals them.
      await tester.tap(find.text('Maria Santos').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve').last);
      await tester.pumpAndSettle();

      expect(store.getCustomerById('CUS-0001')!.approvedDiscount, 200);
      expect(store.pendingDiscountRequestCount, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('discount request notifications open the approvals page', (
      tester,
    ) async {
      final store = _seedStore();
      await store.requestDiscount('CUS-0001', 200, 'Goodwill discount');

      await _pumpApp(tester, store, initialLocation: '/notifications');

      // No inline review actions in the notification itself.
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);

      // Tapping the notification navigates to Discount Approvals.
      await tester.tap(find.text('New discount request'));
      await tester.pumpAndSettle();

      expect(find.text('Discount Approvals'), findsWidgets);
      // The row is collapsed; the actions stay hidden inside it.
      expect(find.textContaining('Goodwill discount'), findsNothing);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('read notifications can be marked unread', (tester) async {
      final store = _seedStore();
      await store.requestDiscount('CUS-0001', 100, 'Loyal client');
      final notification = store.notifications.first;
      await store.markNotificationRead(notification.id, adminUser.uid);
      // 3 customerAdded announcements remain unread.
      expect(store.unreadNotificationCount(adminUser), 3);

      await _pumpApp(tester, store, initialLocation: '/notifications');
      expect(find.text('Read (1)'), findsOneWidget);

      await tester.tap(find.text('Read (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Notification options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as unread'));
      await tester.pumpAndSettle();

      expect(store.unreadNotificationCount(adminUser), 4);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff submits a discount request from the profile', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(
        tester,
        store,
        initialLocation: '/customer/CUS-0001',
        session: FakeAuthSession.staff(),
      );

      await tester.tap(find.text('Request Discount'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '100');
      await tester.enterText(find.byType(TextField).at(1), 'Goodwill');
      await tester.tap(find.text('Send request'));
      await tester.pumpAndSettle();

      expect(store.pendingDiscountRequestCount, 1);
      expect(
        store.getCustomerById('CUS-0001')!.hasPendingDiscountRequest,
        isTrue,
      );
      expect(find.text('Discount pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin creates a pre-made package and uses it', (tester) async {
      final store = CustomerStore();
      await _pumpApp(tester, store, initialLocation: '/add');

      // Admin sees the manage controls next to the package dropdown.
      expect(find.byTooltip('New package'), findsOneWidget);
      expect(find.byTooltip('Edit package'), findsNothing);

      await tester.tap(find.byTooltip('New package'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('package-name-field')),
        'Package 1',
      );
      await tester.enterText(
        find.byKey(const Key('package-item-name-0')),
        'Casket',
      );
      await tester.enterText(
        find.byKey(const Key('package-item-amount-0')),
        '15000',
      );
      await tester.tap(find.text('Create package'));
      await tester.pumpAndSettle();

      // The template exists and is selected in the dropdown.
      expect(store.packageTemplates.length, 1);
      expect(store.packageTemplates.first.name, 'Package 1');
      expect(find.text('Package 1'), findsOneWidget);

      // Selecting prefills the item rows.
      expect(find.text('Casket'), findsOneWidget);
      expect(find.text('15000.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff can pick a pre-made package but not manage it', (
      tester,
    ) async {
      final store = CustomerStore();
      await store.savePackageTemplate(
        PackageTemplate(
          id: 'PT-001',
          name: 'Package 2',
          items: [PackageItem(name: 'Urn', amount: 8000)],
          createdAt: DateTime.now(),
        ),
      );
      await _pumpApp(
        tester,
        store,
        initialLocation: '/add',
        session: FakeAuthSession.staff(),
      );

      expect(find.byTooltip('New package'), findsNothing);

      // Open the dropdown and pick the pre-made package.
      await tester.ensureVisible(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Package 2').last);
      await tester.pumpAndSettle();

      expect(find.text('Urn'), findsOneWidget);
      expect(find.text('8000.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Authentication and roles', () {
    testWidgets('signed-out users land on the login screen', (tester) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/login',
        session: FakeAuthSession.signedOut(),
      );

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);

      await tester.tap(find.text('New here? Create an account'));
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Create staff account'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('register screen offers staff and admin roles', (tester) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/register',
        session: FakeAuthSession.signedOut(),
      );

      expect(find.text('Staff'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('Full name'), findsOneWidget);
      expect(find.text('Administrator access code'), findsNothing);

      await tester.tap(find.text('Admin'));
      await tester.pumpAndSettle();
      expect(find.text('Administrator access code'), findsOneWidget);
      expect(find.text('Full name'), findsNothing);
      expect(find.text('Create admin account'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('protected routes redirect signed-out users to login', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        _seedStore(),
        session: FakeAuthSession.signedOut(),
      );

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Active Accounts'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff sees new customer but not admin navigation', (
      tester,
    ) async {
      await _pumpApp(tester, _seedStore(), session: FakeAuthSession.staff());

      expect(find.byTooltip('Add Customer'), findsOneWidget);

      // Wide viewport: the sidebar opens with the burger button.
      await _openSidebar(tester);
      expect(find.text('Masterlist'), findsOneWidget);
      expect(find.text('Payment'), findsNothing);
      expect(find.text('Discount Approvals'), findsNothing);
      expect(find.text('Staff'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff is redirected away from admin-only routes', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/approvals',
        session: FakeAuthSession.staff(),
      );

      expect(find.text('Active Accounts'), findsOneWidget);
      expect(find.text('Discount Approvals'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff can open the new customer page', (tester) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/add',
        session: FakeAuthSession.staff(),
      );

      expect(find.text('New Customer'), findsWidgets);
      expect(find.text('Package'), findsOneWidget);
      // Staff cannot manage pre-made packages.
      expect(find.byTooltip('New package'), findsNothing);
      expect(find.byTooltip('Edit package'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('back on new customer offers save-to-drafts (staff)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await AppPreferences.load();
      final store = CustomerStore();
      final session = FakeAuthSession.staff();

      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CIPMSApp(
          store: store,
          session: session,
          preferences: prefs,
          initialLocation: '/add',
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'First Name').first,
        'Juan',
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Are you sure you want to exit?'), findsOneWidget);

      await tester.tap(find.text('Save to Drafts'));
      await tester.pumpAndSettle();

      // The page closed and the draft was persisted.
      expect(find.byTooltip('Add Customer'), findsOneWidget);
      expect(prefs.loadDrafts().length, 1);
      expect(prefs.loadDrafts().first.displayName, 'Juan');

      // The draft is listed on the Drafts page (fresh app instance).
      await tester.pumpWidget(
        CIPMSApp(
          key: const ValueKey('drafts-app'),
          store: store,
          session: session,
          preferences: prefs,
          initialLocation: '/drafts',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Juan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin reviews and approves a fully paid account', (
      tester,
    ) async {
      final store = _seedStore();
      // Maria is fully paid and waiting for the archive approval.
      store.addCustomer(
        _customer(
          id: 'CUS-9010',
          name: 'Maria Santos',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.paid,
        ),
      );
      expect(store.paidCustomers.length, 1);

      await _pumpApp(tester, store, initialLocation: '/paid');
      expect(find.text('Fully Paid (Pending approvals)'), findsWidgets);
      expect(find.text('Maria Santos'), findsOneWidget);

      // Open the review page: details, history, and the approve action.
      await tester.tap(find.text('Maria Santos'));
      await tester.pumpAndSettle();
      expect(find.text('Account details'), findsOneWidget);
      expect(find.text('Payment history'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve').last);
      await tester.pumpAndSettle();

      expect(
        store.getCustomerById('CUS-9010')!.accountStatus,
        AccountStatus.completed,
      );
      expect(store.paidCustomers, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a staff full payment request is approved from the paid tab', (
      tester,
    ) async {
      final store = _seedStore();
      // Staff submits the settling payment for Jose (2000 total, 0 paid).
      await store.requestPayment('CUS-0002', 2000);
      expect(store.paidCustomers.map((c) => c.id), contains('CUS-0002'));

      await _pumpApp(tester, store, initialLocation: '/paid');
      expect(find.text('Jose Dela Cruz'), findsOneWidget);

      // Open the review page: the pending request sits inside with its
      // approve action.
      await tester.tap(find.text('Jose Dela Cruz'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pending payment'), findsOneWidget);
      expect(find.text('Approve payment'), findsOneWidget);

      await tester.tap(find.text('Approve payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve').last);
      await tester.pumpAndSettle();

      expect(store.getCustomerById('CUS-0002')!.amountPaid, 2000);
      expect(
        store.getCustomerById('CUS-0002')!.accountStatus,
        AccountStatus.completed,
      );
      expect(store.paidCustomers, isEmpty);
      expect(store.completedCustomers.map((c) => c.id), contains('CUS-0002'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('partial payments lists only partial requests', (tester) async {
      final store = _seedStore();
      // Jose (2000 total, 0 paid): a partial and a settling request.
      await store.requestPayment('CUS-0002', 500);
      await store.requestPayment('CUS-0002', 2000);

      await _pumpApp(tester, store, initialLocation: '/payments');
      expect(find.text('Partial Payments'), findsWidgets);
      // The settling request is not listed here.
      expect(find.text('Jose Dela Cruz'), findsOneWidget);
    });

    testWidgets('a partial payment is approved from its detail page', (
      tester,
    ) async {
      final store = _seedStore();
      await store.requestPayment('CUS-0001', 300);

      await _pumpApp(tester, store, initialLocation: '/payments');
      await tester.tap(find.text('Maria Santos'));
      await tester.pumpAndSettle();

      expect(find.text('Partial Payment Review'), findsOneWidget);
      expect(find.text('Approve partial payment'), findsOneWidget);

      await tester.tap(find.text('Approve partial payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve').last);
      await tester.pumpAndSettle();

      final maria = store.getCustomerById('CUS-0001')!;
      expect(maria.amountPaid, 800);
      expect(maria.accountStatus, AccountStatus.active);
      expect(store.pendingPaymentRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });

    test('the fully paid queue stacks with the newest on top', () async {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0001',
          name: 'First In',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.paid,
          dateAdded: DateTime(2026, 1, 1),
        ),
      );
      store.addCustomer(
        _customer(
          id: 'CUS-0002',
          name: 'Second In',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.paid,
          dateAdded: DateTime(2026, 2, 1),
        ),
      );
      store.addCustomer(_customer(id: 'CUS-0003', name: 'Requested Last'));
      await store.requestPayment('CUS-0003', 1000);

      expect(store.paidCustomers.map((c) => c.id).toList(), [
        'CUS-0003',
        'CUS-0002',
        'CUS-0001',
      ]);
    });

    testWidgets('the archive lists the date completed first', (tester) async {
      final store = _seedStore();
      store.markAsCompleted(store.getCustomerById('CUS-0003')!);

      await _pumpApp(tester, store, initialLocation: '/completed');

      final completedHeader = tester.getRect(find.text('DATE COMPLETED'));
      final addedHeader = tester.getRect(find.text('DATE ADDED'));
      expect(completedHeader.left, lessThan(addedHeader.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('pressing enter records the payment', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/payment');

      await tester.enterText(find.byType(TextField).first, 'Maria');
      await tester.pumpAndSettle();
      expect(find.text('Maria Santos'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '1500');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final maria = store.getCustomerById('CUS-0001')!;
      expect(maria.amountPaid, 2000);
      expect(maria.accountStatus, AccountStatus.completed);
      expect(tester.takeException(), isNull);
    });

    test('searching by address finds the customer', () {
      final store = _seedStore();
      expect(store.searchAllCustomers('Test Address'), isNotEmpty);
      expect(store.searchAllCustomers('no such address'), isEmpty);
    });

    testWidgets('the payment form shows the history with dates', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/payment');
      await tester.enterText(find.byType(TextField).first, 'Maria');
      await tester.pumpAndSettle();
      expect(find.text('No payments recorded yet.'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '500');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // The recorded payment appears in the history, with its date.
      expect(find.text('No payments recorded yet.'), findsNothing);
      expect(find.text('Payment history'), findsOneWidget);
      expect(find.textContaining('500.00'), findsWidgets);
      expect(find.textContaining(', ${DateTime.now().year}'), findsWidgets);
    });

    test('the archive stacks with the most recently completed on top', () {
      final store = CustomerStore();
      store.addCustomer(
        _customer(id: 'CUS-0001', name: 'Old Archive', cost: 1000, paid: 1000),
      );
      store.addCustomer(
        _customer(id: 'CUS-0002', name: 'New Archive', cost: 1000, paid: 1000),
      );
      store.updateCustomer(
        store
            .getCustomerById('CUS-0001')!
            .copyWith(
              accountStatus: AccountStatus.completed,
              completedAt: DateTime(2026, 2, 1),
            ),
      );
      store.updateCustomer(
        store
            .getCustomerById('CUS-0002')!
            .copyWith(
              accountStatus: AccountStatus.completed,
              completedAt: DateTime(2026, 4, 1),
            ),
      );

      expect(store.completedCustomers.first.id, 'CUS-0002');
      expect(store.completedCustomers.last.id, 'CUS-0001');
    });

    testWidgets('the dashboard toolbar is compact with a filter panel', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store);

      // The count pill is gone; the search hint mentions addresses.
      expect(find.textContaining('shown'), findsNothing);
      expect(find.text('Filter by address'), findsNothing);
      expect(
        find.text('Search accounts by name, ID, or address'),
        findsOneWidget,
      );

      // The panel opens on the filter icon and closes on a tap outside.
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Date added'), findsOneWidget);
      expect(find.text('Due date'), findsOneWidget);

      await tester.tapAt(const Offset(20, 500));
      await tester.pumpAndSettle();
      expect(find.text('Status'), findsNothing);

      // Pressing the icon again also closes the panel.
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Status'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Status'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the payment amount uses the peso sign', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/payment');
      await tester.enterText(find.byType(TextField).first, 'Maria');
      await tester.pumpAndSettle();

      // The peso sign is the field's prefix icon; no second one follows.
      expect(find.text('₱'), findsOneWidget);
      expect(find.text('₱ '), findsNothing);
    });

    testWidgets('staff profile can record payments and request discounts', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/customer/CUS-0001',
        session: FakeAuthSession.staff(),
      );

      expect(find.text('Customer Profile'), findsOneWidget);
      expect(find.text('Record Payment'), findsOneWidget);
      expect(find.text('Request Discount'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff page shows requests and staff list tabs', (
      tester,
    ) async {
      await _pumpApp(tester, _seedStore(), initialLocation: '/staff-requests');

      expect(find.text('Staff'), findsWidgets);
      expect(find.text('Staff Requests (0)'), findsOneWidget);
      expect(find.text('Staff List (0)'), findsOneWidget);
      expect(find.text('No pending staff accounts'), findsOneWidget);

      await tester.tap(find.text('Staff List (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No staff yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sidebar is hidden by default and opens with the menu', (
      tester,
    ) async {
      await _pumpApp(tester, _seedStore());

      // Wide viewport: the sidebar starts hidden.
      expect(find.text('Management System'), findsNothing);
      expect(find.text('Masterlist'), findsNothing);

      // The burger button opens it.
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
      expect(find.text('Management System'), findsOneWidget);
      expect(find.text('Masterlist'), findsOneWidget);

      // Tapping it again hides the sidebar.
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
      expect(find.text('Management System'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff notification tap works when staff page already open', (
      tester,
    ) async {
      final store = CustomerStore();

      // Reproduces the crash: the Staff page is already on the navigation
      // stack when the notification is tapped.
      await _pumpApp(tester, store, initialLocation: '/staff-requests');
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();

      store.insertNotification(
        AppNotification(
          id: 'NT-0001',
          type: AppNotificationType.staffRegistered,
          title: 'New staff registration',
          message: 'Sam Staff (staff@cipms.test) is awaiting your approval.',
          audienceRole: 'admin',
          customerId: '',
          staffUid: 'staff-uid',
          createdAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New staff registration'));
      await tester.pumpAndSettle();

      expect(find.text('Staff Requests (0)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('discount notification tap works when approvals already open', (
      tester,
    ) async {
      final store = CustomerStore();

      await _pumpApp(tester, store, initialLocation: '/approvals');
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();

      store.insertNotification(
        AppNotification(
          id: 'NT-0002',
          type: AppNotificationType.discountRequested,
          title: 'New discount request',
          message: 'Maria Santos (CUS-0001) requested a ₱200.00 discount.',
          audienceRole: 'admin',
          customerId: 'CUS-0001',
          createdAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New discount request'));
      await tester.pumpAndSettle();

      expect(find.text('Discount Approvals'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff registration notifications navigate to the staff page', (
      tester,
    ) async {
      final store = CustomerStore();
      store.insertNotification(
        AppNotification(
          id: 'NT-0001',
          type: AppNotificationType.staffRegistered,
          title: 'New staff registration',
          message: 'Sam Staff (staff@cipms.test) is awaiting your approval.',
          audienceRole: 'admin',
          customerId: '',
          staffUid: 'staff-uid',
          createdAt: DateTime.now(),
        ),
      );

      await _pumpApp(tester, store, initialLocation: '/notifications');

      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);

      await tester.tap(find.text('New staff registration'));
      await tester.pumpAndSettle();

      expect(find.text('Staff Requests (0)'), findsOneWidget);
      expect(find.text('Staff List (0)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff delayed accounts hide the restore action', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/delayed',
        session: FakeAuthSession.staff(),
      );

      expect(find.text('Restore'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin profile shows the record payment action', (
      tester,
    ) async {
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/customer/CUS-0001',
      );

      expect(find.text('Record Payment'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('logout returns the user to the login screen', (tester) async {
      await _pumpApp(tester, _seedStore());

      await _openSidebar(tester);
      await tester.ensureVisible(find.text('Logout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Logout'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin switches to the staff view without a password', (
      tester,
    ) async {
      final session = FakeAuthSession.admin();
      await _pumpApp(tester, _seedStore(), session: session);

      await _openSidebar(tester);
      expect(find.text('Administrator'), findsOneWidget);
      expect(find.text('Discount Approvals'), findsOneWidget);

      // The role chip "Staff" sits above the "Staff" navigation item.
      await tester.tap(find.text('Staff').first);
      await tester.pumpAndSettle();
      expect(session.isViewingAsStaff, isTrue);

      expect(find.text('Discount Approvals'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('switching back to admin requires the login dialog', (
      tester,
    ) async {
      final session = FakeAuthSession.admin();
      await _pumpApp(tester, _seedStore(), session: session);

      await _openSidebar(tester);
      await tester.tap(find.text('Staff').first);
      await tester.pumpAndSettle();

      // Role switching hides the sidebar; reopen it to switch back.
      await _openSidebar(tester);
      await tester.tap(find.text('Administrator'));
      await tester.pumpAndSettle();

      expect(find.text('Administrator access'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'admin@cipms.test');
      await tester.enterText(fields.at(1), 'Admin12345!');
      await tester.tap(find.text('Unlock admin'));
      await tester.pumpAndSettle();

      expect(session.isViewingAsStaff, isFalse);
      // Role switching hides the sidebar; reopen it.
      await _openSidebar(tester);
      expect(find.text('Discount Approvals'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('staff must sign in to reach the admin view', (tester) async {
      await _pumpApp(tester, _seedStore(), session: FakeAuthSession.staff());

      await _openSidebar(tester);
      await tester.tap(find.text('Administrator'));
      await tester.pumpAndSettle();

      expect(find.text('Administrator access'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Completed / Archive list', () {
    testWidgets('renders the excel-style table without an actions column', (
      tester,
    ) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0009',
          name: 'Done Client',
          cost: 1500,
          paid: 1500,
          status: AccountStatus.completed,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/completed');

      expect(find.text('Archived Accounts'), findsOneWidget);
      expect(find.text('Done Client'), findsOneWidget);
      // Status, Remarks, Due Date, Days Left, Paid and Balance are gone.
      expect(find.text('STATUS'), findsNothing);
      expect(find.text('REMARKS'), findsNothing);
      expect(find.text('DUE DATE'), findsNothing);
      expect(find.text('DAYS LEFT'), findsNothing);
      expect(find.text('PAID'), findsNothing);
      expect(find.text('BALANCE'), findsNothing);

      // The restore and delete actions live in the customer profile now.
      expect(find.text('ACTIONS'), findsNothing);
      expect(find.byTooltip('Restore to active accounts'), findsNothing);
      expect(find.byTooltip('Delete permanently'), findsNothing);
    });

    testWidgets('the profile restores an archived account after asking for '
        'permission', (tester) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0009',
          name: 'Done Client',
          cost: 1500,
          paid: 1500,
          status: AccountStatus.completed,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/completed');

      await tester.tap(find.text('Done Client'));
      await tester.pumpAndSettle();
      expect(find.text('Archived account'), findsOneWidget);

      // Restore asks for permission first. The archive card sits below the
      // fold, so drag the page to bring it into view.
      await tester.dragFrom(const Offset(700, 500), const Offset(0, -260));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore to active accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Restore to active accounts?'), findsOneWidget);
      await tester.tap(find.text('Restore').last);
      await tester.pumpAndSettle();
      expect(
        store.getCustomerById('CUS-0009')!.accountStatus,
        AccountStatus.active,
      );
    });

    testWidgets('the profile deletes an archived account after asking for '
        'permission', (tester) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0010',
          name: 'Gone Client',
          cost: 800,
          paid: 800,
          status: AccountStatus.completed,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/completed');

      await tester.tap(find.text('Gone Client'));
      await tester.pumpAndSettle();

      await tester.dragFrom(const Offset(700, 500), const Offset(0, -260));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete permanently'));
      await tester.pumpAndSettle();
      expect(find.text('Delete permanently?'), findsOneWidget);
      expect(find.textContaining('erased permanently'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(store.getCustomerById('CUS-0010'), isNull);
    });
  });

  group('Payment closes the profile', () {
    testWidgets('recording a payment from the profile returns to the list', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/search');

      await tester.tap(find.text('Maria Santos').first);
      await tester.pumpAndSettle();
      expect(find.text('Customer Profile'), findsOneWidget);

      await tester.tap(find.text('Record Payment').last);
      await tester.pumpAndSettle();
      // The payment form card is titled Record Payment, like its button.
      expect(find.text('Record Payment'), findsWidgets);

      await tester.enterText(find.byType(TextField), '500');
      await tester.tap(find.text('Record Payment').last);
      await tester.pumpAndSettle();

      // Both the payment page and the profile are closed.
      expect(find.text('Record Payment'), findsNothing);
      expect(find.text('Customer Profile'), findsNothing);
      expect(store.getCustomerById('CUS-0001')!.amountPaid, 1000);
      expect(tester.takeException(), isNull);
    });
  });

  group('Staff notifications navigate directly', () {
    testWidgets('discount decisions open the customer profile without a '
        'dropdown', (tester) async {
      final store = _seedStore();
      store.insertNotification(
        AppNotification(
          id: 'n1',
          type: AppNotificationType.discountApproved,
          title: 'Discount approved',
          message: 'Your discount request was approved.',
          recipientUid: staffUser.uid,
          customerId: 'CUS-0001',
          createdAt: DateTime.now(),
        ),
      );
      await _pumpApp(
        tester,
        store,
        initialLocation: '/notifications',
        session: FakeAuthSession.staff(),
      );

      expect(find.text('Discount approved'), findsOneWidget);
      expect(find.text('View customer'), findsNothing);

      await tester.tap(find.text('Discount approved').first);
      await tester.pumpAndSettle();
      expect(find.text('Customer Profile'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Drafts', () {
    testWidgets('the whole draft card opens the New Customer page', (
      tester,
    ) async {
      final prefs = await AppPreferences.load();
      await prefs.upsertDraft(
        CustomerDraft(
          id: 'D1',
          firstName: 'Juan',
          lastName: 'Dela Cruz',
          items: [PackageItem(name: 'Casket', amount: 500)],
          dueDate: DateTime.now().add(const Duration(days: 30)),
          savedAt: DateTime.now(),
        ),
      );
      await _pumpApp(
        tester,
        _seedStore(),
        initialLocation: '/drafts',
        preferences: prefs,
      );

      expect(find.text('Finalize'), findsNothing);
      expect(find.text('Juan Dela Cruz'), findsOneWidget);

      await tester.tap(find.text('Juan Dela Cruz'));
      await tester.pumpAndSettle();

      expect(find.text('New Customer'), findsWidgets);
      final nameField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'First Name'),
      );
      expect(nameField.controller!.text, 'Juan');
    });
  });

  group('Profile edit mode', () {
    testWidgets('package items are editable and saved with the customer', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/customer/CUS-0001');

      await tester.tap(find.byTooltip('Edit customer'));
      await tester.pumpAndSettle();

      expect(find.text('Add Item'), findsOneWidget);
      final amountField = find.widgetWithText(TextField, 'Amount');
      expect(amountField, findsOneWidget);

      await tester.enterText(amountField, '2500');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save changes'));
      await tester.pumpAndSettle();

      final updated = store.getCustomerById('CUS-0001')!;
      expect(updated.totalPackageCost, 2500);
      expect(updated.remainingBalance, 2000);
    });

    testWidgets('a total below the amount already paid is blocked', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/customer/CUS-0001');

      await tester.tap(find.byTooltip('Edit customer'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '300');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save changes'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('lower than the amount already paid'),
        findsOneWidget,
      );
      expect(store.getCustomerById('CUS-0001')!.totalPackageCost, 2000);
    });
  });

  group('Overdue accounts', () {
    test('a new customer is announced to the other role', () async {
      final store = CustomerStore();
      store.setActorUser(adminUser);

      await store.addCustomer(
        _customer(id: 'CUS-9000', name: 'Juan Dela Cruz'),
      );

      final notification = store.notifications.firstWhere(
        (n) => n.type == AppNotificationType.customerAdded,
      );
      expect(notification.audienceRole, 'staff');
      expect(
        notification.message,
        'Admin Alex Admin has added a new customer: Juan Dela Cruz (CUS-9000).',
      );
    });

    test('a past due account with a balance becomes delayed', () {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9001',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );

      final delayed = store.delayedCustomers;
      expect(delayed, hasLength(1));
      expect(delayed.first.id, 'CUS-9001');
      expect(delayed.first.daysPastDue, 1);
      expect(store.overdueCount, 1);
    });

    test('a settled account is not counted as overdue', () {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9002',
          name: 'Settled Payer',
          cost: 1000,
          paid: 1000,
          dueDate: DateTime.now().subtract(const Duration(days: 10)),
        ),
      );

      expect(store.delayedCustomers, isEmpty);
      expect(store.overdueCount, 0);
    });

    test('admin and every staff member get the first overdue notice', () async {
      final repository = FakeFirestoreRepository();
      repository.staffList.addAll([
        StaffRequest(
          uid: 'staff-1',
          name: 'Sam Staff',
          email: 'sam@cipms.test',
          requestedAt: DateTime.now(),
        ),
        StaffRequest(
          uid: 'staff-2',
          name: 'Sara Staff',
          email: 'sara@cipms.test',
          requestedAt: DateTime.now(),
        ),
      ]);
      final store = CustomerStore(repository: repository);
      store.setActorUser(adminUser);
      await store.addCustomer(
        _customer(
          id: 'CUS-9003',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 2)),
        ),
      );

      await store.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      // One copy for the admins plus one per staff member - two days past
      // due, so no reminder has fired yet.
      expect(overdue, hasLength(3));
      expect(overdue.where((n) => n.audienceRole == 'admin'), hasLength(1));
      expect(overdue.where((n) => n.audienceRole == 'staff'), isEmpty);
      expect(overdue.map((n) => n.recipientUid).whereType<String>().toSet(), {
        'staff-1',
        'staff-2',
      });
      expect(overdue.first.message, contains('Account past due'));

      // The notice is written once; a repeated check adds nothing.
      await store.checkOverdueNotifications();
      final again = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      expect(again, hasLength(3));
    });

    test('every active reminder day-mark fires once', () async {
      final repository = FakeFirestoreRepository();
      repository.staffList.add(
        StaffRequest(
          uid: 'staff-1',
          name: 'Sam Staff',
          email: 'sam@cipms.test',
          requestedAt: DateTime.now(),
        ),
      );
      final store = CustomerStore(repository: repository);
      store.setActorUser(adminUser);
      final customerId = (await store.addCustomer(
        _customer(
          id: 'CUS-9300',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 4)),
        ),
      )).id;

      await store.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      // The due-date notice plus the 4-day reminder, for the admin
      // audience and the staff member: two notices, two copies each.
      expect(overdue, hasLength(4));
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d4')),
        hasLength(2),
      );
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d6')),
        isEmpty,
      );
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d9')),
        isEmpty,
      );
      expect(
        overdue.any((n) => n.message.startsWith('Reminder (day 4):')),
        isTrue,
      );

      // A repeated check never repeats a reminder.
      await store.checkOverdueNotifications();
      expect(
        repository.notifications.where(
          (n) => n.type == AppNotificationType.customerOverdue,
        ),
        hasLength(4),
      );
    });

    test('a switched-off reminder mark never fires', () async {
      final repository = FakeFirestoreRepository();
      final store = CustomerStore(repository: repository);
      store.setActorUser(adminUser);
      await store.saveReminderConfig(
        const OverdueReminderConfig(
          days: [
            OverdueReminderDay(day: 4, active: false, builtIn: true),
            OverdueReminderDay(day: 6, builtIn: true),
          ],
        ),
      );
      final customerId = (await store.addCustomer(
        _customer(
          id: 'CUS-9301',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 6)),
        ),
      )).id;

      await store.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      // The admin copy of the first notice and of the 6-day reminder; the
      // 4-day mark is switched off. No staff list, so no staff copies.
      expect(overdue, hasLength(2));
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d4')),
        isEmpty,
      );
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d6')),
        hasLength(1),
      );
    });

    test('a custom reminder day fires like the defaults', () async {
      final repository = FakeFirestoreRepository();
      final store = CustomerStore(repository: repository);
      store.setActorUser(adminUser);
      await store.saveReminderConfig(
        const OverdueReminderConfig(
          days: [
            OverdueReminderDay(day: 4, builtIn: true),
            OverdueReminderDay(day: 5),
          ],
        ),
      );
      final customerId = (await store.addCustomer(
        _customer(
          id: 'CUS-9302',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 5)),
        ),
      )).id;

      await store.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      // Due-date notice + the 5-day reminder; the 4-day mark is in the
      // past, so it never doubles the batch up.
      expect(overdue, hasLength(2));
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d5')),
        hasLength(1),
      );
      expect(
        overdue.where((n) => n.id.startsWith('reminder-$customerId-d4')),
        isEmpty,
      );
    });

    test('a second session does not announce the same account twice', () async {
      final repository = FakeFirestoreRepository();
      repository.staffList.add(
        StaffRequest(
          uid: staffUser.uid,
          name: 'Sam Staff',
          email: 'sam@cipms.test',
          requestedAt: DateTime.now(),
        ),
      );
      final adminStore = CustomerStore(repository: repository);
      adminStore.setActorUser(adminUser);
      await adminStore.addCustomer(
        _customer(
          id: 'CUS-9005',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 2)),
        ),
      );
      await adminStore.checkOverdueNotifications();

      // A staff session that starts later finds the same account and must
      // not add a second copy of the notices.
      final staffStore = CustomerStore(repository: repository);
      staffStore.setActorUser(staffUser);
      await staffStore.reload();
      await Future<void>.delayed(Duration.zero);
      await staffStore.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      expect(overdue, hasLength(2));
      expect(overdue.map((n) => n.id).toSet(), hasLength(2));
    });

    test('a staff session notifies itself about an overdue account', () async {
      final repository = FakeFirestoreRepository();
      final store = CustomerStore(repository: repository);
      store.setActorUser(staffUser);
      await store.addCustomer(
        _customer(
          id: 'CUS-9011',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 2)),
        ),
      );

      await store.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      expect(overdue, hasLength(1));
      expect(overdue.single.recipientUid, staffUser.uid);
      // A staff session never writes the administrator copy.
      expect(overdue.single.audienceRole, isNull);
    });

    test(
      'the notifications list keeps one copy of each overdue notice',
      () async {
        final repository = FakeFirestoreRepository();
        final now = DateTime.now();
        // Two copies of the same notice - the admin audience copy and one
        // written for a staff member - share the same identity.
        for (final id in ['overdue-CUS-0001-admin', 'overdue-CUS-0001-u1']) {
          repository.notifications.add(
            AppNotification(
              id: id,
              type: AppNotificationType.customerOverdue,
              title: 'Account past due',
              message: 'Late Payer (CUS-0001) is now 2 day(s) past due.',
              audienceRole: 'admin',
              customerId: 'CUS-0001',
              createdAt: now,
            ),
          );
        }
        final store = CustomerStore(repository: repository);
        await store.reload();
        await Future<void>.delayed(Duration.zero);

        expect(store.notificationsFor(adminUser), hasLength(1));
      },
    );

    testWidgets('the delayed accounts page reports how many days are late', (
      tester,
    ) async {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9004',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/delayed');

      // The list stays compact, like the Paid tab.
      expect(find.text('1 day(s) past due'), findsOneWidget);
      expect(find.text('View Profile'), findsNothing);
      expect(find.text('Restore'), findsNothing);

      // Tapping the row opens the detail page with the full information.
      await tester.tap(find.text('Late Payer'));
      await tester.pumpAndSettle();

      expect(find.text('Delayed Account'), findsOneWidget);
      expect(find.text('Account details'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.text('Restore to active accounts'), findsOneWidget);
    });

    testWidgets('the delayed summary and chevron sit at the right edge', (
      tester,
    ) async {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9004',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/delayed');

      final row = find
          .ancestor(
            of: find.text('1 day(s) past due'),
            matching: find.byType(GestureDetector),
          )
          .first;
      final rowRect = tester.getRect(row);
      final textRect = tester.getRect(find.text('1 day(s) past due'));

      // The amount and days block sits at the far right of the row,
      // followed by the chevron and the row padding.
      expect(textRect.right, greaterThan(rowRect.right - 60));
    });

    test('a session without the staff list still alerts the admins', () async {
      final repository = FakeFirestoreRepository()
        ..failFetchApprovedStaff = true;
      final store = CustomerStore(repository: repository);
      store.setActorUser(adminUser);
      await store.addCustomer(
        _customer(
          id: 'CUS-9006',
          name: 'Late Payer',
          cost: 2000,
          paid: 500,
          dueDate: DateTime.now().subtract(const Duration(days: 2)),
        ),
      );
      await store.reload();
      await Future<void>.delayed(Duration.zero);

      await store.checkOverdueNotifications();

      final overdue = repository.notifications
          .where((n) => n.type == AppNotificationType.customerOverdue)
          .toList();
      expect(overdue.any((n) => n.audienceRole == 'admin'), isTrue);
      expect(overdue.any((n) => n.recipientUid != null), isFalse);
      expect(store.lastOverdueError, isNotNull);
    });
  });

  group('Payment and layout polish', () {
    testWidgets('a fully paid account cannot record another payment', (
      tester,
    ) async {
      final store = CustomerStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9005',
          name: 'Settled Payer',
          cost: 1000,
          paid: 1000,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/customer/CUS-9005');

      final button = tester.widget<ButtonStyleButton>(
        find
            .ancestor(
              of: find.text('Record Payment'),
              matching: find.byWidgetPredicate(
                (widget) => widget is ButtonStyleButton,
              ),
            )
            .first,
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('page headers no longer show a subtitle', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/add');

      expect(find.text('New Customer'), findsOneWidget);
      expect(
        find.text(
          'Register a client, build their package, and set the payment schedule.',
        ),
        findsNothing,
      );
    });

    testWidgets('the dashboard uses the new status wording', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store);

      // The stat cards carry the new names.
      expect(find.text('PENDING APPROVAL'), findsOneWidget);
      expect(find.text('DELAYED'), findsOneWidget);
      // The status column shows how the account is paid.
      expect(find.text('Partial Paid'), findsOneWidget);
      expect(find.text('Delayed'), findsOneWidget);
      // The seeded settled account is fully paid.
      expect(find.text('Fully Paid'), findsOneWidget);
      expect(find.text('Paid'), findsNothing);
    });

    testWidgets('all customers marks a settled account as pending approval', (
      tester,
    ) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9020',
          name: 'Pending Ana',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.paid,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/search');

      expect(find.text('Pending approval'), findsOneWidget);
      // Unpaid accounts are called unpaid, not active.
      expect(find.text('Unpaid'), findsNothing);
    });

    testWidgets('the dashboard marks a staff-collected payment as pending '
        'approval', (tester) async {
      final store = _seedStore();
      // Staff submits the settling payment for Jose (2000 total, 0 paid).
      await store.requestPayment('CUS-0002', 2000);
      await _pumpApp(tester, store);

      expect(find.text('Pending approval'), findsOneWidget);
      expect(find.text('Delayed'), findsNothing);
    });

    testWidgets('approved accounts leave the dashboard', (tester) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9021',
          name: 'Approved Ana',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.completed,
        ),
      );

      await _pumpApp(tester, store);
      expect(find.text('Approved Ana'), findsNothing);
    });

    testWidgets('approved accounts show as fully paid in all customers', (
      tester,
    ) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-9021',
          name: 'Approved Ana',
          cost: 1000,
          paid: 1000,
          status: AccountStatus.completed,
        ),
      );

      await _pumpApp(tester, store, initialLocation: '/search');
      expect(find.text('Approved Ana'), findsOneWidget);
      // The approved account and the settled seed account are fully paid.
      expect(find.text('Fully Paid'), findsNWidgets(2));
    });

    testWidgets('the status badge hugs its text inside its column', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/search');

      final badgeText = find.text('Partial Paid');
      expect(badgeText, findsOneWidget);
      final badgeRect = tester.getRect(badgeText);
      final dueDateRect = tester.getRect(find.text('DUE DATE').first);

      // The remarks column is gone; the badge ends before the due date
      // column begins.
      expect(dueDateRect.left - badgeRect.right, greaterThanOrEqualTo(8));
    });

    testWidgets('the all customers status filter narrows the list', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/search');

      // Open the filter panel and pick Delayed from the status dropdown.
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Status'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delayed').last);
      await tester.pumpAndSettle();

      expect(find.text('Jose Dela Cruz'), findsOneWidget);
      expect(find.text('Maria Santos'), findsNothing);
      expect(find.text('Ana Reyes'), findsNothing);
    });

    testWidgets('the all customers page has the dashboard toolbar', (
      tester,
    ) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/search');

      // The gradient hero is gone; the compact toolbar is in its place.
      expect(
        find.text('Search by name, ID, address, or date...'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);

      // The panel holds the status and both date filters.
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Date added'), findsOneWidget);
      expect(find.text('Due date'), findsOneWidget);
    });

    testWidgets('the archive has the month and year filter panel', (
      tester,
    ) async {
      final store = _seedStore();
      store.markAsCompleted(store.getCustomerById('CUS-0003')!);
      await _pumpApp(tester, store, initialLocation: '/completed');

      // The archived capsule is gone; the toolbar carries the filters.
      expect(
        find.text('${store.completedCustomers.length} archived'),
        findsNothing,
      );
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Month completed'), findsOneWidget);
      expect(find.text('Month added'), findsOneWidget);
      expect(find.text('All years'), findsOneWidget);

      // Filtering by a month that does not match empties the list.
      await tester.tap(find.text('Month completed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('January').last);
      await tester.pumpAndSettle();
      expect(find.text('Ana Reyes'), findsNothing);
    });
  });

  group('Tables fill their card', () {
    double cardInnerWidth(WidgetTester tester, Finder table) {
      final cardFinder = find
          .ancestor(of: table, matching: find.byType(Card))
          .first;
      final card = tester.widget<Card>(cardFinder);
      final margin = card.margin ?? EdgeInsets.zero;
      return tester.getRect(cardFinder).width -
          margin.resolve(TextDirection.ltr).horizontal;
    }

    testWidgets('the dashboard table fills the card width', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store);

      final table = find.byType(CustomerTable);
      expect(table, findsOneWidget);
      expect(
        tester.getRect(table).width,
        closeTo(cardInnerWidth(tester, table), 1),
      );
    });

    testWidgets('the all customers table fills the card width', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store, initialLocation: '/search');

      final table = find.byType(CustomerTable);
      expect(table, findsOneWidget);
      expect(
        tester.getRect(table).width,
        closeTo(cardInnerWidth(tester, table), 1),
      );
    });

    testWidgets('the archive table fills the card width', (tester) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0011',
          name: 'Archived Client',
          cost: 800,
          paid: 800,
          status: AccountStatus.completed,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/completed');

      final table = find.byType(ArchiveTable);
      expect(table, findsOneWidget);
      expect(
        tester.getRect(table).width,
        closeTo(cardInnerWidth(tester, table), 1),
      );
    });

    testWidgets('the dashboard and archive tables measure the same', (
      tester,
    ) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0012',
          name: 'Archived Client',
          cost: 800,
          paid: 800,
          status: AccountStatus.completed,
        ),
      );
      await _pumpApp(tester, store);
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
      final dashboardWidth = tester.getRect(find.byType(CustomerTable)).width;

      await tester.ensureVisible(find.text('Completed / Archive').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Completed / Archive').last);
      await tester.pumpAndSettle();

      final archiveWidth = tester.getRect(find.byType(ArchiveTable)).width;
      expect(archiveWidth, closeTo(dashboardWidth, 1));
    });

    testWidgets('table columns keep a gap between them', (tester) async {
      final store = _seedStore();
      await _pumpApp(tester, store);

      int gapCount(Finder table) => find
          .descendant(
            of: table,
            matching: find.byWidgetPredicate(
              (widget) => widget is SizedBox && widget.width == columnGap,
            ),
          )
          .evaluate()
          .length;

      // The dashboard table has 12 columns, so every row plus the header
      // carries 11 gaps.
      expect(gapCount(find.byType(CustomerTable)), greaterThanOrEqualTo(11));
    });
    testWidgets('archive columns keep a gap between them', (tester) async {
      final store = _seedStore();
      store.addCustomer(
        _customer(
          id: 'CUS-0011',
          name: 'Archived Client',
          cost: 800,
          paid: 800,
          status: AccountStatus.completed,
        ),
      );
      await _pumpApp(tester, store, initialLocation: '/completed');

      final gaps = find
          .descendant(
            of: find.byType(ArchiveTable),
            matching: find.byWidgetPredicate(
              (widget) => widget is SizedBox && widget.width == columnGap,
            ),
          )
          .evaluate()
          .length;

      // The archive table has 6 columns -> 5 gaps per row.
      expect(gaps, greaterThanOrEqualTo(5));
    });

    testWidgets('the balance and the status column are clearly separated', (
      tester,
    ) async {
      final store = _seedStore();

      for (final route in ['/dashboard', '/search']) {
        await _pumpApp(tester, store, initialLocation: route);

        final balance = find.textContaining('1,500').first;
        final badge = find.byType(CustomerStatusBadge).first;
        final balanceRect = tester.getRect(balance);
        final badgeRect = tester.getRect(badge);

        // The status block sits apart from the money columns.
        expect(
          badgeRect.left - balanceRect.right,
          greaterThanOrEqualTo(30),
          reason: 'on $route',
        );
      }
    });
  });
}
