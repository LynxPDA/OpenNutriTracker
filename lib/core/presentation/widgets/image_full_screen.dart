import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:opennutritracker/core/presentation/widgets/local_meal_image.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/meal_placeholder.dart';

/// The photo, edge to edge and pinch-zoomable.
///
/// A user-attached photo wins over the remote one, the same order the detail
/// screen and `IntakeCard` use — otherwise tapping the photo a user attached
/// to a corrected bundled row opened a blank screen with a fork-and-knife
/// icon in it.
class ImageFullScreen extends StatefulWidget {
  static const fullScreenHeroTag = 'fullScreenTag';

  const ImageFullScreen({super.key});

  @override
  State<ImageFullScreen> createState() => _ImageFullScreenState();
}

class _ImageFullScreenState extends State<ImageFullScreen> {
  late ImageFullScreenArguments args;

  @override
  void didChangeDependencies() {
    args =
        ModalRoute.of(context)?.settings.arguments as ImageFullScreenArguments;
    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    final localPath = args.localImagePath;
    final Widget image;
    if (localPath != null && localPath.isNotEmpty) {
      image = LocalMealImage(relativePath: localPath, fit: BoxFit.contain);
    } else if (args.remoteUrl.isNotEmpty) {
      image = CachedNetworkImage(
        width: double.infinity,
        height: double.infinity,
        cacheManager: locator<CacheManager>(),
        imageUrl: args.remoteUrl,
        fit: BoxFit.cover,
        placeholder: (context, string) => const MealPlaceholder(),
        errorWidget: (context, url, error) => const MealPlaceholder(),
      );
    } else {
      image = const MealPlaceholder();
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(elevation: 0, backgroundColor: Colors.transparent),
      body: InteractiveViewer(
        child: Hero(tag: ImageFullScreen.fullScreenHeroTag, child: image),
      ),
    );
  }
}

class ImageFullScreenArguments {
  /// The remote image, empty when the food has none.
  final String remoteUrl;

  /// The user-attached photo's relative slug, when there is one.
  final String? localImagePath;

  ImageFullScreenArguments(this.remoteUrl, {this.localImagePath});
}
