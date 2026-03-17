import 'package:flutter/material.dart';
import 'dart:math';

class AudioVisualizer extends StatefulWidget {
  final double barWidth;
  final double height;
  final Color color;

  const AudioVisualizer({
    super.key, 
    this.barWidth = 4, 
    this.height = 24,
    this.color = const Color(0xFF66BB6A),
  });

  @override
  State<AudioVisualizer> createState() => _AudioVisualizerState();
}

class _AudioVisualizerState extends State<AudioVisualizer> with TickerProviderStateMixin {
  late List<AnimationController> _controllers;
  final List<double> _heights = [12, 20, 15, 24, 18, 14, 22, 16]; 

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(8, (index) {
      return AnimationController(
        vsync: this,
        duration: Duration(milliseconds: 300 + Random().nextInt(500)),
      )..repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height, 
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end, 
        children: List.generate(8, (index) {
          return AnimatedBuilder(
            animation: _controllers[index],
            builder: (context, child) {
              double currentHeight = _heights[index] * (0.4 + 0.6 * _controllers[index].value);
              return Container(
                width: widget.barWidth,
                height: currentHeight,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.6), 
                  borderRadius: BorderRadius.circular(widget.barWidth / 2),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}
