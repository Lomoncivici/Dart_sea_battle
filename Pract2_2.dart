import 'dart:io';
import 'dart:math';

const int boardSize = 10;
const List<int> fleetSpec = [4, 3, 3, 2, 2, 2, 1, 1, 1, 1];

enum Cell { empty, ship, hit, miss, fog } // fog: зона вокруг потопленных

class Coord {
  final int r;
  final int c;
  const Coord(this.r, this.c);
  @override
  String toString() => '(${r + 1},${String.fromCharCode('A'.codeUnitAt(0) + c)})';
}

class Ship {
  final List<Coord> tiles;
  Set<Coord> hits = {};
  Ship(this.tiles);
  bool get isSunk => hits.length == tiles.length;
  bool occupies(Coord p) => tiles.any((t) => t.r == p.r && t.c == p.c);
}

class Board {
  final List<List<Cell>> grid =
      List.generate(boardSize, (_) => List.filled(boardSize, Cell.empty));
  final List<Ship> ships = [];

  bool inBounds(int r, int c) => r >= 0 && r < boardSize && c >= 0 && c < boardSize;

  bool canPlace(int r, int c, int len, bool horizontal) {
    for (int i = 0; i < len; i++) {
      int rr = r + (horizontal ? 0 : i);
      int cc = c + (horizontal ? i : 0);
      if (!inBounds(rr, cc)) return false;
      if (!_isClear(rr, cc)) return false;
    }
    return true;
  }

  bool _isClear(int r, int c) {
    for (int dr = -1; dr <= 1; dr++) {
      for (int dc = -1; dc <= 1; dc++) {
        int rr = r + dr, cc = c + dc;
        if (inBounds(rr, cc) && grid[rr][cc] == Cell.ship) return false;
      }
    }
    return true;
  }

  void placeShip(int r, int c, int len, bool horizontal) {
    final tiles = <Coord>[];
    for (int i = 0; i < len; i++) {
      int rr = r + (horizontal ? 0 : i);
      int cc = c + (horizontal ? i : 0);
      grid[rr][cc] = Cell.ship;
      tiles.add(Coord(rr, cc));
    }
    ships.add(Ship(tiles));
  }

  void placeFleetRandom(Random rng) {
    ships.clear();
    for (var len in fleetSpec) {
      while (true) {
        bool horizontal = rng.nextBool();
        int r = rng.nextInt(boardSize);
        int c = rng.nextInt(boardSize);
        if (canPlace(r, c, len, horizontal)) {
          placeShip(r, c, len, horizontal);
          break;
        }
      }
    }
  }

  Ship? shipAt(Coord p) {
    for (var s in ships) {
      if (s.occupies(p)) return s;
    }
    return null;
  }

  bool allSunk() => ships.every((s) => s.isSunk);

  void reset() {
    for (int r = 0; r < boardSize; r++) {
      for (int c = 0; c < boardSize; c++) {
        grid[r][c] = Cell.empty;
      }
    }
    ships.clear();
  }

  void markSunkSurroundings(Ship s) {
    for (var t in s.tiles) {
      for (int dr = -1; dr <= 1; dr++) {
        for (int dc = -1; dc <= 1; dc++) {
          int rr = t.r + dr, cc = t.c + dc;
          if (!inBounds(rr, cc)) continue;
          if (grid[rr][cc] == Cell.empty) {
            grid[rr][cc] = Cell.fog;
          }
        }
      }
    }
  }
}

class Stats {
  int shots = 0;
  int hits = 0;
  int sunk = 0;
  int turns = 0;
  void reset() {
    shots = hits = sunk = turns = 0;
  }

  String summary(String playerName) {
    final acc = shots == 0 ? 0.0 : (hits * 100 / shots);
    return '\n— Итоги для $playerName —\nВыстрелов: $shots\nПопаданий: $hits\nПотоплено: $sunk\nХодов: $turns\nТочность: ${acc.toStringAsFixed(1)}%\n';
  }
}

abstract class Player {
  final String name;
  final Board board = Board();
  final Stats stats = Stats();
  Player(this.name);

  void setup(Random rng) {
    board.placeFleetRandom(rng);
  }

  Coord nextShot(Board enemy, Random rng);
}

class HumanPlayer extends Player {
  HumanPlayer(String name) : super(name);

