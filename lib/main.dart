import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CatDetectionApp());
}

class CatDetectionApp extends StatelessWidget {
  const CatDetectionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cat Detection (Offline)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.redAccent),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  File? _selectedImage;
  final ImagePicker _picker = ImagePicker();
  Interpreter? _interpreter;

  String _result = "";
  double _confidence = 0.0;

  @override
  void initState() {
    super.initState();
    _loadModel();
  }

  Future<void> _loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/models/cat_detection.tflite');
      debugPrint("✅ Model loaded successfully");
    } catch (e) {
      debugPrint("❌ Error loading model: $e");
    }
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() {
      _selectedImage = File(picked.path);
      _result = "";
      _confidence = 0.0;
    });

    await _runModelOnImage(_selectedImage!);
  }

  Future<void> _runModelOnImage(File imageFile) async {
    if (_interpreter == null) return;

    final input = await compute(_preprocessImage, {
      'path': imageFile.path,
      'inputSize': 224,
    });

    var output = List.filled(1, 1.0).reshape([1, 1]);

    try {
      _interpreter!.run(input, output);
      double rawValue = output[0][0];
      double catConfidence = 1.0 - rawValue;
      String label = catConfidence > 0.7 ? 'cat' : 'not_cat'; // ⬆️ more strict

      setState(() {
        _result = label;
        _confidence = catConfidence;
      });

      debugPrint("🐱 Prediction: $_result (${(catConfidence * 100).toStringAsFixed(1)}%)");
    } catch (e) {
      debugPrint("❌ Inference error: $e");
    }
  }

  static List<List<List<List<double>>>> _preprocessImage(Map<String, dynamic> params) {
    final path = params['path'] as String;
    final inputSize = params['inputSize'] as int;

    final imageBytes = File(path).readAsBytesSync();
    img.Image? image = img.decodeImage(imageBytes);
    if (image == null) throw Exception("Failed to decode image");

    final resized = img.copyResize(image, width: inputSize, height: inputSize);

    return [
      List.generate(
        inputSize,
        (y) => List.generate(
          inputSize,
          (x) {
            final pixel = resized.getPixel(x, y);
            return [
              pixel.r / 255.0,
              pixel.g / 255.0,
              pixel.b / 255.0,
            ];
          },
        ),
      ),
    ];
  }

  Future<void> _openCamera() async {
    final cameras = await availableCameras();
    final firstCamera = cameras.first;
    if (!mounted || _interpreter == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LiveCameraPage(
          camera: firstCamera,
          interpreter: _interpreter!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCat = _result == 'cat' && _confidence > 0.7;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Cat Detection"),
        centerTitle: true,
        backgroundColor: Colors.redAccent,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_selectedImage != null)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: isCat ? Colors.red : Colors.grey.shade400,
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: isCat ? Colors.red.withOpacity(0.4) : Colors.black12,
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.file(
                      _selectedImage!,
                      height: 250,
                      width: 250,
                      fit: BoxFit.cover,
                    ),
                  ),
                )
              else
                const Icon(Icons.image_outlined, size: 100, color: Colors.grey),
              const SizedBox(height: 25),
              Text(
                _result.isNotEmpty
                    ? "Detected: ${_result.toUpperCase()}\nConfidence: ${(_confidence * 100).toStringAsFixed(1)}%"
                    : "Select an image or open camera to detect",
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18),
              ),
              const SizedBox(height: 30),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.image),
                    label: const Text("Upload"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 15),
                  ElevatedButton.icon(
                    onPressed: _openCamera,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text("Live Camera"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LiveCameraPage extends StatefulWidget {
  final CameraDescription camera;
  final Interpreter interpreter;

  const LiveCameraPage({
    super.key,
    required this.camera,
    required this.interpreter,
  });

  @override
  State<LiveCameraPage> createState() => _LiveCameraPageState();
}

class _LiveCameraPageState extends State<LiveCameraPage> {
  late CameraController _controller;
  bool _isProcessing = false;
  String _result = "";
  double _confidence = 0.0;
  DateTime _lastInference = DateTime.now();

  final List<double> _recentConfidences = [];

  @override
  void initState() {
    super.initState();
    _controller = CameraController(widget.camera, ResolutionPreset.low, enableAudio: false);
    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _controller.startImageStream(_processCameraImage);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isProcessing) return;
    if (DateTime.now().difference(_lastInference).inMilliseconds < 400) return;

    _isProcessing = true;
    _lastInference = DateTime.now();

    try {
      final inputSize = 224;
      final width = image.width;
      final height = image.height;

      final yBuffer = image.planes[0].bytes;
      final uBuffer = image.planes[1].bytes;
      final vBuffer = image.planes[2].bytes;
      final uvRowStride = image.planes[1].bytesPerRow;
      final uvPixelStride = image.planes[1].bytesPerPixel!;

      final rgbImage = img.Image(width: width, height: height);

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final uvIndex = uvPixelStride * (x ~/ 2) + uvRowStride * (y ~/ 2);
          final yp = yBuffer[y * image.planes[0].bytesPerRow + x] & 0xFF;
          final up = uBuffer[uvIndex] & 0xFF;
          final vp = vBuffer[uvIndex] & 0xFF;

          int r = (yp + 1.402 * (vp - 128)).round().clamp(0, 255);
          int g = (yp - 0.344136 * (up - 128) - 0.714136 * (vp - 128)).round().clamp(0, 255);
          int b = (yp + 1.772 * (up - 128)).round().clamp(0, 255);

          rgbImage.setPixelRgba(x, y, r, g, b, 255);
        }
      }

      final resized = img.copyResize(rgbImage, width: inputSize, height: inputSize);

      final input = [
        List.generate(
          inputSize,
          (y) => List.generate(
            inputSize,
            (x) {
              final pixel = resized.getPixel(x, y);
              return [
                pixel.r / 255.0,
                pixel.g / 255.0,
                pixel.b / 255.0,
              ];
            },
          ),
        ),
      ];

      var output = List.filled(1, 1.0).reshape([1, 1]);
      widget.interpreter.run(input, output);

      double rawValue = output[0][0];
      double catConfidence = 1.0 - rawValue;

      // 👇 confidence smoothing over last few frames
      _recentConfidences.add(catConfidence);
      if (_recentConfidences.length > 10) _recentConfidences.removeAt(0);
      double avgConfidence = _recentConfidences.reduce((a, b) => a + b) / _recentConfidences.length;

      String label = avgConfidence > 0.75 ? 'cat' : 'not_cat'; // stricter threshold

      if (mounted) {
        setState(() {
          _result = label;
          _confidence = avgConfidence;
        });
      }
    } catch (e) {
      debugPrint("❌ Camera inference error: $e");
    } finally {
      _isProcessing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_controller.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Live Camera Detection"),
        backgroundColor: Colors.redAccent,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          CameraPreview(_controller),
          if (_result.isNotEmpty)
            Positioned(
              bottom: 50,
              left: 0,
              right: 0,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    color: _result == 'cat'
                        ? Colors.redAccent.withOpacity(0.8)
                        : Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    "${_result.toUpperCase()} (${(_confidence * 100).toStringAsFixed(1)}%)",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
