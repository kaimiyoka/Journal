import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class DiaryPage extends StatefulWidget {
  const DiaryPage({super.key});

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends State<DiaryPage> {
  late final String _uid;
  late final CollectionReference _daysCol;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('No authenticated user for DiaryPage');
    }
    _uid = user.uid;
    _daysCol = FirebaseFirestore.instance
        .collection('diaries')
        .doc(_uid)
        .collection('days');
  }

  // Local date key YYYY-MM-DD
  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';

  String _weekday(DateTime dt) {
    const names = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
    ];
    // DateTime.weekday: Mon=1..Sun=7
    return names[dt.weekday - 1];
  }

  Future<void> _addDiaryEntry() async {
    final controller = TextEditingController();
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
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('New Diary Entry',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                minLines: 6,
                maxLines: 12,
                decoration: const InputDecoration(
                  hintText: 'Write your thoughts here...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save'),
                  onPressed: () async {
                    final text = controller.text.trim();
                    if (text.isEmpty) return;
                    final now = DateTime.now();
                    final key = _dateKey(now);
                    final dayDoc = _daysCol.doc(key);

                    // Ensure the day document exists (store date metadata once)
                    await dayDoc.set(
                      {
                        'date': key,
                        'createdAt': FieldValue.serverTimestamp(),
                      },
                      SetOptions(merge: true),
                    );

                    // Add entry in subcollection
                    await dayDoc.collection('entries').add({
                      'text': text,
                      'createdAt': FieldValue.serverTimestamp(),
                      'updatedAt': FieldValue.serverTimestamp(),
                    });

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

  Future<void> _editEntry({
    required String dayId,
    required String entryId,
    required String currentText,
  }) async {
    final controller = TextEditingController(text: currentText);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Diary Entry'),
        content: TextField(
          controller: controller,
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save'),
            onPressed: () async {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              await _daysCol
                  .doc(dayId)
                  .collection('entries')
                  .doc(entryId)
                  .update({'text': text, 'updatedAt': FieldValue.serverTimestamp()});
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _deleteEntry({
    required String dayId,
    required String entryId,
  }) async {
    await _daysCol.doc(dayId).collection('entries').doc(entryId).delete();

    // Optional: if that was the last entry, you can auto-delete the day doc:
    final rest = await _daysCol.doc(dayId).collection('entries').limit(1).get();
    if (rest.docs.isEmpty) {
      await _daysCol.doc(dayId).delete();
    }
  }

  Future<void> _deleteDay(String dayId) async {
    // Delete all entries first, then the day doc
    final entriesSnap = await _daysCol.doc(dayId).collection('entries').get();
    for (final doc in entriesSnap.docs) {
      await doc.reference.delete();
    }
    await _daysCol.doc(dayId).delete();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text('What is up for today?'),
        backgroundColor: const Color(0xFF2C2A23),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        // Order days descending by date string
        stream: _daysCol.orderBy('date', descending: true).snapshots(),
        builder: (context, daySnap) {
          if (daySnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!daySnap.hasData || daySnap.data!.docs.isEmpty) {
            return const Center(
              child: Text('No diary entries yet.', style: TextStyle(fontSize: 16)),
            );
          }

          final dayDocs = daySnap.data!.docs;

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
            itemCount: dayDocs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final dayDoc = dayDocs[i];
              final dayId = dayDoc.id;

              // Parse to display weekday
              final parts = dayId.split('-').map(int.parse).toList();
              final dt = DateTime(parts[0], parts[1], parts[2]);
              final title = '${_weekday(dt)} • $dayId';

              return _DayCard(
                title: title,
                dayId: dayId,
                onDeleteDay: () => _deleteDay(dayId),
                entriesStream: _daysCol
                    .doc(dayId)
                    .collection('entries')
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                onEdit: (entryId, text) =>
                    _editEntry(dayId: dayId, entryId: entryId, currentText: text),
                onDelete: (entryId) => _deleteEntry(dayId: dayId, entryId: entryId),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addDiaryEntry,
        icon: const Icon(Icons.add),
        label: const Text('Add Diary'),
      ),
    );
  }
}

// =========================
// Day Panel (expandable)
// =========================
class _DayCard extends StatefulWidget {
  const _DayCard({
    required this.title,
    required this.dayId,
    required this.entriesStream,
    required this.onDeleteDay,
    required this.onEdit,
    required this.onDelete,
  });

  final String title;
  final String dayId;
  final Stream<QuerySnapshot> entriesStream;
  final VoidCallback onDeleteDay;
  final void Function(String entryId, String text) onEdit;
  final void Function(String entryId) onDelete;

  @override
  State<_DayCard> createState() => _DayCardState();
}

class _DayCardState extends State<_DayCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final headerColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF3A3730)
        : const Color(0xFF2C2A23);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black12)],
        gradient: const LinearGradient(
          colors: [Color(0xFFF8F5E7), Color(0xFFEFEADD)],
        ),
      ),
      child: Column(
        children: [
          // Header
          Container(
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.book_outlined, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                IconButton(
                  tooltip: _expanded ? 'Collapse' : 'Expand',
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                      color: Colors.white),
                ),
                IconButton(
                  tooltip: 'Delete entire day',
                  onPressed: widget.onDeleteDay,
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                ),
              ],
            ),
          ),

          // Body
          AnimatedCrossFade(
            crossFadeState:
            _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            firstChild: const SizedBox(height: 0),
            secondChild: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.96),
                borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(14)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: StreamBuilder<QuerySnapshot>(
                stream: widget.entriesStream,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(12.0),
                      child: LinearProgressIndicator(),
                    );
                  }
                  if (!snap.hasData || snap.data!.docs.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(12.0),
                      child: Text('No entries for this day yet.'),
                    );
                  }

                  final docs = snap.data!.docs;

                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final d = docs[i];
                      final text = (d['text'] ?? '') as String;
                      final createdAt = d['createdAt'];
                      final updatedAt = d['updatedAt'];
                      String meta = '';
                      if (createdAt is Timestamp) {
                        final dt = createdAt.toDate();
                        meta = 'Created: ${dt.toLocal()}';
                      }
                      if (updatedAt is Timestamp) {
                        final dt = updatedAt.toDate();
                        meta += '\nUpdated: ${dt.toLocal()}';
                      }

                      return ListTile(
                        title: Text(
                          text,
                          style: const TextStyle(fontSize: 15),
                        ),
                        subtitle: meta.isEmpty ? null : Text(meta, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit',
                              icon: const Icon(Icons.edit_outlined, color: Colors.blueAccent),
                              onPressed: () => widget.onEdit(d.id, text),
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                              onPressed: () => widget.onDelete(d.id),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
