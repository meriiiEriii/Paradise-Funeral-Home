import '../utils/formatters.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/app_user.dart';
import '../models/app_notification.dart';
import '../models/customer.dart';
import '../models/overdue_reminder.dart';
import '../models/discount_request.dart';
import '../models/package_template.dart';
import '../models/payment_entry.dart';
import '../models/payment_request.dart';
import '../models/staff_request.dart';
import 'customer_repository.dart';

class CustomerStore extends ChangeNotifier {
  final CustomerRepository? _repository;
  final List<Customer> _customers = [];
  final List<DiscountRequest> _discountRequests = [];
  final List<AppNotification> _notifications = [];
  final List<StaffRequest> _staffRequests = [];
  final List<StaffRequest> _staffList = [];
  final List<PackageTemplate> _packageTemplates = [];
  final List<PaymentRequest> _paymentRequests = [];
  final Map<String, List<PaymentEntry>> _localPayments = {};
  StreamSubscription<List<Customer>>? _subscription;
  StreamSubscription<List<DiscountRequest>>? _requestSubscription;
  StreamSubscription<List<AppNotification>>? _notificationSubscription;
  StreamSubscription<List<StaffRequest>>? _staffRequestSubscription;
  StreamSubscription<List<StaffRequest>>? _staffListSubscription;
  StreamSubscription<List<PackageTemplate>>? _packageTemplateSubscription;
  StreamSubscription<List<PaymentRequest>>? _paymentRequestSubscription;
  OverdueReminderConfig _reminderConfig = OverdueReminderConfig.defaults;
  StreamSubscription<OverdueReminderConfig>? _reminderSubscription;
  Completer<void>? _firstLoad;
  bool _isLoading = false;
  String? _error;
  AppRole? _notificationRole;

  CustomerStore({CustomerRepository? repository}) : _repository = repository;

  bool get isLoading => _isLoading;

  String? get error => _error;

  bool get isShared => _repository != null;

  static int _newestFirst(Customer a, Customer b) =>
      b.dateAdded.compareTo(a.dateAdded);

  List<Customer> get allCustomers {
    final list = [..._customers]..sort(_newestFirst);
    return List.unmodifiable(list);
  }

  List<Customer> get activeCustomers =>
      _customers.where((c) => c.accountStatus == AccountStatus.active).toList()
        ..sort(_newestFirst);

  /// Accounts whose due date has passed and that still owe a balance.
  List<Customer> get delayedCustomers =>
      _customers.where((c) => c.isPastDue).toList()..sort(_newestFirst);

  /// Archived accounts, stacked with the most recently completed on top.
  List<Customer> get completedCustomers =>
      _customers
          .where((c) => c.accountStatus == AccountStatus.completed)
          .toList()
        ..sort(
          (a, b) => (b.completedAt ?? b.dateAdded).compareTo(
            a.completedAt ?? a.dateAdded,
          ),
        );

  /// Fully paid accounts awaiting admin approval for the archive.
  ///
  /// This also covers accounts whose requested payment would settle them:
  /// the staff member has collected the money, and the admin still has to
  /// approve it before the account is archived. The queue is stacked - the
  /// account that entered it last sits on top.
  List<Customer> get paidCustomers =>
      _customers
          .where((c) => statusFor(c) == CustomerStatus.pendingApproval)
          .toList()
        ..sort((a, b) => _queueEntry(b).compareTo(_queueEntry(a)));

  /// When an account entered the fully paid queue: the newest pending
  /// payment request, or the moment a payment settled it.
  DateTime _queueEntry(Customer customer) {
    DateTime? requestedAt;
    for (final request in _paymentRequests) {
      if (request.isPending && request.customerId == customer.id) {
        if (requestedAt == null || request.requestedAt.isAfter(requestedAt)) {
          requestedAt = request.requestedAt;
        }
      }
    }
    return requestedAt ??
        customer.paidAt ??
        customer.lastPaymentDate ??
        customer.dateAdded;
  }

  /// The total amount of a customer's payment requests that are still
  /// waiting for the admin's approval.
  double pendingPaymentTotal(String customerId) {
    return _paymentRequests
        .where(
          (request) => request.isPending && request.customerId == customerId,
        )
        .fold(0.0, (sum, request) => sum + request.amount);
  }

  /// The status wording of a customer, taking pending payment requests into
  /// account: an account whose applied and requested payments together
  /// settle it is pending approval.
  CustomerStatus statusFor(Customer customer) {
    if (customer.remainingBalance > 0 &&
        customer.amountPaid + pendingPaymentTotal(customer.id) >=
            customer.totalDue) {
      return CustomerStatus.pendingApproval;
    }
    return customer.customerStatus;
  }

  /// The accounts whose status wording is pending approval.
  Set<String> get pendingApprovalCustomerIds => {
    for (final customer in _customers)
      if (statusFor(customer) == CustomerStatus.pendingApproval) customer.id,
  };

  int get paidCustomerCount => paidCustomers.length;

  List<DiscountRequest> get discountRequests =>
      List.unmodifiable(_discountRequests);

  List<DiscountRequest> get pendingDiscountRequests =>
      _discountRequests.where((request) => request.isPending).toList();

  int get pendingDiscountRequestCount => pendingDiscountRequests.length;

  List<StaffRequest> get staffRequests => List.unmodifiable(_staffRequests);

  int get pendingStaffRequestCount => _staffRequests.length;

  List<StaffRequest> get staffList => List.unmodifiable(_staffList);

  int get staffCount => _staffList.length;

