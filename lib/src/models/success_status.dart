part of 'models.dart';

/// The result of an operation that only reports whether it succeeded.
///
/// A failed operation throws instead, so [success] is `true` in practice.
final class SuccessStatus {
  final bool success;

  SuccessStatus({required this.success});

  factory SuccessStatus.fromJson(Map<String, dynamic> json) =>
      SuccessStatus(success: json['success'] as bool);

  Map<String, dynamic> toJson() => {'success': success};

  @override
  int get hashCode => success.hashCode;

  @override
  bool operator ==(Object other) =>
      other is SuccessStatus && other.success == success;
}
