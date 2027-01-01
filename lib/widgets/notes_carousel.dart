import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// A note together with the assessment it belongs to.
typedef ChartNote = ({String entryId, DateTime date, String text});

/// Horizontally scrollable notes, newest first from the right. Notes of
/// highlighted entries are emphasized and scrolled into view (#60).
class NotesCarousel extends StatefulWidget {
  final List<ChartNote> notes;
  final Color color;
  final Set<String> highlightedEntryIds;
  final ValueChanged<String>? onNoteTap;

  const NotesCarousel({
    super.key,
    required this.notes,
    required this.color,
    this.highlightedEntryIds = const {},
    this.onNoteTap,
  });

  @override
  State<NotesCarousel> createState() => _NotesCarouselState();
}

class _NotesCarouselState extends State<NotesCarousel> {
  static const double _cardWidth = 200;
  static const double _cardGap = 8;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // Cards further down the list are only built once scrolled to.
    _scrollToHighlight();
  }

  @override
  void didUpdateWidget(NotesCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.highlightedEntryIds != widget.highlightedEntryIds) _scrollToHighlight();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToHighlight() {
    final int index = widget.notes.lastIndexWhere((note) => widget.highlightedEntryIds.contains(note.entryId));
    if (index == -1) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      // The list is reversed: offset 0 shows the newest (last) note.
      final double offset = (widget.notes.length - 1 - index) * (_cardWidth + _cardGap);
      _scrollController.animateTo(
        offset.clamp(0.0, _scrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 75,
      child: ListView.builder(
        controller: _scrollController,
        reverse: true,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 62, 8),
        itemCount: widget.notes.length,
        itemBuilder: (context, index) => _buildNote(context, widget.notes[widget.notes.length - 1 - index]),
      ),
    );
  }

  Widget _buildNote(BuildContext context, ChartNote note) {
    final color = widget.color;
    final bool highlighted = widget.highlightedEntryIds.contains(note.entryId);

    return Container(
      width: _cardWidth,
      margin: const EdgeInsets.only(left: _cardGap),
      child: Card(
        elevation: 0,
        color: color.withValues(alpha: highlighted ? 0.25 : 0.05),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: color.withValues(alpha: highlighted ? 1 : 0.2), width: highlighted ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            widget.onNoteTap?.call(note.entryId);
            _showDetails(context, note);
          },
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('dd.MM.yy').format(note.date),
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: Text(
                    note.text,
                    style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetails(BuildContext context, ChartNote note) {
    final color = widget.color;
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Color.alphaBlend(color.withValues(alpha: 0.05), Theme.of(context).cardColor),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 15, spreadRadius: 2),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DateFormat('dd.MM.yy').format(note.date),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Text(
                      note.text,
                      style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: Colors.black, height: 1.4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
