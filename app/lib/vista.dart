// Modelo do viewport: escala (zoom), deslocamento (pan) e conversão entre coordenadas de tela e do mundo.
// Sem Flutter widgets: testável sozinho. O ponto do mundo sob o cursor fica parado ao mudar a escala.
import 'dart:math' as math;
import 'dart:ui';

const double zoomMin = 0.1;
const double zoomMax = 16.0;

class VistaViewport {
  VistaViewport({this.zoom = 1, this.pan = Offset.zero});

  /// Tamanho da área onde se vê o mundo e como enquadrar nela (o modo UI diz os dois).
  Size caixa = Size.zero;
  VoidCallback? aoEnquadrar;

  /// Pixels de tela por unidade do mundo.
  double zoom;

  /// Posição, em pixels de tela, da origem (0, 0) do mundo.
  Offset pan;

  Offset mundo(Offset tela) => Offset((tela.dx - pan.dx) / zoom, (tela.dy - pan.dy) / zoom);
  Offset tela(Offset mundo) => Offset(mundo.dx * zoom + pan.dx, mundo.dy * zoom + pan.dy);

  /// Multiplica a escala por [fator] (dentro de [zoomMin], [zoomMax]) mantendo parado o ponto do mundo sob [cursor].
  void zoomEm(Offset cursor, double fator) {
    _alvo = null;
    final antes = mundo(cursor);
    zoom = (zoom * fator).clamp(zoomMin, zoomMax).toDouble();
    pan = Offset(cursor.dx - antes.dx * zoom, cursor.dy - antes.dy * zoom);
  }

  // ---- zoom suave: a escala caminha até um alvo, quadro a quadro, sempre ancorada no cursor ----
  double? _alvo;
  Offset _ancora = Offset.zero;

  /// Há uma animação de zoom em andamento.
  bool get animando => _alvo != null;

  /// Pede um zoom por [fator] ancorado em [cursor]. Pedidos seguidos (roda girando) se acumulam no alvo.
  void zoomSuave(Offset cursor, double fator) {
    final base = _alvo ?? zoom;
    final alvo = (base * fator).clamp(zoomMin, zoomMax).toDouble();
    _ancora = cursor;
    _alvo = (alvo - zoom).abs() < 1e-9 ? null : alvo;
  }

  /// Avança a animação [dt] segundos (aproximação exponencial, ~16/s). Devolve `true` enquanto ainda anima.
  /// O ponto do mundo sob a âncora fica parado em todos os quadros.
  bool passo(double dt) {
    final alvo = _alvo;
    if (alvo == null) return false;
    final k = 1 - math.exp(-dt * 16);
    var z = zoom + (alvo - zoom) * k;
    if ((alvo - z).abs() < alvo * 0.002) z = alvo;
    final antes = mundo(_ancora);
    zoom = z;
    pan = Offset(_ancora.dx - antes.dx * z, _ancora.dy - antes.dy * z);
    if (z == alvo) {
      _alvo = null;
      return false;
    }
    return true;
  }

  /// Cancela a animação deixando a escala onde está (usado antes de enquadrar).
  void cancelarAnimacao() => _alvo = null;

  void deslocar(Offset delta) => pan += delta;

  /// Centraliza uma área `larg x alt` do mundo (a partir de 0,0) dentro de [caixa].
  void enquadrar(Size caixa, double larg, double alt, {double margem = 24}) {
    if (caixa.isEmpty) return;
    _alvo = null;
    final z = math.min((caixa.width - 2 * margem) / larg, (caixa.height - 2 * margem) / alt);
    zoom = z.clamp(zoomMin, zoomMax).toDouble();
    pan = Offset((caixa.width - larg * zoom) / 2, (caixa.height - alt * zoom) / 2);
  }

  /// Fator de escala para um movimento de roda: 10% por "clique" (dy = 100), no máximo 3 cliques por evento.
  /// Rodas de alta resolução (dy pequeno) dão passos proporcionalmente menores.
  static double fatorDaRoda(double dy) =>
      math.pow(1.1, -(dy / 100).clamp(-3.0, 3.0)).toDouble();
}
