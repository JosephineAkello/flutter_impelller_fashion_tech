import 'dart:ui' as ui;

import 'package:flutter/material.dart';

void main() {
  // Decoded images at 100 MB.
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 100 << 20;
  runApp(
    MaterialApp(
      theme: ThemeData(colorSchemeSeed: const Color(0xFF6B1F3A)),
      home: const DefaultTabController(
        length: 2,
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                TabBar(
                  tabs: [
                    Tab(text: 'Editorial'),
                    Tab(text: 'Lookbook'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    physics: NeverScrollableScrollPhysics(),
                    children: [Gallery(), Lookbook()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

// Part 1: image memory
class Gallery extends StatefulWidget {
  const Gallery({super.key});
  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  bool optimised = false;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = (media.size.width / 2 * media.devicePixelRatio).round();
    return Column(
      children: [
        SwitchListTile(
          title: const Text('Decode at display size'),
          value: optimised,
          onChanged: (v) {
            PaintingBinding.instance.imageCache
              ..clear()
              ..clearLiveImages();
            setState(() => optimised = v);
          },
        ),
        Expanded(
          child: GridView.builder(
            key: ValueKey(optimised),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.75,
            ),
            itemCount: 30,
            itemBuilder: (context, i) => Image.network(
              'https://picsum.photos/seed/look$i/3000/4000',
              fit: BoxFit.cover,
              cacheWidth: optimised ? width : null,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              },
              errorBuilder: (context, error, stackTrace) => const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.broken_image),
                    SizedBox(height: 8),
                    Text('Image unavailable', textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Canvas, shader and export
class Item {
  Item(this.name, this.position, this.color);
  final String name;
  Offset position;
  Color color;
  double scale = 1, rotation = 0;

  Path get path => switch (name) {
    'Beret' =>
      Path()
        ..addOval(const Rect.fromLTWH(0, 20, 140, 75))
        ..addRect(const Rect.fromLTWH(30, 80, 80, 20))
        ..addOval(const Rect.fromLTWH(64, 8, 12, 18)),
    'Bag' =>
      Path()
        ..addRRect(RRect.fromLTRBR(15, 45, 125, 130, const Radius.circular(14)))
        ..addRect(const Rect.fromLTWH(45, 15, 8, 35))
        ..addRect(const Rect.fromLTWH(87, 15, 8, 35))
        ..addRect(const Rect.fromLTWH(45, 15, 50, 8)),
    _ =>
      Path()
        ..addRect(const Rect.fromLTWH(45, 0, 35, 140))
        ..addRect(const Rect.fromLTWH(70, 20, 30, 100)),
  };
}

class Lookbook extends StatefulWidget {
  const Lookbook({super.key});
  @override
  State<Lookbook> createState() => _LookbookState();
}

class _LookbookState extends State<Lookbook>
    with AutomaticKeepAliveClientMixin {
  final items = [
    Item('Beret', const Offset(120, 110), const Color(0xFF6B1F3A)),
    Item('Scarf', const Offset(230, 260), const Color(0xFFC28A2C)),
    Item('Bag', const Offset(110, 340), const Color(0xFF23453A)),
  ];
  late Item selected = items.first;
  ui.FragmentShader? shader;
  Size canvasSize = Size.zero;
  double startScale = 1, startRotation = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    ui.FragmentProgram.fromAsset('shaders/fabric.frag').then((program) {
      if (mounted) setState(() => shader = program.fragmentShader());
    });
  }

  @override
  void dispose() {
    shader?.dispose();
    super.dispose();
  }

  void start(ScaleStartDetails d) {
    for (final item in items.reversed) {
      if ((item.position - d.localFocalPoint).distance < 70 * item.scale) {
        selected = item;
        items
          ..remove(item)
          ..add(item);
        break;
      }
    }
    startScale = selected.scale;
    startRotation = selected.rotation;
    setState(() {});
  }

  void update(ScaleUpdateDetails d) => setState(() {
    selected.position += d.focalPointDelta;
    selected.scale = (startScale * d.scale).clamp(0.4, 3.0);
    selected.rotation = startRotation + d.rotation;
  });

  Future<void> export() async {
    const ratio = 3.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    LookPainter(items, shader!).paint(canvas, canvasSize);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (canvasSize.width * ratio).round(),
      (canvasSize.height * ratio).round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final label = '${image.width} x ${image.height} PNG';
    picture.dispose();
    image.dispose();
    if (!mounted || data == null) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(label),
        content: Image.memory(data.buffer.asUint8List(), cacheWidth: 800),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (shader == null) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) {
              canvasSize = box.biggest;
              return GestureDetector(
                onScaleStart: start,
                onScaleUpdate: update,
                child: RepaintBoundary(
                  child: ClipRect(
                    child: CustomPaint(
                      size: canvasSize,
                      painter: LookPainter(items, shader!),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final c in const [
              0xFF6B1F3A,
              0xFFC28A2C,
              0xFF23453A,
              0xFF27408B,
            ])
              IconButton(
                tooltip: 'Change colour',
                icon: Icon(Icons.circle, color: Color(c), size: 34),
                onPressed: () => setState(() => selected.color = Color(c)),
              ),
            FilledButton(onPressed: export, child: const Text('Export')),
          ],
        ),
      ],
    );
  }
}

class LookPainter extends CustomPainter {
  LookPainter(this.items, this.shader);
  final List<Item> items;
  final ui.FragmentShader shader;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFF2F0EF),
    );
    for (final item in items) {
      canvas
        ..save()
        ..translate(item.position.dx, item.position.dy)
        ..rotate(item.rotation)
        ..scale(item.scale)
        ..translate(-70, -70);
      shader
        ..setFloat(0, 140)
        ..setFloat(1, 140)
        ..setFloat(2, item.color.r)
        ..setFloat(3, item.color.g)
        ..setFloat(4, item.color.b);
      canvas
        ..drawPath(item.path, Paint()..shader = shader)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(LookPainter old) => true;
}
