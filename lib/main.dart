import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_popup/flutter_map_marker_popup.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlutterMap Popup Demo',
      debugShowCheckedModeBanner: false,
      home: const MapScreen(),
    );
  }
}

/// -------------------- Media Class --------------------
class MediaFile {
  final File file;
  final bool isVideo;

  MediaFile({required this.file, required this.isVideo});
}


/// -------------------- Marker Data --------------------
class MarkerData {
  final double lat;
  final double lng;
  final List<MediaFile> media;   // ✅ instead of List<File> images

  MarkerData({
    required this.lat,
    required this.lng,
    required this.media,
  });
}


/// -------------------- Full-Screen Image Viewer --------------------
class FullScreenImageViewer extends StatefulWidget {
  final List<File> images;
  final int initialIndex;

  const FullScreenImageViewer({
    Key? key,
    required this.images,
    required this.initialIndex,
  }) : super(key: key);

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('Image ${_currentIndex + 1} of ${widget.images.length}'),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.images.length,
        onPageChanged: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        itemBuilder: (context, index) {
          return Center(
            child: InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4,
              child: Image.file(
                widget.images[index],
                fit: BoxFit.contain,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// -------------------- Video Player Screen --------------------
class VideoPlayerScreen extends StatefulWidget {
  final File file;

  const VideoPlayerScreen({Key? key, required this.file}) : super(key: key);

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(widget.file)
      ..initialize().then((_) {
        setState(() {});
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text("Video"),
      ),
      body: Center(
        child: _controller.value.isInitialized
            ? AspectRatio(
          aspectRatio: _controller.value.aspectRatio,
          child: VideoPlayer(_controller),
        )
            : const CircularProgressIndicator(),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.white,
        onPressed: () {
          setState(() {
            _controller.value.isPlaying
                ? _controller.pause()
                : _controller.play();
          });
        },
        child: Icon(
          _controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
          color: Colors.black,
        ),
      ),
    );
  }
}

/// -------------------- Main Map Screen --------------------
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final PopupController _popupController = PopupController();
  final List<Marker> _markers = [];
  final List<MediaFile> _pickedMedia = []; // ✅ Store both images & videos
  final List<MarkerData> _markerDataList = [];
  final LatLng _center = const LatLng(22.3039, 70.8022);

  bool _isPickingMedia = false;
  String _address = "Loading...";

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    await Permission.photos.status;
    await Permission.storage.status;
  }

  Future<bool> _requestMediaPermissions() async {
    Map<Permission, PermissionStatus> statuses = await [
      Permission.photos,
      Permission.storage,
    ].request();

    return (statuses[Permission.photos]?.isGranted ?? false) ||
        (statuses[Permission.storage]?.isGranted ?? false);
  }

  Future<void> _pickMedia() async {
    if (_isPickingMedia) return;

    setState(() {
      _isPickingMedia = true;
    });

    try {
      bool hasPermission = await _requestMediaPermissions();
      if (!hasPermission) {
        setState(() => _isPickingMedia = false);
        return;
      }

      // Pick multiple images & videos together
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.media,  // Allows both images & videos
        allowMultiple: true,
      );

      if (result != null) {
        for (var file in result.files) {
          final pickedFile = File(file.path!);
          final isVideo = ["mp4", "mov", "avi", "mkv"]
              .contains(file.extension?.toLowerCase());
          _pickedMedia.add(MediaFile(file: pickedFile, isVideo: isVideo));
        }

        setState(() => _isPickingMedia = false);

        if (mounted && _pickedMedia.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("${_pickedMedia.length} media added")),
          );
        }
      } else {
        setState(() => _isPickingMedia = false);
      }
    } catch (e) {
      setState(() => _isPickingMedia = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error picking media: $e")));
      }
    }
  }

  Future<void> _getAddressFromLatLng(double lat, double lng) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(lat, lng);
      Placemark place = placemarks.isNotEmpty ? placemarks[0] : Placemark();
      setState(() {
        _address =
        "${place.street ?? ''}, ${place.locality ?? ''}, ${place.country ?? ''}";
      });
    } catch (e) {
      setState(() {
        _address = "Error: $e";
      });
    }
  }

  @override
  void dispose() {
    _popupController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tap to add marker with popup')),
      body: FlutterMap(
        options: MapOptions(
          initialCenter: _center,
          initialZoom: 12,
          onLongPress: (tapPosition, point) async {
            await _pickMedia();

            if (_pickedMedia.isNotEmpty) {
              final marker = Marker(
                point: point,
                width: 40,
                height: 40,
                child: const Icon(Icons.location_on,
                    color: Colors.red, size: 36),
              );

              setState(() {
                _markers.add(marker);
                _markerDataList.add(
                  MarkerData(
                      lat: point.latitude,
                      lng: point.longitude,
                      media: List.from(_pickedMedia)),
                );
                _pickedMedia.clear();
              });

              WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _popupController.togglePopup(marker));
            }
          },
        ),
        children: [
          TileLayer(
            urlTemplate:
            "https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png",
            subdomains: const ['a', 'b', 'c', 'd'],
          ),
          PopupMarkerLayer(
            options: PopupMarkerLayerOptions(
              markers: _markers,
              popupController: _popupController,
              markerTapBehavior: MarkerTapBehavior.togglePopup(),
              popupDisplayOptions: PopupDisplayOptions(
                builder: (BuildContext context, Marker marker) {
                  final markerData = _markerDataList.firstWhere(
                        (m) =>
                    m.lat == marker.point.latitude &&
                        m.lng == marker.point.longitude,
                    orElse: () => MarkerData(
                        lat: marker.point.latitude,
                        lng: marker.point.longitude,
                        media: []),
                  );

                  return GestureDetector(
                    onTap: () async {
                      await _getAddressFromLatLng(
                          marker.point.latitude, marker.point.longitude);

                      if (!mounted) return;

                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) {
                          return DraggableScrollableSheet(
                            initialChildSize: 0.5,
                            minChildSize: 0.3,
                            maxChildSize: 1.0,
                            builder: (context, scrollController) {
                              return Container(
                                decoration: const BoxDecoration(
                                  color: Colors.black,
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.circular(20),
                                    topRight: Radius.circular(20),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      margin: const EdgeInsets.symmetric(
                                          vertical: 10),
                                      width: 40,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            _address,
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 16),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton(
                                          onPressed: () async {
                                            await _pickMedia();
                                            setState(() {
                                              markerData.media.addAll(
                                                  List.from(_pickedMedia));
                                              _pickedMedia.clear();
                                            });
                                          },
                                          style: ElevatedButton.styleFrom(
                                            shape: const CircleBorder(),
                                            padding: const EdgeInsets.all(12),
                                            backgroundColor: Colors.black,
                                            foregroundColor: Colors.white,
                                            elevation: 4,
                                          ),
                                          child: const Icon(Icons.add,
                                              color: Colors.white),
                                        ),
                                      ],
                                    ),
                                    Expanded(
                                      child: GridView.builder(
                                        controller: scrollController,
                                        gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 3,
                                          crossAxisSpacing: 8,
                                          mainAxisSpacing: 8,
                                          childAspectRatio: 1,
                                        ),
                                        itemCount: markerData.media.length,
                                        itemBuilder: (context, index) {
                                          final media =
                                          markerData.media[index];
                                          return GestureDetector(
                                            onTap: () {
                                              if (media.isVideo) {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        VideoPlayerScreen(
                                                            file: media.file),
                                                  ),
                                                );
                                              } else {
                                                final images = markerData.media
                                                    .where((m) => !m.isVideo)
                                                    .map((m) => m.file)
                                                    .toList();
                                                final imgIndex = images
                                                    .indexOf(media.file);
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        FullScreenImageViewer(
                                                          images: images,
                                                          initialIndex: imgIndex,
                                                        ),
                                                  ),
                                                );
                                              }
                                            },
                                            child: Container(
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                BorderRadius.circular(10),
                                                image: !media.isVideo
                                                    ? DecorationImage(
                                                  image: FileImage(
                                                      media.file),
                                                  fit: BoxFit.cover,
                                                )
                                                    : null,
                                                color: Colors.black,
                                              ),
                                              child: media.isVideo
                                                  ? const Center(
                                                child: Icon(
                                                  Icons.play_circle_fill,
                                                  color: Colors.white,
                                                  size: 40,
                                                ),
                                              )
                                                  : null,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.blue,
                          width: 3,
                        ),
                      ),
                      child: markerData.media.isNotEmpty
                          ? ClipOval(
                        child: mediaPreview(markerData.media[0]),
                      )
                          : const Icon(Icons.location_on,
                          color: Colors.red, size: 36),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget mediaPreview(MediaFile media) {
    return media.isVideo
        ? const Icon(Icons.play_circle_fill,
        color: Colors.white, size: 36)
        : Image.file(media.file, fit: BoxFit.cover, width: 40, height: 40);
  }
}
