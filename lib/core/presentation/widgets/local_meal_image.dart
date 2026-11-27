import 'dart:io';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';

/// Renders a user-attached photo from its stored relative slug.
///
/// [UserImageStorage] persists the relative path, not the absolute one, so a
/// reinstall or an iOS sandbox refresh does not orphan the file — the absolute
/// path is resolved here, per build. Nothing renders until it resolves, and
/// nothing renders if the file has since gone: a missing photo is a blank, not
/// a crash and not a broken-image icon.
class LocalMealImage extends StatelessWidget {
  final String relativePath;
  final BoxFit fit;

  const LocalMealImage({
    super.key,
    required this.relativePath,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: UserImageStorage.absolutePath(relativePath),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final file = File(snapshot.data!);
        if (!file.existsSync()) return const SizedBox.shrink();
        return Image.file(file, fit: fit);
      },
    );
  }
}
