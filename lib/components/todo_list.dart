import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

// ================================
// TODO LIST PAGE
// ================================
class TodoListPage extends StatefulWidget {
  const TodoListPage({super.key});

  @override
  State<TodoListPage> createState() => _TodoListPageState();
}

class _TodoListPageState extends State<TodoListPage> {
  late final String _uid;
  late final DatabaseReference _rootRef;
  late final String _todayKey;

  // Delete mode selections per slot
  final Map<_Slot, bool> _deleteMode = {
    _Slot.morning: false,
    _Slot.afternoon: false,
    _Slot.evening: false
  };
  final Map<_Slot, Set<String>> _selectedForDelete = {
    _Slot.morning: <String>{},
    _Slot.afternoon: <String>{},
    _Slot.evening: <String>{},
  };

  Timer? _missedTimer;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      // Page assumes auth gate, but guard anyway.
      throw StateError('No authenticated user for TodoListPage');
    }
    _uid = user.uid;
    _rootRef = FirebaseDatabase.instance.ref('todos/$_uid');
    _todayKey = _yyyyMmDd(DateTime.now());

    // Periodically enforce "missed" status while the page is open
    _missedTimer =
        Timer.periodic(const Duration(minutes: 1), (_) => _updateMissedStatuses());
    // Also do an initial pass
    _updateMissedStatuses();
  }

  @override
  void dispose() {
    _missedTimer?.cancel();
    super.dispose();
  }

  // ================================
  // Time helpers / slot logic
  // ================================
  String _yyyyMmDd(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  /// Slot boundaries (local time)
  /// Morning: 05:00–11:59, Afternoon: 12:00–17:59, Evening: 18:00–23:59
  int get _currentSlotIndex {
    final now = DateTime.now();
    final hm = now.hour * 60 + now.minute;
    if (hm < 5 * 60) return 0; // before 5am, treat as morning window upcoming
    if (hm < 12 * 60) return 0; // Morning 05:00–11:59
    if (hm < 18 * 60) return 1; // Afternoon 12:00–17:59
    return 2; // Evening 18:00–23:59
  }

  // ================================
  // Data paths
  // ================================
  DatabaseReference _daySlotRef(_Slot slot) =>
      _rootRef.child('$_todayKey/${slot.name}');

  // ================================
  // Mutations
  // ================================
  Future<void> _addTask(String name, _Slot slot) async {
    final ref = _daySlotRef(slot).push();
    await ref.set({
      'id': ref.key,
      'name': name.trim(),
      'slot': slot.name,
      'status': 'undone', // undone | done | missed
      'createdAt': ServerValue.timestamp,
    });
  }

  Future<void> _setTaskStatus(_Slot slot, String id, String status) async {
    await _daySlotRef(slot).child(id).update({'status': status});
  }

  Future<void> _deleteTasks(_Slot slot, Set<String> ids) async {
    final updates = <String, dynamic>{};
    for (final id in ids) {
      updates['$id'] = null;
    }
    await _daySlotRef(slot).update(updates);
  }

  Future<void> _resetStatusesToUndone(_Slot slot, Iterable<String> ids) async {
    final updates = <String, dynamic>{};
    for (final id in ids) {
      updates['$id/status'] = 'undone';
    }
    await _daySlotRef(slot).update(updates);
  }

  /// Enforce "missed" for any undone tasks in slots **before** the current slot.
  Future<void> _updateMissedStatuses() async {
    final current = _currentSlotIndex;
    for (final slot in _Slot.values) {
      if (slot.index < current) {
        final snap = await _daySlotRef(slot).get();
        if (snap.exists && snap.value is Map) {
          final map = Map<String, dynamic>.from(snap.value as Map);
          final updates = <String, dynamic>{};
          map.forEach((key, value) {
            final task = Map<String, dynamic>.from(value as Map);
            final status = (task['status'] ?? 'undone') as String;
            if (status == 'undone') {
              updates['$key/status'] = 'missed';
            }
          });
          if (updates.isNotEmpty) {
            await _daySlotRef(slot).update(updates);
          }
        }
      }
    }
  }

  // ================================
  // UI helpers
  // ================================
  Future<void> _openAddTaskSheet() async {
    final nameCtrl = TextEditingController();
    _Slot selected = _slotForIndex(_currentSlotIndex);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Add Task',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Task Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<_Slot>(
                value: selected,
                items: _Slot.values
                    .map((s) => DropdownMenuItem(
                  value: s,
                  child: Text(_slotPretty(s)),
                ))
                    .toList(),
                onChanged: (s) => selected = s ?? selected,
                decoration: const InputDecoration(
                  labelText: 'Task Schedule',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add Task'),
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    await _addTask(name, selected);
                    if (mounted) Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Card styling per slot
  (Color bg, Color header, Color text, Gradient? grad) _colorsFor(_Slot s) {
    switch (s) {
      case _Slot.morning:
        return (
        const Color(0xFFFFF7CC),
        const Color(0xFFFFD54F),
        const Color(0xFF5D4037),
        const LinearGradient(colors: [Color(0xFFFFF7CC), Color(0xFFFFECB3)])
        );
      case _Slot.afternoon:
        return (
        const Color(0xFFFFE1B2),
        const Color(0xFFFFA726),
        const Color(0xFF5D4037),
        const LinearGradient(colors: [Color(0xFFFFE1B2), Color(0xFFFFCC80)])
        );
      case _Slot.evening:
        return (
        const Color(0xFFE3E0F3),
        const Color(0xFF5C6BC0),
        const Color(0xFF5D4037),
        const LinearGradient(colors: [Color(0xFF2C3E50), Color(0xFF4C5B9A)])
        );
    }
  }

  IconData _slotIcon(_Slot s) {
    switch (s) {
      case _Slot.morning:
        return Icons.wb_sunny_outlined;
      case _Slot.afternoon:
        return Icons.sunny_snowing; // fun alt icon
      case _Slot.evening:
        return Icons.nightlight_outlined;
    }
  }

  String _slotPretty(_Slot s) => switch (s) {
    _Slot.morning => 'Morning (5:00–11:59)',
    _Slot.afternoon => 'Afternoon (12:00–5:59 PM)',
    _Slot.evening => 'Evening (6:00–11:59 PM)',
  };

  _Slot _slotForIndex(int i) => _Slot.values[i.clamp(0, 2)];

  // ================================
  // Build
  // ================================
  @override
  Widget build(BuildContext context) {
    final dateText = _todayKey; // could format nicer if you want
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text('To-Do • $dateText'),
        backgroundColor: const Color(0xFF2C2A23),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
        child: ListView(
          children: [
            _SlotPanel(
              slot: _Slot.morning,
              dayRef: _daySlotRef(_Slot.morning),
              colors: _colorsFor(_Slot.morning),
              icon: _slotIcon(_Slot.morning),
              pretty: _slotPretty(_Slot.morning),
              isDeleteMode: _deleteMode[_Slot.morning]!,
              selectedIds: _selectedForDelete[_Slot.morning]!,
              onToggleDeleteMode: (enabled) =>
                  setState(() => _deleteMode[_Slot.morning] = enabled),
              onToggleTask: (id, checked) =>
                  _setTaskStatus(_Slot.morning, id, checked ? 'done' : 'undone'),
              onSelectForDelete: (id, sel) {
                setState(() {
                  if (sel) {
                    _selectedForDelete[_Slot.morning]!.add(id);
                  } else {
                    _selectedForDelete[_Slot.morning]!.remove(id);
                  }
                });
              },
              onConfirmDelete: (allIds) async {
                final selected = _selectedForDelete[_Slot.morning]!;
                final remaining = allIds.where((id) => !selected.contains(id));
                await _deleteTasks(_Slot.morning, selected);
                await _resetStatusesToUndone(_Slot.morning, remaining);
                setState(() {
                  _selectedForDelete[_Slot.morning]!.clear();
                  _deleteMode[_Slot.morning] = false;
                });
              },
            ),
            const SizedBox(height: 12),
            _SlotPanel(
              slot: _Slot.afternoon,
              dayRef: _daySlotRef(_Slot.afternoon),
              colors: _colorsFor(_Slot.afternoon),
              icon: _slotIcon(_Slot.afternoon),
              pretty: _slotPretty(_Slot.afternoon),
              isDeleteMode: _deleteMode[_Slot.afternoon]!,
              selectedIds: _selectedForDelete[_Slot.afternoon]!,
              onToggleDeleteMode: (enabled) =>
                  setState(() => _deleteMode[_Slot.afternoon] = enabled),
              onToggleTask: (id, checked) =>
                  _setTaskStatus(_Slot.afternoon, id, checked ? 'done' : 'undone'),
              onSelectForDelete: (id, sel) {
                setState(() {
                  if (sel) {
                    _selectedForDelete[_Slot.afternoon]!.add(id);
                  } else {
                    _selectedForDelete[_Slot.afternoon]!.remove(id);
                  }
                });
              },
              onConfirmDelete: (allIds) async {
                final selected = _selectedForDelete[_Slot.afternoon]!;
                final remaining = allIds.where((id) => !selected.contains(id));
                await _deleteTasks(_Slot.afternoon, selected);
                await _resetStatusesToUndone(_Slot.afternoon, remaining);
                setState(() {
                  _selectedForDelete[_Slot.afternoon]!.clear();
                  _deleteMode[_Slot.afternoon] = false;
                });
              },
            ),
            const SizedBox(height: 12),
            _SlotPanel(
              slot: _Slot.evening,
              dayRef: _daySlotRef(_Slot.evening),
              colors: _colorsFor(_Slot.evening),
              icon: _slotIcon(_Slot.evening),
              pretty: _slotPretty(_Slot.evening),
              isDeleteMode: _deleteMode[_Slot.evening]!,
              selectedIds: _selectedForDelete[_Slot.evening]!,
              onToggleDeleteMode: (enabled) =>
                  setState(() => _deleteMode[_Slot.evening] = enabled),
              onToggleTask: (id, checked) =>
                  _setTaskStatus(_Slot.evening, id, checked ? 'done' : 'undone'),
              onSelectForDelete: (id, sel) {
                setState(() {
                  if (sel) {
                    _selectedForDelete[_Slot.evening]!.add(id);
                  } else {
                    _selectedForDelete[_Slot.evening]!.remove(id);
                  }
                });
              },
              onConfirmDelete: (allIds) async {
                final selected = _selectedForDelete[_Slot.evening]!;
                final remaining = allIds.where((id) => !selected.contains(id));
                await _deleteTasks(_Slot.evening, selected);
                await _resetStatusesToUndone(_Slot.evening, remaining);
                setState(() {
                  _selectedForDelete[_Slot.evening]!.clear();
                  _deleteMode[_Slot.evening] = false;
                });
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddTaskSheet,
        icon: const Icon(Icons.add),
        label: const Text('Add Task'),
      ),
    );
  }
}

// ================================
// Slot enum
// ================================
enum _Slot { morning, afternoon, evening }

// ================================
// Slot Panel Widget
// ================================
class _SlotPanel extends StatelessWidget {
  const _SlotPanel({
    required this.slot,
    required this.dayRef,
    required this.colors,
    required this.icon,
    required this.pretty,
    required this.isDeleteMode,
    required this.selectedIds,
    required this.onToggleDeleteMode,
    required this.onToggleTask,
    required this.onSelectForDelete,
    required this.onConfirmDelete,
  });

  final _Slot slot;
  final DatabaseReference dayRef;
  final (Color bg, Color header, Color text, Gradient? grad) colors;
  final IconData icon;
  final String pretty;

  final bool isDeleteMode;
  final Set<String> selectedIds;

  final void Function(bool enabled) onToggleDeleteMode;
  final void Function(String id, bool checked) onToggleTask;
  final void Function(String id, bool selected) onSelectForDelete;
  final Future<void> Function(Iterable<String> allIds) onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: colors.$4,
        color: colors.$1,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black12)],
      ),
      child: StreamBuilder<DatabaseEvent>(
        stream: dayRef.onValue,
        builder: (context, snapshot) {
          final items = <_TaskItem>[];
          if (snapshot.hasData && snapshot.data!.snapshot.exists) {
            final val = snapshot.data!.snapshot.value;
            if (val is Map) {
              val.forEach((k, v) {
                final m = Map<String, dynamic>.from(v as Map);
                items.add(_TaskItem(
                  id: m['id'] as String? ?? k as String,
                  name: (m['name'] ?? '') as String,
                  status: (m['status'] ?? 'undone') as String,
                ));
              });
              items.sort((a, b) =>
                  a.name.toLowerCase().compareTo(b.name.toLowerCase()));
            }
          }

          final allDone =
              items.isNotEmpty && items.every((t) => t.status == 'done');
          final titleRow = Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  pretty.split('(').first.trim(), // Morning / Afternoon / Evening
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              if (allDone && !isDeleteMode)
                IconButton(
                  tooltip: 'Delete tasks…',
                  onPressed: () => onToggleDeleteMode(true),
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                ),
              if (isDeleteMode)
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        await onConfirmDelete(items.map((e) => e.id));
                      },
                      icon: const Icon(Icons.check),
                      label: const Text('Confirm'),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                    ),
                    IconButton(
                      tooltip: 'Cancel',
                      onPressed: () => onToggleDeleteMode(false),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
            ],
          );

          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: colors.$2.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: titleRow,
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'No tasks yet.',
                      style: TextStyle(color: colors.$3),
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final t = items[index];
                        final isMissed = t.status == 'missed';
                        final isDone = t.status == 'done';

                        return ListTile(
                          leading: isDeleteMode
                              ? Checkbox(
                            value: selectedIds.contains(t.id),
                            onChanged: (v) =>
                                onSelectForDelete(t.id, v ?? false),
                          )
                              : Checkbox(
                            value: isDone,
                            // ✅ allow toggling even if status is "missed"
                            onChanged: (v) =>
                                onToggleTask(t.id, v ?? false),
                          ),
                          title: Text(
                            t.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration:
                              isDone ? TextDecoration.lineThrough : null,
                              color:
                              isMissed ? Colors.red[700] : Colors.black87,
                            ),
                          ),
                          subtitle: Text(
                            isMissed
                                ? 'Status: missed'
                                : isDone
                                ? 'Status: done'
                                : 'Status: undone',
                            style: TextStyle(
                              color: isMissed
                                  ? Colors.red[700]
                                  : (isDone
                                  ? Colors.green[700]
                                  : Colors.grey[700]),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          trailing: isMissed
                              ? const Icon(Icons.error_outline,
                              color: Colors.redAccent)
                              : (isDone
                              ? const Icon(Icons.check_circle,
                              color: Colors.green)
                              : null),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ================================
// Model
// ================================
class _TaskItem {
  final String id;
  final String name;
  final String status; // undone | done | missed

  _TaskItem({required this.id, required this.name, required this.status});
}
