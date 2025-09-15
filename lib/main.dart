import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_popup/flutter_map_marker_popup.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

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

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}



// Full-screen image viewer widget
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

class MarkerData {
  final double lat;
  final double lng;
  final List<File> images;

  MarkerData({
    required this.lat,
    required this.lng,
    required this.images,
  });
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

class _MapScreenState extends State<MapScreen> {
  final PopupController _popupController = PopupController();
  final List<Marker> _markers = [];
  final List<File> _pickedImages = []; // Store picked images
  final LatLng _center = const LatLng(22.3039, 70.8022); // Rajkot, Gujarat
  bool _isPickingImage = false; // Track when image picker is active
  final List<MarkerData> _markerDataList = [];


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

  Future<bool> _requestImagePermissions() async {
    Map<Permission, PermissionStatus> statuses = await [
      Permission.photos,
      Permission.storage,
    ].request();

    bool hasPermission =
        (statuses[Permission.photos]?.isGranted ?? false) ||
            (statuses[Permission.storage]?.isGranted ?? false);

    if (!hasPermission) {
      if (await Permission.photos.isPermanentlyDenied ||
          await Permission.storage.isPermanentlyDenied) {
        await showDialog(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            title: const Text('Photo Permissions Required'),
            content: const Text(
                'This app needs access to your photos. Please grant permissions in app settings.'),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  openAppSettings();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _pickImage() async {
    if (_isPickingImage) return;

    setState(() {
      _isPickingImage = true;
    });

    try {
      bool hasPermission = await _requestImagePermissions();
      if (!hasPermission) {
        setState(() {
          _isPickingImage = false;
        });
        return;
      }

      final ImagePicker picker = ImagePicker();
      final List<XFile>? pickedFiles = await picker.pickMultiImage();

      if (pickedFiles != null && pickedFiles.isNotEmpty) {
        setState(() {
          for (var file in pickedFiles) {
            _pickedImages.add(File(file.path));
          }
          _isPickingImage = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text("${pickedFiles.length} images added")));
        }
      } else {
        setState(() {
          _isPickingImage = false;
        });
      }
    } catch (e) {
      setState(() {
        _isPickingImage = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error picking images: $e")));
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
      appBar: AppBar(
        title: const Text('Tap to add marker with popup'),
        actions: [],
      ),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 12,
              onLongPress: (tapPosition, point) async {
                // Pick images first
                await _pickImage();

                if (_pickedImages.isNotEmpty) {
                  final marker = Marker(
                    point: point,
                    width: 40,
                    height: 40,
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.red,
                      size: 36,
                    ),
                  );

                  setState(() {
                    _markers.add(marker);
                    _markerDataList.add(
                      MarkerData(lat: point.latitude, lng: point.longitude, images: List.from(_pickedImages)),
                    );
                    _pickedImages.clear(); // reset global picker for next marker
                  });

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _popupController.togglePopup(marker);
                  });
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
                  markers: _markers,   // ✅ correct
                  popupController: _popupController,
                  markerTapBehavior: MarkerTapBehavior.togglePopup(),
                  popupDisplayOptions: PopupDisplayOptions(
                    builder: (BuildContext context, Marker marker) {
                      // Find this marker’s images
                      final markerData = _markerDataList.firstWhere(
                            (m) => m.lat == marker.point.latitude && m.lng == marker.point.longitude,
                        orElse: () => MarkerData(lat: marker.point.latitude, lng: marker.point.longitude, images: []),
                      );

                      return GestureDetector(
                        onTap: () async {
                          await _getAddressFromLatLng(marker.point.latitude, marker.point.longitude);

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
                                          margin: const EdgeInsets.symmetric(vertical: 10),
                                          width: 40,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            Expanded( // so text takes available width
                                              child: Text(
                                                _address,
                                                style: const TextStyle(color: Colors.white, fontSize: 16),
                                                overflow: TextOverflow.ellipsis, // prevent overflow
                                              ),
                                            ),
                                            const SizedBox(width: 8), // space between text and button
                                            ElevatedButton(
                                              onPressed: () {
                                                // your action
                                              },
                                              style: ElevatedButton.styleFrom(
                                                shape: const CircleBorder(), // makes it round
                                                padding: const EdgeInsets.all(12), // spacing inside
                                                backgroundColor: Colors.black, // background color
                                                foregroundColor: Colors.white, // ripple / icon color
                                                elevation: 4, // shadow (optional)
                                              ),
                                              child: const Icon(Icons.add, color: Colors.white),
                                            ),

                                          ],
                                        ),

                                        Expanded(
                                          child: GridView.builder(
                                            controller: scrollController,
                                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: 3,
                                              crossAxisSpacing: 8,
                                              mainAxisSpacing: 8,
                                              childAspectRatio: 1,
                                            ),
                                            itemCount: markerData.images.length,
                                            itemBuilder: (context, index) {
                                              return GestureDetector(
                                                onTap: () {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) => FullScreenImageViewer(
                                                        images: markerData.images,
                                                        initialIndex: index,
                                                      ),
                                                    ),
                                                  );
                                                },
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    borderRadius: BorderRadius.circular(10),
                                                    image: DecorationImage(
                                                      image: FileImage(markerData.images[index]),
                                                      fit: BoxFit.cover,
                                                    ),
                                                  ),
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
                        child:Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.blue, // border color
                              width: 3,           // border thickness
                            ),
                          ),
                          child: ClipOval(
                            child: Image.file(
                              markerData.images[0],
                              fit: BoxFit.cover,
                              width: 40,
                              height: 40,
                            ),
                          ),
                        )

                      );
                    },
                  ),
                ),
              ),

            ],
          ),

        ],
      ),
    );
  }
}