  void setupManual() {
    board.reset();
    print('\n=== Ручная расстановка для $name ===');
    print('Флот: ${fleetSpec.join(', ')}');
    for (final len in fleetSpec) {
      while (true) {
        Renderer.printSingle(board, 'Поле $name — разместите корабль длиной $len');
        stdout.write('Введите начальную клетку и ориентацию (H/V), напр.: B3 H. Можно ввести R для случайного размещения этого корабля: ');
        final s = stdin.readLineSync();
        if (s == null) continue;
        final t = s.trim();
        if (t.toLowerCase() == 'r') {
          final rng = Random();
          for (int tries = 0; tries < 1000; tries++) {
            final horiz = rng.nextBool();
            final r = rng.nextInt(boardSize);
            final c = rng.nextInt(boardSize);
            if (board.canPlace(r, c, len, horiz)) {
              board.placeShip(r, c, len, horiz);
              break;
            }
          }
          break;
        }
        final parts = t.split(RegExp(r'\\s+'));
        if (parts.isEmpty) { print('Пустой ввод.'); continue; }
        final coord = Input.parseCoord(parts[0]);
        if (coord == null) { print('Координата некорректна. Пример: A5'); continue; }
        bool? horiz;
        if (parts.length >= 2) {
          final o = parts[1].toUpperCase();
          if (o.startsWith('H') || o == 'Г' || o == 'ГОР') horiz = true;
          if (o.startsWith('V') || o == 'В' || o == 'ВЕР') horiz = false;
        }
        if (horiz == null) {
          stdout.write('Уточните ориентацию (H — горизонтально, V — вертикально): ');
          final o2 = stdin.readLineSync();
          if (o2 == null) continue;
          final oo = o2.trim().toUpperCase();
          if (oo.startsWith('H') || oo == 'Г') horiz = true;
          else if (oo.startsWith('V') || oo == 'В') horiz = false;
          else { print('Нужно H или V.'); continue; }
        }
        final r0 = coord.r, c0 = coord.c;
        if (!board.canPlace(r0, c0, len, horiz)) {
          print('Сюда поставить нельзя (границы/столкновение/касание). Попробуйте другое место.');
          continue;
        }
        board.placeShip(r0, c0, len, horiz);
        break;
      }
    }
    print('Ручная расстановка завершена.');
  }

  @override
  Coord nextShot(Board enemy, Random rng) {
    while (true) {
      stdout.write('$name, введите координаты выстрела (например, A5): ');
      final input = stdin.readLineSync();
      if (input == null) continue;
      final parsed = Input.parseCoord(input.trim());
      if (parsed == null) {
        print('Некорректный ввод. Используйте формат буква(A-J)+число(1-10).');
        continue;
      }
      final cell = enemy.grid[parsed.r][parsed.c];
      if (cell == Cell.hit || cell == Cell.miss || cell == Cell.fog) {
        print('Сюда уже стреляли/зона недоступна. Выберите другую цель.');
        continue;
      }
      return parsed;
    }
  }
}

class AIPlayer extends Player {
  final Set<String> tried = {};
  final List<Coord> targetQueue = [];
  AIPlayer(String name) : super(name);

  @override
  @override
Coord nextShot(Board enemy, Random rng) {
  // 1) Если добиваем—стреляем по очереди вокруг попаданий
  while (targetQueue.isNotEmpty) {
    final t = targetQueue.removeAt(0);
    final key = '${t.r},${t.c}';
    if (_isLegal(enemy, t) && !tried.contains(key)) {
      tried.add(key);
      return t;
    }
  }

  // 2) Попытка но с ограничением по количеству попыток
  for (int attempts = 0; attempts < 500; attempts++) {
    final r = rng.nextInt(boardSize);
    final c = rng.nextInt(boardSize);
    if ((r + c) % 2 != 0) continue;
    final t = Coord(r, c);
    final key = '${t.r},${t.c}';
    if (_isLegal(enemy, t) && !tried.contains(key)) {
      tried.add(key);
      return t;
    }
  }

  // 3) любой первый доступный выстрел по всей доске
  for (int r = 0; r < boardSize; r++) {
    for (int c = 0; c < boardSize; c++) {
      final t = Coord(r, c);
      final key = '${t.r},${t.c}';
      if (_isLegal(enemy, t) && !tried.contains(key)) {
        tried.add(key);
        return t;
      }
    }
  }

  // 4) на всякий
  return const Coord(0, 0);
}

  void onHit(Coord p, Board enemy) {
    final dirs = [
      const Coord(-1, 0),
      const Coord(1, 0),
      const Coord(0, -1),
      const Coord(0, 1),
    ];
    for (var d in dirs) {
      final n = Coord(p.r + d.r, p.c + d.c);
      if (_isLegal(enemy, n)) targetQueue.add(n);
    }
  }

