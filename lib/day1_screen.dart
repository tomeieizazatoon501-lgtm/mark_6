import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'virtual_joystick.dart';

/// เกมเอาชีวิตรอด Day 1 มุมมอง Top-Down ใช้เฉพาะวิดเจ็ตมาตรฐานของ Flutter
class Day1Screen extends StatefulWidget {
  const Day1Screen({super.key, this.onEnterDayTwo});

  final VoidCallback? onEnterDayTwo;

  @override
  State<Day1Screen> createState() => _Day1ScreenState();
}

enum _Phase { briefing, day, night, summary, gameOver }

enum _ObjectKind { tree, rock, table, radio }

enum _MovementMode { sceneDrag, circularJoystick }

class _WorldObject {
  const _WorldObject({
    required this.id,
    required this.kind,
    required this.position,
  });

  final String id;
  final _ObjectKind kind;
  final Offset position;
}

class _FallingDebris {
  const _FallingDebris({required this.position, required this.speed});

  final Offset position;
  final double speed;
}

class _Day1ScreenState extends State<Day1Screen> {
  static const double _mapWidth = 1600;
  static const double _mapHeight = 1400;
  static const Rect _house = Rect.fromLTWH(590, 490, 420, 350);
  static const Offset _tablePosition = Offset(800, 700);
  static const Rect _doorway = Rect.fromLTWH(750, 826, 100, 25);
  static const double _playerRadius = 16;
  static const double _interactionRadius = 105;
  static const double _dayDuration = 45;
  static const double _nightDuration = 30;

  static const List<_WorldObject> _objects = [
    _WorldObject(
      id: 'tree-1',
      kind: _ObjectKind.tree,
      position: Offset(310, 340),
    ),
    _WorldObject(
      id: 'tree-2',
      kind: _ObjectKind.tree,
      position: Offset(430, 1030),
    ),
    _WorldObject(
      id: 'tree-3',
      kind: _ObjectKind.tree,
      position: Offset(1160, 360),
    ),
    _WorldObject(
      id: 'tree-4',
      kind: _ObjectKind.tree,
      position: Offset(1270, 1010),
    ),
    _WorldObject(
      id: 'rock-1',
      kind: _ObjectKind.rock,
      position: Offset(250, 760),
    ),
    _WorldObject(
      id: 'rock-2',
      kind: _ObjectKind.rock,
      position: Offset(1080, 1110),
    ),
    _WorldObject(
      id: 'rock-3',
      kind: _ObjectKind.rock,
      position: Offset(1290, 670),
    ),
    _WorldObject(
      id: 'table',
      kind: _ObjectKind.table,
      position: _tablePosition,
    ),
    _WorldObject(
      id: 'radio',
      kind: _ObjectKind.radio,
      position: Offset(660, 570),
    ),
  ];

  final Random _random = Random();
  final Set<String> _collectedObjects = <String>{};
  final List<_FallingDebris> _debris = <_FallingDebris>[];
  Timer? _gameTimer;

