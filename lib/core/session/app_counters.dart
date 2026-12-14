import 'package:flutter/foundation.dart';

import '../utils/json_utils.dart';

/// Счётчики для значков: заявки, итоги, награды, доступ, уведомления.
class AppCounters extends ChangeNotifier {
  int pendingRequests = 0;
  int pendingReviews = 0;
  int rewardsToIssue = 0;
  int accessRequests = 0;
  int unreadNotifications = 0;

  void updateFromDashboard(Map<String, dynamic> d) {
    pendingRequests = asInt(d['pending_requests']);
    pendingReviews = asInt(d['pending_reviews']);
    rewardsToIssue = asInt(d['rewards_to_issue']);
    accessRequests = asInt(d['access_requests']);
    unreadNotifications = asInt(d['unread_notifications']);
    notifyListeners();
  }

  void setUnread(int value) {
    if (unreadNotifications == value) return;
    unreadNotifications = value;
    notifyListeners();
  }

  void incrementUnread() {
    unreadNotifications++;
    notifyListeners();
  }

  void reset() {
    pendingRequests = 0;
    pendingReviews = 0;
    rewardsToIssue = 0;
    accessRequests = 0;
    unreadNotifications = 0;
    notifyListeners();
  }
}
