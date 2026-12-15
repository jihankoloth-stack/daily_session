import 'package:flutter/material.dart';
import 'package:mini_project/services/storage_service.dart';

class StoredAvatar extends StatefulWidget {
  const StoredAvatar({
    super.key,
    this.photoPath,
    this.preview,
    this.radius,
    this.backgroundColor,
    this.child,
  });

  final String? photoPath;
  final ImageProvider? preview;
  final double? radius;
  final Color? backgroundColor;
  final Widget? child;

  @override
  State<StoredAvatar> createState() => _StoredAvatarState();
}

class _StoredAvatarState extends State<StoredAvatar> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant StoredAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoPath != widget.photoPath) _resolve();
  }

  void _resolve() {
    final path = widget.photoPath;
    _url = path == null || path.isEmpty
        ? null
        : StorageService().signedPhotoUrl(path);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      key: ValueKey(widget.photoPath),
      future: _url,
      builder: (context, snapshot) {
        final url = snapshot.data;
        final image =
            widget.preview ?? (url == null ? null : NetworkImage(url));
        return CircleAvatar(
          radius: widget.radius,
          backgroundColor: widget.backgroundColor,
          backgroundImage: image,
          child: image == null ? widget.child : null,
        );
      },
    );
  }
}
