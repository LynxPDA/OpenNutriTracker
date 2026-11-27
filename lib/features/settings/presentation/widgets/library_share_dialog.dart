import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/custom_meals_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/export_import_error_text.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Hands the user's own products and recipes to another person, or takes
/// theirs.
///
/// Its own dialog rather than two more buttons in "Import Custom Food Data":
/// that dialog already stacks five actions on a phone, and an export filed
/// under an import title is the sort of thing a user never finds. This screen
/// is a pair — give and take — and says what the file does and does not
/// contain, because the alternative (the full backup) also contains the diary.
class LibraryShareDialog extends StatefulWidget {
  const LibraryShareDialog({super.key});

  @override
  State<LibraryShareDialog> createState() => _LibraryShareDialogState();
}

class _LibraryShareDialogState extends State<LibraryShareDialog> {
  final _exportImportBloc = locator<ExportImportBloc>();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(
        S.of(context).libraryShareLabel,
        overflow: TextOverflow.ellipsis,
        maxLines: 2,
      ),
      content: Wrap(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                S.of(context).libraryExportSubtitle,
                style: text.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
              const SizedBox(height: 12),
              BlocBuilder<ExportImportBloc, ExportImportState>(
                bloc: _exportImportBloc,
                builder: (context, state) {
                  if (state is ExportImportLoadingState) {
                    return const LinearProgressIndicator();
                  } else if (state is ExportImportSuccess) {
                    return _iconRow(
                      context,
                      Icons.check_circle,
                      Theme.of(context).colorScheme.primary,
                      Text(S.of(context).exportImportSuccessLabel),
                    );
                  } else if (state is LibraryImportResultState) {
                    _refreshScreens();
                    final skipped = state.mealsSkipped + state.recipesSkipped;
                    final summary = skipped == 0
                        ? S.of(context).libraryImportSummaryNothingSkipped(
                              state.mealsAdded,
                              state.recipesAdded,
                            )
                        : S.of(context).libraryImportSummary(
                              state.mealsAdded,
                              state.recipesAdded,
                              skipped,
                            );
                    return _iconRow(
                      context,
                      Icons.check_circle,
                      Theme.of(context).colorScheme.primary,
                      Text(summary),
                    );
                  } else if (state is ExportImportError) {
                    return _iconRow(
                      context,
                      Icons.error,
                      Theme.of(context).colorScheme.error,
                      Text(
                        exportImportErrorText(S.of(context), state.reason),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () =>
              _exportImportBloc.add(ExportLibraryEvent()),
          child: Text(S.of(context).libraryExportAction),
        ),
        TextButton(
          onPressed: () =>
              _exportImportBloc.add(ImportLibraryEvent()),
          child: Text(S.of(context).libraryImportAction),
        ),
      ],
    );
  }

  Widget _iconRow(
    BuildContext context,
    IconData icon,
    Color color,
    Widget label,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Expanded(child: label),
      ],
    );
  }

  /// An imported library is visible on two screens that were built before it
  /// landed, so both are told to reload — the same refresh the diary imports
  /// trigger, minus the parts a library import cannot touch.
  void _refreshScreens() {
    locator<CustomMealsBloc>().add(LoadCustomMealsEvent());
    locator<RecipesBloc>().add(const LoadRecipesEvent());
    locator<HomeBloc>().add(const LoadItemsEvent());
    locator<DiaryBloc>().add(const LoadDiaryYearEvent());
    locator<CalendarDayBloc>().add(RefreshCalendarDayEvent());
  }
}