  bool _isLegal(Board enemy, Coord p) {
    if (!enemy.inBounds(p.r, p.c)) return false;
    final cell = enemy.grid[p.r][p.c];
    return cell != Cell.hit && cell != Cell.miss && cell != Cell.fog;
  }
}

class Input {
  static final RegExp _re = RegExp(r'^(?:([A-Ja-j])\\s*(10|[1-9]))$');

  static Coord? parseCoord(String s) {
    final m = _re.firstMatch(s.replaceAll(',', '.').replaceAll(' ', ''));
    if (m == null) return _altParse(s);
    final colChar = m.group(1)!;
    final rowStr = m.group(2)!;
    int c = colChar.toUpperCase().codeUnitAt(0) - 'A'.codeUnitAt(0);
    int r = int.parse(rowStr) - 1;
    if (r < 0 || r >= boardSize || c < 0 || c >= boardSize) return null;
    return Coord(r, c);
  }

  static Coord? _altParse(String s) {
    final clean = s.trim().toUpperCase().replaceAll(RegExp(r'[^A-J0-9]'), '');
    if (clean.isEmpty) return null;
    final letter = RegExp(r'[A-J]').firstMatch(clean);
    final digits = RegExp(r'(10|[0-9])').allMatches(clean).map((m) => m.group(0)!).join();
    if (letter == null || digits.isEmpty) return null;
    int c = letter.group(0)!.codeUnitAt(0) - 'A'.codeUnitAt(0);
    int r = int.parse(digits) - 1;
    if (r < 0 || r >= boardSize || c < 0 || c >= boardSize) return null;
    return Coord(r, c);
  }
}

class Renderer {
  static const letters = 'A B C D E F G H I J';

  static void printBoards(Board left, String leftTitle, Board right, String rightTitle, {bool revealRight = false}) {
    final leftLines = _boardLines(left, leftTitle, revealShips: true);
    final rightLines = _boardLines(right, rightTitle, revealShips: revealRight);
    final width = max(leftLines.map((l) => l.length).reduce(max), 40);
    for (int i = 0; i < leftLines.length; i++) {
      final a = leftLines[i].padRight(width);
      final b = i < rightLines.length ? rightLines[i] : '';
      print('$a   $b');
    }
  }

  static void printSingle(Board b, String title, {bool revealShips = true}) {
    final lines = _boardLines(b, title, revealShips: revealShips);
    for (final line in lines) {
      print(line);
    }
  }

  static List<String> _boardLines(Board b, String title, {required bool revealShips}) {
    final lines = <String>[];
    lines.add('┌──── $title ────┐');
    lines.add('    $letters');
    for (int r = 0; r < boardSize; r++) {
      final sb = StringBuffer();
      sb.write(r + 1 < 10 ? ' ${r + 1} ' : '${r + 1} ');
      for (int c = 0; c < boardSize; c++) {
        final cell = b.grid[r][c];
        String ch;
        switch (cell) {
          case Cell.empty:
            ch = '·';
            break;
          case Cell.ship:
            ch = revealShips ? '■' : '·';
            break;
          case Cell.hit:
            ch = '✖';
            break;
          case Cell.miss:
            ch = '•';
            break;
          case Cell.fog:
            ch = revealShips ? '◌' : '•';
            break;
        }
        sb.write(' $ch');
      }
      lines.add(sb.toString());
    }
    lines.add('');
    return lines;
  }
}

class Game {
  final Random rng = Random();
  late Player p1;
  late Player p2;

  void start() {
    print('==============================');
    print('        М О Р С К О Й  Б О Й  ');
    print('==============================');
    while (true) {
      _setupMatch();
      _playMatch();
      if (!_askYesNo('Сыграть ещё раз? (y/n): ')) break;
    }
    print('Спасибо за игру!');
  }

    bool _askYesNo(String prompt) {
    while (true) {
      stdout.write(prompt);
      final s = stdin.readLineSync();
      if (s == null) continue;
      final t = s.trim().toLowerCase();
      if (t == 'y' || t == 'д' || t == 'да') return true;
      if (t == 'n' || t == 'н' || t == 'нет') return false;
      print('Пожалуйста, ответьте y/д/да или n/н/нет.');
    }
  }

  bool _askPvP({bool withPrompt = true}) {
    if (withPrompt) {
      print('Режимы:');
      print('1) Игрок vs Компьютер');
      print('2) Игрок vs Игрок (на одном ПК)');
    }
    while (true) {
      stdout.write(withPrompt ? 'Выберите режим (1/2): ' : '');
      final s = stdin.readLineSync();
      if (s == null || s.isEmpty) return false;
      final t = s.trim();
      if (t == '1') return false;
      if (t == '2') return true;
      if (!withPrompt) return false;
      print('Некорректно. Введите 1 или 2.');
    }
  }