  List<PackageTemplate> get packageTemplates {
    final list = [..._packageTemplates]
      ..sort((a, b) {
        final aNum = int.tryParse(a.name.replaceAll(RegExp(r'\D'), ''));
        final bNum = int.tryParse(b.name.replaceAll(RegExp(r'\D'), ''));
        if (aNum != null && bNum != null) return aNum.compareTo(bNum);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return List.unmodifiable(list);
  }

  PackageTemplate? getPackageTemplateById(String id) {
    for (final template in _packageTemplates) {
      if (template.id == id) return template;
    }
    return null;
  }

  /// Creates or updates a pre-made package (admin only).
  Future<PackageTemplate> savePackageTemplate(PackageTemplate template) async {
    if (_repository != null) {
      return _repository.savePackageTemplate(template);
    }
    if (template.id.isEmpty) {
      final created = PackageTemplate(
        id: 'PT-${(_packageTemplates.length + 1).toString().padLeft(3, '0')}',
        name: template.name,
        items: template.items,
        createdAt: DateTime.now(),
      );
      _packageTemplates.add(created);
      notifyListeners();
      return created;
    }
    final index = _packageTemplates.indexWhere((t) => t.id == template.id);
    if (index != -1) {
      _packageTemplates[index] = template;
    } else {
      _packageTemplates.add(template);
    }
    notifyListeners();
    return template;
  }

  Future<void> deletePackageTemplate(String templateId) async {
    if (_repository != null) {
      await _repository.deletePackageTemplate(templateId);
      return;
    }
    _packageTemplates.removeWhere((t) => t.id == templateId);
    notifyListeners();
  }

  List<AppNotification> get notifications => List.unmodifiable(_notifications);

  List<AppNotification> notificationsFor(AppUser user) {
    return _collapseOverdue(
        _notifications.where((notification) => notification.isVisibleTo(user)),
      ).toList()
      // The newest notice first, no matter how the list was built up.
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  int unreadNotificationCount(AppUser user) {
    return _collapseOverdue(
      _notifications.where((notification) => notification.isVisibleTo(user)),
    ).where((notification) => !notification.isReadBy(user)).length;
  }

  /// Keeps a single copy of each overdue notice.
  ///
  /// The same notice may be written by more than one session - an
  /// administrator and a staff member can both detect the overdue account -
  /// so the list is collapsed to the newest copy of each one. Two notices
  /// that share the same identity (everything before the per-target suffix
  /// of their deterministic ids) are copies of one another.
  List<AppNotification> _collapseOverdue(Iterable<AppNotification> source) {
    final seen = <String>{};
    final result = <AppNotification>[];
    for (final notification in source) {
      if (notification.type == AppNotificationType.customerOverdue) {
        final key =
            '${_overdueNoticeKey(notification)}-'
            '${_dayKey(notification.createdAt)}';
        if (!seen.add(key)) continue;
      }
      result.add(notification);
    }
    return result;
  }

  int get totalActiveCustomers => activeCustomers.length;
  int get totalDelayedCustomers => delayedCustomers.length;
  int get totalCompletedCustomers => completedCustomers.length;

  /// Accounts that have not paid anything yet.
  int get unpaidCount =>
      _customers.where((c) => c.customerStatus == CustomerStatus.unpaid).length;

  /// Accounts that have paid part of the total.
  int get partialCount => _customers
      .where((c) => c.customerStatus == CustomerStatus.partial)
      .length;

  /// Total collected payments across every account, including archived
  /// ones - the money actually earned.
  double get totalSales => _customers.fold(0.0, (sum, c) => sum + c.amountPaid);

  /// What is still owed on accounts that are not archived yet.
  double get receivablesTotal => [
    ...activeCustomers,
    ...delayedCustomers,
    ...paidCustomers,
  ].fold(0.0, (sum, c) => sum + c.remainingBalance);

  double get totalRevenue => [
    ...activeCustomers,
    ...delayedCustomers,
  ].fold(0.0, (sum, c) => sum + c.totalDue);

  /// Accounts whose due date has passed and that still owe a balance.
  int get overdueCount => delayedCustomers.length;

  /// Accounts with a zero remaining balance across every status — active,
  /// paid (awaiting approval), and archived.
  int get fullyPaidCount =>
      _customers.where((c) => c.remainingBalance <= 0).length;

  Future<void> initialize() async {
    if (_repository == null || _subscription != null) return;

    _isLoading = true;
    _error = null;
    _firstLoad = Completer<void>();
    notifyListeners();

    _subscription = _repository.watchCustomers().listen(
      (customers) {
        _customers
          ..clear()
          ..addAll(customers);
        applyBusinessRules();
        unawaited(checkOverdueNotifications());
        _isLoading = false;
        _error = null;
        notifyListeners();
        _completeFirstLoad();
      },
      onError: (Object error, StackTrace stackTrace) {
        _isLoading = false;
        _error = error is CustomerRepositoryException
            ? error.message
            : 'Could not load customers. Please try again.';
        notifyListeners();
        _completeFirstLoad();
      },
      cancelOnError: false,
    );

    _requestSubscription = _repository.watchDiscountRequests().listen(
      (requests) {
        _discountRequests
          ..clear()
          ..addAll(requests);
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {},
      cancelOnError: false,
    );

    _notificationSubscription = _repository
        .watchNotifications(viewAs: _notificationRole)
        .listen(
          (notifications) {
            _notifications
              ..clear()
              ..addAll(notifications);
            notifyListeners();
          },
          onError: (Object error, StackTrace stackTrace) {},
          cancelOnError: false,
        );

    _reminderSubscription = _repository.watchReminderSettings().listen(
      (config) {
        if (config.days.isEmpty) return;
        _reminderConfig = config;
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {},
      cancelOnError: false,
    );

    _staffRequestSubscription = _repository.watchStaffRequests().listen(
      (requests) {
        _staffRequests
          ..clear()
          ..addAll(requests);
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {},
      cancelOnError: false,
    );

    _staffListSubscription = _repository.watchStaffList().listen(
      (staff) {
        _staffList
          ..clear()
          ..addAll(staff);
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {},
      cancelOnError: false,
    );

    _packageTemplateSubscription = _repository.watchPackageTemplates().listen(
      (templates) {
        _packageTemplates
          ..clear()
          ..addAll(templates);
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {},
      cancelOnError: false,
    );

    _paymentRequestSubscription = _repository.watchPaymentRequests().listen(
      (requests) {
        _paymentRequests
          ..clear()
          ..addAll(requests);
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {},
      cancelOnError: false,
    );

    await _firstLoad!.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _isLoading = false;
        _error ??= 'Timed out while loading customers.';
        notifyListeners();
      },
    );
  }

  void _completeFirstLoad() {
    final completer = _firstLoad;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Points the notification stream at the given interface role so the bell
  /// matches what the user is currently viewing.
  void setNotificationRole(AppRole? role) {
    if (_notificationRole == role) return;
    _notificationRole = role;
    _notificationSubscription?.cancel();
    _notificationSubscription = null;
    final repository = _repository;
    if (repository == null) return;
    _notificationSubscription = repository
        .watchNotifications(viewAs: role)
        .listen(
          (notifications) {
            _notifications
              ..clear()
              ..addAll(notifications);
            notifyListeners();
          },
          onError: (Object error, StackTrace stackTrace) {},
          cancelOnError: false,
        );
  }

  Future<void> reload() async {
    if (_repository == null) return;
    await _subscription?.cancel();
    await _requestSubscription?.cancel();
    await _notificationSubscription?.cancel();
    await _staffRequestSubscription?.cancel();
    await _staffListSubscription?.cancel();
    await _packageTemplateSubscription?.cancel();
    await _paymentRequestSubscription?.cancel();
    _subscription = null;
    _requestSubscription = null;
    _notificationSubscription = null;
    _staffRequestSubscription = null;
    _staffListSubscription = null;
    _packageTemplateSubscription = null;
    _paymentRequestSubscription = null;
    _firstLoad = null;
    await initialize();
  }

  Customer? getCustomerById(String id) {
    try {
      return _customers.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  List<Customer> searchActiveCustomers(String query) {
    final base = activeCustomers;
    if (query.isEmpty) return base;
    final q = query.toLowerCase();
    return base
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.contactNumber.contains(q) ||
              c.id.toLowerCase().contains(q),
        )
        .toList();
  }

  List<Customer> searchAllCustomers(String query) {
    final base = allCustomers;
    if (query.isEmpty) return base;
    final q = query.toLowerCase();
    return base
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.address.toLowerCase().contains(q) ||
              c.id.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<Customer> addCustomer(Customer customer) async {
    if (_repository != null) {
      final created = await _repository.createCustomer(customer);
      if (getCustomerById(created.id) == null) {
        _customers.add(created);
        applyBusinessRules();
        notifyListeners();
      }
      await _announceNewCustomer(created);
      return created;
    }

    final created = customer.id.isEmpty
        ? customer.copyWith(id: generateCustomerId())
        : customer;
    _customers.add(created);
    applyBusinessRules();
    _announceNewCustomer(created);
    notifyListeners();
    return created;
  }

  /// Notifies the other role about a newly registered customer (admins hear
  /// about staff creations and vice versa; the creator is not notified).
  Future<void> _announceNewCustomer(Customer created) async {
    final actor = _actorUser;
    final isAdmin = actor?.isAdmin ?? false;
    final audience = isAdmin ? 'staff' : 'admin';
    final roleLabel = isAdmin ? 'Admin' : 'Staff';
    final actorName = (actor?.name ?? '').trim().isEmpty
        ? 'A user'
        : actor!.name.trim();
    final notification = AppNotification(
      id: _nextNotificationId(),
      type: AppNotificationType.customerAdded,
      title: 'New customer added',
      message:
          '$roleLabel $actorName has added a new customer: '
          '${created.name} (${created.id}).',
      audienceRole: audience,
      customerId: created.id,
      createdAt: DateTime.now(),
      createdByUid: actor?.uid ?? 'local-user',
    );
    _notifications.insert(0, notification);
  }

  AppUser? get _actorUser => _actorUserOverride;

  /// Set at login so local-mode stores know who is acting.
  void setActorUser(AppUser? user) => _actorUserOverride = user;
  AppUser? _actorUserOverride;

  Future<void> updateCustomer(Customer updated) async {
    if (_repository != null) {
      await _repository.updateCustomer(updated);
      return;
    }
    final index = _customers.indexWhere((c) => c.id == updated.id);
    if (index != -1) {
      _customers[index] = updated;
      applyBusinessRules();
      notifyListeners();
    }
  }

  /// Full payment history of a customer, newest first.
  ///
  /// In repository mode this streams from the payments subcollection; in
  /// local mode it reflects payments recorded in this session.
  Stream<List<PaymentEntry>> watchPayments(String customerId) {
    final repository = _repository;
    if (repository != null) {
      return repository.watchPayments(customerId);
    }
    return Stream.value(
      (_localPayments[customerId] ?? const <PaymentEntry>[]).toList(),
    );
  }

  Future<void> recordPayment(String customerId, double amount) async {
    if (_repository != null) {
      await _repository.recordPayment(customerId, amount);
      await _republishCustomerViewQuietly(customerId);
      return;
    }
    final index = _customers.indexWhere((c) => c.id == customerId);
    if (index != -1) {
      final customer = _customers[index];
      final updated = customer.copyWith(
        amountPaid: customer.amountPaid + amount,
        lastPaymentDate: DateTime.now(),
        paidAt: customer.paidAt ?? DateTime.now(),
      );
      final balanceAfter = updated.remainingBalance;
      final payments = [...?_localPayments[customerId]];
      payments.insert(
        0,
        PaymentEntry(
          id: 'LP-${payments.length + 1}',
          amountCentavos: (amount * 100).round(),
          balanceAfterCentavos: (balanceAfter * 100).round(),
          recordedAt: DateTime.now(),
        ),
      );
      _localPayments[customerId] = payments;
      // A payment recorded by the administration settles the account for
      // good: it is fully paid and moves straight to the archive.
      _customers[index] = updated.remainingBalance <= 0
          ? updated.copyWith(
              accountStatus: AccountStatus.completed,
              completedAt: DateTime.now(),
            )
          : updated;
      applyBusinessRules();
      notifyListeners();
    }
  }

  Future<void> deleteCustomer(String customerId) async {
    if (_repository != null) {
      await _repository.deleteCustomer(customerId);
      return;
    }
    _customers.removeWhere((c) => c.id == customerId);
    notifyListeners();
  }

  Future<void> restoreToActive(Customer customer) async {
    if (_repository != null) {
      await _repository.restoreToActive(customer);
      return;
    }
    final index = _customers.indexWhere((c) => c.id == customer.id);
    if (index != -1) {
      final now = DateTime.now();
      _customers[index] = customer.copyWith(
        accountStatus: AccountStatus.active,
        dueDate: customer.dueDate.isBefore(now)
            ? now.add(const Duration(days: 30))
            : customer.dueDate,
        paidAt: null,
        completedAt: null,
      );
      notifyListeners();
    }
  }

  Future<void> markAsCompleted(Customer customer) async {
    if (_repository != null) {
      await _repository.markAsCompleted(customer);
      return;
    }
    final index = _customers.indexWhere((c) => c.id == customer.id);
    if (index != -1) {
      _customers[index] = customer.copyWith(
        accountStatus: AccountStatus.completed,
        completedAt: DateTime.now(),
        paidAt: customer.paidAt ?? DateTime.now(),
      );
      notifyListeners();
    }
  }

  Future<int> importCustomers(List<Customer> customers) async {
    if (_repository != null) {
      return _repository.importCustomers(customers);
    }
    var imported = 0;
    for (final customer in customers) {
      if (customer.id.isEmpty || getCustomerById(customer.id) != null) {
        continue;
      }
      _customers.add(customer);
      imported += 1;
    }
    if (imported > 0) {
      applyBusinessRules();
      notifyListeners();
    }
    return imported;
  }

  Future<void> requestDiscount(
    String customerId,
    double amount,
    String reason,
  ) async {
    if (_repository != null) {
      await _repository.requestDiscount(customerId, amount, reason);
      return;
    }
    final amountCentavos = (amount * 100).round();
    final trimmedReason = reason.trim();
    if (amountCentavos <= 0) {
      throw const CustomerRepositoryException(
        'Discount must be greater than zero.',
      );
    }
    if (trimmedReason.isEmpty) {
      throw const CustomerRepositoryException(
        'Please provide a reason for the discount request.',
      );
    }
    final index = _customers.indexWhere((c) => c.id == customerId);
    if (index == -1) {
      throw const CustomerRepositoryException('Customer not found.');
    }
    final customer = _customers[index];
    if (customer.hasPendingDiscountRequest) {
      throw const CustomerRepositoryException(
        'A discount request is already pending for this account.',
      );
    }
    if (customer.remainingBalanceCentavos <= 0) {
      throw const CustomerRepositoryException(
        'This account is already fully paid.',
      );
    }
    if (amountCentavos > customer.remainingBalanceCentavos) {
      throw const CustomerRepositoryException(
        'Discount exceeds the remaining balance.',
      );
    }

    final request = DiscountRequest(
      id: _nextDiscountRequestId(),
      customerId: customerId,
      customerName: customer.name,
      amountCentavos: amountCentavos,
      reason: trimmedReason,
      requestedByUid: 'local-user',
      requestedAt: DateTime.now(),
    );
    _discountRequests.insert(0, request);
    _customers[index] = customer.copyWith(pendingDiscountRequestId: request.id);
    _notifications.insert(
      0,
      AppNotification(
        id: _nextNotificationId(),
        type: AppNotificationType.discountRequested,
        title: 'New discount request',
        message:
            '${customer.name} ($customerId) requested a formatPeso(amount) discount.',
        audienceRole: 'admin',
        customerId: customerId,
        requestId: request.id,
        createdAt: DateTime.now(),
        createdByUid: 'local-user',
      ),
    );
    notifyListeners();
  }

  Future<void> approveDiscountRequest(String requestId, {String? note}) async {
    if (_repository != null) {
      await _repository.approveDiscountRequest(requestId, note: note);
      DiscountRequest? reviewed;
      for (final r in _discountRequests) {
        if (r.id == requestId) {
          reviewed = r;
          break;
        }
      }
      await _republishCustomerViewQuietly(reviewed?.customerId ?? '');
      return;
    }
    final requestIndex = _discountRequests.indexWhere(
      (request) => request.id == requestId,
    );
    if (requestIndex == -1) {
      throw const CustomerRepositoryException('Discount request not found.');
    }
    final request = _discountRequests[requestIndex];
    if (!request.isPending) {
      throw const CustomerRepositoryException(
        'This request has already been reviewed.',
      );
    }
    final customerIndex = _customers.indexWhere(
      (customer) => customer.id == request.customerId,
    );
    if (customerIndex == -1) {
      throw const CustomerRepositoryException('Customer not found.');
    }
    final customer = _customers[customerIndex];
    if (request.amountCentavos > customer.remainingBalanceCentavos) {
      throw const CustomerRepositoryException(
        'The requested discount now exceeds the remaining balance. Reject it instead.',
      );
    }

    final newDiscount =
        customer.approvedDiscountCentavos + request.amountCentavos;
    final newTotalDue = (customer.totalPackageCostCentavos - newDiscount).clamp(
      0,
      customer.totalPackageCostCentavos,
    );
    final completed = newTotalDue - customer.amountPaidCentavos <= 0;
    _discountRequests[requestIndex] = request.copyWith(
      status: DiscountRequestStatus.approved,
      reviewedAt: DateTime.now(),
      reviewNote: note ?? '',
    );
    _customers[customerIndex] = customer.copyWith(
      approvedDiscount: newDiscount / 100.0,
      pendingDiscountRequestId: null,
      accountStatus: completed
          ? AccountStatus.completed
          : customer.accountStatus,
    );
    _notifications.insert(
      0,
      AppNotification(
        id: _nextNotificationId(),
        type: AppNotificationType.discountApproved,
        title: 'Discount approved',
        message:
            'Your ${formatPeso(request.amount)} discount request for ${customer.name} (${customer.id}) was approved.',
        recipientUid: request.requestedByUid,
        customerId: customer.id,
        requestId: request.id,
        createdAt: DateTime.now(),
        createdByUid: 'local-user',
      ),
    );
    applyBusinessRules();
    notifyListeners();
  }

  Future<void> rejectDiscountRequest(String requestId, {String? note}) async {
    if (_repository != null) {
      await _repository.rejectDiscountRequest(requestId, note: note);
      return;
    }
    final requestIndex = _discountRequests.indexWhere(
      (request) => request.id == requestId,
    );
    if (requestIndex == -1) {
      throw const CustomerRepositoryException('Discount request not found.');
    }
    final request = _discountRequests[requestIndex];
    if (!request.isPending) {
      throw const CustomerRepositoryException(
        'This request has already been reviewed.',
      );
    }
    final customerIndex = _customers.indexWhere(
      (customer) => customer.id == request.customerId,
    );
    if (customerIndex == -1) {
      throw const CustomerRepositoryException('Customer not found.');
    }
    final customer = _customers[customerIndex];
    _discountRequests[requestIndex] = request.copyWith(
      status: DiscountRequestStatus.rejected,
      reviewedAt: DateTime.now(),
      reviewNote: note ?? '',
    );
    _customers[customerIndex] = customer.copyWith(
      pendingDiscountRequestId: null,
    );
    _notifications.insert(
      0,
      AppNotification(
        id: _nextNotificationId(),
        type: AppNotificationType.discountRejected,
        title: 'Discount request rejected',
        message:
            'Your ${formatPeso(request.amount)} discount request for ${customer.name} (${customer.id}) was rejected.',
        recipientUid: request.requestedByUid,
        customerId: customer.id,
        requestId: request.id,
        createdAt: DateTime.now(),
        createdByUid: 'local-user',
      ),
    );
    notifyListeners();
  }

  Future<void> markNotificationRead(String notificationId, String uid) async {
    if (_repository != null) {
      await _repository.markNotificationRead(notificationId);
      return;
    }
    final index = _notifications.indexWhere(
      (notification) => notification.id == notificationId,
    );
    if (index == -1) return;
    final notification = _notifications[index];
    if (notification.readBy.contains(uid)) return;
    _notifications[index] = notification.copyWith(
      readBy: [...notification.readBy, uid],
    );
    notifyListeners();
  }

  Future<void> markNotificationUnread(String notificationId, String uid) async {
    if (_repository != null) {
      await _repository.markNotificationUnread(notificationId);
      return;
    }
    final index = _notifications.indexWhere(
      (notification) => notification.id == notificationId,
    );
    if (index == -1) return;
    final notification = _notifications[index];
    if (!notification.readBy.contains(uid)) return;
    _notifications[index] = notification.copyWith(
      readBy: notification.readBy.where((id) => id != uid).toList(),
    );
    notifyListeners();
  }

  Future<void> deleteNotification(String notificationId) async {
    if (_repository != null) {
      await _repository.deleteNotification(notificationId);
      return;
    }
    _notifications.removeWhere((n) => n.id == notificationId);
    notifyListeners();
  }

  /// Deletes every notification the given user can see: their own
  /// recipient copies and the audience copies of their role.
  Future<void> deleteAllNotifications(AppUser user) async {
    final visible = notificationsFor(user);
    final repository = _repository;
    if (repository != null) {
      for (final notification in visible) {
        try {
          await repository.deleteNotification(notification.id);
        } catch (error) {
          debugPrint('Deleting notification ${notification.id} failed: $error');
        }
      }
      return;
    }
    final ids = visible.map((n) => n.id).toSet();
    _notifications.removeWhere((n) => ids.contains(n.id));
    notifyListeners();
  }

  List<PaymentRequest> get paymentRequests =>
      List.unmodifiable(_paymentRequests);

  List<PaymentRequest> get pendingPaymentRequests =>
      _paymentRequests.where((request) => request.isPending).toList();

  /// Staff submits a payment for admin approval. Admins record payments
  /// immediately instead.
  Future<void> requestPayment(
    String customerId,
    double amount, {
    String? note,
  }) async {
    if (_repository != null) {
      await _repository.requestPayment(customerId, amount, note: note);
      return;
    }
    final customer = getCustomerById(customerId);
    if (customer == null) {
      throw const CustomerRepositoryException('Customer not found.');
    }
    if (amount <= 0) {
      throw const CustomerRepositoryException(
        'Payment must be greater than zero.',
      );
    }
    if (amount > customer.remainingBalance) {
      throw const CustomerRepositoryException(
        'Payment exceeds the remaining balance.',
      );
    }
    final kind = amount >= customer.remainingBalance ? 'full' : 'partial';
    _paymentRequests.insert(
      0,
      PaymentRequest(
        id: 'PR-${_paymentRequests.length + 1}',
        customerId: customerId,
        customerName: customer.name,
        amountCentavos: (amount * 100).round(),
        kind: kind,
        note: note ?? '',
        requestedByUid: 'local-user',
        requestedAt: DateTime.now(),
      ),
    );
    _notifications.insert(
      0,
      AppNotification(
        id: _nextNotificationId(),
        type: AppNotificationType.paymentRequested,
        title: 'New payment request',
        message:
            '${customer.name} ($customerId): a ${kind == 'full' ? 'full' : 'partial'} '
            'payment of ₱${amount.toStringAsFixed(2)} is awaiting your approval.',
        audienceRole: 'admin',
        customerId: customerId,
        createdAt: DateTime.now(),
        createdByUid: 'local-user',
      ),
    );
    notifyListeners();
  }

  Future<void> approvePaymentRequest(String requestId) async {
    if (_repository != null) {
      await _repository.approvePaymentRequest(requestId);
      return;
    }
    final index = _paymentRequests.indexWhere((r) => r.id == requestId);
    if (index == -1) {
      throw const CustomerRepositoryException('Payment request not found.');
    }
    final request = _paymentRequests[index];
    if (!request.isPending) {
      throw const CustomerRepositoryException(
        'This payment request has already been reviewed.',
      );
    }
    final customer = getCustomerById(request.customerId);
    if (customer == null) {
      throw const CustomerRepositoryException('Customer not found.');
    }
    if (request.amountCentavos / 100 > customer.remainingBalance) {
      throw const CustomerRepositoryException(
        'The requested payment now exceeds the remaining balance. '
        'Reject it instead.',
      );
    }
    _paymentRequests[index] = request.copyWith(
      status: PaymentRequestStatus.approved,
      reviewedByEmail: 'admin',
      reviewedAt: DateTime.now(),
    );
    await recordPayment(customer.id, request.amount);
    _notifications.insert(
      0,
      AppNotification(
        id: _nextNotificationId(),
        type: AppNotificationType.paymentApproved,
        title: 'Payment approved',
        message:
            'Your ${request.kind == 'full' ? 'full' : 'partial'} payment of '
            '₱${request.amount.toStringAsFixed(2)} for ${customer.name} '
            '(${customer.id}) was approved.',
        recipientUid: request.requestedByUid,
        customerId: customer.id,
        createdAt: DateTime.now(),
        createdByUid: 'admin',
      ),
    );
    notifyListeners();
  }

  Future<void> rejectPaymentRequest(String requestId) async {
    if (_repository != null) {
      await _repository.rejectPaymentRequest(requestId);
      return;
    }
    final index = _paymentRequests.indexWhere((r) => r.id == requestId);
    if (index == -1) {
      throw const CustomerRepositoryException('Payment request not found.');
    }
    final request = _paymentRequests[index];
    if (!request.isPending) {
      throw const CustomerRepositoryException(
        'This payment request has already been reviewed.',
      );
    }
    _paymentRequests[index] = request.copyWith(
      status: PaymentRequestStatus.rejected,
      reviewedByEmail: 'admin',
      reviewedAt: DateTime.now(),
    );
    _notifications.insert(
      0,
      AppNotification(
        id: _nextNotificationId(),
        type: AppNotificationType.paymentRejected,
        title: 'Payment request rejected',
        message:
            'Your ${request.kind == 'full' ? 'full' : 'partial'} payment of '
            '₱${request.amount.toStringAsFixed(2)} for '
            '${request.customerName} (${request.customerId}) was rejected.',
        recipientUid: request.requestedByUid,
        customerId: request.customerId,
        createdAt: DateTime.now(),
        createdByUid: 'admin',
      ),
    );
    notifyListeners();
  }

  /// Admin correction: edit a recorded payment's amount.
  Future<void> updatePayment(
    String customerId,
    String paymentId,
    double newAmount,
  ) async {
    if (_repository != null) {
      await _repository.updatePayment(customerId, paymentId, newAmount);
      return;
    }
    if (newAmount <= 0) {
      throw const CustomerRepositoryException(
        'Payment must be greater than zero.',
      );
    }
    final payments = [...?_localPayments[customerId]];
    final index = payments.indexWhere((p) => p.id == paymentId);
    if (index == -1) {
      throw const CustomerRepositoryException('Payment not found.');
    }
    payments[index] = PaymentEntry(
      id: payments[index].id,
      amountCentavos: (newAmount * 100).round(),
      balanceAfterCentavos: 0,
      recordedAt: payments[index].recordedAt,
      note: payments[index].note,
      recordedByEmail: payments[index].recordedByEmail,
    );
    var running = 0.0;
    for (var i = payments.length - 1; i >= 0; i--) {
      running += payments[i].amount;
      payments[i] = PaymentEntry(
        id: payments[i].id,
        amountCentavos: payments[i].amountCentavos,
        balanceAfterCentavos: (running * 100).round(),
        recordedAt: payments[i].recordedAt,
        note: payments[i].note,
        recordedByEmail: payments[i].recordedByEmail,
      );
    }
    _localPayments[customerId] = payments;
    await _recalculateCustomerFromPayments(customerId);
  }

  /// Admin correction: delete a recorded payment.
  Future<void> deletePayment(String customerId, String paymentId) async {
    if (_repository != null) {
      await _repository.deletePayment(customerId, paymentId);
      return;
    }
    final payments = [...?_localPayments[customerId]]
      ..removeWhere((p) => p.id == paymentId);
    var running = 0.0;
    for (var i = payments.length - 1; i >= 0; i--) {
      running += payments[i].amount;
      payments[i] = PaymentEntry(
        id: payments[i].id,
        amountCentavos: payments[i].amountCentavos,
        balanceAfterCentavos: (running * 100).round(),
        recordedAt: payments[i].recordedAt,
        note: payments[i].note,
        recordedByEmail: payments[i].recordedByEmail,
      );
    }
    _localPayments[customerId] = payments;
    await _recalculateCustomerFromPayments(customerId);
  }

  Future<void> _recalculateCustomerFromPayments(String customerId) async {
    final index = _customers.indexWhere((c) => c.id == customerId);
    if (index == -1) return;
    final customer = _customers[index];
    final totalPaid = (_localPayments[customerId] ?? const <PaymentEntry>[])
        .fold(0.0, (sum, p) => sum + p.amount);
    final updated = customer.copyWith(amountPaid: totalPaid);
    _customers[index] = updated.remainingBalance <= 0
        ? updated.copyWith(
            accountStatus: AccountStatus.completed,
            paidAt: customer.paidAt ?? DateTime.now(),
            completedAt: DateTime.now(),
          )
        : updated.copyWith(
            accountStatus:
                customer.accountStatus == AccountStatus.paid ||
                    customer.accountStatus == AccountStatus.completed
                ? AccountStatus.active
                : customer.accountStatus,
            paidAt: null,
            completedAt: null,
          );
    notifyListeners();
  }

  /// Publishes (or refreshes) the public, view-only receipt page that the
  /// customer's QR code links to.
  Future<void> publishCustomerView(String customerId) async {
    if (_repository == null) return;
    await _repository.publishCustomerView(customerId);
  }

  Future<void> _republishCustomerViewQuietly(String customerId) async {
    if (customerId.isEmpty) return;
    try {
      await publishCustomerView(customerId);
    } catch (_) {
      // The receipt page stays stale until the QR is shown again; payments
      // must not fail because of this.
    }
  }

  /// Test hook: injects a notification into the local (repository-less)
  /// store so widget tests can exercise notification screens.
  @visibleForTesting
  void insertNotification(AppNotification notification) {
    _notifications.insert(0, notification);
    notifyListeners();
  }

  String _nextDiscountRequestId() {
    var next = _discountRequests.length + 1;
    while (_discountRequests.any(
      (request) => request.id == 'DR-${next.toString().padLeft(4, '0')}',
    )) {
      next += 1;
    }
    return 'DR-${next.toString().padLeft(4, '0')}';
  }

  String _nextNotificationId() {
    var next = _notifications.length + 1;
    while (_notifications.any(
      (notification) =>
          notification.id == 'NT-${next.toString().padLeft(4, '0')}',
    )) {
      next += 1;
    }
    return 'NT-${next.toString().padLeft(4, '0')}';
  }

  /// Announces overdue accounts to the admin and to every staff member:
  /// one notice at the actual due date, then one reminder per configured
  /// day-mark from the admin's reminder schedule.
  ///
  /// Every notice has a deterministic, once-ever id, so nothing is ever
  /// announced twice. Reminders fire on the exact day an account reaches
  /// the mark, so two identical notices never arrive at once.
  Future<void> checkOverdueNotifications() async {
    final repository = _repository;
    if (repository == null) return;
    final now = DateTime.now();
    for (final customer in _customers) {
      if (!customer.isPastDue) continue;
      final days = customer.daysPastDue;

      // The notice at the actual due date, once ever.
      await _announceOverdue(
        repository,
        customer,
        now,
        idBase: 'overdue-${customer.id}',
        message:
            'Account past due: ${customer.name} (${customer.id}) is now '
            'overdue.',
      );

      // One reminder per active day-mark, on the exact day it is reached.
      for (final mark in _reminderConfig.activeDays) {
        if (days != mark) continue;
        await _announceOverdue(
          repository,
          customer,
          now,
          idBase: 'reminder-${customer.id}-d$mark',
          message:
              'Reminder (day $mark): ${customer.name} (${customer.id}) is '
              '$days day(s) past due.',
        );
      }
    }
  }

  /// The admin's overdue reminder schedule, shared by every session.
  OverdueReminderConfig get reminderConfig => _reminderConfig;

  /// Saves the reminder schedule (administrator only).
  Future<void> saveReminderConfig(OverdueReminderConfig config) async {
    if (!(_actorUser?.isAdmin ?? false)) return;
    final repository = _repository;
    if (repository == null) {
      // Local mode: keep the schedule for this session only.
      _reminderConfig = config;
      notifyListeners();
      return;
    }
    try {
      await repository.saveReminderSettings(config);
      _reminderConfig = config;
      notifyListeners();
    } catch (error) {
      debugPrint('Saving the reminder schedule failed: $error');
      rethrow;
    }
  }

  /// The last problem hit while writing an overdue announcement. It is kept
  /// for diagnostics so a permissions problem is never silently swallowed.
  String? lastOverdueError;

  /// The notice ids this session has already confirmed as delivered, so a
  /// repeated check does not re-read the database for them.
  final Set<String> _overdueDeliveredIds = {};

  /// The identity of an overdue notice: everything before the per-target
  /// suffix of its deterministic id.
  String _overdueNoticeKey(AppNotification notification) {
    final id = notification.id;
    final cut = id.lastIndexOf('-');
    return cut == -1 ? id : id.substring(0, cut);
  }

  String _dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  /// Delivers one overdue notice or reminder to the admin and to every
  /// staff member.
  ///
  /// Returns whether every copy made it to the database, so a failed write
  /// is retried on the next check.
  Future<bool> _announceOverdue(
    CustomerRepository repository,
    Customer customer,
    DateTime now, {
    required String idBase,
    required String message,
  }) async {
    var delivered = true;

    // The admin copy. Only an administrator session writes it, so the
    // notice is never duplicated by several sessions.
    if (_actorUser?.isAdmin ?? false) {
      final written = await _writeOverdue(
        repository,
        message: message,
        customerId: customer.id,
        audienceRole: 'admin',
        now: now,
        notificationId: '$idBase-admin',
        target: 'admin',
      );
      delivered = delivered && written;
    }

    // One copy per staff member, delivered directly so every staff session
    // can always read its own notification.
    final staff = await _resolveStaff(repository);
    for (final member in staff) {
      final written = await _writeOverdue(
        repository,
        message: message,
        customerId: customer.id,
        recipientUid: member.uid,
        now: now,
        notificationId: '$idBase-${member.uid}',
        target: member.uid,
      );
      delivered = delivered && written;
    }

    return delivered;
  }

  /// The staff accounts this session delivers overdue notices to.
  ///
  /// An administrator session already follows the live staff list, so it
  /// notifies everybody. A staff session only knows itself and notifies its
  /// own account; the administrator session covers the rest.
  Future<List<StaffRequest>> _resolveStaff(
    CustomerRepository repository,
  ) async {
    if (_actorUser?.isAdmin ?? false) {
      if (staffList.isNotEmpty) return staffList;
      try {
        return await repository.fetchApprovedStaff();
      } catch (error) {
        lastOverdueError = error.toString();
        debugPrint('Resolving staff for overdue alerts failed: $error');
        return const <StaffRequest>[];
      }
    }

    final actor = _actorUser;
    if (actor == null || actor.isAdmin) return const <StaffRequest>[];
    return [
      StaffRequest(
        uid: actor.uid,
        name: actor.name,
        email: actor.email,
        requestedAt: DateTime.now(),
      ),
    ];
  }

  /// Writes one overdue notice or reminder and returns whether it made it
  /// to the shared database. A failed write is retried once and reported.
  Future<bool> _writeOverdue(
    CustomerRepository repository, {
    required String message,
    required String customerId,
    required DateTime now,
    required String notificationId,
    required String target,
    String? audienceRole,
    String? recipientUid,
  }) async {
    if (_overdueDeliveredIds.contains(notificationId)) return true;

    // Another session may already have delivered this notice.
    if (await repository.notificationExists(notificationId)) {
      _overdueDeliveredIds.add(notificationId);
      return true;
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await repository.createNotification(
          type: AppNotificationType.customerOverdue,
          title: 'Account past due',
          message: message,
          customerId: customerId,
          audienceRole: audienceRole,
          recipientUid: recipientUid,
          notificationId: notificationId,
        );
        // The copy is only remembered locally once the database accepted
        // it, so a failed write is retried on the next check.
        _notifications.insert(
          0,
          AppNotification(
            id: notificationId,
            type: AppNotificationType.customerOverdue,
            title: 'Account past due',
            message: message,
            audienceRole: audienceRole,
            recipientUid: recipientUid,
            customerId: customerId,
            createdAt: now,
            createdByUid: 'system',
          ),
        );
        _overdueDeliveredIds.add(notificationId);
        return true;
      } catch (error) {
        lastOverdueError = error.toString();
        debugPrint('Overdue notification write failed: $error');
        // Another session may have delivered the same notice in the
        // meantime, in which case the notice is already delivered.
        if (await repository.notificationExists(notificationId)) {
          _overdueDeliveredIds.add(notificationId);
          return true;
        }
      }
    }
    return false;
  }

  void applyBusinessRules() {
    for (int i = 0; i < _customers.length; i++) {
      final c = _customers[i];

      // An account that passed its due date and still owes a balance counts
      // as delayed, no matter how recently the due date was.
      if (c.accountStatus == AccountStatus.active &&
          c.remainingBalance > 0 &&
          c.dueDate.isBefore(DateTime.now())) {
        _customers[i] = c.copyWith(accountStatus: AccountStatus.delayed);
      }
    }
  }

  String generateCustomerId() {
    var highest = 0;
    for (final customer in _customers) {
      final match = RegExp(r'(\d+)$').firstMatch(customer.id);
      final value = int.tryParse(match?.group(1) ?? '');
      if (value != null && value > highest) highest = value;
    }
    return 'CUS-${(highest + 1).toString().padLeft(4, '0')}';
  }

  List<Map<String, dynamic>> toJson() {
    return _customers.map((customer) => customer.toJson()).toList();
  }

  void loadFromJson(Iterable<dynamic> data) {
    final customers = data
        .map(
          (item) => Customer.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    _customers
      ..clear()
      ..addAll(customers);
    notifyListeners();
  }

  Future<void> approveStaff(String uid) async {
    if (_repository != null) {
      await _repository.approveStaff(uid);
      return;
    }
    _staffRequests.removeWhere((request) => request.uid == uid);
    notifyListeners();
  }

  Future<void> rejectStaff(String uid) async {
    if (_repository != null) {
      await _repository.rejectStaff(uid);
      return;
    }
    _staffRequests.removeWhere((request) => request.uid == uid);
    notifyListeners();
  }

  /// Deactivates (or reactivates) a staff account. A deactivated staff
  /// member is signed out on their next app start and loses data access
  /// immediately through the security rules. Administrator only.
  Future<void> setStaffActive(String uid, bool active) async {
    final repository = _repository;
    if (repository == null) {
      final index = _staffList.indexWhere((s) => s.uid == uid);
      if (index != -1) {
        _staffList[index] = _staffList[index].copyWith(active: active);
        notifyListeners();
      }
      return;
    }
    try {
      await repository.setStaffActive(uid, active);
      final index = _staffList.indexWhere((s) => s.uid == uid);
      if (index != -1) {
        _staffList[index] = _staffList[index].copyWith(active: active);
        notifyListeners();
      }
    } catch (error) {
      debugPrint('Setting the staff account active state failed: $error');
      rethrow;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _requestSubscription?.cancel();
    _notificationSubscription?.cancel();
    _staffRequestSubscription?.cancel();
    _staffListSubscription?.cancel();
    _packageTemplateSubscription?.cancel();
    _paymentRequestSubscription?.cancel();
    _reminderSubscription?.cancel();
    super.dispose();
  }
}
