import 'package:cloud_firestore/cloud_firestore.dart';

enum TaskPriority { tinggi, sedang, rendah }

enum TaskStatus { belum, proses, selesai }

class TaskChecklistItem {
  final String id;
  final String title;
  final bool isDone;

  const TaskChecklistItem({
    required this.id,
    required this.title,
    this.isDone = false,
  });

  TaskChecklistItem copyWith({String? title, bool? isDone}) {
    return TaskChecklistItem(
      id: id,
      title: title ?? this.title,
      isDone: isDone ?? this.isDone,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'isDone': isDone,
      };

  factory TaskChecklistItem.fromMap(Map<String, dynamic> map) {
    return TaskChecklistItem(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      isDone: map['isDone'] == true,
    );
  }
}

class TaskModel {
  final String id;
  final String title;
  final String subject;
  final DateTime deadline;
  final TaskPriority priority;
  final String description;
  final String notes;
  final List<TaskChecklistItem> checklist;
  final TaskStatus status;
  final DateTime? completedAt;

  const TaskModel({
    required this.id,
    required this.title,
    required this.subject,
    required this.deadline,
    this.priority = TaskPriority.sedang,
    this.status = TaskStatus.belum,
    this.description = '',
    this.notes = '',
    this.checklist = const [],
    this.completedAt,
  });

  bool get isCompleted => status == TaskStatus.selesai;

  int get completedChecklistCount =>
      checklist.where((item) => item.isDone).length;

  int get totalChecklistCount => checklist.length;

  double get progress => checklist.isEmpty
      ? 0
      : completedChecklistCount / totalChecklistCount;

  Map<String, dynamic> toMap() => {
        'title': title,
        'subject': subject,
        'deadline': deadline.toIso8601String(),
        'priority': priority.name,
        'status': status.name,
        'description': description,
        'notes': notes,
        'checklist': checklist.map((item) => item.toMap()).toList(),
        'completedAt': completedAt?.toIso8601String(),
      };

  TaskModel copyWith({
    String? title,
    String? subject,
    DateTime? deadline,
    TaskPriority? priority,
    TaskStatus? status,
    String? description,
    String? notes,
    List<TaskChecklistItem>? checklist,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    return TaskModel(
      id: id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      deadline: deadline ?? this.deadline,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      checklist: checklist ?? this.checklist,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  factory TaskModel.fromFirestore(String docId, Map<String, dynamic> data) {
    final rawChecklist = data['checklist'];
    final checklist = rawChecklist is List
        ? rawChecklist
            .whereType<Map>()
            .map((item) => TaskChecklistItem.fromMap(
                  Map<String, dynamic>.from(item),
                ))
            .toList(growable: false)
        : <TaskChecklistItem>[];

    final parsedDeadline = _parseDate(data['deadline']) ?? DateTime.now();

    return TaskModel(
      id: docId,
      title: data['title']?.toString() ?? '',
      subject: data['subject']?.toString() ?? '',
      deadline: parsedDeadline,
      priority: TaskPriority.values.firstWhere(
        (value) => value.name == data['priority'],
        orElse: () => TaskPriority.sedang,
      ),
      status: TaskStatus.values.firstWhere(
        (value) => value.name == data['status'],
        orElse: () => TaskStatus.belum,
      ),
      description: data['description']?.toString() ?? '',
      notes: data['notes']?.toString() ?? '',
      checklist: checklist,
      completedAt: _parseDate(data['completedAt']),
    );
  }
}
