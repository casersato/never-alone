import '../../../core/models/enums.dart';
import '../../../core/utils/json_utils.dart';

/// Операция начисления очков (заявка).
class PointRequest {
  const PointRequest({
    required this.id,
    required this.memberId,
    required this.memberNickname,
    required this.memberGameId,
    required this.points,
    required this.earnedOn,
    required this.comment,
    required this.isCorrection,
    required this.correctsId,
    required this.status,
    required this.submittedBy,
    required this.submittedByName,
    required this.submittedAt,
    required this.reviewedByName,
    required this.reviewedAt,
    required this.reviewComment,
  });

  factory PointRequest.fromJson(Map<String, dynamic> j) => PointRequest(
        id: asString(j['id']),
        memberId: asString(j['member_id']),
        memberNickname: asString(j['member_nickname'] ?? j['nickname'], '—'),
        memberGameId: asString(j['member_game_id'] ?? j['game_id']),
        points: asInt(j['points']),
        earnedOn: asDate(j['earned_on']),
        comment: asStringOrNull(j['comment']),
        isCorrection: j['kind'] == 'correction',
        correctsId: asStringOrNull(j['corrects_id']),
        status: RequestStatus.parse(j['status']),
        submittedBy: asString(j['submitted_by']),
        submittedByName: asString(j['submitted_by_name'], '—'),
        submittedAt: asTimestamp(j['submitted_at']),
        reviewedByName: asStringOrNull(j['reviewed_by_name']),
        reviewedAt: asTimestamp(j['reviewed_at']),
        reviewComment: asStringOrNull(j['review_comment']),
      );

  final String id;
  final String memberId;
  final String memberNickname;
  final String memberGameId;
  final int points;
  final DateTime? earnedOn;
  final String? comment;
  final bool isCorrection;
  final String? correctsId;
  final RequestStatus status;
  final String submittedBy;
  final String submittedByName;
  final DateTime? submittedAt;
  final String? reviewedByName;
  final DateTime? reviewedAt;
  final String? reviewComment;

  bool get isPending => status == RequestStatus.pending;
}
