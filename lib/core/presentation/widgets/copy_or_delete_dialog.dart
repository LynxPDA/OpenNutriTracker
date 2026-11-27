import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What the user chose in the long-press dialog on a diary entry.
enum CopyOrDeleteChoice { copy, delete, saveToLibrary }

/// Long-press on a diary entry: copy it to today, delete it, or keep the food
/// in the user's own library.
///
/// The third action appears only when [offersSaveToLibrary] — the entry is the
/// user's own one-off food and the library does not already hold it. An
/// action that cannot do anything is worse than one that is absent, so the
/// decision is made by the caller, which can see the library.
class CopyOrDeleteDialog extends StatelessWidget {
  final bool offersSaveToLibrary;

  const CopyOrDeleteDialog({super.key, this.offersSaveToLibrary = false});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      // The body grows with the font, and at 2x a phone screen is not tall
      // enough for title + body + three actions: without this the text was
      // clipped mid-sentence ("Dieses Lebensmittel in der eigenen") with the
      // rest unreachable. Scrolling keeps every word readable instead of
      // letting the layout choose which ones to drop.
      scrollable: true,
      title: Text(s.copyOrDeleteTimeDialogTitle),
      // Both sentences, not one or the other: the dialog has three actions,
      // and choosing a single body meant two of them went unexplained — a
      // "Сохранить в мои продукты" button with no word on what copying or
      // deleting does.
      content: Text(
        offersSaveToLibrary
            ? '${s.copyOrDeleteTimeDialogContent}\n\n'
                  '${s.saveIntakeToLibraryContent}'
            : s.copyOrDeleteTimeDialogContent,
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop(CopyOrDeleteChoice.copy);
          },
          child: Text(s.dialogCopyLabel.toUpperCase()),
        ),
        if (offersSaveToLibrary)
          Semantics(
            identifier: 'diary-save-to-library',
            child: TextButton(
              onPressed: () {
                Navigator.of(context).pop(CopyOrDeleteChoice.saveToLibrary);
              },
              child: Text(s.saveIntakeToLibraryLabel),
            ),
          ),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop(CopyOrDeleteChoice.delete);
          },
          child: Text(s.dialogDeleteLabel.toUpperCase()),
        ),
      ],
    );
  }
}