  _Phase _phase = _Phase.briefing;
  Offset _playerPosition = const Offset(800, 750);
  Offset _joystick = Offset.zero;
  _MovementMode _movementMode = _MovementMode.circularJoystick;
  Offset? _sceneDragStart;
  Offset _facing = const Offset(0, -1);
  double _secondsLeft = _dayDuration;
  double _interactionProgress = 0;
  double _interactionSeconds = 0;
  String? _activeObjectId;
  int _wood = 0;
  int _stone = 0;
  int _hp = 100;
  int _earthquakeElapsed = 0;
  int _knockedDownTicks = 0;
  bool _isSheltering = false;
  bool _tableReinforced = false;
  bool _windowBroken = false;
  bool _boundaryWarningShown = false;
  Offset _shakeOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    _gameTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      _updateGame();
    });
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    super.dispose();
  }

  bool get _isShaking => _phase == _Phase.night && _earthquakeElapsed % 7 < 4;

  void _updateGame() {
    if (!mounted || (_phase != _Phase.day && _phase != _Phase.night)) return;

    setState(() {
      if (_joystick.distance > 0.08 && _knockedDownTicks == 0) {
        _movePlayer();
      }

      if (_knockedDownTicks > 0) _knockedDownTicks--;

      if (_activeObjectId != null) {
        _interactionSeconds += 0.05;
        _interactionProgress = (_interactionSeconds / 2).clamp(0, 1);
        if (_interactionSeconds >= 2) {
          _completeInteraction(_activeObjectId!);
          _activeObjectId = null;
          _interactionSeconds = 0;
          _interactionProgress = 0;
        }
      }

      if (_phase == _Phase.day) {
        _secondsLeft -= 0.05;
        if (_secondsLeft <= 0) _startNight();
      } else {
        _updateNight();
      }
    });
  }

  void _movePlayer() {
    const speed = 5.0;
    final delta = _joystick * speed;
    if (delta.distanceSquared > 0) _facing = delta / delta.distance;

    _tryMoveTo(Offset(_playerPosition.dx + delta.dx, _playerPosition.dy));
    _tryMoveTo(Offset(_playerPosition.dx, _playerPosition.dy + delta.dy));

    if ((_playerPosition - _tablePosition).distance > _interactionRadius) {
      _isSheltering = false;
    }

    if (_playerPosition.dx > _playerRadius + 10 &&
        _playerPosition.dx < _mapWidth - _playerRadius - 10 &&
        _playerPosition.dy > _playerRadius + 10 &&
        _playerPosition.dy < _mapHeight - _playerRadius - 10) {
      _boundaryWarningShown = false;
    }
  }

  void _tryMoveTo(Offset next) {
    final bounded = Offset(
      next.dx.clamp(_playerRadius + 10, _mapWidth - _playerRadius - 10),
      next.dy.clamp(_playerRadius + 10, _mapHeight - _playerRadius - 10),
    );
    if (bounded != next) {
      _showBoundaryWarning();
      return;
    }
    _playerPosition = bounded;
  }

  void _showBoundaryWarning() {
    if (_boundaryWarningShown) return;
    _boundaryWarningShown = true;
    _showMessage(
      'พื้นที่นี้ห่างไกลเกินไป อันตรายเกินกว่าที่จะสำรวจไปไกลกว่าจากนี้ '
      '(ต้องอัปเกรดบ้านและอุปกรณ์ก่อน)',
    );
  }

  void _beginInteraction(_WorldObject object) {
    if (_phase != _Phase.day && _phase != _Phase.night) return;
    if (object.kind == _ObjectKind.radio) {
      _showMessage('วิทยุแจ้งเตือนแผ่นดินไหวระดับปานกลางในคืนนี้');
      return;
    }
    if ((object.position - _playerPosition).distance > _interactionRadius) {
      _showMessage('เข้าใกล้วัตถุก่อน จึงจะโต้ตอบได้');
      return;
    }
    if (_phase == _Phase.day &&
        object.kind != _ObjectKind.table &&
        _collectedObjects.contains(object.id)) {
      _showMessage('เก็บทรัพยากรจากจุดนี้แล้ว');
      return;
    }
    if (_phase == _Phase.night && object.kind != _ObjectKind.table) return;

    setState(() {
      _activeObjectId = object.id;
      _interactionSeconds = 0;
      _interactionProgress = 0;
    });
  }

  void _endInteraction(String objectId) {
    if (_activeObjectId != objectId) return;
    setState(() {
      _activeObjectId = null;
      _interactionSeconds = 0;
      _interactionProgress = 0;
    });
  }

  void _completeInteraction(String objectId) {
    final object = _objects.firstWhere((entry) => entry.id == objectId);

    if (object.kind == _ObjectKind.tree) {
      _collectedObjects.add(object.id);
      _wood++;
      _showMessage('เก็บไม้ได้ 1 ชิ้น');
      return;
    }
    if (object.kind == _ObjectKind.rock) {
      _collectedObjects.add(object.id);
      _stone++;
      _showMessage('เก็บหินได้ 1 ก้อน');
      return;
    }

    if (_phase == _Phase.day) {
      if (_tableReinforced) {
        _showMessage('โต๊ะอาหารเสริมความแข็งแรงแล้ว');
      } else if (_wood < 2 || _stone < 1) {
        _showMessage('ต้องใช้ไม้ 2 ชิ้นและหิน 1 ก้อนเพื่อเสริมโต๊ะ');
      } else {
        _wood -= 2;
        _stone--;
        _tableReinforced = true;
        _showMessage('สำเร็จ! โต๊ะกลายเป็นจุดหลบภัยเสริมความแข็งแรง');
      }
    } else {
      _isSheltering = true;
      _showMessage('หลบใต้โต๊ะและยึดเกาะไว้จนกว่าแรงสั่นจะสงบ');
    }
  }

  void _startNight() {
    _phase = _Phase.night;
    _secondsLeft = _nightDuration;
    _earthquakeElapsed = 0;
    _isSheltering = false;
    _debris.clear();
    _showMessage('แผ่นดินไหวกำลังเริ่ม! รีบหลบใต้โต๊ะอาหาร');
  }

  void _updateNight() {
    _secondsLeft -= 0.05;
    if (_secondsLeft <= 0) {
      _finishDay();
      return;
    }

    _shakeOffset = _isShaking
        ? Offset(
            (_random.nextDouble() - 0.5) * 8,
            (_random.nextDouble() - 0.5) * 8,
          )
        : Offset.zero;

    final wholeSeconds = (_nightDuration - _secondsLeft).floor();
    if (wholeSeconds != _earthquakeElapsed) {
      _earthquakeElapsed = wholeSeconds;
      if (_isShaking) {
        _spawnDebris();
        if (!_isSheltering && wholeSeconds % 2 == 0) {
          _takeDamage(12);
        }
      }
    }

    for (var index = _debris.length - 1; index >= 0; index--) {
      final item = _debris[index];
      final next = item.position.translate(0, item.speed);
      if ((next - _playerPosition).distance < 27) {
        if (!_isSheltering) {
          _takeDamage(18);
        }
        _debris.removeAt(index);
      } else if (next.dy > _playerPosition.dy + 300) {
        _debris.removeAt(index);
      } else {
        _debris[index] = _FallingDebris(position: next, speed: item.speed);
      }
    }
    if (_hp <= 0) _phase = _Phase.gameOver;
  }

  void _spawnDebris() {
    final viewX = _playerPosition.dx + (_random.nextDouble() - 0.5) * 460;
    final viewY = _playerPosition.dy - 260;
    _debris.add(
      _FallingDebris(
        position: Offset(
          viewX.clamp(40, _mapWidth - 40),
          viewY.clamp(40, _mapHeight - 40),
        ),
        speed: 5 + _random.nextDouble() * 3,
      ),
    );
  }

  void _takeDamage(int damage) {
    if (_isSheltering) return;
    _hp = max(0, _hp - damage);
    _knockedDownTicks = 12;
    if (_hp == 0) _phase = _Phase.gameOver;
  }

  void _finishDay() {
    _phase = _Phase.summary;
    _secondsLeft = 0;
    _windowBroken = true;
    _isSheltering = false;
    _joystick = Offset.zero;
  }

  void _acknowledgeRadio() {
    setState(() {
      _phase = _Phase.day;
      _secondsLeft = _dayDuration;
    });
  }

  void _restartDay() {
    setState(() {
      _phase = _Phase.briefing;
      _playerPosition = const Offset(800, 750);
      _joystick = Offset.zero;
      _facing = const Offset(0, -1);
      _secondsLeft = _dayDuration;
      _interactionProgress = 0;
      _interactionSeconds = 0;
      _activeObjectId = null;
      _wood = 0;
      _stone = 0;
      _hp = 100;
      _earthquakeElapsed = 0;
      _knockedDownTicks = 0;
      _isSheltering = false;
      _tableReinforced = false;
      _windowBroken = false;
      _boundaryWarningShown = false;
      _shakeOffset = Offset.zero;
      _collectedObjects.clear();
      _debris.clear();
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF18252A),
      body: SafeArea(
        child: Column(
          children: [
            _buildStatusBar(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Stack(
                    key: const Key('day1-topdown-scene'),
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned.fill(
                        child: _movementMode == _MovementMode.sceneDrag
                            ? Listener(
                                key: const Key('day1-virtual-joystick'),
                                onPointerDown: (event) {
                                  if (_phase != _Phase.day &&
                                      _phase != _Phase.night) {
                                    return;
                                  }
                                  setState(() {
                                    _sceneDragStart = event.localPosition;
                                    _updateSceneDrag(event.localPosition);
                                  });
                                },
                                onPointerMove: (event) {
                                  if (_sceneDragStart != null &&
                                      (_phase == _Phase.day ||
                                          _phase == _Phase.night)) {
                                    setState(
                                      () =>
                                          _updateSceneDrag(event.localPosition),
                                    );
                                  }
                                },
                                onPointerUp: (_) => setState(() {
                                  _sceneDragStart = null;
                                  _joystick = Offset.zero;
                                }),
                                onPointerCancel: (_) => setState(() {
                                  _sceneDragStart = null;
                                  _joystick = Offset.zero;
                                }),
                                child: _buildCameraMap(constraints.biggest),
                              )
                            : _buildCameraMap(constraints.biggest),
                      ),
                      if (_phase == _Phase.night)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ColoredBox(color: const Color(0x88081225)),
                          ),
                        ),
                      if (_phase == _Phase.day || _phase == _Phase.night)
                        _movementMode == _MovementMode.circularJoystick
                            ? _buildCircularJoystick()
                            : Positioned(
                                left: 14,
                                right: 14,
                                bottom: 14,
                                child: IgnorePointer(
                                  child: Align(
                                    alignment: Alignment.bottomLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xCC142326),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Text(
                                        'กดและลากเมาส์ในฉากเพื่อเดิน',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      if (_phase == _Phase.night)
                        Positioned(top: 12, left: 12, child: _nightStatus()),
                      if (_phase == _Phase.briefing) _buildBriefing(),
                      if (_phase == _Phase.summary) _buildSummary(),
                      if (_phase == _Phase.gameOver) _buildGameOver(),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBar() {
    final isWide = MediaQuery.sizeOf(context).width > 650;
    final phase = switch (_phase) {
      _Phase.briefing => 'เช้า',
      _Phase.day => 'กลางวัน',
      _Phase.night => 'กลางคืน',
      _Phase.summary => 'สรุปผล',
      _Phase.gameOver => 'จบเกม',
    };

    return Container(
      key: const Key('day1-status-bar'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: isWide ? 14 : 8, vertical: 8),
      color: const Color(0xFF18252A),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 7,
        spacing: 8,
        children: [
          _statusChip('DAY 1 · $phase', const Color(0xFF315D4A)),
          _statusChip(
            'เวลา ${_secondsLeft.ceil().toString().padLeft(2, '0')} วิ',
            const Color(0xFF715039),
          ),
          SizedBox(width: isWide ? 150 : 96, child: _healthBar()),
          _statusChip('🪵 $_wood   🪨 $_stone', const Color(0xFF354D59)),
        ],
      ),
    );
  }

  Widget _statusChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _healthBar() {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF354047),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          const Icon(Icons.favorite, color: Color(0xFFE56D62), size: 15),
          const SizedBox(width: 5),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: _hp / 100,
                minHeight: 8,
                backgroundColor: const Color(0xFF5C3C3A),
                valueColor: const AlwaysStoppedAnimation(Color(0xFFE56D62)),
              ),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '$_hp%',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraMap(Size viewport) {
    final cameraLeft =
        viewport.width / 2 - _playerPosition.dx + _shakeOffset.dx;
    final cameraTop =
        viewport.height / 2 - _playerPosition.dy + _shakeOffset.dy;
    final isNight = _phase == _Phase.night;
    final playerPosition = _playerPosition;

    return ClipRect(
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: cameraLeft,
            top: cameraTop,
            width: _mapWidth,
            height: _mapHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MapPainter(
                      house: _house,
                      doorway: _doorway,
                      tablePosition: _tablePosition,
                    ),
                  ),
                ),
                for (final object in _objects)
                  _buildWorldObject(object, playerPosition, isNight),
                for (var index = 0; index < _debris.length; index++)
                  Positioned(
                    left: _debris[index].position.dx - 14,
                    top: _debris[index].position.dy - 14,
                    child: const _DebrisToken(),
                  ),
                Positioned(
                  left: playerPosition.dx - 22,
                  top: playerPosition.dy - 22,
                  child: _PlayerToken(
                    key: const Key('day1-player'),
                    direction: _facing,
                    knockedDown: _knockedDownTicks > 0,
                    sheltering: _isSheltering,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorldObject(
    _WorldObject object,
    Offset playerPosition,
    bool isNight,
  ) {
    final isCollected = _collectedObjects.contains(object.id);
    final isTable = object.kind == _ObjectKind.table;
    final canInteract = isTable || !isCollected;
    final active = _activeObjectId == object.id;

    return Positioned(
      left: object.position.dx - 50,
      top: object.position.dy - 50,
      child: GestureDetector(
        key: Key('day1-object-${object.id}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: canInteract
            ? (_) {
                if (isNight && !isTable) return;
                _beginInteraction(object);
              }
            : null,
        onTapUp: (_) => _endInteraction(object.id),
        onTapCancel: () => _endInteraction(object.id),
        child: SizedBox(
          width: 100,
          height: 100,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _objectShape(object, isCollected, isNight),
                  const SizedBox(height: 2),
                  Text(
                    _objectLabel(object, isCollected),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                      shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                    ),
                  ),
                ],
              ),
              if (active)
                SizedBox(
                  width: 72,
                  height: 72,
                  child: CircularProgressIndicator(
                    key: const Key('day1-interaction-progress'),
                    value: _interactionProgress,
                    strokeWidth: 5,
                    backgroundColor: Colors.white38,
                    valueColor: const AlwaysStoppedAnimation(Color(0xFFFFD166)),
                  ),
                ),
              if (isTable && _tableReinforced)
                const Positioned(
                  right: 3,
                  top: 8,
                  child: Icon(
                    Icons.verified,
                    color: Color(0xFF9FE870),
                    size: 19,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _objectShape(_WorldObject object, bool collected, bool isNight) {
    final color = switch (object.kind) {
      _ObjectKind.tree =>
        collected ? const Color(0xFF53624A) : const Color(0xFF278448),
      _ObjectKind.rock =>
        collected ? const Color(0xFF646B6D) : const Color(0xFF929A9D),
      _ObjectKind.table =>
        _tableReinforced ? const Color(0xFF9B7139) : const Color(0xFF81552F),
      _ObjectKind.radio => const Color(0xFF4E6268),
    };
    final icon = switch (object.kind) {
      _ObjectKind.tree => Icons.park,
      _ObjectKind.rock => Icons.landscape,
      _ObjectKind.table => Icons.table_restaurant,
      _ObjectKind.radio => Icons.radio,
    };
    final enabled = !collected || object.kind == _ObjectKind.table;

    return Container(
      width: 46,
      height: 40,
      decoration: BoxDecoration(
        color: isNight ? Color.lerp(color, Colors.black, 0.28) : color,
        borderRadius: BorderRadius.circular(
          object.kind == _ObjectKind.tree ? 24 : 9,
        ),
        border: Border.all(
          color: enabled ? Colors.white70 : Colors.white24,
          width: 2,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(1, 3)),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 27),
    );
  }

  String _objectLabel(_WorldObject object, bool collected) {
    if (collected) return 'เก็บแล้ว';
    return switch (object.kind) {
      _ObjectKind.tree => 'ต้นไม้ · แตะค้าง',
      _ObjectKind.rock => 'ก้อนหิน · แตะค้าง',
      _ObjectKind.table =>
        _phase == _Phase.night
            ? 'โต๊ะ · แตะค้างเพื่อหลบ'
            : _tableReinforced
            ? 'จุดหลบภัยเสริมแรง'
            : 'โต๊ะอาหาร · แตะค้าง',
      _ObjectKind.radio => 'วิทยุ',
    };
  }

  void _updateSceneDrag(Offset currentPosition) {
    if (_sceneDragStart == null) return;
    final delta = currentPosition - _sceneDragStart!;
    if (delta.distance < 8) {
      _joystick = Offset.zero;
      return;
    }
    const maxDistance = 90.0;
    final limited = delta.distance > maxDistance
        ? delta / delta.distance * maxDistance
        : delta;
    _joystick = limited / maxDistance;
  }

  Widget _buildCircularJoystick() {
    return Positioned(
      left: 14,
      bottom: 14,
      child: Container(
        key: const Key('day1-virtual-joystick'),
        width: 152,
        height: 152,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xE018252A),
        ),
        child: VirtualJoystick(
          onDirectionChanged: (direction) {
            setState(() => _joystick = direction);
          },
        ),
      ),
    );
  }

  Widget _nightStatus() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _isShaking ? const Color(0xFF9A3834) : const Color(0xFF315D4A),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        _isShaking
            ? 'แผ่นดินไหว! ${_secondsLeft.ceil()} วิ'
            : 'ช่วงพัก · ${_secondsLeft.ceil()} วิ'
                  '${_isSheltering ? ' · หลบอยู่' : ''}',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _movementOption({
    required Key key,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Ink(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF315D4A) : const Color(0xFFE1E4DA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFFB9CB8A) : const Color(0xFFCDD3C5),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? Colors.white : const Color(0xFF4D5F53),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFF26392E),
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: selected
                          ? const Color(0xFFE8EDDE)
                          : const Color(0xFF718078),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBriefing() {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Material(
                color: const Color(0xFFF2F0E7),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.radio, color: Color(0xFF9B3E36)),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'ประกาศเตือนภัยวันที่ 1',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'คืนนี้จะเกิดแผ่นดินไหวระดับปานกลาง '
                        'ให้รีบเก็บไม้และหินรอบบ้านเพื่อนำมาเสริมความแข็งแรง '
                        'ให้โต๊ะอาหารก่อนมืด',
                        style: TextStyle(height: 1.55),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'เลือกวิธีควบคุมการเดิน',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _movementOption(
                              key: const Key('day1-mode-click-drag'),
                              title: 'ลากในฉาก',
                              subtitle: 'กดและลากเมาส์',
                              icon: Icons.mouse_rounded,
                              selected:
                                  _movementMode == _MovementMode.sceneDrag,
                              onTap: () => setState(
                                () => _movementMode = _MovementMode.sceneDrag,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _movementOption(
                              key: const Key('day1-mode-circular-joystick'),
                              title: 'จอยสติ๊กกลม',
                              subtitle: 'ลาก 360°',
                              icon: Icons.control_camera_rounded,
                              selected:
                                  _movementMode ==
                                  _MovementMode.circularJoystick,
                              onTap: () => setState(
                                () => _movementMode =
                                    _MovementMode.circularJoystick,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('day1-acknowledge-button'),
                          onPressed: _acknowledgeRadio,
                          child: const Text('รับทราบ'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummary() {
    return _resultOverlay(
      title: 'จบวันที่ 1',
      message:
          'HP คงเหลือ $_hp%\nไม้ $_wood ชิ้น · หิน $_stone ก้อน\n'
          'ความเสียหาย: ${_windowBroken ? 'หน้าต่างบ้านแตก 1 บาน' : 'ไม่มี'}',
      buttonKey: const Key('day1-enter-day-two-button'),
      buttonLabel: 'เข้าสู่วันที่ 2',
      onPressed: () {
        widget.onEnterDayTwo?.call();
        Navigator.of(context).maybePop();
      },
    );
  }

  Widget _buildGameOver() {
    return _resultOverlay(
      title: 'Game Over',
      message: 'พลังชีวิตหมดลงระหว่างแผ่นดินไหว',
      buttonKey: const Key('day1-restart-button'),
      buttonLabel: 'เริ่มวันที่ 1 ใหม่',
      onPressed: _restartDay,
    );
  }

  Widget _resultOverlay({
    required String title,
    required String message,
    required Key buttonKey,
    required String buttonLabel,
    required VoidCallback onPressed,
  }) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black87,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Material(
                color: const Color(0xFFF2F0E7),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(message, style: const TextStyle(height: 1.5)),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: buttonKey,
                          onPressed: onPressed,
                          child: Text(buttonLabel),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// แผนที่พื้นหญ้า บ้าน ประตู และขอบเขตสีดำ
class _MapPainter extends CustomPainter {
  const _MapPainter({
    required this.house,
    required this.doorway,
    required this.tablePosition,
  });

  final Rect house;
  final Rect doorway;
  final Offset tablePosition;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFF6EAA62), BlendMode.src);

    final grassPaint = Paint()..color = const Color(0x3371CE6A);
    for (var y = 30.0; y < size.height; y += 86) {
      for (var x = 26.0 + (y % 2) * 18; x < size.width; x += 94) {
        canvas.drawCircle(Offset(x, y), 2.2, grassPaint);
      }
    }

    final road = Paint()..color = const Color(0xFFB7A678);
    canvas.drawRect(
      Rect.fromLTRB(
        doorway.left + doorway.width / 2 - 28,
        house.bottom,
        doorway.left + doorway.width / 2 + 28,
        size.height,
      ),
      road,
    );

    canvas.drawRect(house, Paint()..color = const Color(0xFFD8C99D));
    canvas.drawRect(
      Rect.fromLTWH(
        house.left + 18,
        house.top + 18,
        house.width - 36,
        house.height - 36,
      ),
      Paint()..color = const Color(0xFFE5D9B6),
    );

    // วาดผนังเป็นสี่ด้านแยกช่องประตูออกจากผนังด้านล่าง
    final wall = Paint()
      ..color = const Color(0xFF4A3A2D)
      ..strokeWidth = 20
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(
      Offset(house.left, house.top),
      Offset(house.right, house.top),
      wall,
    );
    canvas.drawLine(
      Offset(house.left, house.top),
      Offset(house.left, house.bottom),
      wall,
    );
    canvas.drawLine(
      Offset(house.right, house.top),
      Offset(house.right, house.bottom),
      wall,
    );
    canvas.drawLine(
      Offset(house.left, house.bottom),
      Offset(doorway.left, house.bottom),
      wall,
    );
    canvas.drawLine(
      Offset(doorway.right, house.bottom),
      Offset(house.right, house.bottom),
      wall,
    );

    final rug = Paint()..color = const Color(0xFF88A978);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: tablePosition, width: 150, height: 110),
        const Radius.circular(12),
      ),
      rug,
    );

    final border = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 34;
    canvas.drawRect(Offset.zero & size, border);
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) => false;
}

/// ตัวละครวงกลมสีฟ้าที่มีขีดแสดงทิศทางการเดิน
class _PlayerToken extends StatelessWidget {
  const _PlayerToken({
    super.key,
    required this.direction,
    required this.knockedDown,
    required this.sheltering,
  });

  final Offset direction;
  final bool knockedDown;
  final bool sheltering;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: CustomPaint(
        painter: _PlayerPainter(
          direction: direction,
          knockedDown: knockedDown,
          sheltering: sheltering,
        ),
      ),
    );
  }
}

class _PlayerPainter extends CustomPainter {
  const _PlayerPainter({
    required this.direction,
    required this.knockedDown,
    required this.sheltering,
  });

  final Offset direction;
  final bool knockedDown;
  final bool sheltering;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      center,
      20,
      Paint()
        ..color = sheltering
            ? const Color(0xFF77D66E)
            : const Color(0xFF27B9F2),
    );
    canvas.drawCircle(
      center,
      20,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final facing = direction.distance == 0 ? const Offset(0, -1) : direction;
    final end = center + facing * 15;
    canvas.drawLine(
      center,
      end,
      Paint()
        ..color = knockedDown
            ? const Color(0xFFFF5D52)
            : const Color(0xFF103546)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _PlayerPainter oldDelegate) =>
      oldDelegate.direction != direction ||
      oldDelegate.knockedDown != knockedDown ||
      oldDelegate.sheltering != sheltering;
}

class _DebrisToken extends StatelessWidget {
  const _DebrisToken();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: const Color(0xFFCAC3B4),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF615D56), width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 5, offset: Offset(2, 3)),
        ],
      ),
      child: const Icon(Icons.broken_image, size: 18, color: Color(0xFF5F5B55)),
    );
  }
}
