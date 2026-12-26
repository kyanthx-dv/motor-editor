import 'dart:io';
import 'package:matcher/matcher.dart';
export 'package:matcher/matcher.dart';
void expect(dynamic a, dynamic m, {String? reason, dynamic skip}) {
  final w = wrapMatcher(m); final st = {};
  if (!w.matches(a, st)) { final d = StringDescription(); w.describe(d); throw 'esperado: $d\nveio: $a ${reason ?? ''}'; }
}
final _antes = <dynamic Function()>[], _depois = <dynamic Function()>[];
void setUp(dynamic Function() f) => _antes.add(f);
void tearDown(dynamic Function() f) => _depois.add(f);
Matcher throwsA(dynamic m) => _Lanca(wrapMatcher(m));
class _Lanca extends Matcher {
  _Lanca(this.m);
  final Matcher m;
  @override
  bool matches(dynamic f, Map st) { try { f(); } catch (e) { return m.matches(e, {}); } return false; }
  @override
  Description describe(Description d) => m.describe(d.add('lança '));
}
void test(String n, dynamic Function() f){ try{ for (final x in _antes) { x(); } f(); for (final x in _depois) { x(); } print('ok  $n'); }catch(e,s){ print('FALHOU $n\n$e\n${s.toString().split("\n").where((l)=>l.contains("_test.dart:")||l.contains("motor_editor_app")).take(4).join("\n")}'); exitCode=1; } }
void group(String n, dynamic Function() f)=>f();