  String _askName(String label) {
    stdout.write('$label, введите имя: ');
    final s = stdin.readLineSync();
    return (s == null || s.trim().isEmpty) ? label : s.trim();
  }

  void _setupMatch() {
    p1 = _askPvP() ? HumanPlayer(_askName('Игрок 1')) : HumanPlayer(_askName('Игрок'));
    p2 = (p1 is HumanPlayer && _askPvP(withPrompt: false))
        ? HumanPlayer(_askName('Игрок 2'))
        : AIPlayer('Компьютер');

    _maybeManualPlacement(p1);
    _clearScreen();
    _maybeManualPlacement(p2);

    print('\nРасстановка завершена. Начинаем!');
  }

  void _maybeManualPlacement(Player pl) {
    if (pl is HumanPlayer) {
      print('\nХод на расстановку: ${pl.name}');
      if (_askYesNo('Хотите расставить корабли вручную для ${pl.name}? (y/n): ')) {
        pl.setupManual();
      } else {
        pl.setup(rng);
        print('Корабли ${pl.name} расставлены случайно.');
      }
      stdout.write('Нажмите Enter, чтобы продолжить...');
      stdin.readLineSync();
    } else {
      pl.setup(rng);
      print('Корабли ${pl.name} расставлены случайно.');
    }
  }

  void _clearScreen() {
    try { 
      stdout.write('\x1B[2J\x1B[H');
    } catch (_) {}
    print(List.filled(10, '').join('\n'));
  }

  void _playMatch() {
    p1.stats.reset();
    p2.stats.reset();
    int turn = 0;

    while (true) {
      final attacker = turn == 0 ? p1 : p2;
      final defender = turn == 0 ? p2 : p1;

      print('\nХод: ${attacker.name}');
      Renderer.printBoards(
        attacker.board, 'Поле ${attacker.name}',
        defender.board, 'Цели по ${defender.name}',
        revealRight: false
      );

      final shot = attacker.nextShot(defender.board, rng);
      final result = _applyShot(defender.board, shot, attacker, defender);

      attacker.stats.shots++;
      attacker.stats.turns++;

      if (defender.board.allSunk()) {
        print('\n*** Победитель: ${attacker.name}! ***');
        Renderer.printBoards(
          attacker.board, 'Поле ${attacker.name}',
          defender.board, 'Поле ${defender.name} (раскрыто)',
          revealRight: true
        );
        print(attacker.stats.summary(attacker.name));
        print(defender.stats.summary(defender.name));
        return;
      }

      if (result == ShotResult.hit || result == ShotResult.sunk) {
        print('Попадание — ${attacker.name} ходит ещё раз!');
      } else {
        turn = 1 - turn;
      }
    }
  }

  ShotResult _applyShot(Board def, Coord p, Player attacker, Player defender) {
    final cell = def.grid[p.r][p.c];
    if (cell == Cell.hit || cell == Cell.miss || cell == Cell.fog) {
      print('(!) Сюда уже стреляли или зона помечена. Ход пропущен.');
      return ShotResult.miss;
    }

    if (cell == Cell.ship) {
      def.grid[p.r][p.c] = Cell.hit;
      final s = def.shipAt(p)!;
      s.hits.add(p);
      attacker.stats.hits++;

      if (attacker is AIPlayer) attacker.onHit(p, def);

      if (s.isSunk) {
        def.markSunkSurroundings(s);
        attacker.stats.sunk++;
        print('→ ${attacker.name} потопил корабль длиной ${s.tiles.length}!');
        return ShotResult.sunk;
      } else {
        print('→ ${attacker.name}: ПРЯМОЕ ПОПАДАНИЕ по ${p}!');
        return ShotResult.hit;
      }
    } else {
      def.grid[p.r][p.c] = Cell.miss;
      print('→ ${attacker.name}: Мимо (${p}).');
      return ShotResult.miss;
    }
  }
}

enum ShotResult { hit, miss, sunk }

void main() {
  try {
    final game = Game();
    game.start();
  } catch (e, st) {
    stderr.writeln('Неожиданная ошибка: $e');
    stderr.writeln(st);
    stdout.write('Попробовать запустить снова? (y/n): ');
    final ans = stdin.readLineSync();
    if (ans != null && ans.trim().toLowerCase().startsWith('y')) {
      main();
    }
  }
}